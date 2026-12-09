import 'dart:convert';

enum ProductCategory {
  meat,
  fish,
  dairy,
  vegetables,
  fruits,
  grains,
  bakery,
  oilsNuts,
  saucesSpices,
  frozen,
  sweetsDrinks,
}

enum MeasureUnit {
  g,
  ml,
  pcs,
  tbsp,
  tsp,
  cup,
  pinch,
}

enum RecipeCategory {
  breakfast,
  soups,
  mains,
  sides,
  salads,
  baking,
  fitLight,
  kids,
  drinks,
}

enum MemberRole {
  planner,
  member,
}

enum NutritionGoal {
  deficit,
  maintain,
  gain,
}

enum ActivityLevel {
  sedentary,
  light,
  moderate,
  active,
}

enum MealType {
  breakfast,
  lunch,
  dinner,
  snack,
}

enum SyncMode {
  offline,
  cloud,
  lanHub,
  lanClient,
  remoteServer,
}

enum CookbookViewMode {
  hybrid,
  byCourse,
  byProtein,
  byScenario,
}

enum MainProtein {
  chicken,
  turkey,
  beef,
  pork,
  fish,
  dairy,
  veggie,
}

enum Allergen {
  nuts,
  dairy,
  gluten,
  eggs,
  fishSeafood,
  soy,
}

T _enumByName<T extends Enum>(List<T> values, Object? raw, T fallback) {
  if (raw is String) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
  }
  return fallback;
}

class ProductItem {
  final String id;
  final String nameRu;
  final String nameEn;
  final List<String> aliases;
  final ProductCategory category;
  final double kcalPer100;
  final double proteinPer100;
  final double fatPer100;
  final double carbsPer100;
  final double gramsPerPiece;
  final double gramsPerTbsp;
  final double gramsPerCup;
  final MeasureUnit defaultUnit;
  final bool isPantryDefault;
  final bool isFrequent;
  final int updatedAt;
  final bool deleted;

  const ProductItem({
    required this.id,
    required this.nameRu,
    required this.nameEn,
    this.aliases = const [],
    required this.category,
    required this.kcalPer100,
    required this.proteinPer100,
    required this.fatPer100,
    required this.carbsPer100,
    this.gramsPerPiece = 100,
    this.gramsPerTbsp = 15,
    this.gramsPerCup = 200,
    this.defaultUnit = MeasureUnit.g,
    this.isPantryDefault = false,
    this.isFrequent = false,
    this.updatedAt = 0,
    this.deleted = false,
  });

  String displayName(bool isRu) => isRu ? nameRu : (nameEn.isEmpty ? nameRu : nameEn);

  ProductItem copyWith({
    String? id,
    String? nameRu,
    String? nameEn,
    List<String>? aliases,
    ProductCategory? category,
    double? kcalPer100,
    double? proteinPer100,
    double? fatPer100,
    double? carbsPer100,
    double? gramsPerPiece,
    double? gramsPerTbsp,
    double? gramsPerCup,
    MeasureUnit? defaultUnit,
    bool? isPantryDefault,
    bool? isFrequent,
    int? updatedAt,
    bool? deleted,
  }) =>
      ProductItem(
        id: id ?? this.id,
        nameRu: nameRu ?? this.nameRu,
        nameEn: nameEn ?? this.nameEn,
        aliases: aliases ?? this.aliases,
        category: category ?? this.category,
        kcalPer100: kcalPer100 ?? this.kcalPer100,
        proteinPer100: proteinPer100 ?? this.proteinPer100,
        fatPer100: fatPer100 ?? this.fatPer100,
        carbsPer100: carbsPer100 ?? this.carbsPer100,
        gramsPerPiece: gramsPerPiece ?? this.gramsPerPiece,
        gramsPerTbsp: gramsPerTbsp ?? this.gramsPerTbsp,
        gramsPerCup: gramsPerCup ?? this.gramsPerCup,
        defaultUnit: defaultUnit ?? this.defaultUnit,
        isPantryDefault: isPantryDefault ?? this.isPantryDefault,
        isFrequent: isFrequent ?? this.isFrequent,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameRu': nameRu,
        'nameEn': nameEn,
        'aliases': aliases,
        'category': category.name,
        'kcalPer100': kcalPer100,
        'proteinPer100': proteinPer100,
        'fatPer100': fatPer100,
        'carbsPer100': carbsPer100,
        'gramsPerPiece': gramsPerPiece,
        'gramsPerTbsp': gramsPerTbsp,
        'gramsPerCup': gramsPerCup,
        'defaultUnit': defaultUnit.name,
        'isPantryDefault': isPantryDefault,
        'isFrequent': isFrequent,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory ProductItem.fromJson(Map<String, dynamic> m) => ProductItem(
        id: (m['id'] as String?) ?? '',
        nameRu: (m['nameRu'] as String?) ?? '',
        nameEn: (m['nameEn'] as String?) ?? '',
        aliases: ((m['aliases'] as List?) ?? const []).map((e) => '$e').toList(),
        category: _enumByName(ProductCategory.values, m['category'], ProductCategory.vegetables),
        kcalPer100: (m['kcalPer100'] as num?)?.toDouble() ?? 0,
        proteinPer100: (m['proteinPer100'] as num?)?.toDouble() ?? 0,
        fatPer100: (m['fatPer100'] as num?)?.toDouble() ?? 0,
        carbsPer100: (m['carbsPer100'] as num?)?.toDouble() ?? 0,
        gramsPerPiece: (m['gramsPerPiece'] as num?)?.toDouble() ?? 100,
        gramsPerTbsp: (m['gramsPerTbsp'] as num?)?.toDouble() ?? 15,
        gramsPerCup: (m['gramsPerCup'] as num?)?.toDouble() ?? 200,
        defaultUnit: _enumByName(MeasureUnit.values, m['defaultUnit'], MeasureUnit.g),
        isPantryDefault: (m['isPantryDefault'] as bool?) ?? false,
        isFrequent: (m['isFrequent'] as bool?) ?? false,
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
        deleted: (m['deleted'] as bool?) ?? false,
      );
}

class RecipeIngredient {
  final String id;
  final String? productId;
  final String customName;
  final double amount;
  final MeasureUnit unit;
  final String note;

