import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../models/models.dart';

/// Deterministic, commutative LWW merge across two device FamilyStoreState snapshots.
/// Local UI preferences (lang, activeMemberId, currentWeekKey, syncConfig) stay local.
FamilyStoreState mergeFamilyStates(
  FamilyStoreState local,
  FamilyStoreState remote,
) {
  List<T> mergeList<T>(
    List<T> a,
    List<T> b,
    String Function(T) idOf,
    int Function(T) tsOf,
  ) {
    final map = <String, T>{};
    for (final item in a) {
      map[idOf(item)] = item;
    }
    for (final item in b) {
      final key = idOf(item);
      final existing = map[key];
      if (existing == null || tsOf(item) > tsOf(existing)) {
        map[key] = item;
      }
    }
    return map.values.toList();
  }

  final mergedFlags = <String, ShoppingCheckFlag>{
    ...local.shoppingCheckFlags,
  };
  for (final entry in remote.shoppingCheckFlags.entries) {
    final prev = mergedFlags[entry.key];
    if (prev == null || entry.value.updatedAt > prev.updatedAt) {
      mergedFlags[entry.key] = entry.value;
    }
  }

  final maxTs =
      local.updatedAt > remote.updatedAt ? local.updatedAt : remote.updatedAt;

  final supporterUnlocked = local.supporterUnlocked || remote.supporterUnlocked;
  final useRemoteSupporter = remote.supporterUpdatedAt > local.supporterUpdatedAt;
  final supporterKind = supporterUnlocked
      ? (useRemoteSupporter
          ? remote.supporterKind
          : (local.supporterKind.isNotEmpty
              ? local.supporterKind
              : remote.supporterKind))
      : '';
  final supporterUpdatedAt =
      local.supporterUpdatedAt > remote.supporterUpdatedAt
          ? local.supporterUpdatedAt
          : remote.supporterUpdatedAt;

  final holidayPlan = remote.holidayPlan.updatedAt > local.holidayPlan.updatedAt
      ? remote.holidayPlan
      : local.holidayPlan;

  final useRemoteGuest = remote.extraGuestUpdatedAt > local.extraGuestUpdatedAt;
  final extraGuestServings =
      useRemoteGuest ? remote.extraGuestServings : local.extraGuestServings;
  final extraGuestUpdatedAt =
      useRemoteGuest ? remote.extraGuestUpdatedAt : local.extraGuestUpdatedAt;

  return local.copyWith(
    supporterUnlocked: supporterUnlocked,
    supporterKind: supporterKind,
    supporterUpdatedAt: supporterUpdatedAt,
    holidayPlan: holidayPlan,
    extraGuestServings: extraGuestServings,
    extraGuestUpdatedAt: extraGuestUpdatedAt,
    products: mergeList(
      local.products,
      remote.products,
      (x) => x.id,
      (x) => x.updatedAt,
    ),
    recipes: mergeList(
      local.recipes,
      remote.recipes,
      (x) => x.id,
      (x) => x.updatedAt,
    ),
    members: mergeList(
      local.members,
      remote.members,
      (x) => x.id,
      (x) => x.updatedAt,
    ),
    votes: mergeList(
      local.votes,
      remote.votes,
      (x) => x.id,
      (x) => x.updatedAt,
    ),
    mealSlots: mergeList(
      local.mealSlots,
      remote.mealSlots,
      (x) => x.id,
      (x) => x.updatedAt,
    ),
    shoppingManualItems: mergeList(
      local.shoppingManualItems,
      remote.shoppingManualItems,
      (x) => x.id,
      (x) => x.updatedAt,
    ),
    shoppingCheckFlags: mergedFlags,
    weightLog: mergeList(
      local.weightLog,
      remote.weightLog,
      (x) => x.id,
      (x) => x.updatedAt,
    ),
    updatedAt: maxTs,
  );
}

String hashFamilyCode(String familyCode) =>
    sha256.convert(utf8.encode('chto_pozhrat::$familyCode')).toString();

/// Built-in local Wi-Fi HTTP sync server so desktop or a designated phone
/// can act as the home Family Sync Hub with zero external cloud.
class LanSyncServer {
  HttpServer? _server;
  int get port => _server?.port ?? 0;
  bool get isRunning => _server != null;

