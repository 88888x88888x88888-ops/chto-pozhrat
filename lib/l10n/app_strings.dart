import '../models/models.dart';

class S {
  final bool isRu;
  const S(this.isRu);

  String get appTitle => isRu ? 'Что пожрать?' : "What's to Eat?";
  String get appTagline => isRu
      ? 'Семейное меню, рецепты, КБЖУ и список покупок'
      : 'Family Menu, Recipes, KBJU & Shopping';

  // Nav tabs
  String get navRecipes => isRu ? 'Рецепты' : 'Recipes';
  String get navPlanner => isRu ? 'Меню недели' : 'Week Menu';
  String get navShopping => isRu ? 'Чё купила?' : 'Shopping';
  String get navKbju => isRu ? 'КБЖУ и вес' : 'KBJU & Weight';
  String get navFamily => isRu ? 'Семья и синхр.' : 'Family & Sync';

  // Common actions
  String get add => isRu ? 'Добавить' : 'Add';
  String get save => isRu ? 'Сохранить' : 'Save';
  String get cancel => isRu ? 'Отмена' : 'Cancel';
  String get delete => isRu ? 'Удалить' : 'Delete';
  String get edit => isRu ? 'Изменить' : 'Edit';
  String get search => isRu ? 'Поиск рецепта или продукта...' : 'Search recipe or ingredient...';
  String get all => isRu ? 'Все' : 'All';
  String get minShort => isRu ? 'мин' : 'min';
  String get kcal => isRu ? 'ккал' : 'kcal';
  String get protShort => isRu ? 'Б' : 'P';
  String get fatShort => isRu ? 'Ж' : 'F';
  String get carbShort => isRu ? 'У' : 'C';
  String get servingsWord => isRu ? 'порц.' : 'serv.';

  // Recipes & Smart Paste
  String get newRecipe => isRu ? 'Новый рецепт' : 'New Recipe';
  String get pickPhoto => isRu ? 'Выбрать фото' : 'Choose photo';
  String get removePhoto => isRu ? 'Убрать фото' : 'Remove';
  String get photoUrlHint =>
      isRu ? 'Или вставьте ссылку на фото (https://...)' : 'Or paste image URL (https://...)';
  String get builderTab => isRu ? 'Конструктор' : 'Builder';
  String get smartPasteTab => isRu ? 'Умная вставка' : 'Smart Paste';
  String get textPhotoImportTab => isRu ? '📋 Текст + фото' : '📋 Text + Photo';
  String get threadsImportTab => isRu ? '🧵 Из Threads' : '🧵 Threads';
  String get pastePhotoClipboard => isRu ? '📋 Из буфера' : '📋 Paste photo';
  String get shareCookbook => isRu ? 'Обмен книгами' : 'Share / Import';
  String get surpriseMe => isRu ? '🎲 Удиви меня' : '🎲 Surprise me';
  String get wantThisWeek => isRu ? 'Хочу' : 'Want';
  String get wantedThisWeek => isRu ? 'Хочу!' : 'Wanted!';
  String get favoriteDish => isRu ? 'Любимое блюдо' : 'Favorite dish';
  String get favoriteFilter => isRu ? '❤️ Любимые' : '❤️ Favorites';
  String get wantResetsWeeklyHint =>
      isRu ? 'Снимается по завершении недели' : 'Resets after the week ends';
  String get frequentChips => isRu ? 'Частые продукты (1 тап):' : 'Quick-add staples:';
  String get pasteHint => isRu
      ? 'Вставьте скопированный рецепт или ветку (название, ингредиенты с граммами/шт/ложками, шаги)...'
      : 'Paste any copied recipe text (title, ingredient quantities, steps)...';
  String get fillExample => isRu ? 'Вставить пример' : 'Load sample';
  String get addToCookbook => isRu ? 'Добавить в книгу' : 'Save to Cookbook';
  String get ingredientsTitle => isRu ? 'Ингредиенты' : 'Ingredients';
  String get stepsTitle => isRu ? 'Приготовление' : 'Instructions';
  String get perServing => isRu ? 'На 1 порцию' : 'Per serving';
  String get per100g => isRu ? 'На 100 г' : 'Per 100g';
  String get matchedCatalog => isRu ? 'распознано из базы' : 'matched from catalog';

