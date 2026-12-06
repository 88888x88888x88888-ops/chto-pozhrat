import '../models/models.dart';

class MacroBreakdown {
  final double grams;
  final double kcal;
  final double protein;
  final double fat;
  final double carbs;

  const MacroBreakdown({
    this.grams = 0,
    this.kcal = 0,
    this.protein = 0,
    this.fat = 0,
    this.carbs = 0,
  });

  MacroBreakdown operator +(MacroBreakdown other) => MacroBreakdown(
        grams: grams + other.grams,
        kcal: kcal + other.kcal,
        protein: protein + other.protein,
        fat: fat + other.fat,
        carbs: carbs + other.carbs,
      );

  MacroBreakdown scaled(double factor) => MacroBreakdown(
        grams: grams * factor,
        kcal: kcal * factor,
        protein: protein * factor,
        fat: fat * factor,
        carbs: carbs * factor,
      );
}

class RecipeNutritionSummary {
  final MacroBreakdown total;
  final MacroBreakdown perServing;
  final MacroBreakdown per100g;

  const RecipeNutritionSummary({
    required this.total,
    required this.perServing,
    required this.per100g,
  });
}

class DailyMacroTargets {
  final int kcal;
  final int proteinG;
  final int fatG;
  final int carbsG;
  final int bmr;
  final int tdee;

  const DailyMacroTargets({
    required this.kcal,
    required this.proteinG,
    required this.fatG,
    required this.carbsG,
    required this.bmr,
    required this.tdee,
  });
}

class NutritionCalculator {
  static double ingredientToGrams(
    RecipeIngredient ing,
    Map<String, ProductItem> productById,
  ) {
    final prod = ing.productId != null ? productById[ing.productId!] : null;
    final amount = ing.amount < 0 ? 0.0 : ing.amount;
    switch (ing.unit) {
      case MeasureUnit.g:
      case MeasureUnit.ml:
        return amount;
      case MeasureUnit.pcs:
        return amount * (prod?.gramsPerPiece ?? 100.0);
      case MeasureUnit.tbsp:
        return amount * (prod?.gramsPerTbsp ?? 15.0);
      case MeasureUnit.tsp:
        return amount * ((prod?.gramsPerTbsp ?? 15.0) / 3.0);
      case MeasureUnit.cup:
        return amount * (prod?.gramsPerCup ?? 200.0);
      case MeasureUnit.pinch:
        return amount * 1.5;
    }
  }

  static MacroBreakdown ingredientMacros(
    RecipeIngredient ing,
    Map<String, ProductItem> productById,
  ) {
    final g = ingredientToGrams(ing, productById);
    final prod = ing.productId != null ? productById[ing.productId!] : null;
    if (prod == null || g <= 0) {
      return MacroBreakdown(grams: g);
    }
    final ratio = g / 100.0;
    return MacroBreakdown(
      grams: g,
      kcal: prod.kcalPer100 * ratio,
      protein: prod.proteinPer100 * ratio,
      fat: prod.fatPer100 * ratio,
      carbs: prod.carbsPer100 * ratio,
    );
  }

  static RecipeNutritionSummary recipeNutrition(
    Recipe recipe,
    Map<String, ProductItem> productById,
  ) {
    var total = const MacroBreakdown();
    for (final ing in recipe.ingredients) {
      total = total + ingredientMacros(ing, productById);
    }
    final servings = recipe.servings <= 0 ? 1 : recipe.servings;
    final perServing = total.scaled(1.0 / servings);
    final per100g =
        total.grams > 0 ? total.scaled(100.0 / total.grams) : const MacroBreakdown();
    return RecipeNutritionSummary(
      total: total,
      perServing: perServing,
      per100g: per100g,
    );
  }

  /// Mifflin-St Jeor equation + goal adjustment (deficit ~ -18% / gain +12%).
  static DailyMacroTargets computeDailyTargets(FamilyMember member) {
    final s = member.isFemale ? -161.0 : 5.0;
    final rawBmr = (10.0 * member.weightKg) +
        (6.25 * member.heightCm) -
        (5.0 * member.age) +
        s;
    final bmr = rawBmr.round().clamp(1000, 3500);

    final actMul = switch (member.activity) {
      ActivityLevel.sedentary => 1.2,
      ActivityLevel.light => 1.375,
      ActivityLevel.moderate => 1.55,
      ActivityLevel.active => 1.725,
    };
    final tdee = (rawBmr * actMul).round();

    int targetKcal;
    if (member.customDailyKcal != null && member.customDailyKcal! >= 1000) {
      targetKcal = member.customDailyKcal!;
    } else {
      targetKcal = switch (member.goal) {
        NutritionGoal.deficit => (tdee * 0.82).round().clamp(1200, 3500),
        NutritionGoal.maintain => tdee.clamp(1200, 4200),
        NutritionGoal.gain => (tdee * 1.12).round().clamp(1400, 4800),
      };
    }

    // Protein: ~1.6g/kg on deficit, 1.4g/kg on maintain/gain; Fat: ~0.85g/kg; Carbs: remainder.
    final proteinMul = member.goal == NutritionGoal.deficit ? 1.6 : 1.4;
    final proteinG =
        (member.weightKg * proteinMul).round().clamp(45, 240);
    final fatG = (member.weightKg * 0.85).round().clamp(30, 140);
    final remainingKcal = (targetKcal - (proteinG * 4) - (fatG * 9)).clamp(160, 2600);
    final carbsG = (remainingKcal / 4.0).round();

    return DailyMacroTargets(
      kcal: targetKcal,
      proteinG: proteinG,
      fatG: fatG,
      carbsG: carbsG,
      bmr: bmr,
      tdee: tdee,
    );
  }

  /// Calculates recommended portion weight (in grams) of a dish for a given meal calorie budget.
  static int recommendedPortionGrams(
    Recipe recipe,
    Map<String, ProductItem> productById,
    double targetMealKcal,
  ) {
    final summary = recipeNutrition(recipe, productById);
    if (summary.per100g.kcal <= 5) {
      final servings = recipe.servings <= 0 ? 1 : recipe.servings;
      return (summary.total.grams / servings).round().clamp(50, 700);
    }
    return ((targetMealKcal / summary.per100g.kcal) * 100.0)
        .round()
        .clamp(60, 700);
  }

  static MacroBreakdown dayPlanTotals(
    Iterable<MealSlot> slotsForDay,
    Map<String, Recipe> recipeById,
    Map<String, ProductItem> productById,
  ) {
    var sum = const MacroBreakdown();
    for (final slot in slotsForDay) {
      if (slot.deleted) continue;
      final rec = recipeById[slot.recipeId];
      if (rec == null || rec.deleted) continue;
      final nut = recipeNutrition(rec, productById);
      sum = sum + nut.perServing;
    }
    return sum;
  }
}
