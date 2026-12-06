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

  static bool _isPrivateLanIp(String ip) {
    if (ip.startsWith('192.168.') || ip.startsWith('10.')) return true;
    if (ip.startsWith('172.')) {
      final parts = ip.split('.');
      if (parts.length == 4) {
        final second = int.tryParse(parts[1]) ?? -1;
        return second >= 16 && second <= 31;
      }
    }
    return false;
  }

  static bool _isExcludedInterface(String name) {
    final n = name.toLowerCase().trim();
    if (n.isEmpty) return false;
    const blockedSubstrings = [
      'vpn',
      'wintun',
      'tailscale',
      'vethernet',
      'virtual',
      'docker',
      'wsl',
      'hyper-v',
      'rmnet',
      'ccmni',
      'pdp',
      'clat',
      'dummy',
    ];
    for (final s in blockedSubstrings) {
      if (n.contains(s)) return true;
    }
    return RegExp(r'(^|[^a-z])(tun|tap|ppp|lo)\d*($|[^a-z])').hasMatch(n);
  }

  static bool _isPreferredLanInterface(String name) {
    final n = name.toLowerCase();
    return n.contains('wlan') ||
        n.contains('swlan') ||
        n.contains('wi-fi') ||
        n.contains('wifi') ||
        n.contains('eth') ||
        RegExp(r'(^|[^a-z])(ap|en)\d*($|[^a-z])').hasMatch(n);
  }

  static List<String> selectLanIpsFromEntries(
    List<({String name, String address})> entries,
  ) {
    final tier1 = <String>[]; // Preferred Wi-Fi / hotspot / Ethernet + RFC1918
    final tier2 = <String>[]; // Other non-excluded + RFC1918
    final tier3 = <String>[]; // Preferred interface + other IPv4
    final tier4 = <String>[]; // Remaining non-excluded

    for (final entry in entries) {
      final addr = entry.address.trim();
      if (addr.isEmpty ||
          addr.startsWith('127.') ||
          addr.startsWith('169.254.')) {
        continue;
      }
      if (_isExcludedInterface(entry.name)) {
        continue;
      }
      final preferred = _isPreferredLanInterface(entry.name);
      final isPrivate = _isPrivateLanIp(addr);
      if (preferred && isPrivate) {
        tier1.add(addr);
      } else if (isPrivate) {
        tier2.add(addr);
      } else if (preferred) {
        tier3.add(addr);
      } else {
        tier4.add(addr);
      }
    }

    final result = <String>[];
    final seen = <String>{};
    for (final ip in [...tier1, ...tier2, ...tier3, ...tier4]) {
      if (seen.add(ip)) {
        result.add(ip);
      }
    }
    return result;
  }

  static Future<List<String>> localLanIps() async {
    final entries = <({String name, String address})>[];
    try {
      final ifaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      for (final nic in ifaces) {
        for (final addr in nic.addresses) {
          entries.add((name: nic.name, address: addr.address));
        }
      }
    } catch (_) {}
    return selectLanIpsFromEntries(entries);
  }
}

const String kDefaultCloudSyncUrl = 'https://chto-pozhrat-sync.dim-sotis.workers.dev';

String resolveSyncEndpointUrl(SyncConfig cfg) =>
    cfg.mode == SyncMode.cloud ? kDefaultCloudSyncUrl : cfg.serverUrl.trim();

class SyncClient {
  final Dio _dio;

  SyncClient({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
                headers: const {
                  'User-Agent': 'chto-pozhrat/1.3.0',
                },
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
    if (cleanUrl.isEmpty) {
      throw StateError('Sync endpoint URL is empty');
    }
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      cleanUrl = 'http://$cleanUrl';
    }
    try {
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
    } on DioException catch (e) {
      throw StateError(_formatDioError(e));
    }
  }

  static String _formatDioError(DioException e) {
    final status = e.response?.statusCode;
    if (status == 401) {
      return 'Сервер отклонил Код семьи (HTTP 401)';
    }
    if (status == 413) {
      return 'База слишком большая для облака (HTTP 413)';
    }
    if (status != null) {
      return 'Ошибка сервера синхронизации (HTTP $status)';
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        'Таймаут соединения — проверьте интернет и повторите',
      DioExceptionType.connectionError =>
        'Нет связи с сервером синхронизации — проверьте интернет',
      _ => 'Сбой синхронизации: ${e.message ?? e.type.name}',
    };
  }
}