  // Weekly plan
  String get familyWishes => isRu ? 'Хотелки семьи на неделю' : 'Family Wishes This Week';
  String get noWishesYet => isRu
      ? 'Пока никто не проголосовал — отметьте блюда во вкладке «Рецепты» 👍'
      : 'No votes yet — tap "Want" on dishes in Recipes 👍';
  String get autoFillWeek => isRu ? 'Автоподбор недели' : 'Auto-fill Week';
  String get goToShopping => isRu ? 'Чё купила? →' : 'Shopping List →';
  String get assignDish => isRu ? 'Назначить блюдо' : 'Pick dish';
  String get plannerModeNote => isRu
      ? 'Составьте план на 7 дней — список покупок и КБЖУ обновятся автоматически.'
      : 'Arrange 7 days of meals — your shopping list and KBJU update automatically.';

  // Shopping ("Чё купила?")
  String get shoppingTitle => isRu ? 'Чё купила? — Список покупок' : 'Shopping Checklist';
  String get hidePantry => isRu ? 'Скрывать запасы' : 'Hide pantry';
  String get addManualItem => isRu ? '+ Докупить вручную' : '+ Add extra item';
  String get copyForChat => isRu ? 'Скопировать список' : 'Copy list';
  String get copiedMsg => isRu ? 'Список покупок скопирован!' : 'Shopping list copied!';
  String get wholeWeek => isRu ? 'Вся неделя' : 'Full week';
  String get firstHalf => isRu ? 'Пн–Ср' : 'Mon–Wed';
  String get secondHalf => isRu ? 'Чт–Вс' : 'Thu–Sun';
  String get shoppingEmpty => isRu
      ? 'В выбранных днях пока нет запланированных блюд.'
      : 'No planned recipes in the selected days yet.';

  // Nutrition & weight
  String get dailyTarget => isRu ? 'Дневная норма' : 'Daily Target';
  String get plannedToday => isRu ? 'В плане на сегодня' : 'Today in menu';
  String get editProfileGoal => isRu ? 'Параметры и цель' : 'Profile & Goal';
  String get logWeight => isRu ? 'Записать вес' : 'Log weight';
  String get portionAdvisor => isRu ? 'Советчик порции под цель' : 'Portion Advisor';
  String get weightTrend => isRu ? 'Динамика веса' : 'Weight Progress';

  // Sync & Family
  String get familyMembers => isRu ? 'Профили семьи' : 'Family Profiles';
  String get syncChannel => isRu ? 'Канал синхронизации устройств' : 'Multi-Device Sync Channel';
  String get syncNow => isRu ? 'Синхронизировать сейчас' : 'Sync now';
  String get productCatalog => isRu ? 'База продуктов и КБЖУ' : 'Products Catalog';
  String get addProduct => isRu ? '+ Свой продукт' : '+ Custom product';
  String get appUpdates => isRu ? 'Обновления GitHub Releases' : 'GitHub Releases Updates';
  String get checkUpdates => isRu ? 'Проверить обновления' : 'Check for updates';

  // First-launch member onboarding
  String get whoAreYouTitle =>
      isRu ? 'Кто вы в семье?' : 'Who are you in the family?';
  String get whoAreYouSubtitle => isRu
      ? 'Выберите свой профиль или добавьте себя — от вашего имени будут ставиться «Хочу 👍» и считаться КБЖУ. Позже поменять профиль можно только в Настройках.'
      : 'Choose your profile or add yourself — your "Want 👍" votes and KBJU will be tracked under your name. You can change this later only in Settings.';
  String get addSelfToFamily =>
      isRu ? 'Добавить себя в семью' : 'Add yourself to the family';
  String get addAndContinue =>
      isRu ? 'Добавить и войти' : 'Add & continue';
  String get changeInSettingsHint => isRu
      ? 'Сменить профиль можно только в разделе «Семья и синхр.»'
      : 'Profile can only be changed in Family & Sync settings';
  String get thisIsYouBadge => isRu ? 'Это вы ✓' : 'You ✓';

  String weekdayShort(int dayIndex) {
    const ru = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return (isRu ? ru : en)[dayIndex.clamp(0, 6)];
  }

  String mealName(MealType t) => switch (t) {
        MealType.breakfast => isRu ? 'Завтрак' : 'Breakfast',
        MealType.lunch => isRu ? 'Обед' : 'Lunch',
        MealType.dinner => isRu ? 'Ужин' : 'Dinner',
        MealType.snack => isRu ? 'Перекус' : 'Snack',
      };

