import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../data/seed_products.dart';
import '../data/starter_recipes.dart';
import '../models/models.dart';
import 'cookbook_share_service.dart';
import 'platform_helper.dart';
import 'surprise_menu_generator.dart';
import 'sync_service.dart';
import 'update_service.dart';

const String _familyCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

Map<String, dynamic>? _decodeJsonMap(String raw) {
  final decoded = jsonDecode(raw);
  return decoded is Map<String, dynamic> ? decoded : null;
}

String generateShortFamilyCode([Random? random]) {
  final rnd = random ?? Random.secure();
  String chunk() => List.generate(
        4,
        (_) => _familyCodeAlphabet[rnd.nextInt(_familyCodeAlphabet.length)],
      ).join();
  return '${chunk()}-${chunk()}';
}

String extractFamilyCode(String rawInput) {
  final trimmed = rawInput.trim();
  if (trimmed.isEmpty) return '';
  final labeledRe = RegExp(
    r'(?:код\s*семьи|family\s*code|code)\s*[:：]\s*([A-Za-z0-9\-]{4,24})',
    caseSensitive: false,
  );
  final labeled = labeledRe.firstMatch(trimmed);
  if (labeled != null) {
    return labeled.group(1)!.toUpperCase();
  }
  final tokenRe = RegExp(
    r'\b([A-Za-z0-9]{4}(?:-[A-Za-z0-9]{4}){1,2})\b',
    caseSensitive: false,
  );
  final match = tokenRe.firstMatch(trimmed);
  if (match != null) {
    return match.group(1)!.toUpperCase();
  }
  final cleaned = trimmed.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  return cleaned.length >= 4 ? cleaned : '';
}

String generateFamilySyncCode([Random? random]) {
  final rnd = random ?? Random.secure();
  String chunk() => List.generate(
        4,
        (_) => _familyCodeAlphabet[rnd.nextInt(_familyCodeAlphabet.length)],
      ).join();
  return '${chunk()}-${chunk()}-${chunk()}';
}

Duration syncPollIntervalFor(SyncMode mode) => mode == SyncMode.cloud
    ? const Duration(minutes: 2)
    : const Duration(seconds: 30);

FamilyStoreState rolloverExpiredWeekVotes(
  FamilyStoreState source, {
  required String todayWeekKey,
  required int nowMs,
}) {
  final todayStart = weekStartFromKey(todayWeekKey);
  final curStart = weekStartFromKey(source.currentWeekKey);
  final advanceWeek = curStart.isBefore(todayStart);

  var votesChanged = false;
  final nextVotes = <WeeklyVote>[
    for (final v in source.votes)
      if (!v.deleted && weekStartFromKey(v.weekKey).isBefore(todayStart))
        (() {
          votesChanged = true;
          return v.copyWith(deleted: true, updatedAt: nowMs);
        })()
      else
        v,
  ];

  if (!advanceWeek && !votesChanged) return source;
  return source.copyWith(
    currentWeekKey: advanceWeek ? todayWeekKey : source.currentWeekKey,
    votes: votesChanged ? nextVotes : source.votes,
    updatedAt: votesChanged ? nowMs : source.updatedAt,
  );
}

bool hasUsableRecipePhoto(String path) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) return false;
  if (trimmed.startsWith('asset:')) {
    final assetPath =
        trimmed.substring('asset:'.length).trim().replaceAll('\\', '/');
    return kBundledStarterAssetPaths.contains(assetPath);
  }
  if (trimmed.startsWith('http://') ||
      trimmed.startsWith('https://') ||
      trimmed.startsWith('data:image/')) {
    return true;
  }
  return File(trimmed).existsSync();
}

const int kFreeRecipeLimit = 50;

extension FamilyStoreRecipeLimits on FamilyStoreState {
  int get activeRecipeCount => recipes.where((r) => !r.deleted).length;
  bool get canAddMoreRecipes =>
      supporterUnlocked || activeRecipeCount < kFreeRecipeLimit;
}

String isoWeekKey(DateTime dt) {
  // ISO 8601 week key YYYY-Www
  final monday = dt.subtract(Duration(days: dt.weekday - 1));
  final thursday = monday.add(const Duration(days: 3));
  final jan1 = DateTime(thursday.year, 1, 1);
  final weekNum = ((thursday.difference(jan1).inDays) ~/ 7) + 1;
  return '${thursday.year}-W${weekNum.toString().padLeft(2, '0')}';
}

DateTime weekStartFromKey(String weekKey) {
  final parts = weekKey.split('-W');
  final year = int.tryParse(parts.first) ?? DateTime.now().year;
  final week = (parts.length > 1 ? int.tryParse(parts[1]) : null) ?? 1;
  final jan4 = DateTime(year, 1, 4);
  final week1Monday = jan4.subtract(Duration(days: jan4.weekday - 1));
  return week1Monday.add(Duration(days: (week - 1) * 7));
}

String formatWeekRange(String weekKey) {
  final mon = weekStartFromKey(weekKey);
  final sun = mon.add(const Duration(days: 6));
  String fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}';
  return '${fmt(mon)} – ${fmt(sun)}';
}

List<String> upcomingWeekKeys(String startWeekKey, int count) {
  final baseMon = weekStartFromKey(startWeekKey);
  return [
    for (var i = 0; i < count; i++)
      isoWeekKey(baseMon.add(Duration(days: i * 7))),
  ];
}

class FamilyStoreNotifier extends StateNotifier<FamilyStoreState> {
  static const _uuid = Uuid();
  late final LanSyncServer _lanServer;
  final SyncClient _syncClient = SyncClient();
  final AppUpdateService _updater = AppUpdateService();

  File? _stateFile;
  Timer? _autoSyncTimer;
  Timer? _syncDebounceTimer;
  Timer? _autoUpdateTimer;
  Timer? _startupSyncTimer;
  WebSocket? _shoppingWs;
  StreamSubscription? _shoppingWsSub;
  Timer? _wsReconnectTimer;
  bool _liveShoppingActive = false;
  bool _initialized = false;
  final bool _skipDiskIo;

  AppUpdateInfo? availableUpdate;
  bool syncBusy = false;
  bool shoppingLiveConnected = false;
  List<String> lanIps = const [];
  bool get isLanHubRunning => _lanServer.isRunning;
  int get activeLanPort =>
      _lanServer.port > 0 ? _lanServer.port : state.syncConfig.lanPort;

