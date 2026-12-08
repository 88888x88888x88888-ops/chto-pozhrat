import '../models/models.dart';

class AggregatedShoppingEntry {
  final String key;
  final String name;
  final ProductCategory category;
  final double amount;
  final MeasureUnit unit;
  final bool isChecked;
  final String checkedBy;
  final bool isManual;
  final bool isPantry;
  final List<String> fromRecipes;

  const AggregatedShoppingEntry({
    required this.key,
    required this.name,
    required this.category,
    required this.amount,
    required this.unit,
    required this.isChecked,
    this.checkedBy = '',
    required this.isManual,
    required this.isPantry,
    required this.fromRecipes,
  });

  String formattedAmount(bool isRu) {
    if (unit == MeasureUnit.g && amount >= 1000) {
      final kg = amount / 1000.0;
      return '${_fmtNum(kg)} ${isRu ? 'кг' : 'kg'}';
    }
    if (unit == MeasureUnit.ml && amount >= 1000) {
      final l = amount / 1000.0;
      return '${_fmtNum(l)} ${isRu ? 'л' : 'L'}';
    }
    final unitStr = switch (unit) {
      MeasureUnit.g => isRu ? 'г' : 'g',
      MeasureUnit.ml => isRu ? 'мл' : 'ml',
      MeasureUnit.pcs => isRu ? 'шт' : 'pcs',
      MeasureUnit.tbsp => isRu ? 'ст.л.' : 'tbsp',
      MeasureUnit.tsp => isRu ? 'ч.л.' : 'tsp',
      MeasureUnit.cup => isRu ? 'стак.' : 'cup',
      MeasureUnit.pinch => isRu ? 'щеп.' : 'pinch',
    };
    return '${_fmtNum(amount)} $unitStr';
  }

  static String _fmtNum(double v) {
    final rounded = (v * 10).round() / 10.0;
    if ((rounded - rounded.roundToDouble()).abs() < 0.05) {
      return rounded.round().toString();
    }
    return rounded.toStringAsFixed(1);
  }
}

class _Accumulator {
  final String key;
  final String name;
  final ProductCategory category;
  final MeasureUnit unit;
  final bool isPantry;
  double amount = 0;
  final Set<String> recipes = <String>{};

  _Accumulator({
    required this.key,
    required this.name,
    required this.category,
    required this.unit,
    required this.isPantry,
  });
}

class ShoppingListBuilder {
  static List<AggregatedShoppingEntry> buildForWeek({
    required String weekKey,
    required Set<int> includedDays,
    required List<MealSlot> mealSlots,
    required List<Recipe> recipes,
    required List<ProductItem> products,
    required List<ShoppingItem> manualItems,
    required Map<String, ShoppingCheckFlag> checkFlags,
    required bool hidePantry,
    required bool isRu,
  }) {
    final recipeMap = {for (final r in recipes) if (!r.deleted) r.id: r};
    final productMap = {for (final p in products) if (!p.deleted) p.id: p};

    final map = <String, _Accumulator>{};

    for (final slot in mealSlots) {
      if (slot.deleted || slot.isLeftover || slot.weekKey != weekKey) continue;
      if (!includedDays.contains(slot.dayIndex)) continue;
      final rec = recipeMap[slot.recipeId];
      if (rec == null) continue;

      final baseServings = rec.servings <= 0 ? 1 : rec.servings;
      final scale = slot.servings / baseServings;

      for (final ing in rec.ingredients) {
        final prod = ing.productId != null ? productMap[ing.productId!] : null;
        final isPantry = prod?.isPantryDefault ?? false;
        if (hidePantry && isPantry) continue;

        final normName = prod != null
            ? prod.displayName(isRu)
            : ing.customName.trim();
        final idBase = prod?.id ?? ing.customName.trim().toLowerCase();
        // Keep g & ml as-is; keep pcs/tbsp/tsp/cup consistent per unit
        final unit = ing.unit;
        final key = 'auto_${weekKey}_${idBase}_${unit.name}';

        final acc = map.putIfAbsent(
          key,
          () => _Accumulator(
            key: key,
            name: normName,
            category: prod?.category ?? ProductCategory.vegetables,
            unit: unit,
            isPantry: isPantry,
          ),
        );
        acc.amount += (ing.amount * scale);
        acc.recipes.add(rec.title);
      }
    }

    final results = <AggregatedShoppingEntry>[];
    for (final acc in map.values) {
      final flag = checkFlags[acc.key];
      final checked = flag?.checked ?? false;
      results.add(
        AggregatedShoppingEntry(
          key: acc.key,
          name: acc.name,
          category: acc.category,
          amount: acc.amount,
          unit: acc.unit,
          isChecked: checked,
          checkedBy: checked ? (flag?.checkedBy ?? '') : '',
          isManual: false,
          isPantry: acc.isPantry,
          fromRecipes: acc.recipes.toList()..sort(),
        ),
      );
    }

    for (final man in manualItems) {
      if (man.deleted || man.weekKey != weekKey) continue;
      final flag = checkFlags[man.id];
      final checked = flag?.checked ?? man.isChecked;
      results.add(
        AggregatedShoppingEntry(
          key: man.id,
          name: man.name,
          category: man.category,
          amount: man.amount,
          unit: man.unit,
          isChecked: checked,
          checkedBy: checked ? (flag?.checkedBy ?? '') : '',
          isManual: true,
          isPantry: false,
          fromRecipes: const [],
        ),
      );
    }

    // Sort: unchecked first, then store aisle category order, then alphabetically
    results.sort((a, b) {
      if (a.isChecked != b.isChecked) return a.isChecked ? 1 : -1;
      final catCmp = a.category.index.compareTo(b.category.index);
      if (catCmp != 0) return catCmp;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return results;
  }
}
