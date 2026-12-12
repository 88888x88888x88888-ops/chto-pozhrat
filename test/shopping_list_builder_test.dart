import 'package:flutter_test/flutter_test.dart';
import 'package:chto_pozhrat/data/seed_products.dart';
import 'package:chto_pozhrat/models/models.dart';
import 'package:chto_pozhrat/services/shopping_list_builder.dart';

void main() {
  test('aggregates ingredients across meal slots, scales servings, and hides pantry', () {
    final recipes = [
      const Recipe(
        id: 'r1',
        title: 'Гречка с курицей',
        servings: 2,
        ingredients: [
          RecipeIngredient(
            id: 'i1',
            productId: 'chicken_breast',
            customName: 'Куриное филе (грудка)',
            amount: 300,
            unit: MeasureUnit.g,
          ),
          RecipeIngredient(
            id: 'i2',
            productId: 'salt',
            customName: 'Соль',
            amount: 1,
            unit: MeasureUnit.pinch,
          ),
        ],
      ),
      const Recipe(
        id: 'r2',
        title: 'Салат с курицей',
        servings: 2,
        ingredients: [
          RecipeIngredient(
            id: 'i3',
            productId: 'chicken_breast',
            customName: 'Куриное филе (грудка)',
            amount: 500,
            unit: MeasureUnit.g,
          ),
        ],
      ),
    ];

    final slots = [
      const MealSlot(
        id: 's1',
        weekKey: '2026-W50',
        dayIndex: 0,
        mealType: MealType.lunch,
        recipeId: 'r1',
        servings: 4, // x2 -> 600g chicken
      ),
      const MealSlot(
        id: 's2',
        weekKey: '2026-W50',
        dayIndex: 2,
        mealType: MealType.dinner,
        recipeId: 'r2',
        servings: 2, // x1 -> 500g chicken (total 1100g = 1.1 kg)
      ),
    ];

    final items = ShoppingListBuilder.buildForWeek(
      weekKey: '2026-W50',
      includedDays: {0, 1, 2, 3, 4, 5, 6},
      mealSlots: slots,
      recipes: recipes,
      products: kSeedProducts,
      manualItems: const [],
      checkFlags: const {},
      hidePantry: true,
      isRu: true,
    );

    expect(items.length, 1);
    expect(items.first.amount, closeTo(1100, 0.1));
    expect(items.first.formattedAmount(true), '1.1 кг');
    expect(items.first.fromRecipes.length, 2);
  });
}
