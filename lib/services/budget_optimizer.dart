import '../models/models.dart';

class BudgetSwap {
  final String fromProductId;
  final String fromNameRu;
  final String fromNameEn;
  final String toProductId;
  final String toNameRu;
  final String toNameEn;
  final int savingsPercent;

  const BudgetSwap({
    required this.fromProductId,
    required this.fromNameRu,
    required this.fromNameEn,
    required this.toProductId,
    required this.toNameRu,
    required this.toNameEn,
    required this.savingsPercent,
  });
}

/// Smart budget swaps (~30% savings) + 3-day holiday prep scheduler inspired by @konchinaanastasiia.
class BudgetOptimizer {
  static const List<BudgetSwap> swaps = [
    BudgetSwap(
      fromProductId: 'salmon',
      fromNameRu: 'Лосось / сёмга свежая',
      fromNameEn: 'Fresh salmon',
      toProductId: 'pink_salmon',
      toNameRu: 'Горбуша / филе минтая',
      toNameEn: 'Pink salmon / pollock',
      savingsPercent: 40,
    ),
    BudgetSwap(
      fromProductId: 'salted_salmon',
      fromNameRu: 'Слабосолёная сёмга',
      fromNameEn: 'Lightly salted salmon',
      toProductId: 'pink_salmon',
      toNameRu: 'Домашний посол горбуши',
      toNameEn: 'Home-cured pink salmon',
      savingsPercent: 42,
    ),
    BudgetSwap(
      fromProductId: 'burrata',
      fromNameRu: 'Сыр буррата',
      fromNameEn: 'Burrata cheese',
      toProductId: 'mozzarella',
      toNameRu: 'Моцарелла или фета',
      toNameEn: 'Mozzarella or feta',
      savingsPercent: 35,
    ),
    BudgetSwap(
      fromProductId: 'prosciutto',
      fromNameRu: 'Прошутто / хамон',
      fromNameEn: 'Prosciutto',
      toProductId: 'smoked_chicken',
      toNameRu: 'Копчёная грудка / индейка',
      toNameEn: 'Smoked chicken / turkey',
      savingsPercent: 45,
    ),
    BudgetSwap(
      fromProductId: 'mango',
      fromNameRu: 'Манго спелое',
      fromNameEn: 'Ripe mango',
      toProductId: 'apple',
      toNameRu: 'Сладкое яблоко / груша',
      toNameEn: 'Sweet apple / pear',
      savingsPercent: 35,
    ),
    BudgetSwap(
      fromProductId: 'pine_nuts',
      fromNameRu: 'Кедровые орехи',
      fromNameEn: 'Pine nuts',
      toProductId: 'sunflower_seeds',
      toNameRu: 'Семечки подсолнечника',
      toNameEn: 'Sunflower seeds',
      savingsPercent: 55,
    ),
    BudgetSwap(
      fromProductId: 'pistachios',
      fromNameRu: 'Фисташки очищенные',
      fromNameEn: 'Pistachios',
      toProductId: 'peanuts',
      toNameRu: 'Жареный арахис',
      toNameEn: 'Roasted peanuts',
      savingsPercent: 45,
    ),
    BudgetSwap(
      fromProductId: 'duck_whole',
      fromNameRu: 'Утка тушка',
      fromNameEn: 'Whole duck',
      toProductId: 'chicken_thigh',
      toNameRu: 'Куриные бёдра',
      toNameEn: 'Chicken thighs',
      savingsPercent: 45,
    ),
    BudgetSwap(
      fromProductId: 'beef_lean',
      fromNameRu: 'Говядина вырезка',
      fromNameEn: 'Lean beef',
      toProductId: 'chicken_thigh',
      toNameRu: 'Куриное бедро',
      toNameEn: 'Chicken thighs',
      savingsPercent: 32,
    ),
    BudgetSwap(
      fromProductId: 'cream_20',
      fromNameRu: 'Сливки 20%',
      fromNameEn: '20% Cream',
      toProductId: 'milk_25',
      toNameRu: 'Молоко + масло + ложка муки',
      toNameEn: 'Milk + butter + flour',
      savingsPercent: 35,
    ),
    BudgetSwap(
      fromProductId: 'shrimp',
      fromNameRu: 'Креветки',
      fromNameEn: 'Shrimp',
      toProductId: 'squid',
      toNameRu: 'Кальмар',
      toNameEn: 'Squid',
      savingsPercent: 35,
    ),
    BudgetSwap(
      fromProductId: 'ricotta',
      fromNameRu: 'Творожный сыр / рикотта',
      fromNameEn: 'Cream cheese / ricotta',
      toProductId: 'tvorog_soft',
      toNameRu: 'Мягкий творог 5%',
      toNameEn: 'Soft cottage cheese',
      savingsPercent: 35,
    ),
    BudgetSwap(
      fromProductId: 'cherry_tomatoes',
      fromNameRu: 'Помидоры черри',
      fromNameEn: 'Cherry tomatoes',
      toProductId: 'tomato',
      toNameRu: 'Плотные томаты',
      toNameEn: 'Regular ripe tomatoes',
      savingsPercent: 30,
    ),
  ];

  static final Map<String, BudgetSwap> _byProductId = {
    for (final s in swaps) s.fromProductId: s,
  };

