import 'package:uuid/uuid.dart';
import '../models/models.dart';

class ParsedRecipeResult {
  final String title;
  final int servings;
  final int prepMinutes;
  final int cookMinutes;
  final RecipeCategory category;
  final List<String> tags;
  final List<RecipeIngredient> ingredients;
  final List<String> steps;
  final int matchedProductsCount;

  const ParsedRecipeResult({
    required this.title,
    required this.servings,
    required this.prepMinutes,
    required this.cookMinutes,
    required this.category,
    required this.tags,
    required this.ingredients,
    required this.steps,
    required this.matchedProductsCount,
  });

  Recipe toRecipe({String authorMemberId = 'mom'}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return Recipe(
      id: 'rec_${const Uuid().v4().substring(0, 8)}',
      title: title,
      category: category,
      tags: tags,
      servings: servings,
      prepMinutes: prepMinutes,
      cookMinutes: cookMinutes,
      ingredients: ingredients,
      steps: steps,
      authorMemberId: authorMemberId,
      createdAt: now,
      updatedAt: now,
    );
  }
}

/// Smart Paste Parser: turns messy recipe notes, Telegram/Threads posts,
/// or voice-dictated ingredient lists into structured Recipes matched
/// against the 140+ Russian ProductItem catalog.
class RecipeParser {
  static final _uuid = const Uuid();

  static final _servingsRe = RegExp(
    r'(?:на\s+)?(\d{1,2})\s*(?:порц|чел|servings?)',
    caseSensitive: false,
  );
  static final _timeRe = RegExp(
    r'(\d{1,3})\s*(?:мин|min|ч(?:ас(?:а|ов)?)?|hours?|hr)',
    caseSensitive: false,
  );

  static ParsedRecipeResult parseText(
    String rawText,
    List<ProductItem> products,
  ) {
    final lines = rawText
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.isEmpty) {
      return const ParsedRecipeResult(
        title: 'Новый рецепт',
        servings: 4,
        prepMinutes: 15,
        cookMinutes: 25,
        category: RecipeCategory.mains,
        tags: ['Семейное'],
        ingredients: [],
        steps: [],
        matchedProductsCount: 0,
      );
    }

    String title = lines.first
        .replaceFirst(RegExp(r'^#+\s*'), '')
        .replaceFirst(RegExp(r'^[🍽️🍲🥗🥣🍳🥪🐟🥩🍰⏱️•\-*]+\s*'), '')
        .trim();
    if (title.length > 80) {
      title = '${title.substring(0, 77)}...';
    }

    int servings = 4;
    int prepMin = 15;
    int cookMin = 25;

    final ingredients = <RecipeIngredient>[];
    final steps = <String>[];
    int matchedCount = 0;

    bool inStepsSection = false;
    bool inIngredientsSection = false;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lower = line.toLowerCase();

      if (i == 0 && !_looksLikeIngredientLine(line) && !RegExp(r'^\d+[\.)]\s').hasMatch(line)) {
        // Title line may also mention time or servings inline
        final sm = _servingsRe.firstMatch(lower);
        if (sm != null) servings = int.tryParse(sm.group(1) ?? '')?.clamp(1, 30) ?? servings;
        continue;
      }

      if (RegExp(r'^(ингредиенты|продукты|состав|ingredients?)\s*:?$', caseSensitive: false)
          .hasMatch(lower)) {
        inIngredientsSection = true;
        inStepsSection = false;
        continue;
      }
      if (RegExp(r'^(приготовление|шаги|рецепт|как готовить|способ приготовления|steps?|instructions?)\s*:?$', caseSensitive: false)
          .hasMatch(lower)) {
        inStepsSection = true;
        inIngredientsSection = false;
        continue;
      }

