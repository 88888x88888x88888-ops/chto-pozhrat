import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/platform_helper.dart';
import '../services/store_repository.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cookbook_share_dialog.dart';
import '../widgets/glass_card.dart';
import '../widgets/supporter_dialog.dart';
import '../widgets/theme_color_picker_card.dart';

class FamilySyncScreen extends ConsumerStatefulWidget {
  const FamilySyncScreen({super.key});

  @override
  ConsumerState<FamilySyncScreen> createState() => _FamilySyncScreenState();
}

class _FamilySyncScreenState extends ConsumerState<FamilySyncScreen> {
  static const _uuid = Uuid();
  int _subTab = 0; // 0 = Family & Sync, 1 = Products Catalog, 2 = Updates & About
  final _serverCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _prodQueryCtrl = TextEditingController();
  final _codeFocus = FocusNode();
  final _serverFocus = FocusNode();
  String? _lastSyncedCode;
  String? _lastSyncedServer;
  AppUpdateInfo? _manualUpdate;
  bool _checkingUpd = false;

  @override
  void dispose() {
    _serverCtrl.dispose();
    _codeCtrl.dispose();
    _prodQueryCtrl.dispose();
    _codeFocus.dispose();
    _serverFocus.dispose();
    super.dispose();
  }

  void _openMemberDialog(
    BuildContext context,
    FamilyStoreNotifier notifier,
    bool isRu, {
    FamilyMember? initial,
  }) {
    final s = S(isRu);
    final nameCtrl = TextEditingController(text: initial?.name ?? '');
    var emoji = initial?.emoji ?? '🧑';
    var role = initial?.role ?? MemberRole.member;
    var isAway = initial?.isAway ?? false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppColors.cardElevated,
          title: Text(
            initial == null
                ? (isRu ? 'Новый профиль' : 'New Member')
                : s.editMember,
            style: const TextStyle(color: AppColors.textTitle),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(labelText: isRu ? 'Имя' : 'Name'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final em in ['👩‍🍳', '🧔', '🧒', '👧', '👵', '👴', '🧑'])
                    FilterChipPill(
                      label: em,
                      active: emoji == em,
                      onTap: () => setLocal(() => emoji = em),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChipPill(
                    label: isRu ? 'Голосует за меню' : 'Voter',
                    active: role == MemberRole.member,
                    onTap: () => setLocal(() => role = MemberRole.member),
                  ),
                  FilterChipPill(
                    label: isRu ? 'Мама-шеф (план)' : 'Planner',
                    active: role == MemberRole.planner,
                    onTap: () => setLocal(() => role = MemberRole.planner),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChipPill(
                    label: s.memberHome,
                    active: !isAway,
                    onTap: () => setLocal(() => isAway = false),
                  ),
                  FilterChipPill(
                    label: s.memberAway,
                    active: isAway,
                    onTap: () => setLocal(() => isAway = true),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                final member = (initial ??
                        FamilyMember(
                          id: 'mem_${_uuid.v4().substring(0, 6)}',
                          name: '',
                        ))
                    .copyWith(
                  name: nameCtrl.text.trim(),
                  emoji: emoji,
                  role: role,
                  isAway: isAway,
                );
                notifier.saveMember(member);
                Navigator.of(ctx).pop();
              },
              child: Text(initial == null ? s.add : s.save),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteMember(
    BuildContext context,
    FamilyStoreNotifier notifier,
    FamilyMember member,
    bool isRu,
  ) {
    final s = S(isRu);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardElevated,
        title: Text(
          isRu ? 'Удалить профиль?' : 'Remove profile?',
          style: const TextStyle(color: AppColors.textTitle),
        ),
        content: Text(
          isRu
              ? 'Убрать «${member.emoji} ${member.name}» из семьи? База порций автоматически пересчитается.'
              : 'Remove "${member.emoji} ${member.name}" from family? Base portions will update automatically.',
          style: const TextStyle(color: AppColors.textBody, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.rose),
            onPressed: () {
              notifier.deleteMember(member.id);
              Navigator.of(ctx).pop();
            },
            child: Text(s.delete),
          ),
        ],
      ),
    );
  }

  void _openAddProduct(BuildContext context, FamilyStoreNotifier notifier, bool isRu) {
    final s = S(isRu);
    final nameCtrl = TextEditingController();
    final kcalCtrl = TextEditingController(text: '120');
    final protCtrl = TextEditingController(text: '10');
    final fatCtrl = TextEditingController(text: '4');
    final carbCtrl = TextEditingController(text: '10');
    var cat = ProductCategory.meat;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppColors.cardElevated,
          title: Text(s.addProduct, style: const TextStyle(color: AppColors.textTitle)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(labelText: isRu ? 'Название продукта' : 'Product name'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<ProductCategory>(
                  initialValue: cat,
                  dropdownColor: AppColors.cardElevated,
                  items: [
                    for (final c in ProductCategory.values)
                      DropdownMenuItem(value: c, child: Text(s.productCatName(c))),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => cat = v);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: kcalCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.kcal))),
                    const SizedBox(width: 6),
                    Expanded(child: TextField(controller: protCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.protShort))),
                    const SizedBox(width: 6),
                    Expanded(child: TextField(controller: fatCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.fatShort))),
                    const SizedBox(width: 6),
                    Expanded(child: TextField(controller: carbCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.carbShort))),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(s.cancel)),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                notifier.saveProduct(ProductItem(
                  id: 'prod_${_uuid.v4().substring(0, 6)}',
                  nameRu: nameCtrl.text.trim(),
                  nameEn: nameCtrl.text.trim(),
                  category: cat,
                  kcalPer100: double.tryParse(kcalCtrl.text.replaceAll(',', '.')) ?? 0,
                  proteinPer100: double.tryParse(protCtrl.text.replaceAll(',', '.')) ?? 0,
                  fatPer100: double.tryParse(fatCtrl.text.replaceAll(',', '.')) ?? 0,
                  carbsPer100: double.tryParse(carbCtrl.text.replaceAll(',', '.')) ?? 0,
                  isFrequent: true,
                ));
                Navigator.of(ctx).pop();
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(familyStoreProvider);
    final notifier = ref.read(familyStoreProvider.notifier);
    final isRu = store.lang == 'ru';
    final s = S(isRu);

    if (_lastSyncedServer != store.syncConfig.serverUrl) {
      _lastSyncedServer = store.syncConfig.serverUrl;
      if (!_serverFocus.hasFocus) {
        _serverCtrl.text = store.syncConfig.serverUrl;
      }
    }
    if (_lastSyncedCode != store.syncConfig.familyCode) {
      _lastSyncedCode = store.syncConfig.familyCode;
      if (!_codeFocus.hasFocus) {
        _codeCtrl.text = store.syncConfig.familyCode;
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
      children: [
        EyebrowPageHeader(
          eyebrow: isRu ? 'НАСТРОЙКИ И СИНХРОНИЗАЦИЯ' : 'SETTINGS & FAMILY SYNC',
          title: s.navFamily,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChipPill(
              label: s.syncChannel,
              active: _subTab == 0,
              onTap: () => setState(() => _subTab = 0),
            ),
            FilterChipPill(
              label: '${s.productCatalog} (${store.products.where((p) => !p.deleted).length})',
              active: _subTab == 1,
              onTap: () => setState(() => _subTab = 1),
            ),
            FilterChipPill(
              label: s.appUpdates,
              active: _subTab == 2,
              onTap: () => setState(() => _subTab = 2),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_subTab == 0) ...[
          FrostedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.familyMembers,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textTitle,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ActionPillButton(
                      label: '+ ${isRu ? 'Добавить' : 'Add'}',
                      accent: AppColors.cyan,
                      onTap: () => _openMemberDialog(context, notifier, isRu),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  isRu
                      ? 'Нажмите на профиль, чтобы выбрать, кто пользуется приложением на этом устройстве.'
                      : 'Tap a profile to choose who uses the app on this device.',
                  style: const TextStyle(color: AppColors.textMeta, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Builder(builder: (_) {
                  final activeMembers =
                      store.members.where((x) => !x.deleted).toList();
                  return Column(
                    children: [
                      for (final m in activeMembers)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            onTap: () => notifier.setActiveMember(m.id),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: m.id == store.activeMemberId
                                    ? AppColors.cyan.withValues(alpha: 0.10)
                                    : const Color(0x0CFFFFFF),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: m.id == store.activeMemberId
                                      ? AppColors.cyan.withValues(alpha: 0.50)
                                      : AppColors.hairline,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    m.emoji,
                                    style: const TextStyle(fontSize: 18),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              m.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: m.isAway
                                                    ? AppColors.textMeta
                                                    : AppColors.textTitle,
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            if (m.id == store.activeMemberId)
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AppColors.cyan
                                                      .withValues(alpha: 0.16),
                                                  borderRadius:
                                                      BorderRadius.circular(999),
                                                  border: Border.all(
                                                    color: AppColors.cyan
                                                        .withValues(alpha: 0.45),
                                                  ),
                                                ),
                                                child: Text(
                                                  s.thisIsYouBadge,
                                                  maxLines: 1,
                                                  softWrap: false,
                                                  style: const TextStyle(
                                                    color: AppColors.cyan,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        Text(
                                          m.role == MemberRole.planner
                                              ? (isRu ? 'Меню-шеф' : 'Chef Planner')
                                              : (isRu ? 'Участник' : 'Voter'),
                                          style: const TextStyle(
                                            color: AppColors.textMeta,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  InkWell(
                                    key: ValueKey('member_away_${m.id}'),
                                    onTap: () => notifier.toggleMemberAway(m.id),
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: (m.isAway
                                                ? AppColors.amber
                                                : AppColors.emerald)
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                          color: (m.isAway
                                                  ? AppColors.amber
                                                  : AppColors.emerald)
                                              .withValues(alpha: 0.45),
                                        ),
                                      ),
                                      child: Text(
                                        m.isAway ? s.memberAway : s.memberHome,
                                        maxLines: 1,
                                        softWrap: false,
                                        style: TextStyle(
                                          color: m.isAway
                                              ? AppColors.amber
                                              : AppColors.emerald,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    key: ValueKey('member_edit_${m.id}'),
                                    onPressed: () => _openMemberDialog(
                                      context,
                                      notifier,
                                      isRu,
                                      initial: m,
                                    ),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: AppColors.cyan,
                                    ),
                                    tooltip: s.edit,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  IconButton(
                                    key: ValueKey('member_delete_${m.id}'),
                                    onPressed: activeMembers.length > 1
                                        ? () => _confirmDeleteMember(
                                              context,
                                              notifier,
                                              m,
                                              isRu,
                                            )
                                        : null,
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: activeMembers.length > 1
                                          ? AppColors.rose
                                          : AppColors.textMuted,
                                    ),
                                    tooltip: s.delete,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                }),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isRu
                              ? '${s.baseServingsLabel}: ${store.familyBaseServings} чел. + гости (+${store.extraGuestServings}) = ${store.effectiveBaseServings} ${s.servingsWord}'
                              : '${s.baseServingsLabel}: ${store.familyBaseServings} + guests (+${store.extraGuestServings}) = ${store.effectiveBaseServings} ${s.servingsWord}',
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          isRu
                              ? 'Временные гости добавляют порции при планировании, не создавая лишних профилей для голосования.'
                              : 'Temporary guests scale planned servings without creating voting profiles.',
                          style: const TextStyle(color: AppColors.textMeta, fontSize: 11.5),
                        ),
                      ],
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0x12FFFFFF),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: store.extraGuestServings > 0
                                ? () => notifier.setExtraGuestServings(
                                      store.extraGuestServings - 1,
                                    )
                                : null,
                            icon: const Icon(Icons.remove_rounded, size: 17),
                            visualDensity: VisualDensity.compact,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              '${s.guestsLabel}: +${store.extraGuestServings}',
                              maxLines: 1,
                              softWrap: false,
                              style: const TextStyle(
                                color: AppColors.cyan,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => notifier.setExtraGuestServings(
                              store.extraGuestServings + 1,
                            ),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FrostedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.cookbookViewLabel,
                  style: const TextStyle(
                    color: AppColors.textTitle,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isRu
                      ? 'Выберите удобную организацию фильтров в книге рецептов (также можно менять прямо на экране «Рецепты»):'
                      : 'Choose how recipes are organized and filtered in your cookbook:',
                  style: const TextStyle(color: AppColors.textMeta, fontSize: 12.5),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final v in CookbookViewMode.values)
                      FilterChipPill(
                        label: s.viewModeName(v),
                        active: store.cookbookViewMode == v,
                        onTap: () => notifier.setCookbookViewMode(v),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FrostedCard(
            borderColor: store.supporterUnlocked
                ? AppColors.emerald.withValues(alpha: 0.38)
                : AppColors.amber.withValues(alpha: 0.38),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.supporterTitle,
                        style: const TextStyle(
                          color: AppColors.textTitle,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        store.supporterUnlocked
                            ? (isRu
                                ? (store.supporterKind == 'smile'
                                    ? 'Открыто с улыбкой для всей семьи 😊'
                                    : 'Спасибо за поддержку! Скидка 30%, импорты и безлимитная книга открыты 💛')
                                : 'Unlocked for your entire family ✨')
                            : (isRu
                                ? 'Свободный донат на любую сумму или с улыбкой — открывает скидку 30%, импорт текста+фото, импорт из Threads и безлимитную книгу (>50 рецептов).'
                                : 'Pay what you want or unlock with a smile — 30% savings, text+photo import, Threads import & unlimited cookbook (>50 recipes).'),
                        style: const TextStyle(
                            color: AppColors.textMeta, fontSize: 12.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ActionPillButton(
                  label: store.supporterUnlocked
                      ? (isRu ? 'Открыто ✓' : 'Unlocked ✓')
                      : (isRu ? 'Подробнее' : 'Open'),
                  accent: store.supporterUnlocked ? AppColors.emerald : AppColors.amber,
                  filled: !store.supporterUnlocked,
                  onTap: () => showDialog(
                    context: context,
                    builder: (_) => SupporterDialog(
                      isRu: isRu,
                      alreadyUnlocked: store.supporterUnlocked,
                      currentKind: store.supporterKind,
                      onUnlock: (k) => notifier.unlockSupporter(k),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ThemeColorPickerCard(
            currentSeedArgb: store.themeSeedColor,
            isRu: isRu,
            onSelectColor: (argb) => notifier.setThemeSeedColor(argb),
          ),
          const SizedBox(height: 14),
          FrostedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isRu ? '☁️ Семейная синхронизация' : '☁️ Family Sync',
                  style: const TextStyle(
                    color: AppColors.textTitle,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                if (store.syncConfig.mode == SyncMode.cloud &&
                    store.syncConfig.familyCode.trim().isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.emerald.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.emerald.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.cloud_done_rounded,
                              size: 18,
                              color: AppColors.emerald,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isRu
                                    ? 'Семья подключена · общий список покупок обновляется в реальном времени'
                                    : 'Family connected · shared shopping list syncs live',
                                style: const TextStyle(
                                  color: AppColors.emerald,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Text(
                              isRu ? 'Код семьи:' : 'Family Code:',
                              style: const TextStyle(
                                color: AppColors.textMeta,
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(width: 8),
                            SelectableText(
                              store.syncConfig.familyCode,
                              style: const TextStyle(
                                color: AppColors.textTitle,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ActionPillButton(
                              key: const ValueKey('sync_copy_invite_btn'),
                              label: isRu
                                  ? '📋 Скопировать приглашение'
                                  : '📋 Copy invite',
                              accent: AppColors.cyan,
                              onTap: () async {
                                final code = store.syncConfig.familyCode;
                                final invite = isRu
                                    ? 'Заходи в нашу семейную книгу «Что пожрать?» — Код семьи: $code'
                                    : 'Join our "What\'s to Eat?" family — Code: $code';
                                await Clipboard.setData(ClipboardData(text: invite));
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      isRu
                                          ? 'Приглашение с кодом $code скопировано'
                                          : 'Invite with code $code copied',
                                    ),
                                  ),
                                );
                              },
                            ),
                            ActionPillButton(
                              label: notifier.syncBusy ? '...' : s.syncNow,
                              icon: Icons.sync_rounded,
                              accent: AppColors.emerald,
                              filled: true,
                              onTap: notifier.syncBusy ? null : () => notifier.syncNow(),
                            ),
                            ActionPillButton(
                              label: isRu ? 'Отключиться' : 'Disconnect',
                              accent: AppColors.rose,
                              onTap: () => notifier.disconnectSync(),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Text(
                    isRu
                        ? 'Никаких серверов и IP-адресов: на первом устройстве нажмите «Создать семью», а на втором просто вставьте код.'
                        : 'Zero server setup: create a family on one device and enter the short code on any other phone or PC.',
                    style: const TextStyle(
                      color: AppColors.textMeta,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ActionPillButton(
                        key: const ValueKey('sync_create_family_btn'),
                        label: isRu
                            ? '☁️ Создать семью (в 1 клик)'
                            : '☁️ Create Family',
                        icon: Icons.group_add_rounded,
                        accent: AppColors.emerald,
                        filled: true,
                        onTap: () async {
                          final code = await notifier.createCloudFamily();
                          _lastSyncedCode = code;
                          _codeCtrl.text = code;
                          final invite = isRu
                              ? 'Заходи в нашу семейную книгу «Что пожрать?» — Код семьи: $code'
                              : 'Join our "What\'s to Eat?" family — Code: $code';
                          await Clipboard.setData(ClipboardData(text: invite));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isRu
                                    ? 'Семья создана! Код $code и приглашение скопированы'
                                    : 'Family created! Code $code copied',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('sync_join_code_input'),
                          controller: _codeCtrl,
                          focusNode: _codeFocus,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: isRu
                                ? 'Есть код или приглашение? Вставьте сюда'
                                : 'Have a family code or invite? Paste here',
                            hintText: 'ABCD-EFGH',
                            suffixIcon: _codeCtrl.text.isNotEmpty
                                ? IconButton(
                                    key: const ValueKey('sync_code_clear_btn'),
                                    icon: const Icon(Icons.close_rounded, size: 18),
                                    tooltip: isRu ? 'Очистить' : 'Clear',
                                    onPressed: () =>
                                        setState(() => _codeCtrl.clear()),
                                  )
                                : IconButton(
                                    key: const ValueKey('sync_code_paste_btn'),
                                    icon: const Icon(
                                      Icons.content_paste_rounded,
                                      size: 18,
                                    ),
                                    tooltip: isRu ? 'Вставить' : 'Paste',
                                    onPressed: () async {
                                      final data = await Clipboard.getData(
                                        'text/plain',
                                      );
                                      final pasted = data?.text?.trim() ?? '';
                                      if (pasted.isNotEmpty && mounted) {
                                        setState(() {
                                          _codeCtrl.text =
                                              extractFamilyCode(pasted);
                                        });
                                      }
                                    },
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ActionPillButton(
                        key: const ValueKey('sync_join_family_btn'),
                        label: isRu ? 'Войти' : 'Join',
                        icon: Icons.login_rounded,
                        accent: AppColors.cyan,
                        filled: extractFamilyCode(_codeCtrl.text).isNotEmpty,
                        onTap: () async {
                          final enteredCode = extractFamilyCode(_codeCtrl.text);
                          if (enteredCode.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isRu
                                      ? 'Введите код семьи (например ABCD-EFGH)'
                                      : 'Enter a valid family code (e.g. ABCD-EFGH)',
                                ),
                              ),
                            );
                            return;
                          }
                          FocusScope.of(context).unfocus();
                          final ok = await notifier.joinCloudFamily(enteredCode);
                          if (!context.mounted) return;
                          final updatedCode =
                              ref.read(familyStoreProvider).syncConfig.familyCode;
                          _lastSyncedCode = updatedCode;
                          _codeCtrl.text = updatedCode;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? (isRu
                                        ? 'Подключено к семье!'
                                        : 'Connected to family!')
                                    : (isRu
                                        ? 'Код сохранён (облако синхронизируется при сети)'
                                        : 'Code saved (syncs when online)'),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionPillButton(
                      label: s.shareCookbook,
                      icon: Icons.ios_share_rounded,
                      accent: AppColors.cyan,
                      onTap: () => showDialog(
                        context: context,
                        builder: (_) => CookbookShareDialog(
                          store: store,
                          onImport: (pack, ids) => notifier.importCookbookPack(
                            pack,
                            selectedRecipeIds: ids,
                          ),
                          onSavePublishedBook: notifier.savePublishedBook,
                          onRemovePublishedBook: notifier.removePublishedBook,
                          onOpenSupporter: () => showDialog(
                            context: context,
                            builder: (_) => SupporterDialog(
                              isRu: isRu,
                              alreadyUnlocked: store.supporterUnlocked,
                              currentKind: store.supporterKind,
                              onUnlock: (k) => notifier.unlockSupporter(k),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Material(
                  type: MaterialType.transparency,
                  child: Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    collapsedIconColor: AppColors.textMuted,
                    iconColor: AppColors.cyan,
                    title: Text(
                      isRu
                          ? '⚙️ Расширенные режимы (домашний Wi‑Fi Hub / свой сервер / JSON)'
                          : '⚙️ Advanced (Home Wi‑Fi Hub / Custom Server / JSON)',
                      style: const TextStyle(
                        color: AppColors.textMeta,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    childrenPadding: const EdgeInsets.only(top: 6),
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final mode in SyncMode.values)
                            FilterChipPill(
                              label: s.syncModeName(mode),
                              active: store.syncConfig.mode == mode,
                              onTap: () => notifier.updateSyncConfig(
                                store.syncConfig.copyWith(mode: mode),
                              ),
                            ),
                        ],
                      ),
                      if (store.syncConfig.mode == SyncMode.lanHub) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.emerald.withValues(alpha: 0.11),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: AppColors.emerald.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      isRu
                                          ? 'Адрес этого устройства-хаба (Wi‑Fi):'
                                          : 'Hub URL (Wi‑Fi):',
                                      style: const TextStyle(
                                        color: AppColors.textBody,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: isRu ? 'Обновить IP' : 'Refresh IP',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => notifier.refreshLanIps(),
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 18,
                                      color: AppColors.emerald,
                                    ),
                                  ),
                                ],
                              ),
                              for (final ip in notifier.lanIps)
                                SelectableText(
                                  'http://$ip:${notifier.activeLanPort}',
                                  style: const TextStyle(
                                    color: AppColors.emerald,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              if (notifier.lanIps.isEmpty)
                                SelectableText(
                                  'http://127.0.0.1:${notifier.activeLanPort}',
                                  style: const TextStyle(color: AppColors.amber),
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (store.syncConfig.mode == SyncMode.lanClient ||
                          store.syncConfig.mode == SyncMode.remoteServer) ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: _serverCtrl,
                          focusNode: _serverFocus,
                          decoration: InputDecoration(
                            labelText: isRu
                                ? 'Адрес хаба или sync-server (например http://192.168.1.50:18550)'
                                : 'Hub or sync-server URL',
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ActionPillButton(
                            label: s.save,
                            icon: Icons.save_outlined,
                            accent: AppColors.cyan,
                            onTap: () => notifier.updateSyncConfig(
                              store.syncConfig.copyWith(
                                familyCode: _codeCtrl.text.trim(),
                                serverUrl: _serverCtrl.text.trim(),
                              ),
                            ),
                          ),
                          ActionPillButton(
                            label: isRu ? 'Экспорт JSON' : 'Export JSON',
                            icon: Icons.upload_file_outlined,
                            accent: AppColors.violet,
                            onTap: () async {
                              await Clipboard.setData(
                                ClipboardData(text: store.toPrettyJson()),
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      isRu
                                          ? 'Семейная база скопирована в буфер обмена'
                                          : 'Family JSON copied to clipboard',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                ),
                if (store.syncConfig.lastSyncAt > 0 &&
                    store.syncConfig.lastSyncError.isEmpty) ...[
                  const SizedBox(height: 8),
                  Builder(builder: (_) {
                    final dt = DateTime.fromMillisecondsSinceEpoch(
                      store.syncConfig.lastSyncAt,
                    ).toLocal();
                    final hh = dt.hour.toString().padLeft(2, '0');
                    final mm = dt.minute.toString().padLeft(2, '0');
                    final ss = dt.second.toString().padLeft(2, '0');
                    return Text(
                      isRu
                          ? 'Последняя синхронизация: $hh:$mm:$ss'
                          : 'Last synced: $hh:$mm:$ss',
                      style: const TextStyle(color: AppColors.emerald, fontSize: 12),
                    );
                  }),
                ],
                if (store.syncConfig.lastSyncError.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    store.syncConfig.lastSyncError,
                    style: const TextStyle(color: AppColors.rose, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ] else if (_subTab == 1) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _prodQueryCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: isRu ? 'Фильтр продуктов...' : 'Filter products...',
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ActionPillButton(
                label: s.addProduct,
                icon: Icons.add_rounded,
                accent: AppColors.cyan,
                filled: true,
                onTap: () => _openAddProduct(context, notifier, isRu),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Builder(builder: (_) {
            final q = _prodQueryCtrl.text.trim().toLowerCase();
            final list = store.products
                .where((p) =>
                    !p.deleted &&
                    (q.isEmpty ||
                        p.nameRu.toLowerCase().contains(q) ||
                        p.nameEn.toLowerCase().contains(q) ||
                        p.aliases.any((a) => a.toLowerCase().contains(q))))
                .toList();
            return FrostedCard(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  for (final p in list.take(60))
                    ListTile(
                      dense: true,
                      title: Text(
                        p.displayName(isRu),
                        style: const TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                      ),
                      subtitle: Text(
                        '${s.productCatName(p.category)} · 100${s.unitShort(MeasureUnit.g)} = ${p.kcalPer100.round()} ${s.kcal} (${s.protShort} ${p.proteinPer100.round()} / ${s.fatShort} ${p.fatPer100.round()} / ${s.carbShort} ${p.carbsPer100.round()})',
                        style: const TextStyle(color: AppColors.textMeta, fontSize: 11.5),
                      ),
                    ),
                ],
              ),
            );
          }),
        ] else ...[
          FrostedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${s.appTitle} v$kAppVersion',
                  style: const TextStyle(
                    color: AppColors.textTitle,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isRu
                      ? 'Еженедельная автопроверка обновлений GitHub Releases при наличии проводного Ethernet (Windows) или Wi‑Fi (Android), плюс ручная проверка.'
                      : 'Checks GitHub Releases automatically once per week on Ethernet/Wi-Fi or manually below.',
                  style: const TextStyle(color: AppColors.textBody, fontSize: 13),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionPillButton(
                      label: _checkingUpd ? '...' : s.checkUpdates,
                      icon: Icons.refresh_rounded,
                      accent: AppColors.cyan,
                      filled: true,
                      onTap: _checkingUpd
                          ? null
                          : () async {
                              setState(() => _checkingUpd = true);
                              final res = await notifier.checkForUpdateManually();
                              if (mounted) {
                                setState(() {
                                  _checkingUpd = false;
                                  _manualUpdate = res;
                                });
                              }
                            },
                    ),
                    ActionPillButton(
                      label: 'GitHub',
                      icon: Icons.open_in_new_rounded,
                      onTap: () => PlatformHelper.openExternalUrl(
                        'https://github.com/$kGithubRepo',
                      ),
                    ),
                    ActionPillButton(
                      label: isRu ? 'ЮMoney (поддержка)' : 'YooMoney (donate)',
                      icon: Icons.favorite_outline_rounded,
                      accent: AppColors.amber,
                      onTap: () => PlatformHelper.openExternalUrl(
                        kYooMoneyFundraiseUrl,
                      ),
                    ),
                  ],
                ),
                if (_manualUpdate != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _manualUpdate!.error != null
                        ? (isRu ? 'Релизов пока нет или сеть недоступна.' : 'No release found yet.')
                        : (_manualUpdate!.available
                            ? '${isRu ? 'Доступна новая версия' : 'New version available'}: v${_manualUpdate!.latestVersion}'
                            : (isRu ? 'У вас последняя версия (v$kAppVersion)' : 'Up to date (v$kAppVersion)')),
                    style: TextStyle(
                      color: _manualUpdate!.available ? AppColors.emerald : AppColors.textMeta,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
