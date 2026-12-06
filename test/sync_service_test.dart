import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chto_pozhrat/models/models.dart';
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
}