      final tm = _timeRe.firstMatch(lower);
      if (tm != null &&
          line.length < 48 &&
          (lower.contains('время') || lower.contains('готовит') || lower.startsWith('⏱') || lower.contains('порц'))) {
        var mins = int.tryParse(tm.group(1) ?? '') ?? 25;
        if (lower.contains('ч') && !lower.contains('чеснок')) {
          mins = (mins * 60).clamp(10, 300);
        }
        cookMin = mins.clamp(5, 300);
      }

      final sm = _servingsRe.firstMatch(lower);
      if (sm != null && line.length < 48) {
        servings = int.tryParse(sm.group(1) ?? '')?.clamp(1, 30) ?? servings;
        if (lower.startsWith('порц') || lower.startsWith('на ') || lower.contains('serv')) {
          continue;
        }
      }

      if (tm != null &&
          line.length < 48 &&
          (lower.contains('время') || lower.contains('готовит') || lower.startsWith('⏱'))) {
        continue;
      }

      if (inStepsSection || RegExp(r'^\d{1,2}[\.\)]\s+\D').hasMatch(line) ||
          (line.length > 48 && !_looksLikeIngredientLine(line))) {
        final cleanStep = line
            .replaceFirst(RegExp(r'^\d{1,2}[\.\)]\s*'), '')
            .replaceFirst(RegExp(r'^[•\-*]\s*'), '')
            .trim();
        if (cleanStep.isNotEmpty) {
          steps.add(cleanStep);
          inStepsSection = true;
        }
        continue;
      }

