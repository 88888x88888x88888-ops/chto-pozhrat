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
  lanHub,
  lanClient,
  remoteServer,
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
  final List<String> tags;
  final int servings;
  final int prepMinutes;
  final int cookMinutes;
  final List<RecipeIngredient> ingredients;
  final List<String> steps;
  final String note;
  final bool isFavorite;
  final String authorMemberId;
  final int createdAt;
  final int updatedAt;
  final bool deleted;

  const Recipe({
    required this.id,
    required this.title,
    this.category = RecipeCategory.mains,
    this.tags = const [],
    this.servings = 4,
    this.prepMinutes = 15,
    this.cookMinutes = 25,
    this.ingredients = const [],
    this.steps = const [],
    this.note = '',
    this.isFavorite = false,
    this.authorMemberId = 'mom',
    this.createdAt = 0,
    this.updatedAt = 0,
    this.deleted = false,
  });

  int get totalMinutes => prepMinutes + cookMinutes;

  Recipe copyWith({
    String? id,
    String? title,
    RecipeCategory? category,
    List<String>? tags,
    int? servings,
    int? prepMinutes,
    int? cookMinutes,
    List<RecipeIngredient>? ingredients,
    List<String>? steps,
    String? note,
    bool? isFavorite,
    String? authorMemberId,
    int? createdAt,
    int? updatedAt,
    bool? deleted,
  }) =>
      Recipe(
        id: id ?? this.id,
        title: title ?? this.title,
        category: category ?? this.category,
        tags: tags ?? this.tags,
        servings: servings ?? this.servings,
        prepMinutes: prepMinutes ?? this.prepMinutes,
        cookMinutes: cookMinutes ?? this.cookMinutes,
        ingredients: ingredients ?? this.ingredients,
        steps: steps ?? this.steps,
        note: note ?? this.note,
        isFavorite: isFavorite ?? this.isFavorite,
        authorMemberId: authorMemberId ?? this.authorMemberId,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category.name,
        'tags': tags,
        'servings': servings,
        'prepMinutes': prepMinutes,
        'cookMinutes': cookMinutes,
        'ingredients': ingredients.map((e) => e.toJson()).toList(),
        'steps': steps,
        'note': note,
        'isFavorite': isFavorite,
        'authorMemberId': authorMemberId,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory Recipe.fromJson(Map<String, dynamic> m) => Recipe(
        id: (m['id'] as String?) ?? '',
        title: (m['title'] as String?) ?? '',
        category: _enumByName(RecipeCategory.values, m['category'], RecipeCategory.mains),
        tags: ((m['tags'] as List?) ?? const []).map((e) => '$e').toList(),
        servings: ((m['servings'] as num?)?.toInt() ?? 4).clamp(1, 30),
        prepMinutes: (m['prepMinutes'] as num?)?.toInt() ?? 10,
        cookMinutes: (m['cookMinutes'] as num?)?.toInt() ?? 20,
        ingredients: ((m['ingredients'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(RecipeIngredient.fromJson)
            .toList(),
        steps: ((m['steps'] as List?) ?? const []).map((e) => '$e').toList(),
        note: (m['note'] as String?) ?? '',
        isFavorite: (m['isFavorite'] as bool?) ?? false,
        authorMemberId: (m['authorMemberId'] as String?) ?? 'mom',
        createdAt: (m['createdAt'] as num?)?.toInt() ?? 0,
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
        deleted: (m['deleted'] as bool?) ?? false,
      );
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
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory MealSlot.fromJson(Map<String, dynamic> m) => MealSlot(
        id: (m['id'] as String?) ?? '',
        weekKey: (m['weekKey'] as String?) ?? '',
        dayIndex: ((m['dayIndex'] as num?)?.toInt() ?? 0).clamp(0, 6),
        mealType: _enumByName(MealType.values, m['mealType'], MealType.dinner),
        recipeId: (m['recipeId'] as String?) ?? '',
        servings: ((m['servings'] as num?)?.toInt() ?? 4).clamp(1, 30),
        note: (m['note'] as String?) ?? '',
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
  final int updatedAt;

  const ShoppingCheckFlag({
    required this.id,
    required this.checked,
    required this.updatedAt,
  });

  ShoppingCheckFlag copyWith({String? id, bool? checked, int? updatedAt}) =>
      ShoppingCheckFlag(
        id: id ?? this.id,
        checked: checked ?? this.checked,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'checked': checked,
        'updatedAt': updatedAt,
      };

  factory ShoppingCheckFlag.fromJson(Map<String, dynamic> m) => ShoppingCheckFlag(
        id: (m['id'] as String?) ?? '',
        checked: (m['checked'] as bool?) ?? false,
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
    this.familyCode = '742819',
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
        familyCode: (m['familyCode'] as String?) ?? '742819',
        serverUrl: (m['serverUrl'] as String?) ?? '',
        lanPort: (m['lanPort'] as num?)?.toInt() ?? 18550,
        autoSync: (m['autoSync'] as bool?) ?? true,
        lastSyncAt: (m['lastSyncAt'] as num?)?.toInt() ?? 0,
        lastSyncError: (m['lastSyncError'] as String?) ?? '',
      );
}

class FamilyStoreState {
  final int schemaVersion;
  final String lang;
  final String activeMemberId;
  final String currentWeekKey;
  final bool hidePantryInShopping;
  final int lastUpdateCheckTs;
  final List<ProductItem> products;
  final List<Recipe> recipes;
  final List<FamilyMember> members;
  final List<WeeklyVote> votes;
  final List<MealSlot> mealSlots;
  final List<ShoppingItem> shoppingManualItems;
  final Map<String, ShoppingCheckFlag> shoppingCheckFlags;
  final List<WeightEntry> weightLog;
  final SyncConfig syncConfig;
  final int updatedAt;

  const FamilyStoreState({
    this.schemaVersion = 1,
    this.lang = 'ru',
    this.activeMemberId = 'mom',
    this.currentWeekKey = '2026-W50',
    this.hidePantryInShopping = true,
    this.lastUpdateCheckTs = 0,
    this.products = const [],
    this.recipes = const [],
    this.members = const [],
    this.votes = const [],
    this.mealSlots = const [],
    this.shoppingManualItems = const [],
    this.shoppingCheckFlags = const {},
    this.weightLog = const [],
    this.syncConfig = const SyncConfig(),
    this.updatedAt = 0,
  });

  FamilyStoreState copyWith({
    int? schemaVersion,
    String? lang,
    String? activeMemberId,
    String? currentWeekKey,
    bool? hidePantryInShopping,
    int? lastUpdateCheckTs,
    List<ProductItem>? products,
    List<Recipe>? recipes,
    List<FamilyMember>? members,
    List<WeeklyVote>? votes,
    List<MealSlot>? mealSlots,
    List<ShoppingItem>? shoppingManualItems,
    Map<String, ShoppingCheckFlag>? shoppingCheckFlags,
    List<WeightEntry>? weightLog,
    SyncConfig? syncConfig,
    int? updatedAt,
  }) =>
      FamilyStoreState(
        schemaVersion: schemaVersion ?? this.schemaVersion,
        lang: lang ?? this.lang,
        activeMemberId: activeMemberId ?? this.activeMemberId,
        currentWeekKey: currentWeekKey ?? this.currentWeekKey,
        hidePantryInShopping: hidePantryInShopping ?? this.hidePantryInShopping,
        lastUpdateCheckTs: lastUpdateCheckTs ?? this.lastUpdateCheckTs,
        products: products ?? this.products,
        recipes: recipes ?? this.recipes,
        members: members ?? this.members,
        votes: votes ?? this.votes,
        mealSlots: mealSlots ?? this.mealSlots,
        shoppingManualItems: shoppingManualItems ?? this.shoppingManualItems,
        shoppingCheckFlags: shoppingCheckFlags ?? this.shoppingCheckFlags,
        weightLog: weightLog ?? this.weightLog,
        syncConfig: syncConfig ?? this.syncConfig,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  /// Produces the shared family snapshot safe for cross-device sync
  /// (excludes per-device local UI/transport settings).
  Map<String, dynamic> toSyncPayloadJson() => {
        'schemaVersion': schemaVersion,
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
        'currentWeekKey': currentWeekKey,
        'hidePantryInShopping': hidePantryInShopping,
        'lastUpdateCheckTs': lastUpdateCheckTs,
        'syncConfig': syncConfig.toJson(),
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
      schemaVersion: (m['schemaVersion'] as num?)?.toInt() ?? 1,
      lang: (m['lang'] as String?) ?? 'ru',
      activeMemberId: (m['activeMemberId'] as String?) ?? 'mom',
      currentWeekKey: (m['currentWeekKey'] as String?) ?? '2026-W50',
      hidePantryInShopping: (m['hidePantryInShopping'] as bool?) ?? true,
      lastUpdateCheckTs: (m['lastUpdateCheckTs'] as num?)?.toInt() ?? 0,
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
      updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}
