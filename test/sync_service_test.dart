import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:chto_pozhrat/models/models.dart';
import 'package:chto_pozhrat/services/store_repository.dart';
import 'package:chto_pozhrat/services/sync_service.dart';
import 'package:chto_pozhrat/services/update_service.dart';

void main() {
  test('mergeFamilyStates preserves newer items and deletes without resurrecting old items', () {
    final local = FamilyStoreState(
      lang: 'ru',
      activeMemberId: 'mom',
      recipes: const [
        Recipe(id: 'r1', title: 'Борщ v1', updatedAt: 100),
        Recipe(id: 'r2', title: 'Котлеты', updatedAt: 200),
      ],
      votes: const [
        WeeklyVote(
          id: 'v1',
          memberId: 'mom',
          recipeId: 'r1',
          weekKey: '2026-W50',
          updatedAt: 150,
        ),
      ],
      updatedAt: 200,
    );

    final remote = FamilyStoreState(
      lang: 'en',
      activeMemberId: 'dad',
      recipes: const [
        Recipe(id: 'r1', title: 'Борщ семейный', updatedAt: 300),
        Recipe(id: 'r2', title: 'Котлеты', updatedAt: 250, deleted: true),
        Recipe(id: 'r3', title: 'Сырники', updatedAt: 260),
      ],
      votes: const [
        WeeklyVote(
          id: 'v2',
          memberId: 'dad',
          recipeId: 'r3',
          weekKey: '2026-W50',
          updatedAt: 280,
        ),
      ],
      updatedAt: 300,
    );

    final merged = mergeFamilyStates(local, remote);
    // Local device preferences remain intact
    expect(merged.lang, 'ru');
    expect(merged.activeMemberId, 'mom');

    final r1 = merged.recipes.firstWhere((r) => r.id == 'r1');
    final r2 = merged.recipes.firstWhere((r) => r.id == 'r2');
    final r3 = merged.recipes.firstWhere((r) => r.id == 'r3');
    expect(r1.title, 'Борщ семейный');
    expect(r2.deleted, isTrue);
    expect(r3.title, 'Сырники');
    expect(merged.votes.length, 2);
  });

  test('LanSyncServer and SyncClient synchronize two devices over localhost HTTP', () async {
    var hubState = const FamilyStoreState(
      recipes: [Recipe(id: 'hub_rec', title: 'Овсяноблин', updatedAt: 100)],
      updatedAt: 100,
    );

    final server = LanSyncServer(
      readState: () => hubState,
      onMerge: (incoming) async {
        hubState = mergeFamilyStates(hubState, incoming);
        return hubState;
      },
      readFamilyCode: () => '123456',
    );
    final port = await server.start(0);
    try {
      const phoneState = FamilyStoreState(
        votes: [
          WeeklyVote(
            id: 'vote_dad',
            memberId: 'dad',
            recipeId: 'hub_rec',
            weekKey: '2026-W50',
            updatedAt: 250,
          ),
        ],
        updatedAt: 250,
      );

      final client = SyncClient();
      final merged = await client.syncWithEndpoint(
        baseUrl: 'http://127.0.0.1:$port',
        familyCode: '123456',
        localState: phoneState,
      );

      expect(merged.recipes.any((r) => r.id == 'hub_rec'), isTrue);
      expect(hubState.votes.any((v) => v.id == 'vote_dad'), isTrue);
    } finally {
      await server.stop();
    }
  });

  test('AppUpdateService compares semver and enforces weekly check', () {
    expect(AppUpdateService.isNewerVersion('1.0.1', '1.0.0'), isTrue);
    expect(AppUpdateService.isNewerVersion('1.0.0', '1.0.0'), isFalse);
    final now = 1800000000;
    expect(AppUpdateService.shouldRunWeeklyCheck(0, now), isTrue);
    expect(
      AppUpdateService.shouldRunWeeklyCheck(now - kWeeklyUpdateCheckSecs + 60, now),
      isFalse,
    );
    expect(
      AppUpdateService.shouldRunWeeklyCheck(now - kWeeklyUpdateCheckSecs, now),
      isTrue,
    );
  });

  test('SyncConfig defaults to empty familyCode and server rejects empty PIN with 401', () async {
    expect(const SyncConfig().familyCode, isEmpty);
    expect(SyncConfig.fromJson(const <String, dynamic>{}).familyCode, isEmpty);

    var hubState = const FamilyStoreState();
    final server = LanSyncServer(
      readState: () => hubState,
      onMerge: (incoming) async => incoming,
      readFamilyCode: () => '',
    );
    final port = await server.start(0);
    final httpClient = HttpClient();
    try {
      final req = await httpClient.postUrl(
        Uri.parse('http://127.0.0.1:$port/api/sync/merge'),
      );
      req.headers.set('X-Family-Token', hashFamilyCode(''));
      req.write('{}');
      final resp = await req.close();
      expect(resp.statusCode, equals(401));
    } finally {
      httpClient.close(force: true);
      await server.stop();
    }
  });

  test('SyncMode.cloud resolves to default Cloudflare Workers URL and round-trips JSON', () {
    const cloudCfg = SyncConfig(
      mode: SyncMode.cloud,
      familyCode: 'ABCD-EFGH-JKLM',
      serverUrl: '',
    );
    expect(resolveSyncEndpointUrl(cloudCfg), equals(kDefaultCloudSyncUrl));

    const customCfg = SyncConfig(
      mode: SyncMode.remoteServer,
      familyCode: 'ABCD-EFGH-JKLM',
      serverUrl: 'https://nas.example.com:18550',
    );
    expect(resolveSyncEndpointUrl(customCfg), equals('https://nas.example.com:18550'));

    final parsed = SyncConfig.fromJson(const {
      'mode': 'cloud',
      'familyCode': 'ABCD-EFGH-JKLM',
    });
    expect(parsed.mode, equals(SyncMode.cloud));
    expect(parsed.familyCode, equals('ABCD-EFGH-JKLM'));
    expect(parsed.toJson()['mode'], equals('cloud'));
  });

  test('generateFamilySyncCode produces XXXX-XXXX-XXXX format with unambiguous alphabet', () {
    final code = generateFamilySyncCode();
    expect(code.length, equals(14));
    expect(RegExp(r'^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4}-[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4}-[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4}$').hasMatch(code), isTrue);
  });

  test('syncPollIntervalFor uses 3 minutes for cloud and 45 seconds for LAN/custom', () {
    expect(syncPollIntervalFor(SyncMode.cloud), equals(const Duration(minutes: 3)));
    expect(syncPollIntervalFor(SyncMode.lanClient), equals(const Duration(seconds: 45)));
    expect(syncPollIntervalFor(SyncMode.remoteServer), equals(const Duration(seconds: 45)));
  });

  test('LanSyncServer.selectLanIpsFromEntries prioritizes Wi-Fi/hotspot and drops cellular/virtual IPs', () {
    final selected = LanSyncServer.selectLanIpsFromEntries([
      (name: 'rmnet_data0', address: '10.120.4.55'),
      (name: 'ccmni0', address: '10.55.1.12'),
      (name: 'clat4', address: '192.0.0.4'),
      (name: 'tun0', address: '10.8.0.2'),
      (name: 'vEthernet (WSL)', address: '172.24.0.1'),
      (name: 'Tailscale', address: '100.64.12.9'),
      (name: 'lo', address: '127.0.0.1'),
      (name: 'Wi-Fi', address: '169.254.10.5'),
      (name: 'eth0', address: '192.168.1.10'),
      (name: 'wlan0', address: '192.168.1.42'),
      (name: 'ap0', address: '192.168.43.1'),
    ]);

    expect(selected, equals(['192.168.1.10', '192.168.1.42', '192.168.43.1']));
  });

  test('rolloverExpiredWeekVotes clears past-week votes while keeping current/future votes and favorites', () {
    const initial = FamilyStoreState(
      currentWeekKey: '2026-W49',
      recipes: [
        Recipe(id: 'r_fav', title: 'Борщ', isFavorite: true, updatedAt: 100),
      ],
      votes: [
        WeeklyVote(
          id: '2026-W49__mom__r_fav',
          memberId: 'mom',
          recipeId: 'r_fav',
          weekKey: '2026-W49',
          updatedAt: 100,
        ),
        WeeklyVote(
          id: '2026-W50__dad__r_fav',
          memberId: 'dad',
          recipeId: 'r_fav',
          weekKey: '2026-W50',
          updatedAt: 200,
        ),
        WeeklyVote(
          id: '2026-W51__mom__r_fav',
          memberId: 'mom',
          recipeId: 'r_fav',
          weekKey: '2026-W51',
          updatedAt: 300,
        ),
      ],
      updatedAt: 300,
    );

    final rolled = rolloverExpiredWeekVotes(
      initial,
      todayWeekKey: '2026-W50',
      nowMs: 999,
    );

    expect(rolled.currentWeekKey, equals('2026-W50'));
    final oldVote = rolled.votes.firstWhere((v) => v.weekKey == '2026-W49');
    final curVote = rolled.votes.firstWhere((v) => v.weekKey == '2026-W50');
    final futVote = rolled.votes.firstWhere((v) => v.weekKey == '2026-W51');
    expect(oldVote.deleted, isTrue);
    expect(oldVote.updatedAt, equals(999));
    expect(curVote.deleted, isFalse);
    expect(futVote.deleted, isFalse);
    expect(rolled.recipes.single.isFavorite, isTrue);

    // Repeating rollover on same week is a no-op
    final unchanged = rolloverExpiredWeekVotes(
      rolled,
      todayWeekKey: '2026-W50',
      nowMs: 1234,
    );
    expect(identical(unchanged, rolled), isTrue);
  });

  test('LanSyncServer and SyncClient upload, deduplicate, and serve recipe photos', () async {
    final tempDir = await Directory.systemTemp.createTemp('chto_photo_sync_');
    final sampleJpg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4, 5, 6]);
    final expectedId = sha256.convert(sampleJpg).toString().substring(0, 32);
    final localFile = File(p.join(tempDir.path, 'dish_a.jpg'));
    await localFile.writeAsBytes(sampleJpg, flush: true);

    const familyCode = 'ABCD-1234-EFGH';
    final server = LanSyncServer(
      readState: () => const FamilyStoreState(),
      onMerge: (incoming) async => incoming,
      readFamilyCode: () => familyCode,
      resolvePhotosDir: () async => tempDir,
    );
    final port = await server.start(0);
    final httpClient = HttpClient();

    try {
      final client = SyncClient();
      final cachedIds = <String>[];
      final initialRecipes = [
        Recipe(id: 'r_local', title: 'Блюдо', imagePath: localFile.path, updatedAt: 10),
        const Recipe(id: 'r_asset', title: 'Борщ', imagePath: 'asset:assets/dishes/borscht.jpg', updatedAt: 10),
      ];

      final firstPass = await client.syncLocalPhotosToEndpoint(
        baseUrl: 'http://127.0.0.1:$port',
        familyCode: familyCode,
        recipes: initialRecipes,
        nowMs: 500,
        onCacheLocal: (photoId, bytes, ct) async {
          cachedIds.add('$photoId:$ct:${bytes.length}');
        },
      );

      final expectedUrl = 'http://127.0.0.1:$port/api/photos/$expectedId';
      expect(firstPass[0].imagePath, equals(expectedUrl));
      expect(firstPass[0].updatedAt, equals(500));
      expect(firstPass[1].imagePath, equals('asset:assets/dishes/borscht.jpg'));
      expect(cachedIds, equals(['$expectedId:image/jpeg:${sampleJpg.length}']));

      // Verify GET /api/photos/<id> returns exact bytes and content-type
      final req = await httpClient.getUrl(Uri.parse(expectedUrl));
      final resp = await req.close();
      expect(resp.statusCode, equals(200));
      expect(resp.headers.contentType?.mimeType, equals('image/jpeg'));
      final fetchedBytes = await resp.fold<List<int>>([], (a, b) => [...a, ...b]);
      expect(Uint8List.fromList(fetchedBytes), equals(sampleJpg));

      // Verify /api/photos/exists reports uploaded photo ID
      final existsReq =
          await httpClient.postUrl(Uri.parse('http://127.0.0.1:$port/api/photos/exists'));
      existsReq.headers.set('Content-Type', 'application/json');
      existsReq.headers.set('X-Family-Token', hashFamilyCode(familyCode));
      existsReq.write(jsonEncode({'ids': [expectedId, '0' * 32]}));
      final existsResp = await existsReq.close();
      expect(existsResp.statusCode, equals(200));
      final existsJson =
          jsonDecode(await utf8.decoder.bind(existsResp).join()) as Map<String, dynamic>;
      expect(existsJson['existing'], equals([expectedId]));
    } finally {
      httpClient.close(force: true);
      await server.stop();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });
}
