import 'package:flutter_test/flutter_test.dart';

import 'package:chto_pozhrat/data/seed_products.dart';
import 'package:chto_pozhrat/data/seed_recipes.dart';
import 'package:chto_pozhrat/data/seed_secrets.dart';
import 'package:chto_pozhrat/models/models.dart';
import 'package:chto_pozhrat/services/budget_optimizer.dart';
import 'package:chto_pozhrat/services/sync_service.dart';

void main() {
  test('Cookbook v1.1.0 catalog integrity (42 recipes + 15 secrets + products)', () {
    expect(kSeedRecipes.length, greaterThanOrEqualTo(42));
    expect(kCulinarySecrets.length, equals(15));

    final productIds = {for (final p in kSeedProducts) p.id};
    final recipeIds = <String>{};
    for (final r in kSeedRecipes) {
      expect(recipeIds.add(r.id), isTrue, reason: 'Duplicate recipe id: ${r.id}');
      expect(r.title.trim(), isNotEmpty);
      expect(r.ingredients, isNotEmpty, reason: 'No ingredients for ${r.id}');
      expect(r.steps, isNotEmpty, reason: 'No steps for ${r.id}');
      for (final ing in r.ingredients) {
        if (ing.productId != null) {
          expect(
            productIds.contains(ing.productId),
            isTrue,
            reason: 'Missing productId ${ing.productId} in recipe ${r.id}',
          );
        }
      }
    }

    final secretIds = <String>{};
    for (final sec in kCulinarySecrets) {
      expect(secretIds.add(sec.id), isTrue, reason: 'Duplicate secret id: ${sec.id}');
      expect(sec.shortRule.trim(), isNotEmpty);
      for (final rid in sec.relatedRecipeIds) {
        expect(
          recipeIds.contains(rid),
          isTrue,
          reason: 'Unknown relatedRecipeId $rid in secret ${sec.id}',
        );
      }
    }
  });

  test('BudgetOptimizer finds holiday swaps and rewrites ingredients', () {
    final salmonRecipe =
        kSeedRecipes.firstWhere((r) => r.id == 'rec_salmon_rillette');
    final burrataSalad = kSeedRecipes
        .firstWhere((r) => r.id == 'rec_salad_prosciutto_mango_burrata');

    final swaps = BudgetOptimizer.findSwapsForRecipes([salmonRecipe, burrataSalad]);
    expect(swaps.map((s) => s.fromProductId), containsAll(['salmon', 'burrata', 'prosciutto']));

    final savings = BudgetOptimizer.estimateSavingsPercent([salmonRecipe, burrataSalad]);
    expect(savings, inInclusiveRange(25, 38));

    final swappedIngs = BudgetOptimizer.applySwapsToIngredients(
      burrataSalad.ingredients,
      isRu: true,
    );
    expect(swappedIngs.any((i) => i.productId == 'mozzarella'), isTrue);
    expect(swappedIngs.any((i) => i.productId == 'smoked_chicken'), isTrue);
  });

  test('HolidayPrepPlanner filters allergens and builds 3-day schedule', () {
    final pickedNoNutsNoFish = HolidayPrepPlanner.defaultMenuIds(
      recipes: kSeedRecipes,
      excludedAllergens: const [Allergen.nuts, Allergen.fishSeafood],
    );
    expect(pickedNoNutsNoFish, isNotEmpty);

    final pickedRecipes = [
      for (final id in pickedNoNutsNoFish)
        kSeedRecipes.firstWhere((r) => r.id == id),
    ];
    for (final r in pickedRecipes) {
      expect(r.allergens.contains(Allergen.nuts), isFalse);
      expect(r.allergens.contains(Allergen.fishSeafood), isFalse);
    }

    final tasks = HolidayPrepPlanner.generateSchedule(
      selectedRecipes: pickedRecipes,
      isRu: true,
    );
    expect(tasks.any((t) => t.dayOffset == -2), isTrue);
    expect(tasks.any((t) => t.dayOffset == -1), isTrue);
    expect(tasks.any((t) => t.dayOffset == 0), isTrue);
  });

  test('LWW sync propagates supporterUnlocked and newer holidayPlan across devices', () {
    const base = FamilyStoreState();
    final local = base.copyWith(
      supporterUnlocked: true,
      supporterKind: 'smile',
      supporterUpdatedAt: 200,
      holidayPlan: const HolidayPlan(
        eventTitle: 'Старый план',
        adultsCount: 4,
        updatedAt: 100,
      ),
    );
    final remote = base.copyWith(
      supporterUnlocked: false,
      supporterUpdatedAt: 50,
      holidayPlan: const HolidayPlan(
        eventTitle: 'Новый год',
        adultsCount: 8,
        budgetMode: true,
        updatedAt: 300,
      ),
    );

    final mergedA = mergeFamilyStates(local, remote);
    final mergedB = mergeFamilyStates(remote, local);

    expect(mergedA.supporterUnlocked, isTrue);
    expect(mergedB.supporterUnlocked, isTrue);
    expect(mergedA.supporterKind, equals('smile'));
    expect(mergedA.holidayPlan.eventTitle, equals('Новый год'));
    expect(mergedA.holidayPlan.adultsCount, equals(8));
    expect(mergedA.holidayPlan.budgetMode, isTrue);
    expect(mergedB.holidayPlan.eventTitle, equals('Новый год'));
  });
}
