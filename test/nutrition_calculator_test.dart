import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chto_pozhrat/data/seed_products.dart';
import 'package:chto_pozhrat/data/seed_recipes.dart';
import 'package:chto_pozhrat/models/models.dart';
import 'package:chto_pozhrat/services/nutrition_calculator.dart';

void main() {
  final prodMap = {for (final p in kSeedProducts) p.id: p};

  test('seed products catalog has 135+ items', () {
    expect(kSeedProducts.length, greaterThanOrEqualTo(135));
  });

  test('computes recipe KBJU totals and per-serving accurately', () {
    final recipe = Recipe(
      id: 't_rec',
      title: 'Курица с рисом',
      servings: 2,
      ingredients: const [
        RecipeIngredient(
          id: '1',
          productId: 'chicken_breast',
          customName: 'Куриное филе',
          amount: 400,
          unit: MeasureUnit.g,
        ),
        RecipeIngredient(
          id: '2',
          productId: 'rice',
          customName: 'Рис',
          amount: 100,
          unit: MeasureUnit.g,
        ),
      ],
    );

    final nut = NutritionCalculator.recipeNutrition(recipe, prodMap);
    // 400g chicken = 452 kcal, 100g rice = 344 kcal -> total 796 kcal, per serving 398 kcal
    expect(nut.total.grams, closeTo(500, 0.1));
    expect(nut.total.kcal, closeTo(796, 1.0));
    expect(nut.perServing.kcal, closeTo(398, 0.5));
  });

  test('Mifflin-St Jeor target applies deficit for weight loss', () {
    const mom = FamilyMember(
      id: 'mom',
      name: 'Мама',
      isFemale: true,
      age: 35,
      heightCm: 165,
      weightKg: 70,
      targetWeightKg: 62,
      activity: ActivityLevel.light,
      goal: NutritionGoal.deficit,
    );
    final targets = NutritionCalculator.computeDailyTargets(mom);
    expect(targets.bmr, greaterThan(1300));
    expect(targets.tdee, greaterThan(targets.bmr));
    expect(targets.kcal, lessThan(targets.tdee));
    expect(targets.proteinG, greaterThan(90));
  });

  test('recommendedPortionGrams scales dish weight to meal kcal budget', () {
    final chickenBake = kSeedRecipes.firstWhere((r) => r.id == 'rec_chicken_veg_bake');
    final recGrams = NutritionCalculator.recommendedPortionGrams(
      chickenBake,
      prodMap,
      450,
    );
    expect(recGrams, greaterThan(200));
    expect(recGrams, lessThanOrEqualTo(700));
  });

  test('Recipe imagePath roundtrips JSON and starter dish photos exist on disk', () {
    const sample = Recipe(
      id: 'photo_test',
      title: 'Test Dish',
      imagePath: 'asset:assets/dishes/borscht.jpg',
    );
    final decoded = Recipe.fromJson(sample.toJson());
    expect(decoded.imagePath, 'asset:assets/dishes/borscht.jpg');

    final withAssets =
        kSeedRecipes.where((r) => r.imagePath.startsWith('asset:')).toList();
    expect(withAssets.length, greaterThanOrEqualTo(10));
    for (final rec in withAssets) {
      expect(rec.imagePath.startsWith('asset:assets/dishes/'), isTrue);
      final filePath = rec.imagePath.substring('asset:'.length);
      expect(File(filePath).existsSync(), isTrue, reason: 'Missing $filePath');
    }
  });
}