  final FamilyStoreState Function() _readState;
  final Future<FamilyStoreState> Function(FamilyStoreState incoming) _onMerge;
  final String Function() _readFamilyCode;

  LanSyncServer({
    required FamilyStoreState Function() readState,
    required Future<FamilyStoreState> Function(FamilyStoreState incoming) onMerge,
    required String Function() readFamilyCode,
  })  : _readState = readState,
        _onMerge = onMerge,
        _readFamilyCode = readFamilyCode;

  Future<int> start(int preferredPort) async {
    await stop();
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, preferredPort);
    } catch (_) {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    _server!.listen(_handleRequest);
    return _server!.port;
  }

  Future<void> stop() async {
    final s = _server;
    _server = null;
    if (s != null) {
      await s.close(force: true);
    }
  }

  Future<void> _handleRequest(HttpRequest req) async {
    try {
      req.response.headers.set('Content-Type', 'application/json; charset=utf-8');

      if (req.method == 'GET' && req.uri.path == '/api/health') {
        req.response.statusCode = 200;
        req.response.write(jsonEncode({
          'ok': true,
          'app': 'chto_pozhrat',
          'updatedAt': _readState().updatedAt,
        }));
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && req.uri.path == '/api/sync/merge') {
        final configuredCode = _readFamilyCode().trim();
        if (configuredCode.isEmpty) {
          req.response.statusCode = 401;
          req.response.write(
            jsonEncode({'ok': false, 'error': 'Family code not configured'}),
          );
          await req.response.close();
          return;
        }
        final expectedHash = hashFamilyCode(configuredCode);
        final authHeader = (req.headers.value('x-family-token') ?? '').trim();
        if (authHeader != expectedHash) {
          req.response.statusCode = 401;
          req.response.write(jsonEncode({'ok': false, 'error': 'Invalid family code'}));
          await req.response.close();
          return;
        }

        final bodyStr = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(bodyStr);
        if (decoded is! Map<String, dynamic>) {
          req.response.statusCode = 400;
          req.response.write(jsonEncode({'ok': false, 'error': 'Invalid JSON'}));
          await req.response.close();
          return;
        }
        final incoming = FamilyStoreState.fromJson(decoded);
        final merged = await _onMerge(incoming);
        req.response.statusCode = 200;
        req.response.write(jsonEncode(merged.toSyncPayloadJson()));
        await req.response.close();
        return;
      }

      req.response.statusCode = 404;
      req.response.write(jsonEncode({'ok': false, 'error': 'Not found'}));
      await req.response.close();
    } catch (e) {
      try {
        req.response.statusCode = 500;
        req.response.write(jsonEncode({'ok': false, 'error': e.toString()}));
        await req.response.close();
      } catch (_) {}
    }
  }

  static Future<List<String>> localLanIps() async {
    final ips = <String>[];
    try {
      final ifaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      for (final nic in ifaces) {
        final n = nic.name.toLowerCase();
        if (n.contains('vpn') ||
            n.contains('wintun') ||
            n.contains('tailscale') ||
            n.contains('vethernet') ||
            n.contains('virtual')) {
          continue;
        }
        for (final addr in nic.addresses) {
          if (!addr.isLoopback && !addr.address.startsWith('169.254.')) {
            ips.add(addr.address);
          }
        }
      }
    } catch (_) {}
    return ips;
  }
}

class SyncClient {
  final Dio _dio;

  SyncClient({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 12),
              ),
            );

  Future<FamilyStoreState> syncWithEndpoint({
    required String baseUrl,
    required String familyCode,
    required FamilyStoreState localState,
  }) async {
    final code = familyCode.trim();
    if (code.isEmpty) {
      throw StateError('Family code is empty');
    }
    var cleanUrl = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      cleanUrl = 'http://$cleanUrl';
    }
    final resp = await _dio.post<Map<String, dynamic>>(
      '$cleanUrl/api/sync/merge',
      data: localState.toSyncPayloadJson(),
      options: Options(
        headers: {
          'Content-Type': 'application/json',
          'X-Family-Token': hashFamilyCode(code),
        },
      ),
    );
    final payload = resp.data ?? const <String, dynamic>{};
    final remote = FamilyStoreState.fromJson(payload);
    return mergeFamilyStates(localState, remote);
  }
}
