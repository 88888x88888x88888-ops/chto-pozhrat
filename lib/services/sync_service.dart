import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../models/models.dart';
import 'platform_helper.dart';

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

const int kMaxSyncPhotoRawBytes = 1024 * 1024;
const Set<String> _kAllowedSyncPhotoMimes = {
  'image/jpeg',
  'image/png',
  'image/webp',
};

/// Built-in local Wi-Fi HTTP sync server so desktop or a designated phone
/// can act as the home Family Sync Hub with zero external cloud.
class LanSyncServer {
  HttpServer? _server;
  int get port => _server?.port ?? 0;
  bool get isRunning => _server != null;

  final FamilyStoreState Function() _readState;
  final Future<FamilyStoreState> Function(FamilyStoreState incoming) _onMerge;
  final String Function() _readFamilyCode;
  final Future<Directory> Function()? _resolvePhotosDir;
  final Future<ShoppingCheckFlag> Function(ShoppingCheckFlag flag)?
      _onShoppingCheck;
  final Set<WebSocket> _wsClients = <WebSocket>{};

  LanSyncServer({
    required FamilyStoreState Function() readState,
    required Future<FamilyStoreState> Function(FamilyStoreState incoming) onMerge,
    required String Function() readFamilyCode,
    Future<Directory> Function()? resolvePhotosDir,
    Future<ShoppingCheckFlag> Function(ShoppingCheckFlag flag)? onShoppingCheck,
  })  : _readState = readState,
        _onMerge = onMerge,
        _readFamilyCode = readFamilyCode,
        _resolvePhotosDir = resolvePhotosDir,
        _onShoppingCheck = onShoppingCheck;

  Future<Directory> _sharedPhotosDir() async {
    final base = _resolvePhotosDir != null
        ? await _resolvePhotosDir()
        : Directory.systemTemp;
    final dir = Directory(p.join(base.path, 'shared'));
    await dir.create(recursive: true);
    return dir;
  }

  Future<({File file, String mime})?> _findSharedPhoto(
    Directory sharedDir,
    String photoId,
  ) async {
    for (final ext in const ['.jpg', '.png', '.webp']) {
      final f = File(p.join(sharedDir.path, '$photoId$ext'));
      if (await f.exists()) {
        final mime = ext == '.png'
            ? 'image/png'
            : ext == '.webp'
                ? 'image/webp'
                : 'image/jpeg';
        return (file: f, mime: mime);
      }
    }
    return null;
  }