      if (inIngredientsSection || _looksLikeIngredientLine(line)) {
        final ing = _parseIngredientLine(line, products);
        if (ing != null) {
          if (ing.productId != null) matchedCount++;
          ingredients.add(ing);
        }
      } else {
        // Fallback: try ingredient parse; if no numbers/product match and reasonably long -> step
        final ing = _parseIngredientLine(line, products);
        if (ing != null && (ing.productId != null || _hasNumericAmount(line))) {
          if (ing.productId != null) matchedCount++;
          ingredients.add(ing);
        } else {
          steps.add(line);
        }
      }
    }

    final cat = _inferCategory(title, lowerText: rawText.toLowerCase());
    final tags = _inferTags(title, rawText.toLowerCase(), prepMin + cookMin, cat);

    return ParsedRecipeResult(
      title: title.isEmpty ? 'Новый рецепт' : title,
      servings: servings,
      prepMinutes: prepMin,
      cookMinutes: cookMin,
      category: cat,
      tags: tags,
      ingredients: ingredients,
      steps: steps,
      matchedProductsCount: matchedCount,
    );
  }

  static bool _hasNumericAmount(String line) =>
      RegExp(r'(\d+(?:[\.,]\d+)?|½|¼|¾|пол(?:стакана|чайной|столовой|лимона|луковицы))',
              caseSensitive: false)
          .hasMatch(line);

  static bool _looksLikeIngredientLine(String line) {
    final trimmed = line.trim();
    if (RegExp(r'^[•\-*]\s*').hasMatch(trimmed)) return true;
    if (_hasNumericAmount(trimmed) &&
        RegExp(r'(?:^|[\s\d])(?:г|гр\.?|кг|мл|л|шт\.?|ст\.?\s*л|ч\.?\s*л|стакан|щепот|зубч|пуч)(?=\s|$|[,\.])',
                caseSensitive: false)
            .hasMatch(trimmed)) {
      return true;
    }
    return RegExp(r'^.+?\s*[—\-–:]\s*\d+', caseSensitive: false).hasMatch(trimmed);
  }

  static RecipeIngredient? _parseIngredientLine(
    String raw,
    List<ProductItem> products,
  ) {
    var line = raw
        .replaceFirst(RegExp(r'^[•\-*]\s*'), '')
        .replaceAll('½', '0.5')
        .replaceAll('¼', '0.25')
        .replaceAll('¾', '0.75')
        .trim();
    if (line.isEmpty) return null;

    var amount = 100.0;
    var unit = MeasureUnit.g;
    var namePart = line;

    // Handle "полстакана" / "пол-лимона" shortcuts without relying on ASCII \b
    final halfMatch = RegExp(
      r'(?:^|\s)пол[-\s]*(стакана|ст\.?\s*л|ч\.?\s*л|лимона|луковицы|авокадо)(?=\s|$|[,\.])',
      caseSensitive: false,
    ).firstMatch(line);
    if (halfMatch != null) {
      amount = 0.5;
      final what = (halfMatch.group(1) ?? '').toLowerCase();
      if (what.contains('стакан')) {
        unit = MeasureUnit.cup;
      } else if (what.contains('ст')) {
        unit = MeasureUnit.tbsp;
      } else if (what.contains('ч')) {
        unit = MeasureUnit.tsp;
      } else {
        unit = MeasureUnit.pcs;
      }
      namePart = line.replaceAll(halfMatch.group(0)!, what.contains('лимон') ? 'лимон' : (what.contains('лук') ? 'лук' : '')).trim();
    } else {
      // Match numeric qty + optional unit anywhere in line (e.g. "Куриное филе - 500 г" or "2 яйца" or "1,5 ст.л. оливкового масла")
      final qtyRe = RegExp(
        r'(\d+(?:[\.,]\d+)?)(?:\s*[-–]\s*\d+(?:[\.,]\d+)?)?\s*(кг|г(?:р\.?)?|мл|л|шт\.?|ст\.?\s*л\.?|ч\.?\s*л\.?|стакан(?:а|ов)?|щепот(?:ка|ки|ок)?|зуб(?:чик(?:а|ов)?)?|kg|g|ml|l|pcs?|tbsp|tsp|cups?)?(?=\s|$|,|\.)',
        caseSensitive: false,
      );
      final m = qtyRe.firstMatch(line);
      if (m != null) {
        final rawNum = (m.group(1) ?? '1').replaceAll(',', '.');
        amount = double.tryParse(rawNum) ?? 1.0;
        final rawUnit = (m.group(2) ?? '').toLowerCase().trim();
        unit = _mapUnit(rawUnit, fallbackIsCount: rawUnit.isEmpty && amount <= 12);
        if (rawUnit == 'кг' || rawUnit == 'kg' || rawUnit == 'л' || rawUnit == 'l') {
          amount *= 1000.0;
        }
        namePart = ('${line.substring(0, m.start)} ${line.substring(m.end)}')
            .replaceAll(RegExp(r'^[\s\-–—:,\.]+|[\s\-–—:,\.]+$'), '')
            .replaceAll(RegExp(r'\s{2,}'), ' ')
            .trim();
      } else if (line.toLowerCase().contains('по вкусу')) {
        amount = 1;
        unit = MeasureUnit.pinch;
        namePart = line.replaceAll(RegExp(r',?\s*по вкусу', caseSensitive: false), '').trim();
      }
    }

    if (namePart.isEmpty) namePart = line;
    final matched = matchProduct(namePart, products);
    if (matched != null && amount == 100.0 && unit == MeasureUnit.g && !_hasNumericAmount(line)) {
      unit = matched.defaultUnit;
      amount = unit == MeasureUnit.pcs || unit == MeasureUnit.tbsp || unit == MeasureUnit.pinch
          ? 1
          : 100;
    }

    return RecipeIngredient(
      id: 'ing_${_uuid.v4().substring(0, 8)}',
      productId: matched?.id,
      customName: matched?.nameRu ?? _capitalize(namePart),
      amount: double.parse(amount.toStringAsFixed(1)),
      unit: unit,
    );
  }

  static MeasureUnit _mapUnit(String raw, {required bool fallbackIsCount}) {
    if (raw.isEmpty) return fallbackIsCount ? MeasureUnit.pcs : MeasureUnit.g;
    if (raw.startsWith('кг') || raw == 'kg' || raw.startsWith('г') || raw == 'g') {
      return MeasureUnit.g;
    }
    if (raw == 'мл' || raw == 'ml' || raw == 'л' || raw == 'l') {
      return MeasureUnit.ml;
    }
    if (raw.startsWith('ст.л') || raw.startsWith('ст л') || raw.startsWith('ст.') || raw == 'tbsp') {
      return MeasureUnit.tbsp;
    }
    if (raw.startsWith('ч.л') || raw.startsWith('ч л') || raw.startsWith('ч.') || raw == 'tsp') {
      return MeasureUnit.tsp;
    }
    if (raw.startsWith('стакан') || raw.startsWith('cup')) {
      return MeasureUnit.cup;
    }
    if (raw.startsWith('щепот')) {
      return MeasureUnit.pinch;
    }
    if (raw.startsWith('шт') || raw.startsWith('зуб') || raw.startsWith('pc')) {
      return MeasureUnit.pcs;
    }
    return MeasureUnit.g;
  }

  /// Fuzzy Russian stem / alias matcher against ProductItem catalog.
  static ProductItem? matchProduct(String query, List<ProductItem> products) {
    final norm = _normalize(query);
    if (norm.isEmpty) return null;

    ProductItem? best;
    int bestScore = 0;

    for (final p in products) {
      if (p.deleted) continue;
      final candidates = <String>[p.nameRu, p.nameEn, ...p.aliases];
      for (final c in candidates) {
        final cn = _normalize(c);
        if (cn.isEmpty) continue;
        if (norm == cn) return p;

        int score = 0;
        if (norm.contains(cn) || cn.contains(norm)) {
          score = cn.length * 10;
        } else {
          final qWords = norm.split(' ').where((w) => w.length >= 3).toList();
          final cWords = cn.split(' ').where((w) => w.length >= 3).toList();
          int hits = 0;
          for (final qw in qWords) {
            final qStem = qw.length > 4 ? qw.substring(0, qw.length - 1) : qw;
            for (final cw in cWords) {
              if (cw.startsWith(qStem) || qw.startsWith(cw.length > 4 ? cw.substring(0, cw.length - 1) : cw)) {
                hits++;
                break;
              }
            }
          }
          if (hits > 0) score = hits * 18 - (cWords.length - hits).abs();
        }
        if (score > bestScore) {
          bestScore = score;
          best = p;
        }
      }
    }
    return bestScore >= 18 ? best : null;
  }

  static String _normalize(String s) => s
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'\([^\)]*\)'), ' ')
      .replaceAll(RegExp(r'[^a-zа-я0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static RecipeCategory _inferCategory(String title, {required String lowerText}) {
    final t = '${title.toLowerCase()} $lowerText';
    if (RegExp(r'борщ|суп|солянк|уха|бульон|щи|окрошк|рассольник').hasMatch(t)) {
      return RecipeCategory.soups;
    }
    if (RegExp(r'овсян|завтрак|сырник|запеканк|омлет|каша|оладь').hasMatch(t)) {
      return RecipeCategory.breakfast;
    }
    if (RegExp(r'салат|цезарь|греческ|винегрет').hasMatch(t)) {
      return RecipeCategory.salads;
    }
    if (RegExp(r'пирог|шарлотк|кекс|булочк|печень|бисквит').hasMatch(t)) {
      return RecipeCategory.baking;
    }
    if (RegExp(r'\bпп\b|похуд|фитнес|диет').hasMatch(t)) {
      return RecipeCategory.fitLight;
    }
    return RecipeCategory.mains;
  }

  static List<String> _inferTags(
    String title,
    String lowerText,
    int totalMin,
    RecipeCategory cat,
  ) {
    final tags = <String>{};
    if (totalMin <= 25) tags.add('Быстро');
    if (cat == RecipeCategory.fitLight || lowerText.contains('пп') || lowerText.contains('без сахара')) {
      tags.add('ПП / Похудение');
    }
    if (cat == RecipeCategory.kids || lowerText.contains('детям')) tags.add('Детям');
    if (cat == RecipeCategory.soups) tags.add('Суп');
    if (tags.isEmpty) tags.add('Семейное');
    return tags.toList();
  }
}
