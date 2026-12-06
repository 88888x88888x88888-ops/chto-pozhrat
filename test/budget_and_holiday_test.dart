import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chto_pozhrat/data/seed_products.dart';
import 'package:chto_pozhrat/data/seed_recipes.dart';
import 'package:chto_pozhrat/data/seed_secrets.dart';
import 'package:chto_pozhrat/main.dart';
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

  testWidgets('Weekly planner picker uses collapsible category accordion',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(const ProviderScope(child: ChtoPozhratApp()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));

    await tester.tap(find.text('Меню недели').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('+ Назначить блюдо').first);
    await tester.pumpAndSettle();

    // Breakfast is open by default; soups is collapsed initially.
    expect(find.text('Творожная запеканка без муки (ПП)'), findsOneWidget);
    expect(find.text('Домашний борщ на говядине'), findsNothing);

    // Collapse Breakfast header to reveal all category headers cleanly.
    await tester.tap(find.byKey(const ValueKey('picker_cat_breakfast')));
    await tester.pumpAndSettle();
    expect(find.text('Творожная запеканка без муки (ПП)'), findsNothing);

    // Expand Soups header and verify soup appears.
    await tester.tap(find.byKey(const ValueKey('picker_cat_soups')));
    await tester.pumpAndSettle();
    expect(find.text('Домашний борщ на говядине'), findsOneWidget);
  });
}
