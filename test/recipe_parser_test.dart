import 'package:flutter_test/flutter_test.dart';
import 'package:chto_pozhrat/data/seed_products.dart';
import 'package:chto_pozhrat/models/models.dart';
import 'package:chto_pozhrat/services/recipe_parser.dart';

void main() {
  test('Smart Paste extracts title, servings, time, matched Russian products, and steps', () {
    const pasted = '''Запечённая курица с овощами
На 4 порции, время 40 мин
Ингредиенты:
- Куриная грудка — 600 г
- Кабачки 300 г
- Перец болгарский 2 шт
- Оливковое масло 1.5 ст.л.
- Соль по вкусу
Приготовление:
1. Нарежьте филе и овощи.
2. Запеките при 190 градусах 30 минут.''';

    final parsed = RecipeParser.parseText(pasted, kSeedProducts);
    expect(parsed.title, 'Запечённая курица с овощами');
    expect(parsed.servings, 4);
    expect(parsed.cookMinutes, 40);
    expect(parsed.ingredients.length, 5);
    expect(parsed.matchedProductsCount, 5);
    expect(parsed.ingredients[0].productId, 'chicken_breast');
    expect(parsed.ingredients[0].amount, 600);
    expect(parsed.ingredients[2].productId, 'bell_pepper');
    expect(parsed.ingredients[2].unit, MeasureUnit.pcs);
    expect(parsed.ingredients[3].productId, 'oil_olive');
    expect(parsed.ingredients[3].unit, MeasureUnit.tbsp);
    expect(parsed.ingredients[3].amount, 1.5);
    expect(parsed.steps.length, 2);
  });

  test('Smart Paste handles half-cup and kg scaling', () {
    const text = '''Каша на завтрак
- Молоко 0.5 л
- Овсяные хлопья полстакана''';
    final parsed = RecipeParser.parseText(text, kSeedProducts);
    expect(parsed.ingredients.length, 2);
    expect(parsed.ingredients[0].productId, 'milk_25');
    expect(parsed.ingredients[0].amount, 500);
    expect(parsed.ingredients[1].productId, 'oatmeal');
    expect(parsed.ingredients[1].unit, MeasureUnit.cup);
    expect(parsed.ingredients[1].amount, 0.5);
  });
}