  String recipeCatName(RecipeCategory c) => switch (c) {
        RecipeCategory.breakfast => isRu ? 'Завтрак' : 'Breakfast',
        RecipeCategory.soups => isRu ? 'Супы' : 'Soups',
        RecipeCategory.mains => isRu ? 'Основные' : 'Mains',
        RecipeCategory.sides => isRu ? 'Гарниры' : 'Sides',
        RecipeCategory.salads => isRu ? 'Салаты' : 'Salads',
        RecipeCategory.baking => isRu ? 'Выпечка' : 'Baking',
        RecipeCategory.fitLight => isRu ? 'ПП / Похудение' : 'Fit & Light',
        RecipeCategory.kids => isRu ? 'Детское' : 'Kids',
        RecipeCategory.drinks => isRu ? 'Напитки' : 'Drinks',
      };

  String productCatName(ProductCategory c) => switch (c) {
        ProductCategory.meat => isRu ? 'Мясо, птица, яйца' : 'Meat, Poultry & Eggs',
        ProductCategory.fish => isRu ? 'Рыба и морепродукты' : 'Fish & Seafood',
        ProductCategory.dairy => isRu ? 'Молочка и сыр' : 'Dairy & Cheese',
        ProductCategory.vegetables => isRu ? 'Овощи и зелень' : 'Vegetables & Herbs',
        ProductCategory.fruits => isRu ? 'Фрукты и ягоды' : 'Fruits & Berries',
        ProductCategory.grains => isRu ? 'Крупы, паста, мука' : 'Grains, Pasta & Flour',
        ProductCategory.bakery => isRu ? 'Хлеб и лаваш' : 'Bakery',
        ProductCategory.oilsNuts => isRu ? 'Масла и орехи' : 'Oils & Nuts',
        ProductCategory.saucesSpices => isRu ? 'Соусы и специи' : 'Sauces & Spices',
        ProductCategory.frozen => isRu ? 'Заморозка' : 'Frozen',
        ProductCategory.sweetsDrinks => isRu ? 'Сладкое и напитки' : 'Sweets & Drinks',
      };

  String unitShort(MeasureUnit u) => switch (u) {
        MeasureUnit.g => isRu ? 'г' : 'g',
        MeasureUnit.ml => isRu ? 'мл' : 'ml',
        MeasureUnit.pcs => isRu ? 'шт' : 'pcs',
        MeasureUnit.tbsp => isRu ? 'ст.л.' : 'tbsp',
        MeasureUnit.tsp => isRu ? 'ч.л.' : 'tsp',
        MeasureUnit.cup => isRu ? 'стак.' : 'cup',
        MeasureUnit.pinch => isRu ? 'щеп.' : 'pinch',
      };

  String goalName(NutritionGoal g) => switch (g) {
        NutritionGoal.deficit => isRu ? 'Похудение (-18% ккал)' : 'Weight loss (-18% kcal)',
        NutritionGoal.maintain => isRu ? 'Поддержание формы' : 'Maintain weight',
        NutritionGoal.gain => isRu ? 'Набор (+12% ккал)' : 'Muscle gain (+12% kcal)',
      };

  String activityName(ActivityLevel a) => switch (a) {
        ActivityLevel.sedentary => isRu ? 'Офис / низкая (×1.2)' : 'Sedentary (×1.2)',
        ActivityLevel.light => isRu ? 'Прогулки / лёгкая (×1.375)' : 'Light activity (×1.375)',
        ActivityLevel.moderate => isRu ? '3–4 тренировки (×1.55)' : 'Moderate (×1.55)',
        ActivityLevel.active => isRu ? 'Высокая (×1.725)' : 'Active (×1.725)',
      };

  String syncModeName(SyncMode m) => switch (m) {
        SyncMode.offline => isRu ? 'Только локально' : 'Local only',
        SyncMode.cloud =>
          isRu ? '☁️ Через интернет (Облако)' : '☁️ Cloud Sync (4G + Wi‑Fi)',
        SyncMode.lanHub =>
          isRu ? 'Главный хаб по Wi‑Fi (это устройство)' : 'Home Wi‑Fi Hub (this device)',
        SyncMode.lanClient =>
          isRu ? 'Подключение к хабу по Wi‑Fi' : 'Connect to Home Wi‑Fi Hub',
        SyncMode.remoteServer => isRu ? 'Свой сервер / NAS' : 'Custom Server / NAS',
      };

