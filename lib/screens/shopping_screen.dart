import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/budget_optimizer.dart';
import '../services/shopping_list_builder.dart';
import '../services/store_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/supporter_dialog.dart';

class ShoppingScreen extends ConsumerStatefulWidget {
  const ShoppingScreen({super.key});

  @override
  ConsumerState<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends ConsumerState<ShoppingScreen> {
  int _rangeMode = 0; // 0 = full week, 1 = Mon-Wed, 2 = Thu-Sun
  bool _budgetMode = false;
  late final FamilyStoreNotifier _storeNotifier;

  @override
  void initState() {
    super.initState();
    _storeNotifier = ref.read(familyStoreProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _storeNotifier.setLiveShoppingActive(true);
      }
    });
  }

  @override
  void dispose() {
    _storeNotifier.setLiveShoppingActive(false);
    super.dispose();
  }

  Set<int> get _days => switch (_rangeMode) {
        1 => {0, 1, 2},
        2 => {3, 4, 5, 6},
        _ => {0, 1, 2, 3, 4, 5, 6},
      };

  void _openAddManual(
    BuildContext context,
    FamilyStoreNotifier notifier,
    bool isRu,
  ) {
    final s = S(isRu);
    final nameCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');
    var cat = ProductCategory.vegetables;
    var unit = MeasureUnit.pcs;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppColors.cardElevated,
          title: Text(s.addManualItem, style: const TextStyle(color: AppColors.textTitle)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  hintText: isRu ? 'Например: Бумажные полотенца' : 'e.g. Paper towels',
                ),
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
                  Expanded(
                    child: TextField(
                      controller: qtyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<MeasureUnit>(
                      initialValue: unit,
                      dropdownColor: AppColors.cardElevated,
                      items: [
                        for (final u in MeasureUnit.values)
                          DropdownMenuItem(value: u, child: Text(s.unitShort(u))),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => unit = v);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(s.cancel)),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                notifier.addManualShoppingItem(
                  name: nameCtrl.text.trim(),
                  category: cat,
                  amount: double.tryParse(qtyCtrl.text.replaceAll(',', '.')) ?? 1,
                  unit: unit,
                );
                Navigator.of(ctx).pop();
              },
              child: Text(s.add),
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

    final activeBudget = _budgetMode && store.supporterUnlocked;
    final weekSlots = store.mealSlots
        .where((slot) =>
            !slot.deleted &&
            slot.weekKey == store.currentWeekKey &&
            _days.contains(slot.dayIndex))
        .toList();
    final plannedRecipeIds = {for (final sl in weekSlots) sl.recipeId};
    final plannedRecipes = [
      for (final r in store.recipes)
        if (!r.deleted && plannedRecipeIds.contains(r.id)) r,
    ];
    final activeSwaps = activeBudget
        ? BudgetOptimizer.findSwapsForRecipes(plannedRecipes)
        : const <BudgetSwap>[];

    final effectiveRecipes = activeBudget
        ? [
            for (final r in store.recipes)
              if (plannedRecipeIds.contains(r.id))
                r.copyWith(
                  ingredients: BudgetOptimizer.applySwapsToIngredients(
                    r.ingredients,
                    isRu: isRu,
                  ),
                )
              else
                r,
          ]
        : store.recipes;

    final items = ShoppingListBuilder.buildForWeek(
      weekKey: store.currentWeekKey,
      includedDays: _days,
      mealSlots: store.mealSlots,
      recipes: effectiveRecipes,
      products: store.products,
      manualItems: store.shoppingManualItems,
      checkFlags: store.shoppingCheckFlags,
      hidePantry: store.hidePantryInShopping,
      isRu: isRu,
    );

    final remainingCount = items.where((i) => !i.isChecked).length;

    // Group items by store category preserving sort order
    final grouped = <ProductCategory, List<AggregatedShoppingEntry>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.category, () => []).add(item);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
      children: [
        EyebrowPageHeader(
          eyebrow: '${formatWeekRange(store.currentWeekKey)} (${store.currentWeekKey}) · $remainingCount / ${items.length} ${isRu ? 'ОСТАЛОСЬ КУПИТЬ' : 'REMAINING'}',
          title: s.shoppingTitle,
          trailing: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (store.syncConfig.mode != SyncMode.offline &&
                  store.syncConfig.familyCode.trim().isNotEmpty)
                InkWell(
                  key: const ValueKey('shopping_live_badge'),
                  onTap: notifier.syncBusy ? null : () => notifier.syncNow(),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: store.syncConfig.lastSyncError.isNotEmpty
                          ? AppColors.rose.withValues(alpha: 0.14)
                          : AppColors.emerald.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: store.syncConfig.lastSyncError.isNotEmpty
                            ? AppColors.rose.withValues(alpha: 0.5)
                            : AppColors.emerald.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: store.syncConfig.lastSyncError.isNotEmpty
                                ? AppColors.rose
                                : AppColors.emerald,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          notifier.syncBusy
                              ? (isRu ? 'Синхр...' : 'Syncing...')
                              : notifier.shoppingLiveConnected
                                  ? (isRu ? 'Онлайн · сигналы' : 'Live push')
                                  : (isRu ? 'Общий список' : 'Shared list'),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            color: store.syncConfig.lastSyncError.isNotEmpty
                                ? AppColors.rose
                                : AppColors.emerald,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0x0EFFFFFF),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () => notifier.shiftWeek(-1),
                      icon: const Icon(Icons.chevron_left_rounded, size: 18),
                      visualDensity: VisualDensity.compact,
                    ),
                    Text(
                      formatWeekRange(store.currentWeekKey),
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    IconButton(
                      onPressed: () => notifier.shiftWeek(1),
                      icon: const Icon(Icons.chevron_right_rounded, size: 18),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              ActionPillButton(
                label: s.addManualItem,
                icon: Icons.add_rounded,
                onTap: () => _openAddManual(context, notifier, isRu),
              ),
              ActionPillButton(
                label: s.copyForChat,
                icon: Icons.copy_rounded,
                filled: true,
                onTap: () async {
                  final lines = <String>[
                    '🛒 ${s.appTitle} (${formatWeekRange(store.currentWeekKey)} · ${store.currentWeekKey}):',
                    for (final it in items.where((i) => !i.isChecked))
                      '☐ ${it.name} — ${it.formattedAmount(isRu)}',
                  ];
                  await Clipboard.setData(ClipboardData(text: lines.join('\n')));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(s.copiedMsg)),
                    );
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChipPill(
              label: s.wholeWeek,
              active: _rangeMode == 0,
              onTap: () => setState(() => _rangeMode = 0),
            ),
            FilterChipPill(
              label: s.firstHalf,
              active: _rangeMode == 1,
              onTap: () => setState(() => _rangeMode = 1),
            ),
            FilterChipPill(
              label: s.secondHalf,
              active: _rangeMode == 2,
              onTap: () => setState(() => _rangeMode = 2),
            ),
            FilterChipPill(
              label: s.hidePantry,
              active: store.hidePantryInShopping,
              onTap: () => notifier.toggleHidePantry(),
            ),
            FilterChipPill(
              label: isRu ? '💸 Экономия до 30%' : '💸 Save up to 30%',
              active: activeBudget,
              onTap: () {
                if (!store.supporterUnlocked) {
                  showDialog(
                    context: context,
                    builder: (_) => SupporterDialog(
                      isRu: isRu,
                      alreadyUnlocked: store.supporterUnlocked,
                      currentKind: store.supporterKind,
                      onUnlock: (k) => notifier.unlockSupporter(k),
                    ),
                  );
                  return;
                }
                setState(() => _budgetMode = !_budgetMode);
              },
            ),
          ],
        ),
        if (activeBudget && activeSwaps.isNotEmpty) ...[
          const SizedBox(height: 10),
          FrostedCard(
            padding: const EdgeInsets.all(10),
            borderColor: AppColors.emerald.withValues(alpha: 0.35),
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              children: [
                for (final sw in activeSwaps)
                  Text(
                    '• ${isRu ? sw.fromNameRu : sw.fromNameEn} → ${isRu ? sw.toNameRu : sw.toNameEn} (-${sw.savingsPercent}%)',
                    style: const TextStyle(
                      color: AppColors.emerald,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (items.isEmpty)
          FrostedCard(
            child: Text(
              s.shoppingEmpty,
              style: const TextStyle(color: AppColors.textMeta, fontSize: 13.5),
            ),
          )
        else
          for (final entry in grouped.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FrostedCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.productCatName(entry.key).toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.cyan,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final it in entry.value)
                      InkWell(
                        onTap: () => notifier.toggleShoppingCheck(it.key),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                          child: Row(
                            children: [
                              Icon(
                                it.isChecked
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: it.isChecked
                                    ? AppColors.emerald
                                    : AppColors.textMuted,
                                size: 22,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      it.name,
                                      style: TextStyle(
                                        color: it.isChecked
                                            ? AppColors.textMuted
                                            : AppColors.textPrimary,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w500,
                                        decoration: it.isChecked
                                            ? TextDecoration.lineThrough
                                            : null,
                                      ),
                                    ),
                                    if (it.fromRecipes.isNotEmpty ||
                                        (it.isChecked && it.checkedBy.isNotEmpty))
                                      Text(
                                        [
                                          if (it.isChecked && it.checkedBy.isNotEmpty)
                                            '✓ ${it.checkedBy}',
                                          if (it.fromRecipes.isNotEmpty)
                                            it.fromRecipes.join(', '),
                                        ].join(' · '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: it.isChecked && it.checkedBy.isNotEmpty
                                              ? AppColors.emerald
                                              : AppColors.textMuted,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                it.formattedAmount(isRu),
                                style: TextStyle(
                                  color: it.isChecked
                                      ? AppColors.textMuted
                                      : AppColors.textTitle,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              if (it.isManual)
                                IconButton(
                                  onPressed: () =>
                                      notifier.deleteManualShoppingItem(it.key),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 17,
                                    color: AppColors.textMuted,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