  FamilyStoreNotifier({
    bool initialMemberSelected = false,
    bool skipDiskIo = false,
    List<Recipe>? initialRecipes,
  })  : _skipDiskIo = skipDiskIo,
        super(
          FamilyStoreState(
            currentWeekKey: isoWeekKey(DateTime.now()),
            products: kSeedProducts,
            recipes: initialRecipes ?? kStarterShellRecipes,
            members: kStarterMembers,
            memberSelected: initialMemberSelected,
            updatedAt: 1,
          ),
        ) {
    _lanServer = LanSyncServer(
      readState: () => state,
      onMerge: _handleIncomingLanMerge,
      readFamilyCode: () => state.syncConfig.familyCode,
      resolvePhotosDir: () async {
        final appDir = await PlatformHelper.resolveAppDataDir();
        return Directory(p.join(appDir.path, 'photos'));
      },
      onShoppingCheck: _handleIncomingShoppingCheck,
    );
  }

  int _nowMs() => DateTime.now().millisecondsSinceEpoch;
  int _nowSecs() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    if (_skipDiskIo) return;
    unawaited(PlatformHelper.warmPhotoCacheIndex());
    try {
      final dir = await PlatformHelper.resolveAppDataDir();
      _stateFile = File(p.join(dir.path, 'chto_pozhrat_state.json'));
      if (await _stateFile!.exists()) {
        final raw = await _stateFile!.readAsString();
        final decoded = raw.length > 65536
            ? await compute(_decodeJsonMap, raw)
            : _decodeJsonMap(raw);
        if (decoded != null) {
          final loaded = FamilyStoreState.fromJson(decoded);
          // Backfill any newly added seed products without overwriting user edits
          final existingIds = loaded.products.map((e) => e.id).toSet();
          final extraProducts = [
            for (final sp in kSeedProducts)
              if (!existingIds.contains(sp.id)) sp,
          ];
          final migratedSync = loaded.syncConfig.familyCode == '742819'
              ? loaded.syncConfig.copyWith(familyCode: '')
              : loaded.syncConfig;
          state = loaded.copyWith(
            products: [...loaded.products, ...extraProducts],
            members: loaded.members.isEmpty ? kStarterMembers : loaded.members,
            syncConfig: migratedSync,
          );
          if (_applyExpiredVotesRollover()) {
            await _persist();
          }
          unawaited(_migrateLegacyInlinePhotosInBackground());
        }
      } else {
        await _persist();
      }
    } catch (_) {
      // Keep clean default seed state if file is inaccessible
    }