  const RecipeIngredient({
    required this.id,
    this.productId,
    required this.customName,
    required this.amount,
    this.unit = MeasureUnit.g,
    this.note = '',
  });

  RecipeIngredient copyWith({
    String? id,
    String? productId,
    bool clearProductId = false,
    String? customName,
    double? amount,
    MeasureUnit? unit,
    String? note,
  }) =>
      RecipeIngredient(
        id: id ?? this.id,
        productId: clearProductId ? null : (productId ?? this.productId),
        customName: customName ?? this.customName,
        amount: amount ?? this.amount,
        unit: unit ?? this.unit,
        note: note ?? this.note,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'productId': productId,
        'customName': customName,
        'amount': amount,
        'unit': unit.name,
        'note': note,
      };

  factory RecipeIngredient.fromJson(Map<String, dynamic> m) => RecipeIngredient(
        id: (m['id'] as String?) ?? '',
        productId: m['productId'] as String?,
        customName: (m['customName'] as String?) ?? '',
        amount: (m['amount'] as num?)?.toDouble() ?? 0,
        unit: _enumByName(MeasureUnit.values, m['unit'], MeasureUnit.g),
        note: (m['note'] as String?) ?? '',
      );
}

class Recipe {
  final String id;
  final String title;
  final RecipeCategory category;
  final MainProtein mainProtein;
  final List<Allergen> allergens;
  final List<String> tags;
  final int servings;
  final int prepMinutes;
  final int cookMinutes;
  final int activeMinutes;
  final bool canPrepAhead;
  final List<RecipeIngredient> ingredients;
  final List<String> steps;
  final List<String> chefSecretIds;
  final List<String> substitutions;
  final String imagePath;
  final String note;
  final bool isFavorite;
  final int cookedCount;
  final int? lastCookedAt;
  final String sourceAuthor;
  final bool isPlusPack;
  final String authorMemberId;
  final int createdAt;
  final int updatedAt;
  final bool deleted;

  const Recipe({
    required this.id,
    required this.title,
    this.category = RecipeCategory.mains,
    this.mainProtein = MainProtein.chicken,
    this.allergens = const [],
    this.tags = const [],
    this.servings = 4,
    this.prepMinutes = 15,
    this.cookMinutes = 25,
    int? activeMinutes,
    this.canPrepAhead = false,
    this.ingredients = const [],
    this.steps = const [],
    this.chefSecretIds = const [],
    this.substitutions = const [],
    this.imagePath = '',
    this.note = '',
    this.isFavorite = false,
    this.cookedCount = 0,
    this.lastCookedAt,
    this.sourceAuthor = '',
    this.isPlusPack = false,
    this.authorMemberId = 'mom',
    this.createdAt = 0,
    this.updatedAt = 0,
    this.deleted = false,
  }) : activeMinutes = activeMinutes ?? prepMinutes;

  int get totalMinutes => prepMinutes + cookMinutes;