  // v1.1.0 Cookbook views, Secrets, Holiday mode & Supporter
  String get recipesSubTab => isRu ? '📖 Рецепты' : '📖 Recipes';
  String get secretsSubTab => isRu ? '💡 Секреты' : '💡 Secrets';
  String get weekModeTab => isRu ? '📅 Меню недели' : '📅 Week Menu';
  String get holidayModeTab => isRu ? '🎉 Праздничный стол' : '🎉 Holiday Feast';
  String get cookbookViewLabel => isRu ? 'Вид книги рецептов' : 'Cookbook View Layout';
  String get supporterTitle => isRu ? '✨ Семейный Плюс' : '✨ Family Plus';
  String get cookedToday => isRu ? 'Приготовили сегодня' : 'Cooked today';
  String get chefSecretsTitle => isRu ? 'Секреты шефа' : 'Chef Secrets';

  // v1.1.0+2 Family Base Servings, Temporary Guests & Multi-day Cooking
  String get baseServingsLabel => isRu ? 'База семьи' : 'Family base';
  String get guestsLabel => isRu ? 'Гости' : 'Guests';
  String get leftoverBadge => isRu ? '♻️ Доедаем' : '♻️ Leftover';
  String cookDaysLabel(int days) => isRu ? 'На $days дн.' : '${days}d batch';
  String get memberHome => isRu ? '🏠 Дома' : '🏠 Home';
  String get memberAway => isRu ? '✈️ В отъезде' : '✈️ Away';
  String get editMember => isRu ? 'Редактировать профиль' : 'Edit Member';

  String viewModeName(CookbookViewMode v) => switch (v) {
        CookbookViewMode.hybrid => isRu ? 'Гибрид' : 'Hybrid',
        CookbookViewMode.byCourse => isRu ? 'По курсам' : 'By Course',
        CookbookViewMode.byProtein => isRu ? 'По белку' : 'By Protein',
        CookbookViewMode.byScenario => isRu ? 'По сценарию' : 'By Scenario',
      };

  String proteinName(MainProtein p) => switch (p) {
        MainProtein.chicken => isRu ? 'Курица' : 'Chicken',
        MainProtein.turkey => isRu ? 'Индейка' : 'Turkey',
        MainProtein.beef => isRu ? 'Говядина' : 'Beef',
        MainProtein.pork => isRu ? 'Свинина' : 'Pork',
        MainProtein.fish => isRu ? 'Рыба' : 'Fish',
        MainProtein.dairy => isRu ? 'Яйца / Творог' : 'Eggs / Dairy',
        MainProtein.veggie => isRu ? 'Овощи / Без мяса' : 'Veggie',
      };

  String allergenName(Allergen a) => switch (a) {
        Allergen.nuts => isRu ? 'Орехи' : 'Nuts',
        Allergen.dairy => isRu ? 'Молочка' : 'Dairy',
        Allergen.gluten => isRu ? 'Глютен' : 'Gluten',
        Allergen.eggs => isRu ? 'Яйца' : 'Eggs',
        Allergen.fishSeafood => isRu ? 'Рыба и море' : 'Seafood',
        Allergen.soy => isRu ? 'Соя' : 'Soy',
      };

  String scenarioName(String key) => switch (key) {
        'quick_15' => isRu ? '⚡ Быстро ≤15 мин' : '⚡ Quick ≤15m',
        'fit_pp' => isRu ? '🥗 ПП / Дефицит' : '🥗 Fit & Light',
        'holiday' => isRu ? '🎉 Праздник' : '🎉 Holiday',
        'prep_ahead' => isRu ? '❄️ На 2+ дня / Впрок' : '❄️ Prep Ahead',
        'kids' => isRu ? '🧒 Детям' : '🧒 Kids',
        _ => all,
      };

  String secretTopicName(String topic) => switch (topic) {
        'baking' => isRu ? 'Выпечка и хлеб' : 'Baking & Bread',
        'meat' => isRu ? 'Мясо и птица' : 'Meat & Poultry',
        'soups' => isRu ? 'Супы' : 'Soups',
        'breakfast' => isRu ? 'Завтраки' : 'Breakfasts',
        'salads' => isRu ? 'Салаты и томаты' : 'Salads',
        'sides' => isRu ? 'Гарниры и овощи' : 'Sides & Veggies',
        'prep' => isRu ? 'Заготовки впрок' : 'Meal Prep',
        _ => all,
      };
}