    _startupSyncTimer?.cancel();
    _startupSyncTimer = Timer(const Duration(milliseconds: 1200), () {
      unawaited(_finishDeferredInit());
    });
  }

  Future<void> _finishDeferredInit() async {
    await _applySyncMode();
    lanIps = await LanSyncServer.localLanIps();
    if (lanIps.isNotEmpty) {
      state = state.copyWith();
    }

    _autoUpdateTimer?.cancel();
    _autoUpdateTimer = Timer.periodic(
      const Duration(hours: 6),
      (_) => checkWeeklyUpdateIfDue(),
    );
    Future<void>.delayed(const Duration(seconds: 6), checkWeeklyUpdateIfDue);
  }

  Future<void> _migrateLegacyInlinePhotosInBackground() async {
    if (_skipDiskIo) return;
    var migratedAny = false;
    final nextRecipes = <Recipe>[];
    var idx = 0;
    for (final r in state.recipes) {
      final img = r.imagePath.trim();
      if (!r.deleted && img.startsWith('data:image/')) {
        final saved = await PlatformHelper.saveDataUriPhoto(
          img,
          prefix: 'imp',
        );
        if (saved != null && saved.isNotEmpty) {
          migratedAny = true;
          nextRecipes.add(r.copyWith(imagePath: saved));
        } else {
          nextRecipes.add(r);
        }
      } else {
        nextRecipes.add(r);
      }
      idx++;
      if (idx % 4 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    if (migratedAny) {
      state = state.copyWith(recipes: nextRecipes);
      await _persist();
    }
  }

  @override
  void dispose() {
    _autoSyncTimer?.cancel();
    _syncDebounceTimer?.cancel();
    _autoUpdateTimer?.cancel();
    _startupSyncTimer?.cancel();
    _disconnectShoppingSignalWs();
    unawaited(_lanServer.stop());
    super.dispose();
  }

  void _disconnectShoppingSignalWs() {
    _wsReconnectTimer?.cancel();
    _wsReconnectTimer = null;
    unawaited(_shoppingWsSub?.cancel());
    _shoppingWsSub = null;
    final ws = _shoppingWs;
    _shoppingWs = null;
    if (ws != null) {
      unawaited(ws.close());
    }
    shoppingLiveConnected = false;
  }

  Future<ShoppingCheckFlag> _handleIncomingShoppingCheck(
    ShoppingCheckFlag incoming,
  ) async {
    final prev = state.shoppingCheckFlags[incoming.id];
    if (prev != null && prev.updatedAt > incoming.updatedAt) {
      return prev;
    }
    final nextFlags = Map<String, ShoppingCheckFlag>.from(state.shoppingCheckFlags)
      ..[incoming.id] = incoming;
    final nextUpdated =
        incoming.updatedAt > state.updatedAt ? incoming.updatedAt : state.updatedAt;
    if (mounted) {
      state = state.copyWith(
        shoppingCheckFlags: nextFlags,
        updatedAt: nextUpdated,
      );
    }
    await _persist();
    return incoming;
  }

  void _applyRemoteShoppingCheckFrame(dynamic rawData) {
    if (rawData is! String) return;
    try {
      final decoded = jsonDecode(rawData);
      if (decoded is! Map<String, dynamic>) return;
      if (decoded['type'] != 'shopping_check') return;
      final itemKey = ('${decoded['itemKey'] ?? decoded['id'] ?? ''}').trim();
      if (itemKey.isEmpty) return;
      final flag = ShoppingCheckFlag(
        id: itemKey,
        checked: decoded['checked'] == true,
        checkedBy: ('${decoded['checkedBy'] ?? ''}').trim(),
        updatedAt: (decoded['updatedAt'] as num?)?.toInt() ?? _nowMs(),
      );
      unawaited(_handleIncomingShoppingCheck(flag));
    } catch (_) {}
  }

  Future<void> _connectShoppingSignalWs() async {
    if (_skipDiskIo || !_liveShoppingActive || !mounted) return;
    final cfg = state.syncConfig;
    if (cfg.mode == SyncMode.lanHub) {
      shoppingLiveConnected = true;
      if (mounted) state = state.copyWith();
      return;
    }
    if (cfg.mode != SyncMode.cloud &&
        cfg.mode != SyncMode.lanClient &&
        cfg.mode != SyncMode.remoteServer) {
      return;
    }
    if (cfg.familyCode.trim().isEmpty) return;
    final endpoint = resolveSyncEndpointUrl(cfg);
    final wsUrl = SyncClient.buildShoppingWsUrl(endpoint, cfg.familyCode);
    if (wsUrl.isEmpty) return;

    _disconnectShoppingSignalWs();
    try {
      final ws = await WebSocket.connect(wsUrl).timeout(const Duration(seconds: 8));
      if (!_liveShoppingActive || !mounted) {
        unawaited(ws.close());
        return;
      }
      _shoppingWs = ws;
      shoppingLiveConnected = true;
      state = state.copyWith();
      _shoppingWsSub = ws.listen(
        _applyRemoteShoppingCheckFrame,
        onDone: _onShoppingWsClosed,
        onError: (_) => _onShoppingWsClosed(),
        cancelOnError: true,
      );
    } catch (_) {
      shoppingLiveConnected = false;
      if (mounted) state = state.copyWith();
      _scheduleWsReconnect();
    }
  }

  void _onShoppingWsClosed() {
    _shoppingWsSub = null;
    _shoppingWs = null;
    shoppingLiveConnected = false;
    if (mounted) state = state.copyWith();
    _scheduleWsReconnect();
  }

  void _scheduleWsReconnect() {
    if (!_liveShoppingActive || _skipDiskIo || !mounted) return;
    _wsReconnectTimer?.cancel();
    _wsReconnectTimer = Timer(const Duration(seconds: 5), () {
      unawaited(_connectShoppingSignalWs());
    });
  }

  Future<void> _sendShoppingCheckOrFallback(ShoppingCheckFlag flag) async {
    final cfg = state.syncConfig;
    final endpoint = resolveSyncEndpointUrl(cfg);
    final ok = await _syncClient.sendShoppingCheckSignal(
      baseUrl: endpoint,
      familyCode: cfg.familyCode,
      flag: flag,
    );
    if (!ok && mounted) {
      _scheduleFastSync();
    }
  }

  void _scheduleDebouncedSync() {
    _syncDebounceTimer?.cancel();
    _syncDebounceTimer = Timer(
      const Duration(seconds: 4),
      () => unawaited(syncNow()),
    );
  }

  void _scheduleFastSync() {
    _syncDebounceTimer?.cancel();
    _syncDebounceTimer = Timer(
      const Duration(milliseconds: 500),
      () => unawaited(syncNow()),
    );
  }

  void setLiveShoppingActive(bool active) {
    if (_liveShoppingActive == active) return;
    _liveShoppingActive = active;
    if (!active) {
      _disconnectShoppingSignalWs();
      return;
    }

    final mode = state.syncConfig.mode;
    if (mode == SyncMode.offline) return;
    if (state.syncConfig.familyCode.trim().isEmpty) return;

    if (mode == SyncMode.lanHub) {
      shoppingLiveConnected = true;
      if (mounted) state = state.copyWith();
      return;
    }

    // Event-driven: sync once on opening «Чё купила?», then listen to WebSocket check push signals.
    if (!_skipDiskIo) {
      unawaited(syncNow());
      unawaited(_connectShoppingSignalWs());
    }
  }

  Future<void> _persist() async {
    if (_skipDiskIo) return;
    final file = _stateFile;
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(state.toJson()), flush: true);
      await tmp.rename(file.path);
    } catch (_) {}
  }

  Future<void> _commit(
    FamilyStoreState next, {
    bool bumpSharedTs = true,
    bool triggerSync = true,
    bool fastSync = false,
  }) async {
    state = bumpSharedTs ? next.copyWith(updatedAt: _nowMs()) : next;
    await _persist();
    if (!_skipDiskIo && triggerSync && state.syncConfig.autoSync) {
      if (state.syncConfig.mode == SyncMode.cloud) {
        if (fastSync) {
          _scheduleFastSync();
        } else {
          _scheduleDebouncedSync();
        }
      } else if (state.syncConfig.mode == SyncMode.lanClient ||
          state.syncConfig.mode == SyncMode.remoteServer) {
        if (fastSync) {
          _scheduleFastSync();
        } else {
          unawaited(syncNow());
        }
      }
    }
  }

  bool _applyExpiredVotesRollover() {
    final rolled = rolloverExpiredWeekVotes(
      state,
      todayWeekKey: isoWeekKey(DateTime.now()),
      nowMs: _nowMs(),
    );
    if (identical(rolled, state)) return false;
    state = rolled;
    return true;
  }

  Future<FamilyStoreState> _handleIncomingLanMerge(
    FamilyStoreState incoming,
  ) async {
    final merged = mergeFamilyStates(state, incoming);
    final rolled = rolloverExpiredWeekVotes(
      merged,
      todayWeekKey: isoWeekKey(DateTime.now()),
      nowMs: _nowMs(),
    );
    state = rolled.copyWith(
      syncConfig: state.syncConfig.copyWith(
        lastSyncAt: _nowMs(),
        lastSyncError: '',
      ),
    );
    await _persist();
    return state;
  }

  Future<void> refreshLanIps() async {
    lanIps = await LanSyncServer.localLanIps();
    state = state.copyWith();
  }

  Future<void> _applySyncMode({bool runImmediateSync = true}) async {
    _autoSyncTimer?.cancel();
    _syncDebounceTimer?.cancel();
    if (state.syncConfig.mode == SyncMode.lanHub) {
      await _lanServer.start(state.syncConfig.lanPort);
      lanIps = await LanSyncServer.localLanIps();
    } else {
      await _lanServer.stop();
    }
    state = state.copyWith();

    if (!_skipDiskIo &&
        state.syncConfig.autoSync &&
        (state.syncConfig.mode == SyncMode.cloud ||
            state.syncConfig.mode == SyncMode.lanClient ||
            state.syncConfig.mode == SyncMode.remoteServer)) {
      _autoSyncTimer = Timer.periodic(
        syncPollIntervalFor(state.syncConfig.mode),
        (_) => syncNow(),
      );
      if (runImmediateSync) {
        unawaited(syncNow());
      }
    }
  }

  Future<void> checkWeeklyUpdateIfDue({bool forceManual = false}) async {
    final nowSecs = _nowSecs();
    if (!forceManual) {
      if (!AppUpdateService.shouldRunWeeklyCheck(state.lastUpdateCheckTs, nowSecs)) {
        return;
      }
      if (!await _updater.hasPreferredAutoCheckNetwork()) {
        return;
      }
    }
    final info = await _updater.checkForUpdate();
    if (info.error == null) {
      availableUpdate = info;
      await _commit(
        state.copyWith(lastUpdateCheckTs: nowSecs),
        bumpSharedTs: false,
        triggerSync: false,
      );
    } else if (forceManual) {
      availableUpdate = info;
      state = state.copyWith();
    }
  }

  Future<AppUpdateInfo> checkForUpdateManually() async {
    await checkWeeklyUpdateIfDue(forceManual: true);
    return availableUpdate ??
        const AppUpdateInfo(
          available: false,
          currentVersion: kAppVersion,
          latestVersion: kAppVersion,
          downloadUrl: '',
          releaseUrl: '',
        );
  }

  // ─── General / Navigation state ───
  Future<void> setLang(String lang) =>
      _commit(state.copyWith(lang: lang), bumpSharedTs: false, triggerSync: false);

  Future<void> setActiveMember(String memberId) => _commit(
        state.copyWith(activeMemberId: memberId, memberSelected: true),
        bumpSharedTs: false,
        triggerSync: false,
      );

  Future<FamilyMember> addSelfAndSelect({
    required String name,
    required String emoji,
    MemberRole role = MemberRole.member,
  }) async {
    final now = _nowMs();
    final member = FamilyMember(
      id: 'mem_${_uuid.v4().substring(0, 8)}',
      name: name.trim(),
      emoji: emoji,
      role: role,
      updatedAt: now,
    );
    await _commit(
      state.copyWith(
        members: [...state.members, member],
        activeMemberId: member.id,
        memberSelected: true,
      ),
    );
    return member;
  }

  Future<void> shiftWeek(int deltaWeeks) {
    final curStart = weekStartFromKey(state.currentWeekKey);
    final nextKey = isoWeekKey(curStart.add(Duration(days: deltaWeeks * 7)));
    return setWeekKey(nextKey);
  }

  Future<void> setWeekKey(String weekKey) {
    if (weekKey.trim().isEmpty || weekKey == state.currentWeekKey) {
      return Future.value();
    }
    return _commit(
      state.copyWith(currentWeekKey: weekKey),
      bumpSharedTs: false,
      triggerSync: false,
    );
  }

  Future<void> toggleHidePantry() => _commit(
        state.copyWith(hidePantryInShopping: !state.hidePantryInShopping),
        bumpSharedTs: false,
        triggerSync: false,
      );

  // ─── Recipes ───
  Future<void> saveRecipe(Recipe recipe) {
    final now = _nowMs();
    final updated = recipe.copyWith(
      createdAt: recipe.createdAt == 0 ? now : recipe.createdAt,
      updatedAt: now,
      deleted: false,
    );
    final exists = state.recipes.any((r) => r.id == updated.id);
    final nextList = exists
        ? [for (final r in state.recipes) if (r.id == updated.id) updated else r]
        : [updated, ...state.recipes];
    return _commit(state.copyWith(recipes: nextList));
  }

  Future<void> deleteRecipe(String recipeId) {
    final now = _nowMs();
    final nextList = [
      for (final r in state.recipes)
        if (r.id == recipeId) r.copyWith(deleted: true, updatedAt: now) else r,
    ];
    return _commit(state.copyWith(recipes: nextList));
  }

  Future<void> toggleFavoriteRecipe(String recipeId) {
    final now = _nowMs();
    final nextList = [
      for (final r in state.recipes)
        if (r.id == recipeId)
          r.copyWith(isFavorite: !r.isFavorite, updatedAt: now)
        else
          r,
    ];
    return _commit(state.copyWith(recipes: nextList));
  }

  Future<void> updateRecipeNote(String recipeId, String note) {
    final now = _nowMs();
    final trimmed = note.trim();
    final nextList = [
      for (final r in state.recipes)
        if (r.id == recipeId) r.copyWith(note: trimmed, updatedAt: now) else r,
    ];
    return _commit(state.copyWith(recipes: nextList));
  }

  Future<void> setRecipeDialogSize(double width, double height) => _commit(
        state.copyWith(
          recipeDialogWidth: width,
          recipeDialogHeight: height,
        ),
        bumpSharedTs: false,
        triggerSync: false,
      );

  Future<void> setThemeSeedColor(int argb) => _commit(
        state.copyWith(themeSeedColor: argb),
        bumpSharedTs: false,
        triggerSync: false,
      );

  // ─── Products ───
  Future<void> saveProduct(ProductItem product) {
    final now = _nowMs();
    final updated = product.copyWith(updatedAt: now, deleted: false);
    final exists = state.products.any((p) => p.id == updated.id);
    final nextList = exists
        ? [for (final p in state.products) if (p.id == updated.id) updated else p]
        : [updated, ...state.products];
    return _commit(state.copyWith(products: nextList));
  }

  Future<void> deleteProduct(String productId) {
    final now = _nowMs();
    final nextList = [
      for (final p in state.products)
        if (p.id == productId) p.copyWith(deleted: true, updatedAt: now) else p,
    ];
    return _commit(state.copyWith(products: nextList));
  }

  // ─── Family Votes & Weekly Meal Planner ───
  Future<void> toggleVote(String recipeId) {
    final now = _nowMs();
    final id = '${state.currentWeekKey}__${state.activeMemberId}__$recipeId';
    final existingIdx = state.votes.indexWhere((v) => v.id == id);
    final nextVotes = [...state.votes];
    if (existingIdx >= 0) {
      final cur = nextVotes[existingIdx];
      nextVotes[existingIdx] =
          cur.copyWith(deleted: !cur.deleted, updatedAt: now);
    } else {
      nextVotes.add(
        WeeklyVote(
          id: id,
          memberId: state.activeMemberId,
          recipeId: recipeId,
          weekKey: state.currentWeekKey,
          updatedAt: now,
        ),
      );
    }
    return _commit(state.copyWith(votes: nextVotes));
  }

  Future<void> setExtraGuestServings(int guests) {
    final now = _nowMs();
    return _commit(
      state.copyWith(
        extraGuestServings: guests.clamp(0, 20),
        extraGuestUpdatedAt: now,
      ),
    );
  }

  Future<void> assignMealSlot({
    required int dayIndex,
    required MealType mealType,
    required String recipeId,
    int servings = 4,
    int cookForDays = 1,
  }) {
    final now = _nowMs();
    final perMeal = servings.clamp(1, 60);
    final days = cookForDays.clamp(1, 4);
    final parentId = 'slot_${_uuid.v4().substring(0, 8)}';
    final parentSlot = MealSlot(
      id: parentId,
      weekKey: state.currentWeekKey,
      dayIndex: dayIndex.clamp(0, 6),
      mealType: mealType,
      recipeId: recipeId,
      servings: (perMeal * days).clamp(1, 60),
      cookForDays: days,
      isLeftover: false,
      updatedAt: now,
    );
    final added = <MealSlot>[parentSlot];
    for (var offset = 1; offset < days; offset++) {
      final d = dayIndex + offset;
      if (d >= 7) break;
      added.add(
        MealSlot(
          id: 'slot_${_uuid.v4().substring(0, 8)}',
          weekKey: state.currentWeekKey,
          dayIndex: d,
          mealType: mealType,
          recipeId: recipeId,
          servings: perMeal,
          cookForDays: 1,
          isLeftover: true,
          note: 'leftover:$parentId',
          updatedAt: now,
        ),
      );
    }
    return _commit(state.copyWith(mealSlots: [...state.mealSlots, ...added]));
  }

  Future<void> removeMealSlot(String slotId) {
    final now = _nowMs();
    final leftoverTag = 'leftover:$slotId';
    final next = [
      for (final s in state.mealSlots)
        if (s.id == slotId || s.note == leftoverTag)
          s.copyWith(deleted: true, updatedAt: now)
        else
          s,
    ];
    return _commit(state.copyWith(mealSlots: next));
  }

  /// Auto-populates empty Lunch & Dinner slots on the current week
  /// prioritizing dishes with the highest family vote counts.
  Future<void> autoFillWeekFromVotes() async {
    final now = _nowMs();
    final week = state.currentWeekKey;
    final activeRecipes =
        state.recipes.where((r) => !r.deleted).toList();
    if (activeRecipes.isEmpty) return;

    final voteCounts = <String, int>{};
    for (final v in state.votes) {
      if (!v.deleted && v.weekKey == week) {
        voteCounts[v.recipeId] = (voteCounts[v.recipeId] ?? 0) + 1;
      }
    }

    final ranked = [...activeRecipes]..sort((a, b) {
        final vc = (voteCounts[b.id] ?? 0).compareTo(voteCounts[a.id] ?? 0);
        if (vc != 0) return vc;
        return (b.isFavorite ? 1 : 0).compareTo(a.isFavorite ? 1 : 0);
      });

    final breakfasts = ranked
        .where((r) => r.category == RecipeCategory.breakfast)
        .toList();
    final lunchesAndDinners = ranked
        .where((r) => r.category != RecipeCategory.breakfast)
        .toList();

    final occupied = <(int, MealType)>{};
    for (final s in state.mealSlots) {
      if (!s.deleted && s.weekKey == week) {
        occupied.add((s.dayIndex, s.mealType));
      }
    }

    final added = <MealSlot>[];
    var bIdx = 0;
    var mIdx = 0;

    for (var day = 0; day < 7; day++) {
      if (!occupied.contains((day, MealType.breakfast)) && breakfasts.isNotEmpty) {
        final rec = breakfasts[bIdx % breakfasts.length];
        bIdx++;
        added.add(MealSlot(
          id: 'slot_${_uuid.v4().substring(0, 8)}',
          weekKey: week,
          dayIndex: day,
          mealType: MealType.breakfast,
          recipeId: rec.id,
          servings: state.effectiveBaseServings,
          updatedAt: now,
        ));
      }
      for (final mt in [MealType.lunch, MealType.dinner]) {
        if (!occupied.contains((day, mt)) && lunchesAndDinners.isNotEmpty) {
          final rec = lunchesAndDinners[mIdx % lunchesAndDinners.length];
          mIdx++;
          added.add(MealSlot(
            id: 'slot_${_uuid.v4().substring(0, 8)}',
            weekKey: week,
            dayIndex: day,
            mealType: mt,
            recipeId: rec.id,
            servings: state.effectiveBaseServings,
            updatedAt: now,
          ));
        }
      }
    }

    if (added.isNotEmpty) {
      await _commit(state.copyWith(mealSlots: [...state.mealSlots, ...added]));
    }
  }

  // ─── Shopping List ───
  Future<void> setDayServings({
    required int dayIndex,
    required int perMealServings,
  }) {
    final target = perMealServings.clamp(1, 60);
    final now = _nowMs();
    final next = <MealSlot>[
      for (final sl in state.mealSlots)
        if (!sl.deleted &&
            sl.weekKey == state.currentWeekKey &&
            sl.dayIndex == dayIndex)
          sl.copyWith(
            servings: sl.isLeftover
                ? target
                : (target * sl.cookForDays.clamp(1, 4)).clamp(1, 60),
            updatedAt: now,
          )
        else
          sl,
    ];
    return _commit(state.copyWith(mealSlots: next));
  }

  Future<void> setSlotServings(String slotId, int perMealServings) {
    final target = perMealServings.clamp(1, 60);
    final now = _nowMs();
    final childPrefix = 'leftover:$slotId';
    final next = <MealSlot>[
      for (final sl in state.mealSlots)
        if (sl.id == slotId)
          sl.copyWith(
            servings: sl.isLeftover
                ? target
                : (target * sl.cookForDays.clamp(1, 4)).clamp(1, 60),
            updatedAt: now,
          )
        else if (!sl.deleted && sl.note == childPrefix)
          sl.copyWith(servings: target, updatedAt: now)
        else
          sl,
    ];
    return _commit(state.copyWith(mealSlots: next));
  }

  Future<void> applyServingsToDays(Set<int> dayIndices, int perMealServings) {
    if (dayIndices.isEmpty) return Future<void>.value();
    final target = perMealServings.clamp(1, 60);
    final now = _nowMs();
    final next = <MealSlot>[
      for (final sl in state.mealSlots)
        if (!sl.deleted &&
            sl.weekKey == state.currentWeekKey &&
            dayIndices.contains(sl.dayIndex))
          sl.copyWith(
            servings: sl.isLeftover
                ? target
                : (target * sl.cookForDays.clamp(1, 4)).clamp(1, 60),
            updatedAt: now,
          )
        else
          sl,
    ];
    return _commit(state.copyWith(mealSlots: next));
  }

  Future<int> exportHolidayShoppingItems(
    List<({String key, String name, ProductCategory category, double amount, MeasureUnit unit})>
        items,
  ) async {
    final now = _nowMs();
    final incomingById = <String, ShoppingItem>{};
    for (final item in items) {
      final id = 'hol_${item.key}';
      incomingById[id] = ShoppingItem(
        id: id,
        weekKey: state.currentWeekKey,
        name: item.name,
        category: item.category,
        amount: item.amount,
        unit: item.unit,
        isManual: true,
        updatedAt: now,
      );
    }

    final nextManual = <ShoppingItem>[];
    for (final existing in state.shoppingManualItems) {
      if (existing.id.startsWith('hol_') &&
          existing.weekKey == state.currentWeekKey) {
        final replacement = incomingById.remove(existing.id);
        if (replacement != null) {
          nextManual.add(replacement);
        } else if (!existing.deleted) {
          nextManual.add(existing.copyWith(deleted: true, updatedAt: now));
        } else {
          nextManual.add(existing);
        }
      } else {
        nextManual.add(existing);
      }
    }
    nextManual.addAll(incomingById.values);

    await _commit(state.copyWith(shoppingManualItems: nextManual));
    return items.length;
  }

  Future<void> toggleShoppingCheck(String key) async {
    final now = _nowMs();
    final prev = state.shoppingCheckFlags[key]?.checked ?? false;
    final nextChecked = !prev;
    final activeMember = state.members.firstWhere(
      (m) => !m.deleted && m.id == state.activeMemberId,
      orElse: () => state.members.isNotEmpty
          ? state.members.first
          : const FamilyMember(id: 'mom', name: 'Семья'),
    );
    final byLabel = nextChecked
        ? '${activeMember.emoji} ${activeMember.name}'.trim()
        : '';
    final newFlag = ShoppingCheckFlag(
      id: key,
      checked: nextChecked,
      checkedBy: byLabel,
      updatedAt: now,
    );
    final nextFlags = Map<String, ShoppingCheckFlag>.from(state.shoppingCheckFlags)
      ..[key] = newFlag;
    await _commit(
      state.copyWith(shoppingCheckFlags: nextFlags),
      triggerSync: false,
    );

    if (_skipDiskIo) return;
    final cfg = state.syncConfig;
    if (cfg.familyCode.trim().isEmpty) return;
    if (cfg.mode == SyncMode.lanHub) {
      _lanServer.broadcastShoppingCheck(newFlag);
    } else if (cfg.mode == SyncMode.cloud ||
        cfg.mode == SyncMode.lanClient ||
        cfg.mode == SyncMode.remoteServer) {
      unawaited(_sendShoppingCheckOrFallback(newFlag));
    }
  }

  Future<void> addManualShoppingItem({
    required String name,
    required ProductCategory category,
    double amount = 1,
    MeasureUnit unit = MeasureUnit.pcs,
  }) {
    final now = _nowMs();
    final item = ShoppingItem(
      id: 'man_${_uuid.v4().substring(0, 8)}',
      weekKey: state.currentWeekKey,
      name: name.trim(),
      category: category,
      amount: amount,
      unit: unit,
      isManual: true,
      updatedAt: now,
    );
    return _commit(
      state.copyWith(shoppingManualItems: [...state.shoppingManualItems, item]),
      fastSync: true,
    );
  }

  Future<void> deleteManualShoppingItem(String id) {
    final now = _nowMs();
    final next = [
      for (final s in state.shoppingManualItems)
        if (s.id == id) s.copyWith(deleted: true, updatedAt: now) else s,
    ];
    return _commit(state.copyWith(shoppingManualItems: next), fastSync: true);
  }

  // ─── Family Members & Weight Tracking ───
  Future<void> saveMember(FamilyMember member) {
    final now = _nowMs();
    final updated = member.copyWith(updatedAt: now, deleted: false);
    final exists = state.members.any((m) => m.id == updated.id);
    final next = exists
        ? [for (final m in state.members) if (m.id == updated.id) updated else m]
        : [...state.members, updated];
    return _commit(state.copyWith(members: next));
  }

  Future<void> toggleMemberAway(String memberId) {
    final now = _nowMs();
    final next = [
      for (final m in state.members)
        if (m.id == memberId)
          m.copyWith(isAway: !m.isAway, updatedAt: now)
        else
          m,
    ];
    return _commit(state.copyWith(members: next));
  }

  Future<void> deleteMember(String memberId) {
    final remaining =
        state.members.where((m) => !m.deleted && m.id != memberId).toList();
    if (remaining.isEmpty) return Future<void>.value();
    final now = _nowMs();
    final next = [
      for (final m in state.members)
        if (m.id == memberId) m.copyWith(deleted: true, updatedAt: now) else m,
    ];
    final nextActive = state.activeMemberId == memberId
        ? remaining.first.id
        : state.activeMemberId;
    return _commit(state.copyWith(members: next, activeMemberId: nextActive));
  }

  Future<void> addWeightEntry({
    required String memberId,
    required double weightKg,
    String note = '',
  }) async {
    final now = _nowMs();
    final dateIso = DateTime.now().toIso8601String().substring(0, 10);
    final entry = WeightEntry(
      id: 'w_${_uuid.v4().substring(0, 8)}',
      memberId: memberId,
      dateIso: dateIso,
      weightKg: weightKg,
      note: note,
      updatedAt: now,
    );
    final nextMembers = [
      for (final m in state.members)
        if (m.id == memberId) m.copyWith(weightKg: weightKg, updatedAt: now) else m,
    ];
    await _commit(state.copyWith(
      weightLog: [...state.weightLog, entry],
      members: nextMembers,
    ));
  }

  // ─── Sync & Backups ───
  String generateRandomFamilyCode() => generateFamilySyncCode();

  Future<String> createCloudFamily() async {
    final code = generateShortFamilyCode();
    await updateSyncConfig(
      state.syncConfig.copyWith(
        mode: SyncMode.cloud,
        familyCode: code,
        autoSync: true,
        lastSyncError: '',
      ),
    );
    return code;
  }

  Future<bool> joinCloudFamily(String rawInput) async {
    final code = extractFamilyCode(rawInput);
    if (code.isEmpty) return false;
    await updateSyncConfig(
      state.syncConfig.copyWith(
        mode: SyncMode.cloud,
        familyCode: code,
        autoSync: true,
        lastSyncError: '',
      ),
      runImmediateSync: false,
    );
    if (!_skipDiskIo) {
      await syncNow();
    }
    return state.syncConfig.lastSyncError.isEmpty;
  }

  Future<void> disconnectSync() {
    setLiveShoppingActive(false);
    return updateSyncConfig(
      state.syncConfig.copyWith(
        mode: SyncMode.offline,
        lastSyncError: '',
      ),
    );
  }

  Future<void> updateSyncConfig(
    SyncConfig cfg, {
    bool runImmediateSync = true,
  }) async {
    await _commit(
      state.copyWith(syncConfig: cfg),
      bumpSharedTs: false,
      triggerSync: false,
    );
    await _applySyncMode(runImmediateSync: runImmediateSync);
  }

  Future<void> syncNow() async {
    _syncDebounceTimer?.cancel();
    final cfg = state.syncConfig;
    if (cfg.mode != SyncMode.cloud &&
        cfg.mode != SyncMode.lanClient &&
        cfg.mode != SyncMode.remoteServer) {
      return;
    }
    if (cfg.familyCode.trim().isEmpty) {
      state = state.copyWith(
        syncConfig: cfg.copyWith(
          lastSyncError: state.lang == 'ru'
              ? 'Сначала сгенерируйте или введите Код семьи'
              : 'Generate or enter Family Code first',
        ),
      );
      return;
    }
    final endpoint = resolveSyncEndpointUrl(cfg);
    if (endpoint.isEmpty) {
      state = state.copyWith(
        syncConfig: cfg.copyWith(
          lastSyncError: state.lang == 'ru'
              ? 'Укажите адрес сервера синхронизации'
              : 'Enter sync server URL',
        ),
      );
      return;
    }
    if (syncBusy) return;
    if (_applyExpiredVotesRollover()) {
      await _persist();
    }
    syncBusy = true;
    state = state.copyWith();
    try {
      if (!_skipDiskIo) {
        final uploadedRecipes = await _syncClient.syncLocalPhotosToEndpoint(
          baseUrl: endpoint,
          familyCode: cfg.familyCode,
          recipes: state.recipes,
          nowMs: _nowMs(),
          onCacheLocal: (photoId, bytes, contentType) =>
              PlatformHelper.cachePhotoBytes(photoId, bytes, contentType),
        );
        if (!mounted) return;
        if (!identical(uploadedRecipes, state.recipes)) {
          state = state.copyWith(
            recipes: uploadedRecipes,
            updatedAt: _nowMs(),
          );
          await _persist();
        }
      }
      final merged = await _syncClient.syncWithEndpoint(
        baseUrl: endpoint,
        familyCode: cfg.familyCode,
        localState: state,
      );
      if (!mounted) return;
      state = merged.copyWith(
        syncConfig: cfg.copyWith(lastSyncAt: _nowMs(), lastSyncError: ''),
      );
      await _persist();
      if (!_skipDiskIo) {
        unawaited(_cacheSyncedRemotePhotos(state.recipes));
      }
    } catch (e) {
      if (!mounted) return;
      final rawErr = e.toString();
      final cleanErr = rawErr.startsWith('Bad state: ')
          ? rawErr.substring('Bad state: '.length)
          : rawErr;
      state = state.copyWith(
        syncConfig: cfg.copyWith(lastSyncError: cleanErr),
      );
    } finally {
      syncBusy = false;
      if (mounted) {
        state = state.copyWith();
      }
    }
  }

  Future<void> importJsonBackup(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid JSON object');
    }
    final incoming = FamilyStoreState.fromJson(decoded);
    final merged = mergeFamilyStates(state, incoming);
    await _commit(merged, bumpSharedTs: true, triggerSync: true);
  }

  // ─── v1.1.0 Cookbook View, Supporter & Holiday Planner ───
  Future<void> setCookbookViewMode(CookbookViewMode mode) => _commit(
        state.copyWith(cookbookViewMode: mode),
        bumpSharedTs: false,
        triggerSync: false,
      );

  Future<void> unlockSupporter(String kind) {
    final now = _nowMs();
    return _commit(
      state.copyWith(
        supporterUnlocked: true,
        supporterKind: kind,
        supporterUpdatedAt: now,
      ),
    );
  }

  Future<void> markRecipeCooked(String recipeId) {
    final now = _nowMs();
    final nextList = [
      for (final r in state.recipes)
        if (r.id == recipeId)
          r.copyWith(
            cookedCount: r.cookedCount + 1,
            lastCookedAt: now,
            updatedAt: now,
          )
        else
          r,
    ];
    return _commit(state.copyWith(recipes: nextList));
  }

  Future<void> updateHolidayPlan(HolidayPlan plan) {
    final now = _nowMs();
    return _commit(
      state.copyWith(holidayPlan: plan.copyWith(updatedAt: now)),
    );
  }

  Future<void> toggleHolidayTask(String taskId) {
    final nextTasks = [
      for (final t in state.holidayPlan.tasks)
        if (t.id == taskId) t.copyWith(done: !t.done) else t,
    ];
    return updateHolidayPlan(state.holidayPlan.copyWith(tasks: nextTasks));
  }

  Future<void> assignHolidayTaskMember(String taskId, String memberId) {
    final nextTasks = [
      for (final t in state.holidayPlan.tasks)
        if (t.id == taskId) t.copyWith(assigneeMemberId: memberId) else t,
    ];
    return updateHolidayPlan(state.holidayPlan.copyWith(tasks: nextTasks));
  }

  Future<void> applySurpriseProposal(
    SurpriseMenuProposal proposal, {
    String? targetWeekKey,
    bool replaceExisting = true,
  }) =>
      applyMultiWeekProposals(
        {targetWeekKey ?? state.currentWeekKey: proposal},
        replaceExisting: replaceExisting,
      );

  /// Atomically applies multi-week generated menu proposals for each week key.
  Future<void> applyMultiWeekProposals(
    Map<String, SurpriseMenuProposal> proposalsByWeek, {
    bool replaceExisting = true,
  }) async {
    if (proposalsByWeek.isEmpty) return;
    final nonEmptyWeeks = <String, SurpriseMenuProposal>{
      for (final e in proposalsByWeek.entries)
        if (e.value.items.isNotEmpty) e.key: e.value,
    };
    if (nonEmptyWeeks.isEmpty) return;

    final now = _nowMs();
    final targetWeeks = nonEmptyWeeks.keys.toSet();

    final updatedSlots = [
      for (final s in state.mealSlots)
        if (replaceExisting && !s.deleted && targetWeeks.contains(s.weekKey))
          s.copyWith(deleted: true, updatedAt: now)
        else
          s,
    ];

    final occupied = <(String, int, MealType)>{
      for (final s in updatedSlots)
        if (!s.deleted && targetWeeks.contains(s.weekKey))
          (s.weekKey, s.dayIndex, s.mealType),
    };

    final added = <MealSlot>[];
    for (final entry in nonEmptyWeeks.entries) {
      final week = entry.key;
      final parentIdsByGroup = <String, String>{};
      for (final item in entry.value.items) {
        if (!replaceExisting &&
            occupied.contains((week, item.dayIndex, item.mealType))) {
          continue;
        }
        final id = 'slot_${_uuid.v4().substring(0, 8)}';
        final groupKey = '${item.recipe.id}__${item.mealType.name}';
        var note = '';
        if (!item.isLeftover && item.cookForDays > 1) {
          parentIdsByGroup[groupKey] = id;
        } else if (item.isLeftover) {
          final pid = parentIdsByGroup[groupKey];
          if (pid != null) note = 'leftover:$pid';
        }
        added.add(
          MealSlot(
            id: id,
            weekKey: week,
            dayIndex: item.dayIndex,
            mealType: item.mealType,
            recipeId: item.recipe.id,
            servings: item.servings.clamp(1, 60),
            cookForDays: item.cookForDays.clamp(1, 4),
            isLeftover: item.isLeftover,
            note: note,
            updatedAt: now,
          ),
        );
      }
    }

    if (added.isNotEmpty || replaceExisting) {
      await _commit(state.copyWith(mealSlots: [...updatedSlots, ...added]));
    }
  }

  /// Clones all planned slots from [fromWeekKey] (default currentWeekKey) into
  /// the following week while remapping 2-day leftover parent references.
  Future<int> copyWeekToNext({
    String? fromWeekKey,
    bool replaceTarget = true,
  }) async {
    final srcKey = fromWeekKey ?? state.currentWeekKey;
    final srcSlots = state.mealSlots
        .where((s) => !s.deleted && s.weekKey == srcKey)
        .toList();
    if (srcSlots.isEmpty) return 0;

    final dstKey = isoWeekKey(
      weekStartFromKey(srcKey).add(const Duration(days: 7)),
    );
    final now = _nowMs();

    final baseSlots = [
      for (final s in state.mealSlots)
        if (replaceTarget && !s.deleted && s.weekKey == dstKey)
          s.copyWith(deleted: true, updatedAt: now)
        else
          s,
    ];

    final idMap = <String, String>{
      for (final s in srcSlots) s.id: 'slot_${_uuid.v4().substring(0, 8)}',
    };

    final cloned = <MealSlot>[
      for (final s in srcSlots)
        () {
          var nextNote = s.note;
          if (nextNote.startsWith('leftover:')) {
            final oldParentId = nextNote.substring('leftover:'.length);
            final newParentId = idMap[oldParentId];
            nextNote = newParentId != null ? 'leftover:$newParentId' : '';
          }
          return s.copyWith(
            id: idMap[s.id],
            weekKey: dstKey,
            note: nextNote,
            updatedAt: now,
          );
        }(),
    ];

    await _commit(
      state.copyWith(
        mealSlots: [...baseSlots, ...cloned],
        currentWeekKey: dstKey,
      ),
    );
    return cloned.length;
  }

  Future<void> _cacheSyncedRemotePhotos(List<Recipe> recipes) async {
    var cachedAny = false;
    final checked = <String>{};
    for (final r in recipes) {
      if (r.deleted) continue;
      final img = r.imagePath.trim();
      if (!img.startsWith('http://') && !img.startsWith('https://')) continue;
      if (PlatformHelper.extractSyncPhotoId(img) == null) continue;
      if (!checked.add(img)) continue;
      if (PlatformHelper.cachedPhotoPathSync(img) != null) continue;
      final saved = await PlatformHelper.ensureRemotePhotoCached(img);
      if (saved != null) cachedAny = true;
    }
    if (cachedAny && mounted) {
      state = state.copyWith();
    }
  }

  bool _hasUsablePhoto(String path) => hasUsableRecipePhoto(path);

  Future<int> importCookbookPack(
    CookbookPack pack, {
    Set<String>? selectedRecipeIds,
  }) async {
    final now = _nowMs();
    final existingProdIds = {
      for (final p in state.products)
        if (!p.deleted) p.id,
    };
    final mergedProducts = [
      ...state.products,
      for (final cp in pack.customProducts)
        if (!existingProdIds.contains(cp.id))
          cp.copyWith(updatedAt: now, deleted: false),
    ];

    final allRecipeIds = {for (final r in state.recipes) r.id};
    final activeById = <String, Recipe>{};
    final activeByTitle = <String, Recipe>{};
    for (final r in state.recipes) {
      if (r.deleted) continue;
      activeById[r.id] = r;
      final normTitle = r.title.trim().toLowerCase();
      if (normTitle.isNotEmpty) {
        activeByTitle.putIfAbsent(normTitle, () => r);
      }
    }

    final toImport = [
      for (final r in pack.recipes)
        if (selectedRecipeIds == null || selectedRecipeIds.contains(r.id)) r,
    ];
    final nextRecipes = [...state.recipes];
    final newlyAdded = <Recipe>[];
    var changedCount = 0;

    for (final r in toImport) {
      var resolvedImagePath = r.imagePath;
      if (!_skipDiskIo && resolvedImagePath.startsWith('data:image/')) {
        final saved = await PlatformHelper.saveDataUriPhoto(
          resolvedImagePath,
          prefix: 'imp',
        );
        if (saved != null && saved.isNotEmpty) {
          resolvedImagePath = saved;
        }
      }

      final normTitle = r.title.trim().toLowerCase();
      final existing = activeById[r.id] ?? activeByTitle[normTitle];
      if (existing != null) {
        if (!_hasUsablePhoto(existing.imagePath) &&
            resolvedImagePath.trim().isNotEmpty) {
          final idx = nextRecipes.indexWhere((x) => x.id == existing.id);
          if (idx >= 0) {
            final upgraded = existing.copyWith(
              imagePath: resolvedImagePath,
              updatedAt: now,
            );
            nextRecipes[idx] = upgraded;
            activeById[upgraded.id] = upgraded;
            if (normTitle.isNotEmpty) {
              activeByTitle[normTitle] = upgraded;
            }
            changedCount++;
          }
        }
        continue;
      }

      var targetId = r.id;
      if (targetId.isEmpty || allRecipeIds.contains(targetId)) {
        targetId = 'rec_${_uuid.v4().substring(0, 8)}';
      }
      allRecipeIds.add(targetId);
      final created = r.copyWith(
        id: targetId,
        imagePath: resolvedImagePath,
        isPlusPack: false,
        deleted: false,
        createdAt: r.createdAt == 0 ? now : r.createdAt,
        updatedAt: now,
      );
      newlyAdded.add(created);
      activeById[targetId] = created;
      if (normTitle.isNotEmpty) {
        activeByTitle[normTitle] = created;
      }
      changedCount++;
    }

    if (changedCount == 0 && mergedProducts.length == state.products.length) {
      return 0;
    }

    await _commit(
      state.copyWith(
        products: mergedProducts,
        recipes: [...newlyAdded, ...nextRecipes],
      ),
    );
    return changedCount;
  }

  Future<void> savePublishedBook(PublishedCookbookRecord record) {
    final next = [
      record,
      for (final b in state.publishedBooks)
        if (b.code.toUpperCase() != record.code.toUpperCase()) b,
    ];
    return _commit(
      state.copyWith(publishedBooks: next),
      bumpSharedTs: false,
      triggerSync: false,
    );
  }

  Future<void> removePublishedBook(String code) {
    final norm = code.trim().toUpperCase();
    final next = [
      for (final b in state.publishedBooks)
        if (b.code.toUpperCase() != norm) b,
    ];
    return _commit(
      state.copyWith(publishedBooks: next),
      bumpSharedTs: false,
      triggerSync: false,
    );
  }
}

final familyStoreProvider =
    StateNotifierProvider<FamilyStoreNotifier, FamilyStoreState>((ref) {
  final notifier = FamilyStoreNotifier();
  unawaited(notifier.init());
  return notifier;
});
