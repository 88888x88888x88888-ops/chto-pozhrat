import 'dart:math';

import '../models/models.dart';
import 'nutrition_calculator.dart';

class SurpriseSlotItem {
  final int dayIndex;
  final MealType mealType;
  final Recipe recipe;
  final int servings;
  final int cookForDays;
  final bool isLeftover;
  final int voteCount;

  const SurpriseSlotItem({
    required this.dayIndex,
    required this.mealType,
    required this.recipe,
    required this.servings,
    this.cookForDays = 1,
    this.isLeftover = false,
    this.voteCount = 0,
  });
}

class SurpriseMenuProposal {
  final List<SurpriseSlotItem> items;
  final String taglineRu;
  final String taglineEn;
  final int avgKcalPerDay;

  const SurpriseMenuProposal({
    required this.items,
    required this.taglineRu,
    required this.taglineEn,
    required this.avgKcalPerDay,
  });
}

/// Generates a varied, practical 7-day family menu proposal ("Удиви меня")
/// balancing family votes, favorites, 2-day soups, and diverse proteins.
class SurpriseMenuGenerator {
  static const _taglinesRu = [
    'Сбалансированная неделя: любимые хиты семьи, супы на 2 дня и свежие идеи',
    'Вкусная неделя без рутины: разнообразные ужины и минимум времени у плиты',
    'Сюрприз для семьи: чередуем птицу, рыбу, мясо и уютную домашнюю выпечку',
  ];

  static const _taglinesEn = [
    'Balanced week: family favorites, 2-day soups & fresh dinner picks',
    'Tasty week without routine: varied dinners & smart leftovers',
    'Family surprise: rotating poultry, fish, meat & cozy baking',
  ];

  static SurpriseMenuProposal generate({
    required List<Recipe> recipes,
    required List<WeeklyVote> votes,
    required String weekKey,
    required int baseServings,
    Map<String, ProductItem> prodMap = const {},
    Set<String> avoidRecentRecipeIds = const {},
    Random? random,
  }) {
    final rng = random ?? Random();
    final active = recipes.where((r) => !r.deleted).toList();
    if (active.isEmpty) {
      return const SurpriseMenuProposal(
        items: [],
        taglineRu: 'Добавьте рецепты в книгу, чтобы подобрать меню.',
        taglineEn: 'Add recipes to your book to generate a menu.',
        avgKcalPerDay: 0,
      );
    }

    final voteCounts = <String, int>{};
    for (final v in votes) {
      if (!v.deleted && v.weekKey == weekKey) {
        voteCounts[v.recipeId] = (voteCounts[v.recipeId] ?? 0) + 1;
      }
    }

    List<Recipe> weightedShuffle(List<Recipe> pool) {
      final scored = [
        for (final r in pool)
          (
            recipe: r,
            score: (voteCounts[r.id] ?? 0) * 1.4 +
                (r.isFavorite ? 0.9 : 0.0) -
                (avoidRecentRecipeIds.contains(r.id) ? 2.2 : 0.0) +
                rng.nextDouble() * 3.0,
          ),
      ]..sort((a, b) => b.score.compareTo(a.score));
      return [for (final s in scored) s.recipe];
    }

    final breakfasts = weightedShuffle([
      for (final r in active)
        if (r.category == RecipeCategory.breakfast) r,
    ]);
    final breakfastFallback = breakfasts.isNotEmpty
        ? breakfasts
        : weightedShuffle([
            for (final r in active)
              if (r.category == RecipeCategory.baking ||
                  r.category == RecipeCategory.fitLight)
                r,
          ]);
    final breakfastPool =
        breakfastFallback.isNotEmpty ? breakfastFallback : weightedShuffle(active);

    final soups = weightedShuffle([
      for (final r in active)
        if (r.category == RecipeCategory.soups) r,
    ]);

    final mainsPool = weightedShuffle([
      for (final r in active)
        if (r.category == RecipeCategory.mains ||
            r.category == RecipeCategory.fitLight ||
            r.category == RecipeCategory.kids)
          r,
    ]);
    final dinnerPool = weightedShuffle([
      for (final r in active)
        if (r.category == RecipeCategory.mains ||
            r.category == RecipeCategory.fitLight ||
            r.category == RecipeCategory.salads ||
            r.category == RecipeCategory.baking)
          r,
    ]);

    final lunchPool = mainsPool.isNotEmpty ? mainsPool : weightedShuffle(active);
    final eveningPool = dinnerPool.isNotEmpty ? dinnerPool : weightedShuffle(active);

    final items = <SurpriseSlotItem>[];
    final perMeal = baseServings.clamp(1, 60);

    // 1. 7 Breakfasts
    for (var day = 0; day < 7; day++) {
      final r = breakfastPool[day % breakfastPool.length];
      items.add(
        SurpriseSlotItem(
          dayIndex: day,
          mealType: MealType.breakfast,
          recipe: r,
          servings: perMeal,
          voteCount: voteCounts[r.id] ?? 0,
        ),
      );
    }

    // 2. 7 Lunches: cook 2-day soups on Mon-Tue & Thu-Fri when soups exist
    final lunchHandled = <int>{};
    var soupIdx = 0;
    for (final startDay in [0, 3]) {
      if (soups.isEmpty || startDay + 1 >= 7) continue;
      final soup = soups[soupIdx % soups.length];
      soupIdx++;
      items.add(
        SurpriseSlotItem(
          dayIndex: startDay,
          mealType: MealType.lunch,
          recipe: soup,
          servings: (perMeal * 2).clamp(1, 60),
          cookForDays: 2,
          isLeftover: false,
          voteCount: voteCounts[soup.id] ?? 0,
        ),
      );
      items.add(
        SurpriseSlotItem(
          dayIndex: startDay + 1,
          mealType: MealType.lunch,
          recipe: soup,
          servings: perMeal,
          cookForDays: 1,
          isLeftover: true,
          voteCount: voteCounts[soup.id] ?? 0,
        ),
      );
      lunchHandled.add(startDay);
      lunchHandled.add(startDay + 1);
    }

    final usedLunchIds = <String>{};
    var lCursor = 0;
    for (var day = 0; day < 7; day++) {
      if (lunchHandled.contains(day)) continue;
      final picked = _pickNonRepeating(lunchPool, usedLunchIds, lCursor);
      lCursor++;
      usedLunchIds.add(picked.id);
      items.add(
        SurpriseSlotItem(
          dayIndex: day,
          mealType: MealType.lunch,
          recipe: picked,
          servings: perMeal,
          voteCount: voteCounts[picked.id] ?? 0,
        ),
      );
    }

    // 3. 7 Dinners: avoid back-to-back same protein & repeating same lunch on that day
    final usedDinnerIds = <String>{};
    MainProtein? prevProtein;
    for (var day = 0; day < 7; day++) {
      final lunchIdToday = items
          .where((it) => it.dayIndex == day && it.mealType == MealType.lunch)
          .map((it) => it.recipe.id)
          .firstOrNull;
      final picked = _pickDinner(
        eveningPool,
        usedDinnerIds: usedDinnerIds,
        avoidId: lunchIdToday,
        avoidProtein: prevProtein,
        fallbackIndex: day,
      );
      usedDinnerIds.add(picked.id);
      prevProtein = picked.mainProtein;
      items.add(
        SurpriseSlotItem(
          dayIndex: day,
          mealType: MealType.dinner,
          recipe: picked,
          servings: perMeal,
          voteCount: voteCounts[picked.id] ?? 0,
        ),
      );
    }

    items.sort((a, b) {
      final d = a.dayIndex.compareTo(b.dayIndex);
      if (d != 0) return d;
      return a.mealType.index.compareTo(b.mealType.index);
    });

    double totalWeekKcal = 0;
    if (prodMap.isNotEmpty) {
      for (final item in items) {
        final nut = NutritionCalculator.recipeNutrition(item.recipe, prodMap);
        totalWeekKcal += nut.perServing.kcal;
      }
    }
    final avgDaily = prodMap.isNotEmpty ? (totalWeekKcal / 7.0).round() : 0;
    final tagIdx = rng.nextInt(_taglinesRu.length);

    return SurpriseMenuProposal(
      items: items,
      taglineRu: _taglinesRu[tagIdx],
      taglineEn: _taglinesEn[tagIdx],
      avgKcalPerDay: avgDaily,
    );
  }

