import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/budget_optimizer.dart';
import '../services/nutrition_calculator.dart';
import '../services/store_repository.dart';
import '../services/surprise_menu_generator.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/recipe_details_dialog.dart';
import '../widgets/recipe_photo.dart';
import '../widgets/supporter_dialog.dart';

class WeeklyPlanScreen extends ConsumerStatefulWidget {
  final VoidCallback onOpenShopping;

  const WeeklyPlanScreen({super.key, required this.onOpenShopping});

  @override
  ConsumerState<WeeklyPlanScreen> createState() => _WeeklyPlanScreenState();
}

class _WeeklyPlanScreenState extends ConsumerState<WeeklyPlanScreen> {
  int _modeTab = 0; // 0 = Week Menu, 1 = Holiday Feast

  Future<void> _openDayServingsDialog(
    BuildContext context,
    FamilyStoreState store,
    FamilyStoreNotifier notifier,
    S s, {
    required int dayIndex,
    required List<MealSlot> daySlots,
  }) async {
    final isRu = store.lang == 'ru';
    var perMeal = daySlots.isNotEmpty
        ? (daySlots.first.isLeftover
            ? daySlots.first.servings
            : (daySlots.first.servings / daySlots.first.cookForDays.clamp(1, 4))
                .round())
        : store.effectiveBaseServings;
    perMeal = perMeal.clamp(1, 40);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppThemePalette.of(ctx).cardElevated,
          title: Text(
            isRu
                ? '👥 Порции на ${s.weekdayShort(dayIndex)}'
                : '👥 Servings for ${s.weekdayShort(dayIndex)}',
            style: const TextStyle(color: AppColors.textTitle, fontSize: 16),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isRu
                    ? 'Пересчитаются только блюда этого дня и список покупок «Чё купила?» — остальные дни недели не изменятся.'
                    : 'Only this day\'s meals and the Shopping List will update — other days stay untouched.',
                style: const TextStyle(
                  color: AppColors.textMeta,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    key: const ValueKey('day_servings_minus'),
                    onPressed: perMeal > 1
                        ? () => setLocal(() => perMeal--)
                        : null,
                    icon: const Icon(Icons.remove_circle_outline_rounded),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$perMeal ${s.servingsWord}',
                    style: const TextStyle(
                      color: AppColors.cyan,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    key: const ValueKey('day_servings_plus'),
                    onPressed: perMeal < 40
                        ? () => setLocal(() => perMeal++)
                        : null,
                    icon: const Icon(Icons.add_circle_outline_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final quick in [2, 4, 6, 8, 10])
                    FilterChipPill(
                      label: '$quick',
                      active: perMeal == quick,
                      onTap: () => setLocal(() => perMeal = quick),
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
              key: const ValueKey('day_servings_apply'),
              onPressed: () async {
                await notifier.setDayServings(
                  dayIndex: dayIndex,
                  perMealServings: perMeal,
                );
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isRu
                          ? 'Порции на ${s.weekdayShort(dayIndex)} обновлены: $perMeal ${s.servingsWord}'
                          : '${s.weekdayShort(dayIndex)} servings updated: $perMeal',
                    ),
                  ),
                );
              },
              child: Text(isRu ? 'Применить к этому дню' : 'Apply to this day'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeGlobalGuests(
    BuildContext context,
    FamilyStoreState store,
    FamilyStoreNotifier notifier,
    S s,
    int nextExtraGuests,
  ) async {
    final clamped = nextExtraGuests.clamp(0, 20);
    await notifier.setExtraGuestServings(clamped);

    final weekSlots = store.mealSlots
        .where((sl) => !sl.deleted && sl.weekKey == store.currentWeekKey)
        .toList();
    if (weekSlots.isEmpty || !context.mounted) return;

    final isRu = store.lang == 'ru';
    final nextTotal = (store.familyBaseServings + clamped).clamp(1, 40);
    final activeDays = {for (final sl in weekSlots) sl.dayIndex};
    final selectedDays = <int>{};

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppThemePalette.of(ctx).cardElevated,
          title: Text(
            isRu
                ? 'Стало $nextTotal ${s.servingsWord} — пересчитать уже добавленные блюда?'
                : 'Now $nextTotal ${s.servingsWord} — update existing meals?',
            style: const TextStyle(color: AppColors.textTitle, fontSize: 16),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isRu
                    ? 'Выберите дни, в которые придут гости (остальные дни останутся как раньше):'
                    : 'Pick the days guests are expected (other days keep current servings):',
                style: const TextStyle(
                  color: AppColors.textMeta,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 0; d < 7; d++)
                    if (activeDays.contains(d))
                      FilterChipPill(
                        label: s.weekdayShort(d),
                        active: selectedDays.contains(d),
                        onTap: () => setLocal(() {
                          if (!selectedDays.add(d)) {
                            selectedDays.remove(d);
                          }
                        }),
                      ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(isRu ? 'Только для новых' : 'New meals only'),
            ),
            TextButton(
              onPressed: () async {
                await notifier.applyServingsToDays(activeDays, nextTotal);
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: Text(isRu ? 'Всю неделю' : 'Whole week'),
            ),
            if (selectedDays.isNotEmpty)
              FilledButton(
                onPressed: () async {
                  await notifier.applyServingsToDays(selectedDays, nextTotal);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                child: Text(
                  isRu
                      ? 'Выбранные (${selectedDays.length})'
                      : 'Selected (${selectedDays.length})',
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _pickRecipeForSlot(
    BuildContext context,
    FamilyStoreState store,
    FamilyStoreNotifier notifier, {
    required int dayIndex,
    required MealType mealType,
    bool allowMealSwitch = true,
    String? customTitle,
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

    final dialogTitle = customTitle ?? '${s.weekdayShort(dayIndex)} · ${s.mealName(mealType)}';
    final isNarrow = MediaQuery.of(context).size.width < 760;

    if (isNarrow) {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => _RecipePickerDialog(
          title: dialogTitle,
          recipes: recipes,
          voteCounts: voteCounts,
          prodMap: prodMap,
          isRu: isRu,
          preferredMealType: mealType,
          allowMealSwitch: allowMealSwitch,
          isBottomSheet: true,
          defaultServings: store.effectiveBaseServings,
          familyCount: store.familyBaseServings,
          guestCount: store.extraGuestServings,
          onSelect: (recipe, chosenMeal, perMealServings, cookForDays) {
            notifier.assignMealSlot(
              dayIndex: dayIndex,
              mealType: chosenMeal ?? mealType,
              recipeId: recipe.id,
              servings: perMealServings,
              cookForDays: cookForDays,
            );
            Navigator.of(ctx).pop();
          },
        ),
      );
      return;
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => _RecipePickerDialog(
        title: dialogTitle,
        recipes: recipes,
        voteCounts: voteCounts,
        prodMap: prodMap,
        isRu: isRu,
        preferredMealType: mealType,
        allowMealSwitch: allowMealSwitch,
        isBottomSheet: false,
        defaultServings: store.effectiveBaseServings,
        familyCount: store.familyBaseServings,
        guestCount: store.extraGuestServings,
        onSelect: (recipe, chosenMeal, perMealServings, cookForDays) {
          notifier.assignMealSlot(
            dayIndex: dayIndex,
            mealType: chosenMeal ?? mealType,
            recipeId: recipe.id,
            servings: perMealServings,
            cookForDays: cookForDays,
          );
          Navigator.of(ctx).pop();
        },
      ),
    );
    // Keep handleSelect referenced cleanly if needed, or remove unused local function.
    // Wait: remove unused handleSelect!
  }

  void _openSurpriseDialog(
    BuildContext context,
    FamilyStoreState store,
    FamilyStoreNotifier notifier,
    Map<String, ProductItem> prodMap,
  ) {
    showDialog(
      context: context,
      builder: (_) => _SurpriseMenuDialog(
        store: store,
        prodMap: prodMap,
        onApply: (proposals, replaceExisting) =>
            notifier.applyMultiWeekProposals(
          proposals,
          replaceExisting: replaceExisting,
        ),
      ),
    );
  }

  void _pickHolidayDish(
    BuildContext context,
    FamilyStoreState store,
    FamilyStoreNotifier notifier,
    HolidayPlan plan,
  ) {
    final isRu = store.lang == 'ru';
    final prodMap = {
      for (final p in store.products)
        if (!p.deleted) p.id: p,
    };
    final eligible = store.recipes.where((r) {
      if (r.deleted) return false;
      if (plan.excludedAllergens.any(r.allergens.contains)) return false;
      if (plan.selectedRecipeIds.contains(r.id)) return false;
      return true;
    }).toList();

    showDialog(
      context: context,
      builder: (ctx) => _RecipePickerDialog(
        title: isRu
            ? 'Добавить блюдо в праздничное меню'
            : 'Add dish to Holiday Feast',
        recipes: eligible,
        voteCounts: const {},
        prodMap: prodMap,
        isRu: isRu,
        preferredMealType: null,
        allowMealSwitch: false,
        defaultServings: store.effectiveBaseServings,
        familyCount: store.familyBaseServings,
        guestCount: store.extraGuestServings,
        onSelect: (recipe, _, __, ___) {
          final nextIds = [...plan.selectedRecipeIds, recipe.id];
          final recipeById = {
            for (final r in store.recipes)
              if (!r.deleted) r.id: r,
          };
          final nextRecipes = [
            for (final id in nextIds)
              if (recipeById.containsKey(id)) recipeById[id]!,
          ];
          notifier.updateHolidayPlan(
            plan.copyWith(
              selectedRecipeIds: nextIds,
              tasks: HolidayPrepPlanner.generateSchedule(
                selectedRecipes: nextRecipes,
                isRu: isRu,
              ),
            ),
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
    var cookDays = 1;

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
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final d in [1, 2, 3])
                    FilterChipPill(
                      label: s.cookDaysLabel(d),
                      active: cookDays == d,
                      onTap: () => setLocal(() => cookDays = d),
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
                  servings: store.effectiveBaseServings,
                  cookForDays: cookDays,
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

  Widget _buildHolidayPlanner(
    BuildContext context,
    FamilyStoreState store,
    FamilyStoreNotifier notifier,
    S s,
    Map<String, Recipe> recipeMap,
    Map<String, ProductItem> prodMap,
  ) {
    final isRu = store.lang == 'ru';
    var plan = store.holidayPlan;
    final activeRecipes = store.recipes.where((r) => !r.deleted).toList();

    // Ensure initial holiday menu exists locally for immediate preview
    final effectiveIds = plan.selectedRecipeIds.isEmpty
        ? HolidayPrepPlanner.defaultMenuIds(
            recipes: activeRecipes,
            excludedAllergens: plan.excludedAllergens,
          )
        : plan.selectedRecipeIds;
    final selectedRecipes = [
      for (final id in effectiveIds)
        if (recipeMap.containsKey(id)) recipeMap[id]!,
    ];
    final effectiveTasks = plan.tasks.isEmpty
        ? HolidayPrepPlanner.generateSchedule(
            selectedRecipes: selectedRecipes,
            isRu: isRu,
          )
        : plan.tasks;

    final swaps = BudgetOptimizer.findSwapsForRecipes(selectedRecipes);
    final estSavings = BudgetOptimizer.estimateSavingsPercent(selectedRecipes);
    final members = store.members.where((m) => !m.deleted).toList();

    void commitHoliday(HolidayPlan next) {
      notifier.updateHolidayPlan(next);
    }

    Future<void> exportHolidayToShopping() async {
      final ratioGuests = plan.adultsCount + (plan.kidsCount * 0.6);
      final agg = <String, ({String name, ProductCategory cat, double amount, MeasureUnit unit})>{};
      for (final r in selectedRecipes) {
        final mult = ratioGuests / r.servings.clamp(1, 30);
        final ings = plan.budgetMode
            ? BudgetOptimizer.applySwapsToIngredients(r.ingredients, isRu: isRu)
            : r.ingredients;
        for (final ing in ings) {
          final prod = ing.productId != null ? prodMap[ing.productId] : null;
          if (prod != null && prod.isPantryDefault) continue;
          final key = '${ing.productId ?? ing.customName}__${ing.unit.name}';
          final cat = prod?.category ?? ProductCategory.vegetables;
          final prev = agg[key];
          agg[key] = (
            name: prev?.name ?? ing.customName,
            cat: cat,
            amount: (prev?.amount ?? 0) + (ing.amount * mult),
            unit: ing.unit,
          );
        }
      }
      await notifier.exportHolidayShoppingItems([
        for (final entry in agg.entries)
          (
            key: entry.key.replaceAll(RegExp(r'[^a-zA-Z0-9_а-яА-Я]'), '_'),
            name: entry.value.name,
            category: entry.value.cat,
            amount: double.parse(entry.value.amount.toStringAsFixed(1)),
            unit: entry.value.unit,
          ),
      ]);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isRu
                ? 'Список покупок обновлён: ${agg.length} поз. на ${plan.totalGuests} чел. (без дублей)'
                : 'Shopping list updated: ${agg.length} items for ${plan.totalGuests} guests',
          ),
        ),
      );
      widget.onOpenShopping();
    }

    Widget dayColumn(int offset, String heading, Color accent) {
      final tasks = effectiveTasks.where((t) => t.dayOffset == offset).toList();
      return FrostedCard(
        padding: const EdgeInsets.all(14),
        borderColor: accent.withValues(alpha: 0.35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    heading,
                    style: const TextStyle(
                      color: AppColors.textTitle,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${tasks.where((t) => t.done).length}/${tasks.length}',
                  style: TextStyle(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final task in tasks)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Checkbox(
                      value: task.done,
                      activeColor: accent,
                      onChanged: (_) {
                        if (plan.tasks.isEmpty) {
                          commitHoliday(plan.copyWith(
                            selectedRecipeIds: effectiveIds,
                            tasks: [
                              for (final t in effectiveTasks)
                                if (t.id == task.id) t.copyWith(done: !t.done) else t,
                            ],
                          ));
                        } else {
                          notifier.toggleHolidayTask(task.id);
                        }
                      },
                    ),
                    Expanded(
                      child: Text(
                        task.title,
                        style: TextStyle(
                          color: task.done ? AppColors.textMuted : AppColors.textPrimary,
                          fontSize: 13,
                          decoration: task.done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () {
                        if (members.isEmpty) return;
                        final curIdx = members.indexWhere((m) => m.id == task.assigneeMemberId);
                        final nextMember = members[(curIdx + 1) % members.length];
                        if (plan.tasks.isEmpty) {
                          commitHoliday(plan.copyWith(
                            selectedRecipeIds: effectiveIds,
                            tasks: [
                              for (final t in effectiveTasks)
                                if (t.id == task.id)
                                  t.copyWith(assigneeMemberId: nextMember.id)
                                else
                                  t,
                            ],
                          ));
                        } else {
                          notifier.assignHolidayTaskMember(task.id, nextMember.id);
                        }
                      },
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0x16FFFFFF),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          () {
                            final mem = members
                                .where((m) => m.id == task.assigneeMemberId)
                                .firstOrNull;
                            return mem == null
                                ? '👩‍🍳'
                                : '${mem.emoji} ${mem.name.split(' ').first}';
                          }(),
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            color: AppColors.textBody,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!store.supporterUnlocked)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: FrostedCard(
              padding: const EdgeInsets.all(14),
              borderColor: AppColors.amber.withValues(alpha: 0.45),
              child: Row(
                children: [
                  const Text('✨ ', style: TextStyle(fontSize: 20)),
                  Expanded(
                    child: Text(
                      isRu
                          ? 'Экономия до 30% без потери вкуса открывается в «Семейном Плюсе» — поддержите проект или откройте с улыбкой!'
                          : '30% Smart Budget Savings is part of Family Plus — support freely or unlock with a smile!',
                      style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ActionPillButton(
                    label: isRu ? 'Открыть ✨' : 'Unlock ✨',
                    accent: AppColors.amber,
                    filled: true,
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
          ),
        FrostedCard(
          padding: const EdgeInsets.all(14),
          borderColor: AppColors.cyan.withValues(alpha: 0.30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final preset in isRu
                      ? const ['Праздничный стол', 'Новый год', 'День рождения']
                      : const ['Holiday Feast', 'New Year', 'Birthday Party'])
                    FilterChipPill(
                      label: preset,
                      active: plan.eventTitle == preset,
                      onTap: () => commitHoliday(plan.copyWith(eventTitle: preset)),
                    ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isRu ? 'Взрослые:' : 'Adults:',
                        style: const TextStyle(color: AppColors.textMeta, fontSize: 12.5),
                      ),
                      IconButton(
                        onPressed: () => commitHoliday(plan.copyWith(
                            adultsCount: (plan.adultsCount - 1).clamp(1, 40))),
                        icon: const Icon(Icons.remove_circle_outline, size: 18),
                      ),
                      Text('${plan.adultsCount}',
                          style: const TextStyle(
                              color: AppColors.textTitle, fontWeight: FontWeight.w700)),
                      IconButton(
                        onPressed: () => commitHoliday(plan.copyWith(
                            adultsCount: (plan.adultsCount + 1).clamp(1, 40))),
                        icon: const Icon(Icons.add_circle_outline, size: 18),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isRu ? 'Дети:' : 'Kids:',
                        style: const TextStyle(color: AppColors.textMeta, fontSize: 12.5),
                      ),
                      IconButton(
                        onPressed: () => commitHoliday(plan.copyWith(
                            kidsCount: (plan.kidsCount - 1).clamp(0, 30))),
                        icon: const Icon(Icons.remove_circle_outline, size: 18),
                      ),
                      Text('${plan.kidsCount}',
                          style: const TextStyle(
                              color: AppColors.textTitle, fontWeight: FontWeight.w700)),
                      IconButton(
                        onPressed: () => commitHoliday(plan.copyWith(
                            kidsCount: (plan.kidsCount + 1).clamp(0, 30))),
                        icon: const Icon(Icons.add_circle_outline, size: 18),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                isRu ? 'Исключить аллергены гостей:' : 'Exclude guest allergens:',
                style: const TextStyle(color: AppColors.textMeta, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final al in Allergen.values)
                    FilterChipPill(
                      label: s.allergenName(al),
                      active: plan.excludedAllergens.contains(al),
                      onTap: () {
                        final nextAl = [...plan.excludedAllergens];
                        if (nextAl.contains(al)) {
                          nextAl.remove(al);
                        } else {
                          nextAl.add(al);
                        }
                        final filteredIds = effectiveIds
                            .where((id) =>
                                recipeMap[id] != null &&
                                !nextAl.any(recipeMap[id]!.allergens.contains))
                            .toList();
                        final nextRecipes = [
                          for (final id in filteredIds)
                            if (recipeMap[id] != null) recipeMap[id]!,
                        ];
                        commitHoliday(plan.copyWith(
                          excludedAllergens: nextAl,
                          selectedRecipeIds: filteredIds,
                          tasks: HolidayPrepPlanner.generateSchedule(
                            selectedRecipes: nextRecipes,
                            isRu: isRu,
                          ),
                        ));
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionPillButton(
                    label: plan.budgetMode
                        ? (isRu
                            ? '💸 Экономия ~$estSavings% включена ✓'
                            : '💸 ~$estSavings% budget swaps ON ✓')
                        : (isRu
                            ? '💸 Сделать на 30% дешевле'
                            : '💸 Make 30% cheaper'),
                    accent: AppColors.emerald,
                    filled: plan.budgetMode,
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
                      commitHoliday(
                        plan.copyWith(
                          selectedRecipeIds: effectiveIds,
                          budgetMode: !plan.budgetMode,
                        ),
                      );
                    },
                  ),
                  ActionPillButton(
                    label: isRu ? 'Собрать в «Чё купила?» →' : 'Send to Shopping →',
                    icon: Icons.shopping_cart_checkout_rounded,
                    accent: AppColors.cyan,
                    filled: true,
                    onTap: exportHolidayToShopping,
                  ),
                ],
              ),
              if (plan.budgetMode && swaps.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.emerald.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.emerald.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      for (final sw in swaps)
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
            ],
          ),
        ),
        const SizedBox(height: 12),
        FrostedCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    isRu
                        ? 'Меню на ${plan.totalGuests} гостей (${selectedRecipes.length})'
                        : 'Menu for ${plan.totalGuests} guests (${selectedRecipes.length})',
                    style: const TextStyle(
                      color: AppColors.textTitle,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  ActionPillButton(
                    label: isRu ? '+ Добавить блюдо' : '+ Add dish',
                    accent: AppColors.cyan,
                    onTap: () => _pickHolidayDish(context, store, notifier,
                        plan.copyWith(selectedRecipeIds: effectiveIds)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in selectedRecipes)
                    InputChip(
                      backgroundColor: const Color(0x16FFFFFF),
                      side: const BorderSide(color: AppColors.border),
                      tooltip: isRu ? 'Открыть рецепт' : 'Open recipe',
                      label: Text(
                        r.title,
                        style: const TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
                      ),
                      onPressed: () => showRecipeDetailsDialog(
                        context: context,
                        recipe: r,
                        store: store,
                        notifier: notifier,
                        prodMap: prodMap,
                        initialServings: plan.totalGuests,
                      ),
                      deleteIconColor: AppColors.textMeta,
                      onDeleted: () {
                        final nextIds = effectiveIds.where((id) => id != r.id).toList();
                        final nextRecipes = [
                          for (final id in nextIds)
                            if (recipeMap[id] != null) recipeMap[id]!,
                        ];
                        commitHoliday(plan.copyWith(
                          selectedRecipeIds: nextIds,
                          tasks: HolidayPrepPlanner.generateSchedule(
                            selectedRecipes: nextRecipes,
                            isRu: isRu,
                          ),
                        ));
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        dayColumn(
          -2,
          isRu
              ? 'За 2 дня — маринады, паштет и закупка'
              : '2 Days Before — marinades & groceries',
          AppColors.violet,
        ),
        const SizedBox(height: 10),
        dayColumn(
          -1,
          isRu
              ? 'За 1 день — нарезка, соусы и выпечка'
              : '1 Day Before — prep, salads & baking',
          AppColors.amber,
        ),
        const SizedBox(height: 10),
        dayColumn(
          0,
          isRu
              ? 'В день X — до 2 часов на кухне!'
              : 'Day Of — under 2 hours in kitchen!',
          AppColors.emerald,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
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
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
      children: [
        EyebrowPageHeader(
          eyebrow: _modeTab == 0
              ? (isRu
                  ? 'ПЛАНИРОВЩИК НЕДЕЛИ · ${formatWeekRange(store.currentWeekKey)} (${store.currentWeekKey})'
                  : 'WEEKLY PLANNER · ${formatWeekRange(store.currentWeekKey)} (${store.currentWeekKey})')
              : (isRu ? 'ПРАЗДНИЧНЫЙ ТАЙМЛАЙН · 3 ДНЯ' : 'HOLIDAY TIMELINE · 3 DAYS'),
          title: _modeTab == 0 ? s.navPlanner : s.holidayModeTab,
          subtitle: _modeTab == 0
              ? s.plannerModeNote
              : (isRu
                  ? 'Распределите готовку на 3 дня, поручите шаги папе и детям и не стойте в день праздника у плиты.'
                  : 'Split cooking across 3 days, delegate tasks, and enjoy the party.'),
          trailing: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChipPill(
                label: s.weekModeTab,
                active: _modeTab == 0,
                onTap: () => setState(() => _modeTab = 0),
              ),
              FilterChipPill(
                label: s.holidayModeTab,
                active: _modeTab == 1,
                onTap: () => setState(() => _modeTab = 1),
              ),
              if (_modeTab == 0) ...[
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
                      Tooltip(
                        message: store.currentWeekKey,
                        child: Text(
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
                      ),
                      IconButton(
                        onPressed: () => notifier.shiftWeek(1),
                        icon: const Icon(Icons.chevron_right_rounded, size: 18),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0x0EFFFFFF),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: store.extraGuestServings > 0
                          ? AppColors.amber.withValues(alpha: 0.45)
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: Text(
                          store.extraGuestServings > 0
                              ? '${isRu ? 'Семья' : 'Fam'} ${store.familyBaseServings} + ${isRu ? 'гости' : 'guests'} ${store.extraGuestServings}'
                              : '${isRu ? 'Семья' : 'Family'}: ${store.familyBaseServings} + ${isRu ? 'гости' : 'guests'}',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            color: store.extraGuestServings > 0
                                ? AppColors.amber
                                : AppColors.textBody,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: store.extraGuestServings > 0
                            ? () => _changeGlobalGuests(
                                  context,
                                  store,
                                  notifier,
                                  s,
                                  store.extraGuestServings - 1,
                                )
                            : null,
                        icon: const Icon(Icons.remove_rounded, size: 16),
                        visualDensity: VisualDensity.compact,
                      ),
                      IconButton(
                        onPressed: () => _changeGlobalGuests(
                          context,
                          store,
                          notifier,
                          s,
                          store.extraGuestServings + 1,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
                ActionPillButton(
                  label: s.surpriseMe,
                  icon: Icons.casino_outlined,
                  accent: AppColors.violet,
                  onTap: () => _openSurpriseDialog(context, store, notifier, prodMap),
                ),
                ActionPillButton(
                  label: s.autoFillWeek,
                  icon: Icons.auto_awesome_rounded,
                  onTap: () => notifier.autoFillWeekFromVotes(),
                ),
                ActionPillButton(
                  label: s.goToShopping,
                  icon: Icons.shopping_cart_checkout_rounded,
                  filled: true,
                  onTap: widget.onOpenShopping,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_modeTab == 1)
          _buildHolidayPlanner(context, store, notifier, s, recipeMap, prodMap)
        else ...[
          _buildMultiWeekStrip(context, store, notifier, isRu),
          const SizedBox(height: 12),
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
                    Expanded(
                      child: Text(
                        s.familyWishes,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textTitle,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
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
              final defaultDayMeal = MealType.values.firstWhere(
                (mt) => !daySlots.any((sl) => sl.mealType == mt),
                orElse: () => MealType.dinner,
              );
              final sortedDaySlots = [...daySlots]
                ..sort((a, b) => a.mealType.index.compareTo(b.mealType.index));

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: FrostedCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    '${s.weekdayShort(d)} · $dateLbl',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textTitle,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (daySlots.isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      color: AppColors.emerald,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '${dayTotals.kcal.round()} / ${targets.kcal} ${s.kcal}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                color: dayTotals.kcal > targets.kcal * 1.05
                                    ? AppColors.rose
                                    : AppColors.emerald,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Tooltip(
                            message: isRu
                                ? 'Порции / гости только на этот день'
                                : 'Servings / guests for this day only',
                            child: InkWell(
                              key: ValueKey('day_servings_btn_$d'),
                              onTap: () => _openDayServingsDialog(
                                context,
                                store,
                                notifier,
                                s,
                                dayIndex: d,
                                daySlots: daySlots,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0x14FFFFFF),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Text(
                                  '👥 ${daySlots.isNotEmpty ? (daySlots.first.isLeftover ? daySlots.first.servings : (daySlots.first.servings / daySlots.first.cookForDays.clamp(1, 4)).round()) : store.effectiveBaseServings}',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: const TextStyle(
                                    color: AppColors.textBody,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Tooltip(
                            message: isRu ? 'Добавить блюдо на день' : 'Add dish to day',
                            child: InkWell(
                              key: ValueKey('day_add_btn_$d'),
                              onTap: () => _pickRecipeForSlot(
                                context,
                                store,
                                notifier,
                                dayIndex: d,
                                mealType: defaultDayMeal,
                                allowMealSwitch: true,
                                customTitle: isRu
                                    ? 'Добавить на ${s.weekdayShort(d)}, $dateLbl'
                                    : 'Add to ${s.weekdayShort(d)}, $dateLbl',
                              ),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: const Color(0x16FFFFFF),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: const Icon(
                                  Icons.add_rounded,
                                  size: 17,
                                  color: AppColors.cyan,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (_, boxConstraints) {
                          final wideSlots = boxConstraints.maxWidth >= 760;
                          Widget buildBox(MealType mt) => _MealSlotBox(
                                mealLabel: s.mealName(mt),
                                slots: daySlots.where((sl) => sl.mealType == mt).toList(),
                                recipeMap: recipeMap,
                                prodMap: prodMap,
                                isRu: isRu,
                                expandWidth: wideSlots,
                                onAdd: () => _pickRecipeForSlot(
                                  context,
                                  store,
                                  notifier,
                                  dayIndex: d,
                                  mealType: mt,
                                  allowMealSwitch: true,
                                ),
                                onRemove: (slotId) => notifier.removeMealSlot(slotId),
                                onOpenRecipe: (rec, servings) => showRecipeDetailsDialog(
                                  context: context,
                                  recipe: rec,
                                  store: store,
                                  notifier: notifier,
                                  prodMap: prodMap,
                                  initialServings: servings,
                                ),
                              );

                          if (wideSlots) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (var i = 0; i < MealType.values.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 8),
                                  Expanded(child: buildBox(MealType.values[i])),
                                ],
                              ],
                            );
                          }

                          if (sortedDaySlots.isEmpty) {
                            return InkWell(
                              onTap: () => _pickRecipeForSlot(
                                context,
                                store,
                                notifier,
                                dayIndex: d,
                                mealType: defaultDayMeal,
                                allowMealSwitch: true,
                                customTitle: isRu
                                    ? 'Добавить на ${s.weekdayShort(d)}, $dateLbl'
                                    : 'Add to ${s.weekdayShort(d)}, $dateLbl',
                              ),
                              borderRadius: BorderRadius.circular(11),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0x0AFFFFFF),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: AppColors.hairline),
                                ),
                                child: Text(
                                  '+ ${s.assignDish}',
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            );
                          }

                          return Column(
                            children: [
                              for (var idx = 0; idx < sortedDaySlots.length; idx++) ...[
                                if (idx > 0) const SizedBox(height: 6),
                                Builder(builder: (_) {
                                  final sl = sortedDaySlots[idx];
                                  final rec = recipeMap[sl.recipeId];
                                  if (rec == null) return const SizedBox.shrink();
                                  final nut = NutritionCalculator.recipeNutrition(rec, prodMap);
                                  final badgeExtra = sl.isLeftover
                                      ? ' · ${s.leftoverBadge}'
                                      : (sl.cookForDays > 1
                                          ? ' · ${s.cookDaysLabel(sl.cookForDays)}'
                                          : '');
                                  return Material(
                                    color: const Color(0x0EFFFFFF),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: const BorderSide(color: AppColors.hairline),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      key: ValueKey('meal_slot_recipe_card_${sl.id}'),
                                      onTap: () => showRecipeDetailsDialog(
                                        context: context,
                                        recipe: rec,
                                        store: store,
                                        notifier: notifier,
                                        prodMap: prodMap,
                                        initialServings: sl.servings,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                        child: Row(
                                          children: [
                                            RecipePhotoThumb(
                                              imagePath: rec.imagePath,
                                              category: rec.category,
                                              size: 46,
                                              borderRadius: 10,
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    rec.title,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: AppColors.textTitle,
                                                      fontSize: 13.5,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${s.mealName(sl.mealType)} · ${sl.servings} ${s.servingsWord} · ${nut.perServing.kcal.round()} ${s.kcal}$badgeExtra',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: sl.isLeftover
                                                          ? AppColors.emerald
                                                          : (sl.cookForDays > 1
                                                              ? AppColors.amber
                                                              : AppColors.textMeta),
                                                      fontSize: 11.5,
                                                      fontWeight: (sl.isLeftover || sl.cookForDays > 1)
                                                          ? FontWeight.w600
                                                          : FontWeight.w400,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            IconButton(
                                              onPressed: () => notifier.removeMealSlot(sl.id),
                                              icon: const Icon(
                                                Icons.close_rounded,
                                                size: 16,
                                                color: AppColors.textMuted,
                                              ),
                                              visualDensity: VisualDensity.compact,
                                              tooltip: isRu ? 'Убрать' : 'Remove',
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ],
    );
  }

  Widget _buildMultiWeekStrip(
    BuildContext context,
    FamilyStoreState store,
    FamilyStoreNotifier notifier,
    bool isRu,
  ) {
    final todayWeek = isoWeekKey(DateTime.now());
    final todayWindow = upcomingWeekKeys(todayWeek, 4);
    final stripKeys = todayWindow.contains(store.currentWeekKey)
        ? todayWindow
        : upcomingWeekKeys(store.currentWeekKey, 4);

    final activeCurrentCount = store.mealSlots
        .where((s) => !s.deleted && s.weekKey == store.currentWeekKey)
        .length;

    return FrostedCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (var i = 0; i < stripKeys.length; i++)
            Builder(builder: (_) {
              final wk = stripKeys[i];
              final isSelected = wk == store.currentWeekKey;
              final dishCount = store.mealSlots
                  .where((s) => !s.deleted && s.weekKey == wk)
                  .length;
              final relOffset = todayWindow.indexOf(wk);
              final label = switch (relOffset) {
                0 => isRu ? 'Эта нед.' : 'This wk',
                1 => isRu ? '+1 нед.' : '+1 wk',
                2 => isRu ? '+2 нед.' : '+2 wks',
                3 => isRu ? '+3 нед.' : '+3 wks',
                _ => wk,
              };
              return InkWell(
                key: ValueKey('week_pill_$wk'),
                onTap: () => notifier.setWeekKey(wk),
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.cyan.withValues(alpha: 0.16)
                        : const Color(0x0DFFFFFF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.cyan.withValues(alpha: 0.65)
                          : AppColors.hairline,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatWeekRange(wk),
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              color: isSelected
                                  ? AppColors.textTitle
                                  : AppColors.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          Text(
                            label,
                            maxLines: 1,
                            softWrap: false,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: dishCount > 0
                              ? AppColors.emerald.withValues(alpha: 0.15)
                              : const Color(0x10FFFFFF),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          dishCount > 0
                              ? (isRu ? '$dishCount бл.' : '$dishCount')
                              : (isRu ? 'Пусто' : 'Empty'),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            color: dishCount > 0
                                ? AppColors.emerald
                                : AppColors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          if (activeCurrentCount > 0)
            ActionPillButton(
              label: isRu ? '📋 На след. неделю' : '📋 Copy to next week',
              accent: AppColors.cyan,
              onTap: () async {
                final copied = await notifier.copyWeekToNext();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isRu
                          ? 'Скопировано $copied блюд на следующую неделю'
                          : 'Copied $copied dishes to next week',
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _MealSlotBox extends StatelessWidget {
  final String mealLabel;
  final List<MealSlot> slots;
  final Map<String, Recipe> recipeMap;
  final Map<String, ProductItem> prodMap;
  final bool isRu;
  final bool expandWidth;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;
  final void Function(Recipe recipe, int servings) onOpenRecipe;

  const _MealSlotBox({
    required this.mealLabel,
    required this.slots,
    required this.recipeMap,
    required this.prodMap,
    required this.isRu,
    this.expandWidth = false,
    required this.onAdd,
    required this.onRemove,
    required this.onOpenRecipe,
  });

  @override
  Widget build(BuildContext context) {
    final s = S(isRu);
    return Container(
      width: expandWidth ? null : 245,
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
                        child: Tooltip(
                          message: isRu ? 'Открыть рецепт' : 'Open recipe',
                          child: InkWell(
                            key: ValueKey('meal_slot_recipe_card_${sl.id}'),
                            onTap: () => onOpenRecipe(rec, sl.servings),
                            borderRadius: BorderRadius.circular(8),
                            hoverColor: const Color(0x14FFFFFF),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 4,
                              ),
                              child: Row(
                                children: [
                                  RecipePhotoThumb(
                                    imagePath: rec.imagePath,
                                    category: rec.category,
                                    size: 38,
                                    borderRadius: 8,
                                  ),
                                  const SizedBox(width: 8),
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
                                        const SizedBox(height: 2),
                                        Text(
                                          sl.isLeftover
                                              ? '${nut.perServing.kcal.round()} ${s.kcal} · ${s.leftoverBadge} (${sl.servings} ${s.servingsWord})'
                                              : (sl.cookForDays > 1
                                                  ? '${nut.perServing.kcal.round()} ${s.kcal} · ${s.cookDaysLabel(sl.cookForDays)} · ${sl.servings} ${s.servingsWord}'
                                                  : '${nut.perServing.kcal.round()} ${s.kcal} · ${sl.servings} ${s.servingsWord}'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: sl.isLeftover
                                                ? AppColors.emerald
                                                : (sl.cookForDays > 1
                                                    ? AppColors.amber
                                                    : AppColors.textMuted),
                                            fontSize: 11,
                                            fontWeight: (sl.isLeftover || sl.cookForDays > 1)
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => onRemove(sl.id),
                        borderRadius: BorderRadius.circular(6),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: AppColors.textMuted,
                          ),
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
  final MealType? preferredMealType;
  final bool allowMealSwitch;
  final bool isBottomSheet;
  final int defaultServings;
  final int familyCount;
  final int guestCount;
  final void Function(
    Recipe recipe,
    MealType? mealType,
    int perMealServings,
    int cookForDays,
  ) onSelect;

  const _RecipePickerDialog({
    required this.title,
    required this.recipes,
    required this.voteCounts,
    required this.prodMap,
    required this.isRu,
    this.preferredMealType,
    this.allowMealSwitch = false,
    this.isBottomSheet = false,
    this.defaultServings = 4,
    this.familyCount = 3,
    this.guestCount = 0,
    required this.onSelect,
  });

  @override
  State<_RecipePickerDialog> createState() => _RecipePickerDialogState();
}

List<RecipeCategory> _orderedCategories(MealType? mealType) => switch (mealType) {
      MealType.breakfast => const [
          RecipeCategory.breakfast,
          RecipeCategory.baking,
          RecipeCategory.fitLight,
          RecipeCategory.drinks,
          RecipeCategory.soups,
          RecipeCategory.mains,
          RecipeCategory.sides,
          RecipeCategory.salads,
          RecipeCategory.kids,
        ],
      MealType.lunch => const [
          RecipeCategory.soups,
          RecipeCategory.mains,
          RecipeCategory.salads,
          RecipeCategory.sides,
          RecipeCategory.fitLight,
          RecipeCategory.kids,
          RecipeCategory.baking,
          RecipeCategory.breakfast,
          RecipeCategory.drinks,
        ],
      MealType.dinner => const [
          RecipeCategory.mains,
          RecipeCategory.fitLight,
          RecipeCategory.salads,
          RecipeCategory.sides,
          RecipeCategory.soups,
          RecipeCategory.kids,
          RecipeCategory.baking,
          RecipeCategory.breakfast,
          RecipeCategory.drinks,
        ],
      MealType.snack => const [
          RecipeCategory.baking,
          RecipeCategory.salads,
          RecipeCategory.fitLight,
          RecipeCategory.drinks,
          RecipeCategory.kids,
          RecipeCategory.breakfast,
          RecipeCategory.mains,
          RecipeCategory.sides,
          RecipeCategory.soups,
        ],
      null => const [
          RecipeCategory.salads,
          RecipeCategory.mains,
          RecipeCategory.baking,
          RecipeCategory.soups,
          RecipeCategory.sides,
          RecipeCategory.fitLight,
          RecipeCategory.breakfast,
          RecipeCategory.kids,
          RecipeCategory.drinks,
        ],
    };

class _RecipePickerDialogState extends State<_RecipePickerDialog> {
  final _qCtrl = TextEditingController();
  final Set<RecipeCategory> _expanded = {};
  late int _servings;
  int _cookForDays = 1;
  MealType? _selectedMealType;

  @override
  void initState() {
    super.initState();
    _servings = widget.defaultServings.clamp(1, 40);
    _selectedMealType = widget.preferredMealType;
    _expandFirstNonEmptyFor(_selectedMealType);
  }

  void _expandFirstNonEmptyFor(MealType? mealType) {
    _expanded.clear();
    for (final cat in _orderedCategories(mealType)) {
      if (widget.recipes.any((r) => r.category == cat)) {
        _expanded.add(cat);
        break;
      }
    }
  }

  @override
  void dispose() {
    _qCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S(widget.isRu);
    final q = _qCtrl.text.trim().toLowerCase();
    final filtered = widget.recipes.where((r) {
      if (q.isEmpty) return true;
      return r.title.toLowerCase().contains(q) ||
          r.ingredients.any((ing) => ing.customName.toLowerCase().contains(q));
    }).toList();

    final orderedCats = _orderedCategories(_selectedMealType);
    final groups = <({RecipeCategory cat, List<Recipe> items})>[];
    for (final cat in orderedCats) {
      final items = filtered.where((r) => r.category == cat).toList();
      if (items.isNotEmpty) {
        groups.add((cat: cat, items: items));
      }
    }

    final pickerBody = Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        widget.isBottomSheet ? 10 : 16,
        16,
        16 + (widget.isBottomSheet ? MediaQuery.of(context).viewInsets.bottom : 0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.isBottomSheet) ...[
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0x38FFFFFF),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        color: AppColors.textTitle,
                        fontSize: widget.isBottomSheet ? 19 : 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_selectedMealType != null)
                      Text(
                        widget.guestCount > 0
                            ? (widget.isRu
                                ? 'Семья ${widget.familyCount} + гости ${widget.guestCount}'
                                : 'Family ${widget.familyCount} + guests ${widget.guestCount}')
                            : (widget.isRu
                                ? 'По составу семьи (${widget.familyCount} чел.)'
                                : 'Based on family (${widget.familyCount})'),
                        style: const TextStyle(
                          color: AppColors.textMeta,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
              Text('${s.servingsWord}: $_servings',
                  style: const TextStyle(color: AppColors.cyan, fontSize: 13)),
              IconButton(
                onPressed: () =>
                    setState(() => _servings = (_servings - 1).clamp(1, 30)),
                icon: const Icon(Icons.remove_circle_outline, size: 18),
              ),
              IconButton(
                onPressed: () =>
                    setState(() => _servings = (_servings + 1).clamp(1, 30)),
                icon: const Icon(Icons.add_circle_outline, size: 18),
              ),
            ],
          ),
          if (widget.allowMealSwitch && _selectedMealType != null) ...[
            const SizedBox(height: 10),
            Text(
              widget.isRu ? 'Какой приём пищи' : 'Meal type',
              style: const TextStyle(
                color: AppColors.textMeta,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final mt in MealType.values)
                  FilterChipPill(
                    key: ValueKey('picker_meal_${mt.name}'),
                    label: s.mealName(mt),
                    active: _selectedMealType == mt,
                    onTap: () => setState(() {
                      _selectedMealType = mt;
                      _expandFirstNonEmptyFor(mt);
                    }),
                  ),
              ],
            ),
          ],
          if (_selectedMealType != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final d in [1, 2, 3])
                  FilterChipPill(
                    label: s.cookDaysLabel(d),
                    active: _cookForDays == d,
                    onTap: () => setState(() => _cookForDays = d),
                  ),
                if (_cookForDays > 1)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      widget.isRu
                          ? 'Всего в кастрюле: ${_servings * _cookForDays} ${s.servingsWord}'
                          : 'Batch total: ${_servings * _cookForDays} ${s.servingsWord}',
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        color: AppColors.amber,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _qCtrl,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
            decoration: InputDecoration(
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 19,
                color: AppColors.textMuted,
              ),
              hintText: widget.isRu
                  ? 'Поиск среди ${widget.recipes.length} рецептов...'
                  : 'Search ${widget.recipes.length} recipes...',
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: groups.isEmpty
                ? Center(
                    child: Text(
                      widget.isRu ? 'Ничего не найдено' : 'Nothing found',
                      style: const TextStyle(color: AppColors.textMeta, fontSize: 13),
                    ),
                  )
                : ListView(
                    children: [
                      for (final g in groups)
                        Builder(builder: (_) {
                          final isOpen = q.isNotEmpty || _expanded.contains(g.cat);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: const Color(0x0DFFFFFF),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: isOpen
                                      ? AppColors.cyan.withValues(alpha: 0.35)
                                      : AppColors.hairline,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  InkWell(
                                    key: ValueKey('picker_cat_${g.cat.name}'),
                                    onTap: () {
                                      setState(() {
                                        if (_expanded.contains(g.cat)) {
                                          _expanded.remove(g.cat);
                                        } else {
                                          _expanded.add(g.cat);
                                        }
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 11,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              s.recipeCatName(g.cat),
                                              maxLines: 1,
                                              softWrap: false,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: isOpen
                                                    ? AppColors.cyan
                                                    : AppColors.textTitle,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0x16FFFFFF),
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              '${g.items.length}',
                                              maxLines: 1,
                                              softWrap: false,
                                              style: const TextStyle(
                                                color: AppColors.textMeta,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Icon(
                                            isOpen
                                                ? Icons.keyboard_arrow_up_rounded
                                                : Icons.keyboard_arrow_down_rounded,
                                            color: isOpen
                                                ? AppColors.cyan
                                                : AppColors.textMeta,
                                            size: 20,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (isOpen) ...[
                                    const Divider(height: 1),
                                    for (var idx = 0; idx < g.items.length; idx++) ...[
                                      if (idx > 0) const Divider(height: 1),
                                      Builder(builder: (_) {
                                        final r = g.items[idx];
                                        final votes = widget.voteCounts[r.id] ?? 0;
                                        final nut = NutritionCalculator.recipeNutrition(
                                          r,
                                          widget.prodMap,
                                        );
                                        return InkWell(
                                          onTap: () => widget.onSelect(
                                            r,
                                            _selectedMealType,
                                            _servings,
                                            _cookForDays,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 9,
                                            ),
                                            child: Row(
                                              children: [
                                                RecipePhotoThumb(
                                                  imagePath: r.imagePath,
                                                  category: r.category,
                                                  size: 46,
                                                  borderRadius: 10,
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child: Text(
                                                              r.title,
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                              style: const TextStyle(
                                                                color: AppColors.textPrimary,
                                                                fontSize: 13.5,
                                                                fontWeight: FontWeight.w600,
                                                              ),
                                                            ),
                                                          ),
                                                          if (r.isFavorite) ...[
                                                            const SizedBox(width: 4),
                                                            const Text(
                                                              '❤️',
                                                              style: TextStyle(fontSize: 12),
                                                            ),
                                                          ],
                                                          if (votes > 0) ...[
                                                            const SizedBox(width: 6),
                                                            Text(
                                                              '👍 $votes',
                                                              style: const TextStyle(
                                                                color: AppColors.emerald,
                                                                fontSize: 12,
                                                                fontWeight: FontWeight.w700,
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                      const SizedBox(height: 3),
                                                      Text(
                                                        '${r.totalMinutes} ${s.minShort} · ${r.servings} ${s.servingsWord} · ${nut.perServing.kcal.round()} ${s.kcal}',
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: const TextStyle(
                                                          color: AppColors.textMeta,
                                                          fontSize: 12,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Container(
                                                  width: 32,
                                                  height: 32,
                                                  decoration: BoxDecoration(
                                                    color: const Color(0x16FFFFFF),
                                                    borderRadius: BorderRadius.circular(9),
                                                    border: Border.all(color: AppColors.border),
                                                  ),
                                                  child: const Icon(
                                                    Icons.add_rounded,
                                                    size: 18,
                                                    color: AppColors.cyan,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      }),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
          ),
        ],
      ),
    );

    if (widget.isBottomSheet) {
      return Container(
        height: (MediaQuery.of(context).size.height * 0.86).clamp(420.0, 760.0),
        decoration: BoxDecoration(
          color: AppColors.cardElevated,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          border: Border.all(color: AppColors.border),
        ),
        child: SafeArea(
          top: false,
          child: pickerBody,
        ),
      );
    }

    return Dialog(
      backgroundColor: AppColors.cardElevated,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: pickerBody,
      ),
    );
  }
}

class _SurpriseMenuDialog extends StatefulWidget {
  final FamilyStoreState store;
  final Map<String, ProductItem> prodMap;
  final Future<void> Function(
    Map<String, SurpriseMenuProposal> proposalsByWeek,
    bool replaceExisting,
  ) onApply;

  const _SurpriseMenuDialog({
    required this.store,
    required this.prodMap,
    required this.onApply,
  });

  @override
  State<_SurpriseMenuDialog> createState() => _SurpriseMenuDialogState();
}

class _SurpriseMenuDialogState extends State<_SurpriseMenuDialog> {
  late Map<String, SurpriseMenuProposal> _proposals;
  late List<String> _weekKeys;
  int _weeksCount = 1;
  int _previewWeekIndex = 0;
  bool _replaceExisting = true;

  @override
  void initState() {
    super.initState();
    _spin();
  }

  void _spin() {
    setState(() {
      _weekKeys = upcomingWeekKeys(widget.store.currentWeekKey, _weeksCount);
      _proposals = SurpriseMenuGenerator.generateMultiWeek(
        recipes: widget.store.recipes,
        votes: widget.store.votes,
        weekKeys: _weekKeys,
        baseServings: widget.store.effectiveBaseServings,
        prodMap: widget.prodMap,
      );
      if (_previewWeekIndex >= _weekKeys.length) {
        _previewWeekIndex = 0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isRu = widget.store.lang == 'ru';
    final s = S(isRu);
    final activeWk = _weekKeys[_previewWeekIndex];
    final proposal = _proposals[activeWk] ??
        const SurpriseMenuProposal(
          items: [],
          taglineRu: '',
          taglineEn: '',
          avgKcalPerDay: 0,
        );
    final byDay = <int, List<SurpriseSlotItem>>{};
    for (final item in proposal.items) {
      byDay.putIfAbsent(item.dayIndex, () => []).add(item);
    }

    return Dialog(
      backgroundColor: AppColors.cardElevated,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.violet.withValues(alpha: 0.45)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 740),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
              child: Row(
                children: [
                  const Text('🎲 ', style: TextStyle(fontSize: 20)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isRu ? 'Вариант меню для семьи' : 'Family Menu Surprise',
                          style: const TextStyle(
                            color: AppColors.textTitle,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          isRu ? proposal.taglineRu : proposal.taglineEn,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMeta,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: AppColors.textMeta),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final w in [1, 2, 3, 4])
                        FilterChipPill(
                          key: ValueKey('surprise_weeks_$w'),
                          label: isRu
                              ? (w == 1 ? '1 неделя' : '$w нед.')
                              : (w == 1 ? '1 week' : '$w wks'),
                          active: _weeksCount == w,
                          onTap: () {
                            if (_weeksCount == w) return;
                            _weeksCount = w;
                            _spin();
                          },
                        ),
                      const SizedBox(width: 4),
                      FilterChipPill(
                        label: isRu ? 'Заменить целиком' : 'Replace weeks',
                        active: _replaceExisting,
                        onTap: () => setState(() => _replaceExisting = true),
                      ),
                      FilterChipPill(
                        label: isRu ? 'Только пустые слоты' : 'Fill empty only',
                        active: !_replaceExisting,
                        onTap: () => setState(() => _replaceExisting = false),
                      ),
                      if (proposal.avgKcalPerDay > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.cyan.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                                color: AppColors.cyan.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            '~${proposal.avgKcalPerDay} ${s.kcal}/${isRu ? 'день на 1 порц.' : 'day/serv.'}',
                            maxLines: 1,
                            softWrap: false,
                            style: const TextStyle(
                              color: AppColors.cyan,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (_weeksCount > 1) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < _weekKeys.length; i++)
                          FilterChipPill(
                            label: '${i + 1}: ${formatWeekRange(_weekKeys[i])}',
                            active: _previewWeekIndex == i,
                            onTap: () => setState(() => _previewWeekIndex = i),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: proposal.items.isEmpty
                  ? Center(
                      child: Text(
                        isRu ? proposal.taglineRu : proposal.taglineEn,
                        style: const TextStyle(color: AppColors.textMeta),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                      itemCount: 7,
                      itemBuilder: (_, day) {
                        final dayItems = byDay[day] ?? const [];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: FrostedCard(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.weekdayShort(day),
                                  style: const TextStyle(
                                    color: AppColors.cyan,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                for (final it in dayItems)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 68,
                                          child: Text(
                                            s.mealName(it.mealType),
                                            style: const TextStyle(
                                              color: AppColors.textMeta,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            it.recipe.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: AppColors.textPrimary,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        if (it.isLeftover)
                                          Text(
                                            ' ${s.leftoverBadge}',
                                            style: const TextStyle(
                                              color: AppColors.emerald,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          )
                                        else if (it.cookForDays > 1)
                                          Text(
                                            ' · ${s.cookDaysLabel(it.cookForDays)}',
                                            style: const TextStyle(
                                              color: AppColors.amber,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        if (it.voteCount > 0)
                                          Text(
                                            ' 👍${it.voteCount}',
                                            style: const TextStyle(
                                              color: AppColors.emerald,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                children: [
                  ActionPillButton(
                    label: s.cancel,
                    accent: AppColors.textMeta,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  ActionPillButton(
                    label: isRu ? '🎲 Другой вариант' : '🎲 Shuffle again',
                    accent: AppColors.violet,
                    onTap: _spin,
                  ),
                  const SizedBox(width: 8),
                  ActionPillButton(
                    label: _weeksCount == 1
                        ? (isRu ? 'Применить меню' : 'Apply Menu')
                        : (isRu
                            ? 'Применить на $_weeksCount нед.'
                            : 'Apply $_weeksCount wks'),
                    icon: Icons.check_rounded,
                    accent: AppColors.emerald,
                    filled: true,
                    onTap: proposal.items.isEmpty
                        ? () {}
                        : () {
                            widget.onApply(_proposals, _replaceExisting);
                            Navigator.of(context).pop();
                          },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