  Recipe copyWith({
    String? id,
    String? title,
    RecipeCategory? category,
    MainProtein? mainProtein,
    List<Allergen>? allergens,
    List<String>? tags,
    int? servings,
    int? prepMinutes,
    int? cookMinutes,
    int? activeMinutes,
    bool? canPrepAhead,
    List<RecipeIngredient>? ingredients,
    List<String>? steps,
    List<String>? chefSecretIds,
    List<String>? substitutions,
    String? imagePath,
    String? note,
    bool? isFavorite,
    int? cookedCount,
    int? lastCookedAt,
    String? sourceAuthor,
    bool? isPlusPack,
    String? authorMemberId,
    int? createdAt,
    int? updatedAt,
    bool? deleted,
  }) =>
      Recipe(
        id: id ?? this.id,
        title: title ?? this.title,
        category: category ?? this.category,
        mainProtein: mainProtein ?? this.mainProtein,
        allergens: allergens ?? this.allergens,
        tags: tags ?? this.tags,
        servings: servings ?? this.servings,
        prepMinutes: prepMinutes ?? this.prepMinutes,
        cookMinutes: cookMinutes ?? this.cookMinutes,
        activeMinutes: activeMinutes ?? this.activeMinutes,
        canPrepAhead: canPrepAhead ?? this.canPrepAhead,
        ingredients: ingredients ?? this.ingredients,
        steps: steps ?? this.steps,
        chefSecretIds: chefSecretIds ?? this.chefSecretIds,
        substitutions: substitutions ?? this.substitutions,
        imagePath: imagePath ?? this.imagePath,
        note: note ?? this.note,
        isFavorite: isFavorite ?? this.isFavorite,
        cookedCount: cookedCount ?? this.cookedCount,
        lastCookedAt: lastCookedAt ?? this.lastCookedAt,
        sourceAuthor: sourceAuthor ?? this.sourceAuthor,
        isPlusPack: isPlusPack ?? this.isPlusPack,
        authorMemberId: authorMemberId ?? this.authorMemberId,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category.name,
        'mainProtein': mainProtein.name,
        'allergens': allergens.map((e) => e.name).toList(),
        'tags': tags,
        'servings': servings,
        'prepMinutes': prepMinutes,
        'cookMinutes': cookMinutes,
        'activeMinutes': activeMinutes,
        'canPrepAhead': canPrepAhead,
        'ingredients': ingredients.map((e) => e.toJson()).toList(),
        'steps': steps,
        'chefSecretIds': chefSecretIds,
        'substitutions': substitutions,
        'imagePath': imagePath,
        'note': note,
        'isFavorite': isFavorite,
        'cookedCount': cookedCount,
        'lastCookedAt': lastCookedAt,
        'sourceAuthor': sourceAuthor,
        'isPlusPack': isPlusPack,
        'authorMemberId': authorMemberId,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory Recipe.fromJson(Map<String, dynamic> m) {
    final prep = (m['prepMinutes'] as num?)?.toInt() ?? 10;
    return Recipe(
      id: (m['id'] as String?) ?? '',
      title: (m['title'] as String?) ?? '',
      category: _enumByName(RecipeCategory.values, m['category'], RecipeCategory.mains),
      mainProtein: _enumByName(MainProtein.values, m['mainProtein'], MainProtein.chicken),
      allergens: ((m['allergens'] as List?) ?? const [])
          .map((e) => _enumByName(Allergen.values, e, Allergen.dairy))
          .toSet()
          .toList(),
      tags: ((m['tags'] as List?) ?? const []).map((e) => '$e').toList(),
      servings: ((m['servings'] as num?)?.toInt() ?? 4).clamp(1, 30),
      prepMinutes: prep,
      cookMinutes: (m['cookMinutes'] as num?)?.toInt() ?? 20,
      activeMinutes: (m['activeMinutes'] as num?)?.toInt() ?? prep,
      canPrepAhead: (m['canPrepAhead'] as bool?) ?? false,
      ingredients: ((m['ingredients'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RecipeIngredient.fromJson)
          .toList(),
      steps: ((m['steps'] as List?) ?? const []).map((e) => '$e').toList(),
      chefSecretIds:
          ((m['chefSecretIds'] as List?) ?? const []).map((e) => '$e').toList(),
      substitutions:
          ((m['substitutions'] as List?) ?? const []).map((e) => '$e').toList(),
      imagePath: (m['imagePath'] as String?) ?? '',
      note: (m['note'] as String?) ?? '',
      isFavorite: (m['isFavorite'] as bool?) ?? false,
      cookedCount: (m['cookedCount'] as num?)?.toInt() ?? 0,
      lastCookedAt: (m['lastCookedAt'] as num?)?.toInt(),
      sourceAuthor: (m['sourceAuthor'] as String?) ?? '',
      isPlusPack: (m['isPlusPack'] as bool?) ?? false,
      authorMemberId: (m['authorMemberId'] as String?) ?? 'mom',
      createdAt: (m['createdAt'] as num?)?.toInt() ?? 0,
      updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
      deleted: (m['deleted'] as bool?) ?? false,
    );
  }
}

class FamilyMember {
  final String id;
  final String name;
  final String emoji;
  final MemberRole role;
  final bool isFemale;
  final int age;
  final double heightCm;
  final double weightKg;
  final double targetWeightKg;
  final ActivityLevel activity;
  final NutritionGoal goal;
  final int? customDailyKcal;
  final bool isAway;
  final int updatedAt;
  final bool deleted;

  const FamilyMember({
    required this.id,
    required this.name,
    this.emoji = '🍽️',
    this.role = MemberRole.member,
    this.isFemale = true,
    this.age = 35,
    this.heightCm = 168,
    this.weightKg = 68,
    this.targetWeightKg = 62,
    this.activity = ActivityLevel.light,
    this.goal = NutritionGoal.deficit,
    this.customDailyKcal,
    this.isAway = false,
    this.updatedAt = 0,
    this.deleted = false,
  });

  FamilyMember copyWith({
    String? id,
    String? name,
    String? emoji,
    MemberRole? role,
    bool? isFemale,
    int? age,
    double? heightCm,
    double? weightKg,
    double? targetWeightKg,
    ActivityLevel? activity,
    NutritionGoal? goal,
    int? customDailyKcal,
    bool clearCustomDailyKcal = false,
    bool? isAway,
    int? updatedAt,
    bool? deleted,
  }) =>
      FamilyMember(
        id: id ?? this.id,
        name: name ?? this.name,
        emoji: emoji ?? this.emoji,
        role: role ?? this.role,
        isFemale: isFemale ?? this.isFemale,
        age: age ?? this.age,
        heightCm: heightCm ?? this.heightCm,
        weightKg: weightKg ?? this.weightKg,
        targetWeightKg: targetWeightKg ?? this.targetWeightKg,
        activity: activity ?? this.activity,
        goal: goal ?? this.goal,
        customDailyKcal:
            clearCustomDailyKcal ? null : (customDailyKcal ?? this.customDailyKcal),
        isAway: isAway ?? this.isAway,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'role': role.name,
        'isFemale': isFemale,
        'age': age,
        'heightCm': heightCm,
        'weightKg': weightKg,
        'targetWeightKg': targetWeightKg,
        'activity': activity.name,
        'goal': goal.name,
        'customDailyKcal': customDailyKcal,
        'isAway': isAway,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory FamilyMember.fromJson(Map<String, dynamic> m) => FamilyMember(
        id: (m['id'] as String?) ?? '',
        name: (m['name'] as String?) ?? '',
        emoji: (m['emoji'] as String?) ?? '🍽️',
        role: _enumByName(MemberRole.values, m['role'], MemberRole.member),
        isFemale: (m['isFemale'] as bool?) ?? true,
        age: (m['age'] as num?)?.toInt() ?? 35,
        heightCm: (m['heightCm'] as num?)?.toDouble() ?? 168,
        weightKg: (m['weightKg'] as num?)?.toDouble() ?? 68,
        targetWeightKg: (m['targetWeightKg'] as num?)?.toDouble() ?? 62,
        activity: _enumByName(ActivityLevel.values, m['activity'], ActivityLevel.light),
        goal: _enumByName(NutritionGoal.values, m['goal'], NutritionGoal.deficit),
        customDailyKcal: (m['customDailyKcal'] as num?)?.toInt(),
        isAway: (m['isAway'] as bool?) ?? false,
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
        deleted: (m['deleted'] as bool?) ?? false,
      );
}

class WeeklyVote {
  final String id;
  final String memberId;
  final String recipeId;
  final String weekKey;
  final int updatedAt;
  final bool deleted;

  const WeeklyVote({
    required this.id,
    required this.memberId,
    required this.recipeId,
    required this.weekKey,
    this.updatedAt = 0,
    this.deleted = false,
  });

  WeeklyVote copyWith({
    String? id,
    String? memberId,
    String? recipeId,
    String? weekKey,
    int? updatedAt,
    bool? deleted,
  }) =>
      WeeklyVote(
        id: id ?? this.id,
        memberId: memberId ?? this.memberId,
        recipeId: recipeId ?? this.recipeId,
        weekKey: weekKey ?? this.weekKey,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'memberId': memberId,
        'recipeId': recipeId,
        'weekKey': weekKey,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory WeeklyVote.fromJson(Map<String, dynamic> m) => WeeklyVote(
        id: (m['id'] as String?) ?? '',
        memberId: (m['memberId'] as String?) ?? '',
        recipeId: (m['recipeId'] as String?) ?? '',
        weekKey: (m['weekKey'] as String?) ?? '',
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
        deleted: (m['deleted'] as bool?) ?? false,
      );
}

class MealSlot {
  final String id;
  final String weekKey;
  final int dayIndex;
  final MealType mealType;
  final String recipeId;
  final int servings;
  final String note;
  final int cookForDays;
  final bool isLeftover;
  final int updatedAt;
  final bool deleted;

  const MealSlot({
    required this.id,
    required this.weekKey,
    required this.dayIndex,
    required this.mealType,
    required this.recipeId,
    this.servings = 4,
    this.note = '',
    this.cookForDays = 1,
    this.isLeftover = false,
    this.updatedAt = 0,
    this.deleted = false,
  });

  MealSlot copyWith({
    String? id,
    String? weekKey,
    int? dayIndex,
    MealType? mealType,
    String? recipeId,
    int? servings,
    String? note,
    int? cookForDays,
    bool? isLeftover,
    int? updatedAt,
    bool? deleted,
  }) =>
      MealSlot(
        id: id ?? this.id,
        weekKey: weekKey ?? this.weekKey,
        dayIndex: dayIndex ?? this.dayIndex,
        mealType: mealType ?? this.mealType,
        recipeId: recipeId ?? this.recipeId,
        servings: servings ?? this.servings,
        note: note ?? this.note,
        cookForDays: cookForDays ?? this.cookForDays,
        isLeftover: isLeftover ?? this.isLeftover,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'weekKey': weekKey,
        'dayIndex': dayIndex,
        'mealType': mealType.name,
        'recipeId': recipeId,
        'servings': servings,
        'note': note,
        'cookForDays': cookForDays,
        'isLeftover': isLeftover,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory MealSlot.fromJson(Map<String, dynamic> m) => MealSlot(
        id: (m['id'] as String?) ?? '',
        weekKey: (m['weekKey'] as String?) ?? '',
        dayIndex: ((m['dayIndex'] as num?)?.toInt() ?? 0).clamp(0, 6),
        mealType: _enumByName(MealType.values, m['mealType'], MealType.dinner),
        recipeId: (m['recipeId'] as String?) ?? '',
        servings: ((m['servings'] as num?)?.toInt() ?? 4).clamp(1, 60),
        note: (m['note'] as String?) ?? '',
        cookForDays: ((m['cookForDays'] as num?)?.toInt() ?? 1).clamp(1, 7),
        isLeftover: (m['isLeftover'] as bool?) ?? false,
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
        deleted: (m['deleted'] as bool?) ?? false,
      );
}

class ShoppingItem {
  final String id;
  final String weekKey;
  final String name;
  final ProductCategory category;
  final double amount;
  final MeasureUnit unit;
  final bool isChecked;
  final bool isManual;
  final List<String> fromRecipes;
  final int updatedAt;
  final bool deleted;

  const ShoppingItem({
    required this.id,
    required this.weekKey,
    required this.name,
    required this.category,
    required this.amount,
    required this.unit,
    this.isChecked = false,
    this.isManual = false,
    this.fromRecipes = const [],
    this.updatedAt = 0,
    this.deleted = false,
  });

  ShoppingItem copyWith({
    String? id,
    String? weekKey,
    String? name,
    ProductCategory? category,
    double? amount,
    MeasureUnit? unit,
    bool? isChecked,
    bool? isManual,
    List<String>? fromRecipes,
    int? updatedAt,
    bool? deleted,
  }) =>
      ShoppingItem(
        id: id ?? this.id,
        weekKey: weekKey ?? this.weekKey,
        name: name ?? this.name,
        category: category ?? this.category,
        amount: amount ?? this.amount,
        unit: unit ?? this.unit,
        isChecked: isChecked ?? this.isChecked,
        isManual: isManual ?? this.isManual,
        fromRecipes: fromRecipes ?? this.fromRecipes,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'weekKey': weekKey,
        'name': name,
        'category': category.name,
        'amount': amount,
        'unit': unit.name,
        'isChecked': isChecked,
        'isManual': isManual,
        'fromRecipes': fromRecipes,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory ShoppingItem.fromJson(Map<String, dynamic> m) => ShoppingItem(
        id: (m['id'] as String?) ?? '',
        weekKey: (m['weekKey'] as String?) ?? '',
        name: (m['name'] as String?) ?? '',
        category: _enumByName(ProductCategory.values, m['category'], ProductCategory.vegetables),
        amount: (m['amount'] as num?)?.toDouble() ?? 1,
        unit: _enumByName(MeasureUnit.values, m['unit'], MeasureUnit.pcs),
        isChecked: (m['isChecked'] as bool?) ?? false,
        isManual: (m['isManual'] as bool?) ?? false,
        fromRecipes: ((m['fromRecipes'] as List?) ?? const []).map((e) => '$e').toList(),
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
        deleted: (m['deleted'] as bool?) ?? false,
      );
}

class ShoppingCheckFlag {
  final String id;
  final bool checked;
  final String checkedBy;
  final int updatedAt;

  const ShoppingCheckFlag({
    required this.id,
    required this.checked,
    this.checkedBy = '',
    required this.updatedAt,
  });

  ShoppingCheckFlag copyWith({
    String? id,
    bool? checked,
    String? checkedBy,
    int? updatedAt,
  }) =>
      ShoppingCheckFlag(
        id: id ?? this.id,
        checked: checked ?? this.checked,
        checkedBy: checkedBy ?? this.checkedBy,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'checked': checked,
        'checkedBy': checkedBy,
        'updatedAt': updatedAt,
      };

  factory ShoppingCheckFlag.fromJson(Map<String, dynamic> m) => ShoppingCheckFlag(
        id: (m['id'] as String?) ?? '',
        checked: (m['checked'] as bool?) ?? false,
        checkedBy: (m['checkedBy'] as String?) ?? '',
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
      );
}

class WeightEntry {
  final String id;
  final String memberId;
  final String dateIso;
  final double weightKg;
  final String note;
  final int updatedAt;
  final bool deleted;

  const WeightEntry({
    required this.id,
    required this.memberId,
    required this.dateIso,
    required this.weightKg,
    this.note = '',
    this.updatedAt = 0,
    this.deleted = false,
  });

  WeightEntry copyWith({
    String? id,
    String? memberId,
    String? dateIso,
    double? weightKg,
    String? note,
    int? updatedAt,
    bool? deleted,
  }) =>
      WeightEntry(
        id: id ?? this.id,
        memberId: memberId ?? this.memberId,
        dateIso: dateIso ?? this.dateIso,
        weightKg: weightKg ?? this.weightKg,
        note: note ?? this.note,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'memberId': memberId,
        'dateIso': dateIso,
        'weightKg': weightKg,
        'note': note,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory WeightEntry.fromJson(Map<String, dynamic> m) => WeightEntry(
        id: (m['id'] as String?) ?? '',
        memberId: (m['memberId'] as String?) ?? '',
        dateIso: (m['dateIso'] as String?) ?? '',
        weightKg: (m['weightKg'] as num?)?.toDouble() ?? 0,
        note: (m['note'] as String?) ?? '',
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
        deleted: (m['deleted'] as bool?) ?? false,
      );
}

class SyncConfig {
  final SyncMode mode;
  final String familyCode;
  final String serverUrl;
  final int lanPort;
  final bool autoSync;
  final int lastSyncAt;
  final String lastSyncError;

  const SyncConfig({
    this.mode = SyncMode.offline,
    this.familyCode = '',
    this.serverUrl = '',
    this.lanPort = 18550,
    this.autoSync = true,
    this.lastSyncAt = 0,
    this.lastSyncError = '',
  });

  SyncConfig copyWith({
    SyncMode? mode,
    String? familyCode,
    String? serverUrl,
    int? lanPort,
    bool? autoSync,
    int? lastSyncAt,
    String? lastSyncError,
  }) =>
      SyncConfig(
        mode: mode ?? this.mode,
        familyCode: familyCode ?? this.familyCode,
        serverUrl: serverUrl ?? this.serverUrl,
        lanPort: lanPort ?? this.lanPort,
        autoSync: autoSync ?? this.autoSync,
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
        lastSyncError: lastSyncError ?? this.lastSyncError,
      );

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'familyCode': familyCode,
        'serverUrl': serverUrl,
        'lanPort': lanPort,
        'autoSync': autoSync,
        'lastSyncAt': lastSyncAt,
        'lastSyncError': lastSyncError,
      };

  factory SyncConfig.fromJson(Map<String, dynamic> m) => SyncConfig(
        mode: _enumByName(SyncMode.values, m['mode'], SyncMode.offline),
        familyCode: (m['familyCode'] as String?) ?? '',
        serverUrl: (m['serverUrl'] as String?) ?? '',
        lanPort: (m['lanPort'] as num?)?.toInt() ?? 18550,
        autoSync: (m['autoSync'] as bool?) ?? true,
        lastSyncAt: (m['lastSyncAt'] as num?)?.toInt() ?? 0,
        lastSyncError: (m['lastSyncError'] as String?) ?? '',
      );
}

class CulinarySecret {
  final String id;
  final String title;
  final String topic;
  final String shortRule;
  final String details;
  final String sourceAuthor;
  final List<String> relatedRecipeIds;
  final bool isPlusPack;

  const CulinarySecret({
    required this.id,
    required this.title,
    required this.topic,
    required this.shortRule,
    required this.details,
    this.sourceAuthor = '',
    this.relatedRecipeIds = const [],
    this.isPlusPack = true,
  });
}

class HolidayTask {
  final String id;
  final int dayOffset;
  final String title;
  final String assigneeMemberId;
  final bool done;
  final String? recipeId;

  const HolidayTask({
    required this.id,
    required this.dayOffset,
    required this.title,
    this.assigneeMemberId = 'mom',
    this.done = false,
    this.recipeId,
  });

  HolidayTask copyWith({
    String? id,
    int? dayOffset,
    String? title,
    String? assigneeMemberId,
    bool? done,
    String? recipeId,
  }) =>
      HolidayTask(
        id: id ?? this.id,
        dayOffset: dayOffset ?? this.dayOffset,
        title: title ?? this.title,
        assigneeMemberId: assigneeMemberId ?? this.assigneeMemberId,
        done: done ?? this.done,
        recipeId: recipeId ?? this.recipeId,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'dayOffset': dayOffset,
        'title': title,
        'assigneeMemberId': assigneeMemberId,
        'done': done,
        'recipeId': recipeId,
      };

  factory HolidayTask.fromJson(Map<String, dynamic> m) => HolidayTask(
        id: (m['id'] as String?) ?? '',
        dayOffset: ((m['dayOffset'] as num?)?.toInt() ?? 0).clamp(-2, 0),
        title: (m['title'] as String?) ?? '',
        assigneeMemberId: (m['assigneeMemberId'] as String?) ?? 'mom',
        done: (m['done'] as bool?) ?? false,
        recipeId: m['recipeId'] as String?,
      );
}

class HolidayPlan {
  final String eventTitle;
  final int adultsCount;
  final int kidsCount;
  final List<Allergen> excludedAllergens;
  final bool budgetMode;
  final List<String> selectedRecipeIds;
  final List<HolidayTask> tasks;
  final int updatedAt;

  const HolidayPlan({
    this.eventTitle = 'Праздничный стол',
    this.adultsCount = 4,
    this.kidsCount = 2,
    this.excludedAllergens = const [],
    this.budgetMode = false,
    this.selectedRecipeIds = const [],
    this.tasks = const [],
    this.updatedAt = 0,
  });

  int get totalGuests => adultsCount + kidsCount;

  HolidayPlan copyWith({
    String? eventTitle,
    int? adultsCount,
    int? kidsCount,
    List<Allergen>? excludedAllergens,
    bool? budgetMode,
    List<String>? selectedRecipeIds,
    List<HolidayTask>? tasks,
    int? updatedAt,
  }) =>
      HolidayPlan(
        eventTitle: eventTitle ?? this.eventTitle,
        adultsCount: adultsCount ?? this.adultsCount,
        kidsCount: kidsCount ?? this.kidsCount,
        excludedAllergens: excludedAllergens ?? this.excludedAllergens,
        budgetMode: budgetMode ?? this.budgetMode,
        selectedRecipeIds: selectedRecipeIds ?? this.selectedRecipeIds,
        tasks: tasks ?? this.tasks,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'eventTitle': eventTitle,
        'adultsCount': adultsCount,
        'kidsCount': kidsCount,
        'excludedAllergens': excludedAllergens.map((e) => e.name).toList(),
        'budgetMode': budgetMode,
        'selectedRecipeIds': selectedRecipeIds,
        'tasks': tasks.map((e) => e.toJson()).toList(),
        'updatedAt': updatedAt,
      };

  factory HolidayPlan.fromJson(Map<String, dynamic> m) => HolidayPlan(
        eventTitle: (m['eventTitle'] as String?) ?? 'Праздничный стол',
        adultsCount: ((m['adultsCount'] as num?)?.toInt() ?? 4).clamp(1, 40),
        kidsCount: ((m['kidsCount'] as num?)?.toInt() ?? 2).clamp(0, 30),
        excludedAllergens: ((m['excludedAllergens'] as List?) ?? const [])
            .map((e) => _enumByName(Allergen.values, e, Allergen.nuts))
            .toSet()
            .toList(),
        budgetMode: (m['budgetMode'] as bool?) ?? false,
        selectedRecipeIds:
            ((m['selectedRecipeIds'] as List?) ?? const []).map((e) => '$e').toList(),
        tasks: ((m['tasks'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(HolidayTask.fromJson)
            .toList(),
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
      );
}

class PublishedCookbookRecord {
  final String code;
  final String editToken;
  final String title;
  final String authorName;
  final String description;
  final int recipeCount;
  final bool isPublic;
  final String shareUrl;
  final int updatedAt;

  const PublishedCookbookRecord({
    required this.code,
    required this.editToken,
    required this.title,
    this.authorName = '',
    this.description = '',
    this.recipeCount = 0,
    this.isPublic = false,
    this.shareUrl = '',
    this.updatedAt = 0,
  });

  PublishedCookbookRecord copyWith({
    String? code,
    String? editToken,
    String? title,
    String? authorName,
    String? description,
    int? recipeCount,
    bool? isPublic,
    String? shareUrl,
    int? updatedAt,
  }) =>
      PublishedCookbookRecord(
        code: code ?? this.code,
        editToken: editToken ?? this.editToken,
        title: title ?? this.title,
        authorName: authorName ?? this.authorName,
        description: description ?? this.description,
        recipeCount: recipeCount ?? this.recipeCount,
        isPublic: isPublic ?? this.isPublic,
        shareUrl: shareUrl ?? this.shareUrl,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'code': code,
        'editToken': editToken,
        'title': title,
        'authorName': authorName,
        'description': description,
        'recipeCount': recipeCount,
        'isPublic': isPublic,
        'shareUrl': shareUrl,
        'updatedAt': updatedAt,
      };

  factory PublishedCookbookRecord.fromJson(Map<String, dynamic> m) =>
      PublishedCookbookRecord(
        code: (m['code'] as String?) ?? '',
        editToken: (m['editToken'] as String?) ?? '',
        title: (m['title'] as String?) ?? '',
        authorName: (m['authorName'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        recipeCount: (m['recipeCount'] as num?)?.toInt() ?? 0,
        isPublic: (m['isPublic'] as bool?) ?? false,
        shareUrl: (m['shareUrl'] as String?) ?? '',
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
      );
}

class FamilyStoreState {
  final int schemaVersion;
  final String lang;
  final String activeMemberId;
  final bool memberSelected;
  final String currentWeekKey;
  final bool hidePantryInShopping;
  final int lastUpdateCheckTs;
  final CookbookViewMode cookbookViewMode;
  final bool supporterUnlocked;
  final String supporterKind;
  final int supporterUpdatedAt;
  final HolidayPlan holidayPlan;
  final int extraGuestServings;
  final int extraGuestUpdatedAt;
  final List<ProductItem> products;
  final List<Recipe> recipes;
  final List<FamilyMember> members;
  final List<WeeklyVote> votes;
  final List<MealSlot> mealSlots;
  final List<ShoppingItem> shoppingManualItems;
  final Map<String, ShoppingCheckFlag> shoppingCheckFlags;
  final List<WeightEntry> weightLog;
  final SyncConfig syncConfig;
  final int themeSeedColor;
  final double recipeDialogWidth;
  final double recipeDialogHeight;
  final List<PublishedCookbookRecord> publishedBooks;
  final int updatedAt;

  const FamilyStoreState({
    this.schemaVersion = 2,
    this.lang = 'ru',
    this.activeMemberId = 'mom',
    this.memberSelected = false,
    this.currentWeekKey = '2026-W50',
    this.hidePantryInShopping = true,
    this.lastUpdateCheckTs = 0,
    this.cookbookViewMode = CookbookViewMode.hybrid,
    this.supporterUnlocked = false,
    this.supporterKind = '',
    this.supporterUpdatedAt = 0,
    this.holidayPlan = const HolidayPlan(),
    this.extraGuestServings = 0,
    this.extraGuestUpdatedAt = 0,
    this.products = const [],
    this.recipes = const [],
    this.members = const [],
    this.votes = const [],
    this.mealSlots = const [],
    this.shoppingManualItems = const [],
    this.shoppingCheckFlags = const {},
    this.weightLog = const [],
    this.syncConfig = const SyncConfig(),
    this.themeSeedColor = 0,
    this.recipeDialogWidth = 0,
    this.recipeDialogHeight = 0,
    this.publishedBooks = const [],
    this.updatedAt = 0,
  });

  int get familyBaseServings =>
      members.where((m) => !m.deleted && !m.isAway).length.clamp(1, 30);

  int get effectiveBaseServings =>
      (familyBaseServings + extraGuestServings).clamp(1, 40);

  FamilyStoreState copyWith({
    int? schemaVersion,
    String? lang,
    String? activeMemberId,
    bool? memberSelected,
    String? currentWeekKey,
    bool? hidePantryInShopping,
    int? lastUpdateCheckTs,
    CookbookViewMode? cookbookViewMode,
    bool? supporterUnlocked,
    String? supporterKind,
    int? supporterUpdatedAt,
    HolidayPlan? holidayPlan,
    int? extraGuestServings,
    int? extraGuestUpdatedAt,
    List<ProductItem>? products,
    List<Recipe>? recipes,
    List<FamilyMember>? members,
    List<WeeklyVote>? votes,
    List<MealSlot>? mealSlots,
    List<ShoppingItem>? shoppingManualItems,
    Map<String, ShoppingCheckFlag>? shoppingCheckFlags,
    List<WeightEntry>? weightLog,
    SyncConfig? syncConfig,
    int? themeSeedColor,
    double? recipeDialogWidth,
    double? recipeDialogHeight,
    List<PublishedCookbookRecord>? publishedBooks,
    int? updatedAt,
  }) =>
      FamilyStoreState(
        schemaVersion: schemaVersion ?? this.schemaVersion,
        lang: lang ?? this.lang,
        activeMemberId: activeMemberId ?? this.activeMemberId,
        memberSelected: memberSelected ?? this.memberSelected,
        currentWeekKey: currentWeekKey ?? this.currentWeekKey,
        hidePantryInShopping: hidePantryInShopping ?? this.hidePantryInShopping,
        lastUpdateCheckTs: lastUpdateCheckTs ?? this.lastUpdateCheckTs,
        cookbookViewMode: cookbookViewMode ?? this.cookbookViewMode,
        supporterUnlocked: supporterUnlocked ?? this.supporterUnlocked,
        supporterKind: supporterKind ?? this.supporterKind,
        supporterUpdatedAt: supporterUpdatedAt ?? this.supporterUpdatedAt,
        holidayPlan: holidayPlan ?? this.holidayPlan,
        extraGuestServings: extraGuestServings ?? this.extraGuestServings,
        extraGuestUpdatedAt: extraGuestUpdatedAt ?? this.extraGuestUpdatedAt,
        products: products ?? this.products,
        recipes: recipes ?? this.recipes,
        members: members ?? this.members,
        votes: votes ?? this.votes,
        mealSlots: mealSlots ?? this.mealSlots,
        shoppingManualItems: shoppingManualItems ?? this.shoppingManualItems,
        shoppingCheckFlags: shoppingCheckFlags ?? this.shoppingCheckFlags,
        weightLog: weightLog ?? this.weightLog,
        syncConfig: syncConfig ?? this.syncConfig,
        themeSeedColor: themeSeedColor ?? this.themeSeedColor,
        recipeDialogWidth: recipeDialogWidth ?? this.recipeDialogWidth,
        recipeDialogHeight: recipeDialogHeight ?? this.recipeDialogHeight,
        publishedBooks: publishedBooks ?? this.publishedBooks,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  /// Produces the shared family snapshot safe for cross-device sync
  /// (excludes per-device local UI/transport settings).
  Map<String, dynamic> toSyncPayloadJson() => {
        'schemaVersion': schemaVersion,
        'supporterUnlocked': supporterUnlocked,
        'supporterKind': supporterKind,
        'supporterUpdatedAt': supporterUpdatedAt,
        'holidayPlan': holidayPlan.toJson(),
        'extraGuestServings': extraGuestServings,
        'extraGuestUpdatedAt': extraGuestUpdatedAt,
        'products': products.map((e) => e.toJson()).toList(),
        'recipes': recipes.map((e) => e.toJson()).toList(),
        'members': members.map((e) => e.toJson()).toList(),
        'votes': votes.map((e) => e.toJson()).toList(),
        'mealSlots': mealSlots.map((e) => e.toJson()).toList(),
        'shoppingManualItems': shoppingManualItems.map((e) => e.toJson()).toList(),
        'shoppingCheckFlags':
            shoppingCheckFlags.map((k, v) => MapEntry(k, v.toJson())),
        'weightLog': weightLog.map((e) => e.toJson()).toList(),
        'updatedAt': updatedAt,
      };

  Map<String, dynamic> toJson() => {
        ...toSyncPayloadJson(),
        'lang': lang,
        'activeMemberId': activeMemberId,
        'memberSelected': memberSelected,
        'currentWeekKey': currentWeekKey,
        'hidePantryInShopping': hidePantryInShopping,
        'lastUpdateCheckTs': lastUpdateCheckTs,
        'cookbookViewMode': cookbookViewMode.name,
        'syncConfig': syncConfig.toJson(),
        'themeSeedColor': themeSeedColor,
        'recipeDialogWidth': recipeDialogWidth,
        'recipeDialogHeight': recipeDialogHeight,
        'publishedBooks': publishedBooks.map((e) => e.toJson()).toList(),
      };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory FamilyStoreState.fromJson(Map<String, dynamic> m) {
    final flagsRaw = (m['shoppingCheckFlags'] as Map<String, dynamic>?) ?? const {};
    final flags = <String, ShoppingCheckFlag>{};
    for (final entry in flagsRaw.entries) {
      if (entry.value is Map<String, dynamic>) {
        flags[entry.key] =
            ShoppingCheckFlag.fromJson(entry.value as Map<String, dynamic>);
      }
    }
    return FamilyStoreState(
      schemaVersion: (m['schemaVersion'] as num?)?.toInt() ?? 2,
      lang: (m['lang'] as String?) ?? 'ru',
      activeMemberId: (m['activeMemberId'] as String?) ?? 'mom',
      memberSelected: (m['memberSelected'] as bool?) ?? false,
      currentWeekKey: (m['currentWeekKey'] as String?) ?? '2026-W50',
      hidePantryInShopping: (m['hidePantryInShopping'] as bool?) ?? true,
      lastUpdateCheckTs: (m['lastUpdateCheckTs'] as num?)?.toInt() ?? 0,
      cookbookViewMode: _enumByName(
        CookbookViewMode.values,
        m['cookbookViewMode'],
        CookbookViewMode.hybrid,
      ),
      supporterUnlocked: (m['supporterUnlocked'] as bool?) ?? false,
      supporterKind: (m['supporterKind'] as String?) ?? '',
      supporterUpdatedAt: (m['supporterUpdatedAt'] as num?)?.toInt() ?? 0,
      holidayPlan: m['holidayPlan'] is Map<String, dynamic>
          ? HolidayPlan.fromJson(m['holidayPlan'] as Map<String, dynamic>)
          : const HolidayPlan(),
      extraGuestServings:
          ((m['extraGuestServings'] as num?)?.toInt() ?? 0).clamp(0, 20),
      extraGuestUpdatedAt: (m['extraGuestUpdatedAt'] as num?)?.toInt() ?? 0,
      products: ((m['products'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ProductItem.fromJson)
          .toList(),
      recipes: ((m['recipes'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Recipe.fromJson)
          .toList(),
      members: ((m['members'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(FamilyMember.fromJson)
          .toList(),
      votes: ((m['votes'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(WeeklyVote.fromJson)
          .toList(),
      mealSlots: ((m['mealSlots'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MealSlot.fromJson)
          .toList(),
      shoppingManualItems: ((m['shoppingManualItems'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ShoppingItem.fromJson)
          .toList(),
      shoppingCheckFlags: flags,
      weightLog: ((m['weightLog'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(WeightEntry.fromJson)
          .toList(),
      syncConfig: m['syncConfig'] is Map<String, dynamic>
          ? SyncConfig.fromJson(m['syncConfig'] as Map<String, dynamic>)
          : const SyncConfig(),
      themeSeedColor: (m['themeSeedColor'] as num?)?.toInt() ?? 0,
      recipeDialogWidth: (m['recipeDialogWidth'] as num?)?.toDouble() ?? 0,
      recipeDialogHeight: (m['recipeDialogHeight'] as num?)?.toDouble() ?? 0,
      publishedBooks: ((m['publishedBooks'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PublishedCookbookRecord.fromJson)
          .where((b) => b.code.isNotEmpty)
          .toList(),
      updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}