  Future<bool> _requireAuth(HttpRequest req) async {
    final configuredCode = _readFamilyCode().trim();
    if (configuredCode.isEmpty) {
      req.response.statusCode = 401;
      req.response.write(
        jsonEncode({'ok': false, 'error': 'Family code not configured'}),
      );
      await req.response.close();
      return false;
    }
    final expectedHash = hashFamilyCode(configuredCode);
    final authHeader = (req.headers.value('x-family-token') ?? '').trim();
    if (authHeader != expectedHash) {
      req.response.statusCode = 401;
      req.response.write(jsonEncode({'ok': false, 'error': 'Invalid family code'}));
      await req.response.close();
      return false;
    }
    return true;
  }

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
    for (final ws in _wsClients.toList()) {
      try {
        await ws.close();
      } catch (_) {}
    }
    _wsClients.clear();
    final s = _server;
    _server = null;
    if (s != null) {
      await s.close(force: true);
    }
  }

  void broadcastShoppingCheck(ShoppingCheckFlag flag) {
    if (_wsClients.isEmpty) return;
    final frame = jsonEncode({
      'type': 'shopping_check',
      'itemKey': flag.id,
      'checked': flag.checked,
      'checkedBy': flag.checkedBy,
      'updatedAt': flag.updatedAt,
    });
    for (final ws in _wsClients.toList()) {
      try {
        ws.add(frame);
      } catch (_) {
        _wsClients.remove(ws);
      }
    }
  }

  Future<void> _handleRequest(HttpRequest req) async {
    try {
      if (req.method == 'GET' && req.uri.path == '/api/shopping/ws') {
        final configuredCode = _readFamilyCode().trim();
        final token = (req.uri.queryParameters['token'] ?? '').trim().toLowerCase();
        if (configuredCode.isEmpty || token != hashFamilyCode(configuredCode)) {
          req.response.headers.set('Content-Type', 'application/json; charset=utf-8');
          req.response.statusCode = 401;
          req.response.write(jsonEncode({'ok': false, 'error': 'Invalid token'}));
          await req.response.close();
          return;
        }
        final ws = await WebSocketTransformer.upgrade(req);
        _wsClients.add(ws);
        ws.listen(
          (msg) {
            if (msg == 'ping') {
              try {
                ws.add('pong');
              } catch (_) {}
            }
          },
          onDone: () => _wsClients.remove(ws),
          onError: (_) => _wsClients.remove(ws),
          cancelOnError: true,
        );
        return;
      }

      req.response.headers.set('Content-Type', 'application/json; charset=utf-8');

      if (req.method == 'POST' && req.uri.path == '/api/shopping/check') {
        if (!await _requireAuth(req)) return;
        final bodyStr = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(bodyStr);
        if (decoded is! Map<String, dynamic>) {
          req.response.statusCode = 400;
          req.response.write(jsonEncode({'ok': false, 'error': 'Invalid JSON'}));
          await req.response.close();
          return;
        }
        final itemKey = ('${decoded['itemKey'] ?? decoded['id'] ?? ''}').trim();
        if (itemKey.isEmpty) {
          req.response.statusCode = 400;
          req.response.write(jsonEncode({'ok': false, 'error': 'Missing itemKey'}));
          await req.response.close();
          return;
        }
        final incoming = ShoppingCheckFlag(
          id: itemKey,
          checked: decoded['checked'] == true,
          checkedBy: ('${decoded['checkedBy'] ?? ''}').trim(),
          updatedAt: (decoded['updatedAt'] as num?)?.toInt() ??
              DateTime.now().millisecondsSinceEpoch,
        );
        final resolved =
            _onShoppingCheck != null ? await _onShoppingCheck(incoming) : incoming;
        broadcastShoppingCheck(resolved);
        req.response.statusCode = 200;
        req.response.write(
          jsonEncode({'ok': true, 'flag': resolved.toJson(), 'pushed': true}),
        );
        await req.response.close();
        return;
      }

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

      final photoMatch = req.method == 'GET'
          ? RegExp(r'^/api/photos/([a-f0-9]{32})$', caseSensitive: false)
              .firstMatch(req.uri.path)
          : null;
      if (photoMatch != null) {
        final photoId = photoMatch.group(1)!.toLowerCase();
        final sharedDir = await _sharedPhotosDir();
        final hit = await _findSharedPhoto(sharedDir, photoId);
        if (hit == null) {
          req.response.statusCode = 404;
          req.response.write(jsonEncode({'ok': false, 'error': 'Photo not found'}));
          await req.response.close();
          return;
        }
        final bytes = await hit.file.readAsBytes();
        req.response.statusCode = 200;
        req.response.headers.set('Content-Type', hit.mime);
        req.response.headers
            .set('Cache-Control', 'public, max-age=31536000, immutable');
        req.response.add(bytes);
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && req.uri.path == '/api/photos/exists') {
        if (!await _requireAuth(req)) return;
        final bodyStr = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(bodyStr);
        final rawIds = (decoded is Map ? decoded['ids'] : null) as List? ?? const [];
        final sharedDir = await _sharedPhotosDir();
        final existing = <String>[];
        final seen = <String>{};
        final idRx = RegExp(r'^[a-f0-9]{32}$', caseSensitive: false);
        for (final raw in rawIds) {
          final clean = '$raw'.trim().toLowerCase();
          if (!idRx.hasMatch(clean) || !seen.add(clean)) continue;
          if (await _findSharedPhoto(sharedDir, clean) != null) {
            existing.add(clean);
          }
          if (existing.length >= 100) break;
        }
        req.response.statusCode = 200;
        req.response.write(jsonEncode({'ok': true, 'existing': existing}));
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && req.uri.path == '/api/photos') {
        if (!await _requireAuth(req)) return;
        final bodyStr = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(bodyStr);
        if (decoded is! Map<String, dynamic>) {
          req.response.statusCode = 400;
          req.response.write(jsonEncode({'ok': false, 'error': 'Invalid JSON'}));
          await req.response.close();
          return;
        }
        final contentType =
            ('${decoded['contentType'] ?? ''}').trim().toLowerCase();
        if (!_kAllowedSyncPhotoMimes.contains(contentType)) {
          req.response.statusCode = 400;
          req.response.write(
            jsonEncode({'ok': false, 'error': 'Unsupported contentType'}),
          );
          await req.response.close();
          return;
        }
        final cleanB64 =
            ('${decoded['dataBase64'] ?? ''}').replaceAll(RegExp(r'\s+'), '');
        final Uint8List bytes;
        try {
          bytes = base64Decode(cleanB64);
        } catch (_) {
          req.response.statusCode = 400;
          req.response.write(jsonEncode({'ok': false, 'error': 'Invalid base64'}));
          await req.response.close();
          return;
        }
        if (bytes.isEmpty || bytes.length > kMaxSyncPhotoRawBytes) {
          req.response.statusCode = 413;
          req.response.write(
            jsonEncode({'ok': false, 'error': 'Photo exceeds 1 MB limit'}),
          );
          await req.response.close();
          return;
        }
        final photoId = sha256.convert(bytes).toString().substring(0, 32);
        final ext = contentType == 'image/png'
            ? '.png'
            : contentType == 'image/webp'
                ? '.webp'
                : '.jpg';
        final sharedDir = await _sharedPhotosDir();
        final outFile = File(p.join(sharedDir.path, '$photoId$ext'));
        if (!await outFile.exists()) {
          await outFile.writeAsBytes(bytes, flush: true);
        }
        final host = req.headers.value('host')?.trim();
        final origin =
            (host != null && host.isNotEmpty) ? 'http://$host' : 'http://127.0.0.1:$port';
        req.response.statusCode = 200;
        req.response.write(
          jsonEncode({
            'ok': true,
            'photoId': photoId,
            'url': '$origin/api/photos/$photoId',
          }),
        );
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && req.uri.path == '/api/sync/merge') {
        if (!await _requireAuth(req)) return;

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
                  'User-Agent': 'chto-pozhrat/1.5.0',
                },
              ),
            );

  static String normalizeBaseUrl(String baseUrl) {
    var cleanUrl = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleanUrl.isEmpty) return '';
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      cleanUrl = 'http://$cleanUrl';
    }
    return cleanUrl;
  }

  static String buildShoppingWsUrl(String baseUrl, String familyCode) {
    final cleanUrl = normalizeBaseUrl(baseUrl);
    final code = familyCode.trim();
    if (cleanUrl.isEmpty || code.isEmpty) return '';
    final wsBase = cleanUrl.startsWith('https://')
        ? 'wss://${cleanUrl.substring('https://'.length)}'
        : 'ws://${cleanUrl.substring('http://'.length)}';
    return '$wsBase/api/shopping/ws?token=${hashFamilyCode(code)}';
  }

  Future<bool> sendShoppingCheckSignal({
    required String baseUrl,
    required String familyCode,
    required ShoppingCheckFlag flag,
  }) async {
    final cleanUrl = normalizeBaseUrl(baseUrl);
    final code = familyCode.trim();
    if (cleanUrl.isEmpty || code.isEmpty) return false;
    try {
      final resp = await _dio.post<Map<String, dynamic>>(
        '$cleanUrl/api/shopping/check',
        data: {
          'itemKey': flag.id,
          'checked': flag.checked,
          'checkedBy': flag.checkedBy,
          'updatedAt': flag.updatedAt,
        },
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'X-Family-Token': hashFamilyCode(code),
          },
        ),
      );
      return resp.statusCode == 200 && resp.data?['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<List<Recipe>> syncLocalPhotosToEndpoint({
    required String baseUrl,
    required String familyCode,
    required List<Recipe> recipes,
    required int nowMs,
    Future<void> Function(String photoId, Uint8List bytes, String contentType)?
        onCacheLocal,
  }) async {
    final code = familyCode.trim();
    if (code.isEmpty) return recipes;
    var cleanUrl = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleanUrl.isEmpty) return recipes;
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      cleanUrl = 'http://$cleanUrl';
    }

    final candidates = <String,
        ({String photoId, Uint8List bytes, String contentType})>{};
    for (final r in recipes) {
      if (r.deleted) continue;
      final img = r.imagePath.trim();
      if (img.isEmpty ||
          img.startsWith('asset:') ||
          img.startsWith('http://') ||
          img.startsWith('https://') ||
          img.startsWith('data:image/')) {
        continue;
      }
      if (candidates.containsKey(img)) continue;
      final f = File(img);
      if (!f.existsSync()) continue;
      try {
        final bytes = await f.readAsBytes();
        if (bytes.isEmpty || bytes.length > kMaxSyncPhotoRawBytes) continue;
        final photoId = sha256.convert(bytes).toString().substring(0, 32);
        final contentType = PlatformHelper.mimeTypeForBytesOrPath(bytes, img);
        candidates[img] =
            (photoId: photoId, bytes: bytes, contentType: contentType);
      } catch (_) {}
    }

    if (candidates.isEmpty) return recipes;

    final token = hashFamilyCode(code);
    final uniqueIds = {
      for (final c in candidates.values) c.photoId,
    }.toList();
    final existingOnServer = <String>{};

    for (var i = 0; i < uniqueIds.length; i += 80) {
      final chunk = uniqueIds.sublist(
        i,
        i + 80 > uniqueIds.length ? uniqueIds.length : i + 80,
      );
      try {
        final resp = await _dio.post<Map<String, dynamic>>(
          '$cleanUrl/api/photos/exists',
          data: {'ids': chunk},
          options: Options(
            headers: {
              'Content-Type': 'application/json',
              'X-Family-Token': token,
            },
          ),
        );
        final list = (resp.data?['existing'] as List?) ?? const [];
        for (final id in list) {
          existingOnServer.add('$id'.toLowerCase());
        }
      } catch (_) {
        // Ignore connectivity errors here; main state sync handles reporting
        return recipes;
      }
    }

    final uploadedIds = <String>{...existingOnServer};
    final pathToUrl = <String, String>{};
    final alreadyAttemptedUpload = <String>{};

    for (final entry in candidates.entries) {
      final item = entry.value;
      if (!uploadedIds.contains(item.photoId) &&
          alreadyAttemptedUpload.add(item.photoId)) {
        try {
          final resp = await _dio.post<Map<String, dynamic>>(
            '$cleanUrl/api/photos',
            data: {
              'contentType': item.contentType,
              'dataBase64': base64Encode(item.bytes),
            },
            options: Options(
              headers: {
                'Content-Type': 'application/json',
                'X-Family-Token': token,
              },
            ),
          );
          if (resp.data?['ok'] == true) {
            uploadedIds.add(item.photoId);
          }
        } catch (_) {}
      }

      if (uploadedIds.contains(item.photoId)) {
        await onCacheLocal?.call(item.photoId, item.bytes, item.contentType);
        pathToUrl[entry.key] = '$cleanUrl/api/photos/${item.photoId}';
      }
    }

    if (pathToUrl.isEmpty) return recipes;
    return [
      for (final r in recipes)
        if (!r.deleted && pathToUrl.containsKey(r.imagePath.trim()))
          r.copyWith(
            imagePath: pathToUrl[r.imagePath.trim()]!,
            updatedAt: nowMs,
          )
        else
          r,
    ];
  }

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