  static List<BudgetSwap> findSwapsForRecipes(List<Recipe> recipes) {
    final seen = <String>{};
    final out = <BudgetSwap>[];
    for (final r in recipes) {
      for (final ing in r.ingredients) {
        final pid = ing.productId;
        if (pid != null && _byProductId.containsKey(pid) && seen.add(pid)) {
          out.add(_byProductId[pid]!);
        }
      }
    }
    return out;
  }

  static int estimateSavingsPercent(List<Recipe> recipes) {
    final matched = findSwapsForRecipes(recipes);
    if (matched.isEmpty) return 0;
    final avg = matched.fold<int>(0, (sum, e) => sum + e.savingsPercent) ~/
        matched.length;
    return avg.clamp(18, 38);
  }

  static List<RecipeIngredient> applySwapsToIngredients(
    List<RecipeIngredient> ingredients, {
    required bool isRu,
  }) {
    return [
      for (final ing in ingredients)
        if (ing.productId != null && _byProductId.containsKey(ing.productId))
          (() {
            final swap = _byProductId[ing.productId]!;
            return ing.copyWith(
              productId: swap.toProductId,
              customName: isRu ? swap.toNameRu : swap.toNameEn,
            );
          })()
        else
          ing,
    ];
  }
}

class HolidayPrepPlanner {
  /// Default holiday starter menu filtered by excluded allergens.
  static List<String> defaultMenuIds({
    required List<Recipe> recipes,
    required List<Allergen> excludedAllergens,
  }) {
    const preferredOrder = [
      'rec_duck_apple_veg',
      'rec_pate_ferritin_jelly',
      'rec_salad_women_love',
      'rec_salad_red_sea',
      'rec_tartlets_baked_roll',
      'rec_salmon_rillette',
      'rec_biscuit_roll',
      'rec_wafer_no_bake_cake',
      'rec_chicken_veg_bake',
      'rec_greek_salad',
    ];
    final byId = {for (final r in recipes) if (!r.deleted) r.id: r};
    final selected = <String>[];
    for (final id in preferredOrder) {
      final r = byId[id];
      if (r != null && !_hasExcludedAllergen(r, excludedAllergens)) {
        selected.add(id);
        if (selected.length >= 5) break;
      }
    }
    if (selected.length < 4) {
      for (final r in recipes) {
        if (!r.deleted &&
            !selected.contains(r.id) &&
            !_hasExcludedAllergen(r, excludedAllergens)) {
          selected.add(r.id);
          if (selected.length >= 5) break;
        }
      }
    }
    return selected;
  }

  static bool _hasExcludedAllergen(Recipe r, List<Allergen> excluded) {
    if (excluded.isEmpty) return false;
    return r.allergens.any(excluded.contains);
  }

  /// Builds 3-day timeline (-2, -1, 0) from selected holiday dishes so Day 0 <= 2 hours.
  static List<HolidayTask> generateSchedule({
    required List<Recipe> selectedRecipes,
    required bool isRu,
  }) {
    final tasks = <HolidayTask>[];
    var idx = 0;
    String nextId() => 'ht_${idx++}';

    tasks.add(HolidayTask(
      id: nextId(),
      dayOffset: -2,
      title: isRu
          ? 'Основная закупка продуктов по списку «Чё купила?»'
          : 'Main grocery shopping run',
      assigneeMemberId: 'dad',
    ));

    for (final r in selectedRecipes) {
      if (r.canPrepAhead || r.totalMinutes >= 60) {
        tasks.add(HolidayTask(
          id: nextId(),
          dayOffset: -2,
          title: isRu
              ? 'Замариновать / сделать базу: ${r.title}'
              : 'Marinate / prep ahead: ${r.title}',
          assigneeMemberId: 'mom',
          recipeId: r.id,
        ));
      }

      if (r.category == RecipeCategory.salads ||
          r.category == RecipeCategory.sides) {
        tasks.add(HolidayTask(
          id: nextId(),
          dayOffset: -1,
          title: isRu
              ? 'Нарезать основу и подготовить заправку: ${r.title}'
              : 'Chop base & dressing: ${r.title}',
          assigneeMemberId: r.allergens.contains(Allergen.fishSeafood) ? 'mom' : 'dad',
          recipeId: r.id,
        ));
      } else if (r.category == RecipeCategory.baking) {
        tasks.add(HolidayTask(
          id: nextId(),
          dayOffset: -1,
          title: isRu
              ? 'Испечь и убрать на пропитку: ${r.title}'
              : 'Bake & chill: ${r.title}',
          assigneeMemberId: 'kids',
          recipeId: r.id,
        ));
      } else {
        tasks.add(HolidayTask(
          id: nextId(),
          dayOffset: 0,
          title: isRu
              ? 'Поставить в духовку / довести горячее: ${r.title}'
              : 'Bake & finish hot dish: ${r.title}',
          assigneeMemberId: 'mom',
          recipeId: r.id,
        ));
      }
    }

    tasks.add(HolidayTask(
      id: nextId(),
      dayOffset: 0,
      title: isRu
          ? 'Финальная заправка салатов, тарталетки в духовку и сервировка стола (до 2 ч)'
          : 'Dress salads, bake tartlets & set the table (<= 2h)',
      assigneeMemberId: 'kids',
    ));

    return tasks;
  }
}