  /// Generates coordinated menus across multiple consecutive [weekKeys],
  /// down-ranking dishes just selected in the preceding week for variety.
  static Map<String, SurpriseMenuProposal> generateMultiWeek({
    required List<Recipe> recipes,
    required List<WeeklyVote> votes,
    required List<String> weekKeys,
    required int baseServings,
    Map<String, ProductItem> prodMap = const {},
    Random? random,
  }) {
    final rng = random ?? Random();
    final out = <String, SurpriseMenuProposal>{};
    var prevIds = <String>{};

    for (final wk in weekKeys) {
      final proposal = generate(
        recipes: recipes,
        votes: votes,
        weekKey: wk,
        baseServings: baseServings,
        prodMap: prodMap,
        avoidRecentRecipeIds: prevIds,
        random: rng,
      );
      out[wk] = proposal;
      prevIds = {
        for (final item in proposal.items)
          if (item.mealType != MealType.breakfast) item.recipe.id,
      };
    }
    return out;
  }

  static Recipe _pickNonRepeating(
    List<Recipe> pool,
    Set<String> usedIds,
    int fallbackIndex,
  ) {
    for (final r in pool) {
      if (!usedIds.contains(r.id)) return r;
    }
    return pool[fallbackIndex % pool.length];
  }

  static Recipe _pickDinner(
    List<Recipe> pool, {
    required Set<String> usedDinnerIds,
    String? avoidId,
    MainProtein? avoidProtein,
    required int fallbackIndex,
  }) {
    for (final r in pool) {
      if (!usedDinnerIds.contains(r.id) &&
          r.id != avoidId &&
          r.mainProtein != avoidProtein) {
        return r;
      }
    }
    for (final r in pool) {
      if (!usedDinnerIds.contains(r.id) && r.id != avoidId) {
        return r;
      }
    }
    for (final r in pool) {
      if (r.id != avoidId) return r;
    }
    return pool[fallbackIndex % pool.length];
  }
}
