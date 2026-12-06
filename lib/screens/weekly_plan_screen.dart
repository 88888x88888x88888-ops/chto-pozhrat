import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/nutrition_calculator.dart';
import '../services/store_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';

class WeeklyPlanScreen extends ConsumerWidget {
  final VoidCallback onOpenShopping;

  const WeeklyPlanScreen({super.key, required this.onOpenShopping});

  void _pickRecipeForSlot(
    BuildContext context,
    FamilyStoreState store,
    FamilyStoreNotifier notifier, {
    required int dayIndex,
    required MealType mealType,
  }) {
    final isRu = store.lang == 'ru';
    final s = S(isRu);
    final prodMap = {
      for (final p in store.products)
        if (!p.deleted) p.id: p,
    };
    final voteCounts = <String, int>{};
    for (final v in store.votes) {
      if (!v.deleted && v.weekKey == store.currentWeekKey) {
        voteCounts[v.recipeId] = (voteCounts[v.recipeId] ?? 0) + 1;
      }
    }
    final recipes = store.recipes.where((r) => !r.deleted).toList()
      ..sort((a, b) => (voteCounts[b.id] ?? 0).compareTo(voteCounts[a.id] ?? 0));

    showDialog(
      context: context,
      builder: (ctx) => _RecipePickerDialog(
        title: '${s.weekdayShort(dayIndex)} · ${s.mealName(mealType)}',
        recipes: recipes,
        voteCounts: voteCounts,
        prodMap: prodMap,
        isRu: isRu,
        onSelect: (recipe, servings) {
          notifier.assignMealSlot(
            dayIndex: dayIndex,
            mealType: mealType,
            recipeId: recipe.id,
            servings: servings,
          );
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  void _quickPlaceWish(
    BuildContext context,
    FamilyStoreState store,
    FamilyStoreNotifier notifier,
    Recipe recipe,
  ) {
    final s = S(store.lang == 'ru');
    var selectedDay = DateTime.now().weekday - 1;
    var selectedMeal = recipe.category == RecipeCategory.breakfast
        ? MealType.breakfast
        : MealType.dinner;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppColors.cardElevated,
          title: Text(recipe.title, style: const TextStyle(color: AppColors.textTitle)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 0; d < 7; d++)
                    FilterChipPill(
                      label: s.weekdayShort(d),
                      active: selectedDay == d,
                      onTap: () => setLocal(() => selectedDay = d),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final mt in MealType.values)
                    FilterChipPill(
                      label: s.mealName(mt),
                      active: selectedMeal == mt,
                      onTap: () => setLocal(() => selectedMeal = mt),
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
                notifier.assignMealSlot(
                  dayIndex: selectedDay,
                  mealType: selectedMeal,
                  recipeId: recipe.id,
                  servings: recipe.servings,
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
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(familyStoreProvider);
    final notifier = ref.read(familyStoreProvider.notifier);
    final isRu = store.lang == 'ru';
    final s = S(isRu);

    final recipeMap = {
      for (final r in store.recipes)
        if (!r.deleted) r.id: r,
    };
    final prodMap = {
      for (final p in store.products)
        if (!p.deleted) p.id: p,
    };

    final activeMember = store.members.firstWhere(
      (m) => m.id == store.activeMemberId,
      orElse: () => store.members.first,
    );
    final targets = NutritionCalculator.computeDailyTargets(activeMember);

    // Aggregate family wishes for current week
    final wishMap = <String, List<String>>{};
    for (final v in store.votes) {
      if (!v.deleted && v.weekKey == store.currentWeekKey && recipeMap.containsKey(v.recipeId)) {
        wishMap.putIfAbsent(v.recipeId, () => []).add(v.memberId);
      }
    }
    final rankedWishes = wishMap.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    final weekStart = weekStartFromKey(store.currentWeekKey);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.navPlanner,
                  style: const TextStyle(
                    color: AppColors.textTitle,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  s.plannerModeNote,
                  style: const TextStyle(color: AppColors.textMeta, fontSize: 12.5),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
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
                        onPressed: () => notifier.shiftWeek(-1),
                        icon: const Icon(Icons.chevron_left_rounded, size: 18),
                        visualDensity: VisualDensity.compact,
                      ),
                      Text(
                        store.currentWeekKey,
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
                  label: s.autoFillWeek,
                  icon: Icons.auto_awesome_rounded,
                  accent: AppColors.violet,
                  onTap: () => notifier.autoFillWeekFromVotes(),
                ),
                ActionPillButton(
                  label: s.goToShopping,
                  icon: Icons.shopping_cart_checkout_rounded,
                  accent: AppColors.emerald,
                  filled: true,
                  onTap: onOpenShopping,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        // Family wishes panel
        FrostedCard(
          padding: const EdgeInsets.all(14),
          borderColor: AppColors.amber.withValues(alpha: 0.30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.favorite_outline_rounded, color: AppColors.amber, size: 17),
                  const SizedBox(width: 8),
                  Text(
                    s.familyWishes,
                    style: const TextStyle(
                      color: AppColors.textTitle,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (rankedWishes.isEmpty)
                Text(
                  s.noWishesYet,
                  style: const TextStyle(color: AppColors.textMeta, fontSize: 12.5),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in rankedWishes)
                      Builder(builder: (_) {
                        final rec = recipeMap[entry.key]!;
                        final emojis = entry.value
                            .map((id) => store.members
                                .where((m) => m.id == id)
                                .map((m) => m.emoji)
                                .firstOrNull ?? '👍')
                            .join();
                        return ActionPillButton(
                          label: '$emojis ${rec.title}',
                          accent: AppColors.amber,
                          onTap: () => _quickPlaceWish(context, store, notifier, rec),
                        );
                      }),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // 7 days planner grid
        for (var d = 0; d < 7; d++)
          Builder(builder: (_) {
            final dayDate = weekStart.add(Duration(days: d));
            final daySlots = store.mealSlots
                .where((sl) =>
                    !sl.deleted &&
                    sl.weekKey == store.currentWeekKey &&
                    sl.dayIndex == d)
                .toList();
            final dayTotals = NutritionCalculator.dayPlanTotals(
              daySlots,
              recipeMap,
              prodMap,
            );
            final dateLbl =
                '${dayDate.day.toString().padLeft(2, '0')}.${dayDate.month.toString().padLeft(2, '0')}';

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FrostedCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${s.weekdayShort(d)} · $dateLbl',
                          style: const TextStyle(
                            color: AppColors.textTitle,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${dayTotals.kcal.round()} / ${targets.kcal} ${s.kcal}',
                          style: TextStyle(
                            color: dayTotals.kcal > targets.kcal * 1.05
                                ? AppColors.rose
                                : AppColors.emerald,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final mt in MealType.values)
                          _MealSlotBox(
                            mealLabel: s.mealName(mt),
                            slots: daySlots.where((sl) => sl.mealType == mt).toList(),
                            recipeMap: recipeMap,
                            prodMap: prodMap,
                            isRu: isRu,
                            onAdd: () => _pickRecipeForSlot(
                              context,
                              store,
                              notifier,
                              dayIndex: d,
                              mealType: mt,
                            ),
                            onRemove: (slotId) => notifier.removeMealSlot(slotId),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _MealSlotBox extends StatelessWidget {
  final String mealLabel;
  final List<MealSlot> slots;
  final Map<String, Recipe> recipeMap;
  final Map<String, ProductItem> prodMap;
  final bool isRu;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;

  const _MealSlotBox({
    required this.mealLabel,
    required this.slots,
    required this.recipeMap,
    required this.prodMap,
    required this.isRu,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final s = S(isRu);
    return Container(
      width: 245,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0x0DFFFFFF),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                mealLabel,
                style: const TextStyle(
                  color: AppColors.textMeta,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: onAdd,
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.add_rounded, size: 17, color: AppColors.cyan),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (slots.isEmpty)
            InkWell(
              onTap: onAdd,
              child: Text(
                '+ ${s.assignDish}',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            )
          else
            for (final sl in slots)
              Builder(builder: (_) {
                final rec = recipeMap[sl.recipeId];
                if (rec == null) return const SizedBox.shrink();
                final nut = NutritionCalculator.recipeNutrition(rec, prodMap);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rec.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${nut.perServing.kcal.round()} ${s.kcal} · ${sl.servings} ${s.servingsWord}',
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: () => onRemove(sl.id),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 15,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                );
              }),
        ],
      ),
    );
  }
}

class _RecipePickerDialog extends StatefulWidget {
  final String title;
  final List<Recipe> recipes;
  final Map<String, int> voteCounts;
  final Map<String, ProductItem> prodMap;
  final bool isRu;
  final void Function(Recipe recipe, int servings) onSelect;

  const _RecipePickerDialog({
    required this.title,
    required this.recipes,
    required this.voteCounts,
    required this.prodMap,
    required this.isRu,
    required this.onSelect,
  });

  @override
  State<_RecipePickerDialog> createState() => _RecipePickerDialogState();
}

class _RecipePickerDialogState extends State<_RecipePickerDialog> {
  final _qCtrl = TextEditingController();
  int _servings = 4;

  @override
  void dispose() {
    _qCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S(widget.isRu);
    final q = _qCtrl.text.trim().toLowerCase();
    final filtered = widget.recipes
        .where((r) => q.isEmpty || r.title.toLowerCase().contains(q))
        .toList();

    return Dialog(
      backgroundColor: AppColors.cardElevated,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        color: AppColors.textTitle,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text('${s.servingsWord}: $_servings',
                      style: const TextStyle(color: AppColors.cyan, fontSize: 13)),
                  IconButton(
                    onPressed: () =>
                        setState(() => _servings = (_servings - 1).clamp(1, 20)),
                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                  ),
                  IconButton(
                    onPressed: () =>
                        setState(() => _servings = (_servings + 1).clamp(1, 20)),
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _qCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(hintText: s.search),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final r = filtered[i];
                    final votes = widget.voteCounts[r.id] ?? 0;
                    final nut = NutritionCalculator.recipeNutrition(r, widget.prodMap);
                    return ListTile(
                      onTap: () => widget.onSelect(r, _servings),
                      title: Text(
                        r.title,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${nut.perServing.kcal.round()} ${s.kcal}/${s.servingsWord} · ${s.recipeCatName(r.category)}',
                        style: const TextStyle(color: AppColors.textMeta, fontSize: 12),
                      ),
                      trailing: votes > 0
                          ? Text(
                              '👍 $votes',
                              style: const TextStyle(
                                color: AppColors.emerald,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : null,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
