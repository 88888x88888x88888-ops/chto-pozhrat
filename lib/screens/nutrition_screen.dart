import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/nutrition_calculator.dart';
import '../services/store_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/kbju_rings.dart';

class NutritionScreen extends ConsumerStatefulWidget {
  const NutritionScreen({super.key});

  @override
  ConsumerState<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends ConsumerState<NutritionScreen> {
  int _selectedDay = DateTime.now().weekday - 1;

  void _editGoalDialog(
    BuildContext context,
    FamilyMember member,
    FamilyStoreNotifier notifier,
    bool isRu,
  ) {
    final s = S(isRu);
    var isFemale = member.isFemale;
    var ageCtrl = TextEditingController(text: member.age.toString());
    var heightCtrl = TextEditingController(text: member.heightCm.round().toString());
    var weightCtrl = TextEditingController(text: member.weightKg.toStringAsFixed(1));
    var targetCtrl =
        TextEditingController(text: member.targetWeightKg.toStringAsFixed(1));
    var activity = member.activity;
    var goal = member.goal;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppColors.cardElevated,
          title: Text('${member.emoji} ${member.name} — ${s.editProfileGoal}',
              style: const TextStyle(color: AppColors.textTitle, fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    FilterChipPill(
                      label: isRu ? 'Женский' : 'Female',
                      active: isFemale,
                      onTap: () => setLocal(() => isFemale = true),
                    ),
                    const SizedBox(width: 8),
                    FilterChipPill(
                      label: isRu ? 'Мужской' : 'Male',
                      active: !isFemale,
                      onTap: () => setLocal(() => isFemale = false),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: ageCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: isRu ? 'Возраст' : 'Age'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: heightCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: isRu ? 'Рост (см)' : 'Height (cm)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: weightCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: isRu ? 'Вес (кг)' : 'Weight (kg)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: targetCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: isRu ? 'Цель (кг)' : 'Target (kg)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<ActivityLevel>(
                  initialValue: activity,
                  dropdownColor: AppColors.cardElevated,
                  items: [
                    for (final a in ActivityLevel.values)
                      DropdownMenuItem(value: a, child: Text(s.activityName(a))),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => activity = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<NutritionGoal>(
                  initialValue: goal,
                  dropdownColor: AppColors.cardElevated,
                  items: [
                    for (final g in NutritionGoal.values)
                      DropdownMenuItem(value: g, child: Text(s.goalName(g))),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => goal = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(s.cancel)),
            FilledButton(
              onPressed: () {
                notifier.saveMember(
                  member.copyWith(
                    isFemale: isFemale,
                    age: int.tryParse(ageCtrl.text) ?? member.age,
                    heightCm: double.tryParse(heightCtrl.text) ?? member.heightCm,
                    weightKg: double.tryParse(weightCtrl.text.replaceAll(',', '.')) ??
                        member.weightKg,
                    targetWeightKg:
                        double.tryParse(targetCtrl.text.replaceAll(',', '.')) ??
                            member.targetWeightKg,
                    activity: activity,
                    goal: goal,
                    clearCustomDailyKcal: true,
                  ),
                );
                Navigator.of(ctx).pop();
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }

  void _logWeightDialog(
    BuildContext context,
    FamilyMember member,
    FamilyStoreNotifier notifier,
    bool isRu,
  ) {
    final s = S(isRu);
    final ctrl = TextEditingController(text: member.weightKg.toStringAsFixed(1));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardElevated,
        title: Text('${member.emoji} ${s.logWeight}',
            style: const TextStyle(color: AppColors.textTitle)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: isRu ? 'Вес (кг)' : 'Weight (kg)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(s.cancel)),
          FilledButton(
            onPressed: () {
              final w = double.tryParse(ctrl.text.replaceAll(',', '.'));
              if (w != null && w > 15 && w < 300) {
                notifier.addWeightEntry(memberId: member.id, weightKg: w);
                Navigator.of(ctx).pop();
              }
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(familyStoreProvider);
    final notifier = ref.read(familyStoreProvider.notifier);
    final isRu = store.lang == 'ru';
    final s = S(isRu);

    final activeMember = store.members.firstWhere(
      (m) => m.id == store.activeMemberId,
      orElse: () => store.members.first,
    );
    final targets = NutritionCalculator.computeDailyTargets(activeMember);

    final recipeMap = {
      for (final r in store.recipes)
        if (!r.deleted) r.id: r,
    };
    final prodMap = {
      for (final p in store.products)
        if (!p.deleted) p.id: p,
    };

    final daySlots = store.mealSlots
        .where((sl) =>
            !sl.deleted &&
            sl.weekKey == store.currentWeekKey &&
            sl.dayIndex == _selectedDay)
        .toList();
    final dayMacros = NutritionCalculator.dayPlanTotals(daySlots, recipeMap, prodMap);

    final memberWeights = store.weightLog
        .where((w) => !w.deleted && w.memberId == activeMember.id)
        .toList()
      ..sort((a, b) => a.dateIso.compareTo(b.dateIso));
    final chartPts = [
      if (memberWeights.isEmpty)
        (dateIso: DateTime.now().toIso8601String().substring(0, 10), weightKg: activeMember.weightKg),
      for (final w in memberWeights) (dateIso: w.dateIso, weightKg: w.weightKg),
    ];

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
                  s.navKbju,
                  style: const TextStyle(
                    color: AppColors.textTitle,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${s.dailyTarget}: ${targets.kcal} ${s.kcal} · BMR ${targets.bmr} · ${s.goalName(activeMember.goal)}',
                  style: const TextStyle(color: AppColors.textMeta, fontSize: 12.5),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionPillButton(
                  label: s.editProfileGoal,
                  icon: Icons.tune_rounded,
                  accent: AppColors.cyan,
                  onTap: () => _editGoalDialog(context, activeMember, notifier, isRu),
                ),
                ActionPillButton(
                  label: s.logWeight,
                  icon: Icons.monitor_weight_outlined,
                  accent: AppColors.emerald,
                  filled: true,
                  onTap: () => _logWeightDialog(context, activeMember, notifier, isRu),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Member switcher + day selector
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in store.members.where((x) => !x.deleted))
              FilterChipPill(
                label: '${m.emoji} ${m.name}',
                active: m.id == activeMember.id,
                onTap: () => notifier.setActiveMember(m.id),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var d = 0; d < 7; d++)
              FilterChipPill(
                label: s.weekdayShort(d),
                active: _selectedDay == d,
                onTap: () => setState(() => _selectedDay = d),
              ),
          ],
        ),
        const SizedBox(height: 14),
        // 4 Macro rings grid
        LayoutBuilder(
          builder: (_, constraints) {
            final cols = constraints.maxWidth >= 780 ? 4 : 2;
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: cols,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: constraints.maxWidth >= 780 ? 2.4 : 2.1,
              children: [
                MacroRingTile(
                  label: isRu ? 'Калории' : 'Calories',
                  current: dayMacros.kcal,
                  target: targets.kcal.toDouble(),
                  unit: s.kcal,
                  color: AppColors.cyan,
                ),
                MacroRingTile(
                  label: isRu ? 'Белки' : 'Protein',
                  current: dayMacros.protein,
                  target: targets.proteinG.toDouble(),
                  unit: s.unitShort(MeasureUnit.g),
                  color: AppColors.emerald,
                ),
                MacroRingTile(
                  label: isRu ? 'Жиры' : 'Fat',
                  current: dayMacros.fat,
                  target: targets.fatG.toDouble(),
                  unit: s.unitShort(MeasureUnit.g),
                  color: AppColors.amber,
                ),
                MacroRingTile(
                  label: isRu ? 'Углеводы' : 'Carbs',
                  current: dayMacros.carbs,
                  target: targets.carbsG.toDouble(),
                  unit: s.unitShort(MeasureUnit.g),
                  color: AppColors.violet,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        // Portion advisor for the selected day's planned recipes
        FrostedCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${s.portionAdvisor} (${s.weekdayShort(_selectedDay)})',
                style: const TextStyle(
                  color: AppColors.textTitle,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (daySlots.isEmpty)
                Text(
                  isRu
                      ? 'Добавьте блюда на этот день во вкладке «Меню недели», чтобы рассчитать точный размер порции.'
                      : 'Assign meals to this day in Week Menu to calculate exact portion weights.',
                  style: const TextStyle(color: AppColors.textMeta, fontSize: 13),
                )
              else
                for (final sl in daySlots)
                  Builder(builder: (_) {
                    final rec = recipeMap[sl.recipeId];
                    if (rec == null) return const SizedBox.shrink();
                    final mealShare = switch (sl.mealType) {
                      MealType.breakfast => 0.25,
                      MealType.lunch => 0.38,
                      MealType.dinner => 0.27,
                      MealType.snack => 0.10,
                    };
                    final mealKcal = targets.kcal * mealShare;
                    final grams = NutritionCalculator.recommendedPortionGrams(
                      rec,
                      prodMap,
                      mealKcal,
                    );
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Text(
                            '${s.mealName(sl.mealType)}:',
                            style: const TextStyle(
                              color: AppColors.cyan,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              rec.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.textPrimary),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.emerald.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$grams ${s.unitShort(MeasureUnit.g)} (~${mealKcal.round()} ${s.kcal})',
                              style: const TextStyle(
                                color: AppColors.emerald,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Weight trend card
        FrostedCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    s.weightTrend,
                    style: const TextStyle(
                      color: AppColors.textTitle,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${activeMember.weightKg.toStringAsFixed(1)} → ${activeMember.targetWeightKg.toStringAsFixed(1)} кг',
                    style: const TextStyle(
                      color: AppColors.emerald,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              WeightTrendChart(
                points: chartPts,
                targetKg: activeMember.targetWeightKg,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
