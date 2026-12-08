import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:chto_pozhrat/data/seed_products.dart';
import 'package:chto_pozhrat/data/seed_recipes.dart';
import 'package:chto_pozhrat/main.dart';
import 'package:chto_pozhrat/models/models.dart';
import 'package:chto_pozhrat/services/cookbook_share_service.dart';
import 'package:chto_pozhrat/services/shopping_list_builder.dart';
import 'package:chto_pozhrat/services/store_repository.dart';
import 'package:chto_pozhrat/services/surprise_menu_generator.dart';
import 'package:chto_pozhrat/services/sync_service.dart';
import 'package:chto_pozhrat/services/threads_importer.dart';
import 'package:chto_pozhrat/theme/app_theme.dart';
import 'package:chto_pozhrat/data/starter_recipes.dart';
import 'package:chto_pozhrat/widgets/cookbook_share_dialog.dart';
import 'package:chto_pozhrat/widgets/recipe_editor_sheet.dart';
import 'package:chto_pozhrat/widgets/recipe_photo.dart';
import 'package:chto_pozhrat/widgets/supporter_dialog.dart';

Widget _testApp({bool memberSelected = true}) => ProviderScope(
      overrides: [
        familyStoreProvider.overrideWith(
          (_) => FamilyStoreNotifier(
            skipDiskIo: true,
            initialMemberSelected: memberSelected,
          ),
        ),
      ],
      child: const ChtoPozhratApp(),
    );

void main() {
  test('SurpriseMenuGenerator creates 7-day balanced menu with 2-day soups', () {
    final p1 = SurpriseMenuGenerator.generate(
      recipes: kSeedRecipes,
      votes: const [
        WeeklyVote(
          id: '2026-W50__mom__rec_borscht',
          memberId: 'mom',
          recipeId: 'rec_borscht',
          weekKey: '2026-W50',
        ),
      ],
      weekKey: '2026-W50',
      baseServings: 4,
      random: Random(42),
    );
    final p2 = SurpriseMenuGenerator.generate(
      recipes: kSeedRecipes,
      votes: const [],
      weekKey: '2026-W50',
      baseServings: 4,
      random: Random(99),
    );

    expect(p1.items.length, equals(21)); // 7 days × (breakfast + lunch + dinner)
    expect(p1.items.where((i) => i.mealType == MealType.breakfast).length, equals(7));
    expect(p1.items.where((i) => i.mealType == MealType.lunch).length, equals(7));
    expect(p1.items.where((i) => i.mealType == MealType.dinner).length, equals(7));
    expect(p1.items.any((i) => i.isLeftover), isTrue);
    expect(p1.items.where((i) => !i.isLeftover).every((i) => i.servings >= 4), isTrue);

    final titles1 = p1.items.map((e) => e.recipe.id).join(',');
    final titles2 = p2.items.map((e) => e.recipe.id).join(',');
    expect(titles1 == titles2, isFalse);
  });

  test('FamilyStoreNotifier.applySurpriseProposal replaces or fills slots', () async {
    final notifier = FamilyStoreNotifier();
    final proposal = SurpriseMenuGenerator.generate(
      recipes: kSeedRecipes,
      votes: const [],
      weekKey: notifier.state.currentWeekKey,
      baseServings: 3,
      random: Random(7),
    );

    await notifier.applySurpriseProposal(proposal, replaceExisting: true);
    final active1 = notifier.state.mealSlots
        .where((s) => !s.deleted && s.weekKey == notifier.state.currentWeekKey)
        .toList();
    expect(active1.length, equals(21));
    expect(active1.any((s) => s.isLeftover && s.note.startsWith('leftover:')), isTrue);
  });

  test('ThreadsRecipeImporter parses multi-comment pasted branch and strips UI noise', () {
    const pastedBranch = '''
@chef_user
1/2
Пышные оладьи на кефире
Нравится
Ответить
2 ч.
Ингредиенты:
- Кефир 250 мл
- Яйцо 1 шт
- Мука пшеничная 180 г
- Сахар 2 ст.л.
- Соль щепотка
2/2
Приготовление:
1. Смешайте тёплый кефир с яйцом, сахаром и солью.
2. Вмешайте муку и жарьте на разогретой сковороде по 2 минуты.
#завтрак #оладьи
''';
    final res = ThreadsRecipeImporter.parseThreadsText(pastedBranch, kSeedProducts);
    expect(res.authorHandle, equals('@chef_user'));
    expect(res.parsed.title, equals('Пышные оладьи на кефире'));
    expect(res.parsed.ingredients.length, equals(5));
    expect(res.parsed.steps.length, equals(2));
    expect(res.parsed.tags, contains('Из Threads'));
    expect(res.needsManualBranchPaste, isFalse);
  });

  test('CookbookShareService round-trips JSON and multi-part Threads share code', () {
    final seedIds = {for (final p in kSeedProducts) p.id};
    const customProd = ProductItem(
      id: 'cust_matcha',
      nameRu: 'Чай матча порошок',
      nameEn: 'Matcha powder',
      category: ProductCategory.sweetsDrinks,
      kcalPer100: 324,
      proteinPer100: 29.6,
      fatPer100: 5.3,
      carbsPer100: 38.5,
    );
    final customRecipe = Recipe(
      id: 'rec_custom_matcha',
      title: 'Матча-латте домашний',
      category: RecipeCategory.drinks,
      imagePath: r'C:\Users\photo\local_secret.png',
      ingredients: const [
        RecipeIngredient(
          id: 'm1',
          productId: 'cust_matcha',
          customName: 'Чай матча порошок',
          amount: 5,
        ),
      ],
      steps: const ['Взбейте венчиком с горячим молоком.'],
    );

    final pack = CookbookShareService.buildPack(
      bookTitle: 'Семейная подборка',
      authorName: '@mom',
      selectedRecipes: [kSeedRecipes.first, customRecipe],
      allProducts: [...kSeedProducts, customProd],
      seedProductIds: seedIds,
    );

    // Local filesystem photo path must be stripped for privacy/portability
    expect(pack.recipes.last.imagePath, isEmpty);
    expect(pack.customProducts.length, equals(1));
    expect(pack.customProducts.first.id, equals('cust_matcha'));

    final postText = CookbookShareService.formatThreadsPost(pack, isRu: true);
    final chunks = CookbookShareService.splitForThreads(postText, maxChars: 240);
    expect(chunks.length, greaterThanOrEqualTo(1));
    final joinedFromThreads = chunks.join('\n');

    final decoded = CookbookShareService.decodeFromAnyText(joinedFromThreads);
    expect(decoded.bookTitle, equals('Семейная подборка'));
    expect(decoded.recipes.length, equals(2));
    expect(decoded.customProducts.first.id, equals('cust_matcha'));
  });

  test('FamilyStoreNotifier.importCookbookPack imports new recipes and custom products', () async {
    final notifier = FamilyStoreNotifier();
    final beforeCount = notifier.state.activeRecipeCount;
    const pack = CookbookPack(
      bookTitle: 'От друзей из Threads',
      authorName: '@friend',
      exportedAt: 1000,
      recipes: [
        Recipe(
          id: 'rec_friend_special',
          title: 'Дружеский пирог с яблоками',
          category: RecipeCategory.baking,
          ingredients: [
            RecipeIngredient(
              id: 'a1',
              productId: 'apple',
              customName: 'Яблоко',
              amount: 3,
              unit: MeasureUnit.pcs,
            ),
          ],
          steps: ['Запекайте 35 минут при 180 °C.'],
        ),
      ],
      customProducts: [
        ProductItem(
          id: 'friend_spice_mix',
          nameRu: 'Смесь для яблочного пирога',
          nameEn: 'Apple pie spice',
          category: ProductCategory.saucesSpices,
          kcalPer100: 250,
          proteinPer100: 6.0,
          fatPer100: 3.0,
          carbsPer100: 50.0,
        ),
      ],
    );

    final imported = await notifier.importCookbookPack(pack);
    expect(imported, equals(1));
    expect(notifier.state.activeRecipeCount, equals(beforeCount + 1));
    expect(
      notifier.state.products.any((p) => p.id == 'friend_spice_mix'),
      isTrue,
    );
  });

  testWidgets('SupporterDialog shows updated perks and WeeklyPlanScreen opens Surprise Me',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        home: SupporterDialog(
          isRu: true,
          alreadyUnlocked: false,
          currentKind: '',
          onUnlock: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('42 рецепта'), findsNothing);
    expect(find.textContaining('Первые 50 рецептов'), findsOneWidget);
    expect(find.textContaining('из веток Threads'), findsOneWidget);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Меню недели').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('🎲 Удиви меня').first);
    await tester.pumpAndSettle();

    expect(find.text('Вариант меню для семьи'), findsOneWidget);
    expect(find.text('Применить меню'), findsOneWidget);
  });

  testWidgets('RecipeEditorSheet quick-add chips use smart unit defaults and steppers work',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        home: RecipeEditorSheet(
          products: kSeedProducts,
          authorMemberId: 'mom',
          isRu: true,
          onSave: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('+ Лук репчатый'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Морковь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Куриное филе'));
    await tester.pumpAndSettle();

    expect(find.text('1 шт'), findsNWidgets(2));
    expect(find.text('200 г'), findsOneWidget);
    expect(find.text('200 шт'), findsNothing);
    // 90g onion + 110g carrot + 200g chicken = 400g total -> 100g per serving (of 4)
    expect(find.textContaining('Всё блюдо: 400 г'), findsOneWidget);
    expect(find.textContaining('На 1 порцию (из 4): 100 г'), findsOneWidget);

    // Stepper + increases first piece ingredient (onion) from 1 шт to 2 шт (+90g total)
    await tester.tap(find.byIcon(Icons.add_rounded).at(1));
    await tester.pumpAndSettle();
    expect(find.text('2 шт'), findsOneWidget);
    expect(find.textContaining('Всё блюдо: 490 г'), findsOneWidget);
  });

  testWidgets('RecipesScreen sticky header hides on scroll down and returns on scroll up',
      (tester) async {
    tester.view.physicalSize = const Size(400, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    AnimatedAlign sticky() => tester.widget<AnimatedAlign>(
          find.byKey(const ValueKey('recipes_sticky_header')),
        );

    expect(sticky().heightFactor, equals(1.0));

    final grid = find.byType(GridView);
    await tester.drag(grid, const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(sticky().heightFactor, equals(0.0));

    await tester.drag(grid, const Offset(0, 140));
    await tester.pumpAndSettle();
    expect(sticky().heightFactor, equals(1.0));
  });

  test('ThreadsRecipeImporter.detectEmbeddedPhotoRect extracts photo and skips text-only cards',
      () {
    const w = 1200;
    const h = 800;

    Uint8List makeWhiteCard() {
      final bytes = Uint8List(w * h * 4);
      bytes.fillRange(0, bytes.length, 255);
      // Add thin dark header/caption text rows at y=120..180 with white gaps
      for (final bandY in [120, 145, 170]) {
        for (var y = bandY; y < bandY + 10; y++) {
          for (var x = 100; x < 700; x++) {
            final idx = (y * w + x) * 4;
            bytes[idx] = 30;
            bytes[idx + 1] = 30;
            bytes[idx + 2] = 35;
          }
        }
      }
      return bytes;
    }

    // Text-only card must return null so UI screenshot is not saved
    final textOnly = makeWhiteCard();
    expect(ThreadsRecipeImporter.detectEmbeddedPhotoRect(textOnly, w, h), isNull);

    // Card with colorful photo rectangle at (260, 260, 680x440)
    final withPhoto = makeWhiteCard();
    for (var y = 260; y < 700; y++) {
      for (var x = 260; x < 940; x++) {
        final idx = (y * w + x) * 4;
        withPhoto[idx] = (180 + (x % 60)).clamp(0, 255);
        withPhoto[idx + 1] = (110 + (y % 50)).clamp(0, 255);
        withPhoto[idx + 2] = 45;
      }
    }

    final rect = ThreadsRecipeImporter.detectEmbeddedPhotoRect(withPhoto, w, h);
    expect(rect, isNotNull);
    expect(rect!.left, closeTo(264, 4));
    expect(rect.top, closeTo(264, 4));
    expect(rect.width, closeTo(672, 8));
    expect(rect.height, closeTo(432, 8));
  });

  testWidgets('RecipesScreen GridView adds extra columns on wide screens',
      (tester) async {
    Future<int> measureCols(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(_testApp());
      await tester.pumpAndSettle();
      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      return delegate.crossAxisCount;
    }

    addTearDown(() => tester.view.resetPhysicalSize());
    expect(await measureCols(const Size(1920, 1080)), equals(5));
    expect(await measureCols(const Size(1280, 800)), equals(3));
    expect(await measureCols(const Size(400, 840)), equals(1));
  });

  testWidgets('WeeklyPlanScreen opens scaled recipe details when tapping a meal slot',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Меню недели').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('🎲 Удиви меня').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Применить меню'));
    await tester.pumpAndSettle();

    // Tap first assigned dish entry via its recipe photo thumbnail
    await tester.tap(find.byType(RecipePhotoThumb).first);
    await tester.pumpAndSettle();

    expect(find.text('Ингредиенты'), findsOneWidget);
    expect(find.byKey(const ValueKey('recipe_servings_plus')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('recipe_servings_plus')));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pumpAndSettle();
    expect(find.text('Ингредиенты'), findsNothing);
  });

  test('SurpriseMenuGenerator.generateMultiWeek and copyWeekToNext preserve multi-week plans',
      () async {
    final weeks = upcomingWeekKeys('2026-W50', 3);
    expect(weeks.length, equals(3));

    final multi = SurpriseMenuGenerator.generateMultiWeek(
      recipes: kSeedRecipes,
      votes: const [],
      weekKeys: weeks,
      baseServings: 4,
      random: Random(17),
    );
    expect(multi.keys.toList(), equals(weeks));
    for (final wk in weeks) {
      expect(multi[wk]!.items.length, equals(21));
    }
    final w1Dinners = multi[weeks[0]]!
        .items
        .where((i) => i.mealType == MealType.dinner)
        .map((i) => i.recipe.id)
        .toList();
    final w2Dinners = multi[weeks[1]]!
        .items
        .where((i) => i.mealType == MealType.dinner)
        .map((i) => i.recipe.id)
        .toList();
    expect(w1Dinners.join(','), isNot(equals(w2Dinners.join(','))));

    final notifier = FamilyStoreNotifier();
    await notifier.applyMultiWeekProposals(multi, replaceExisting: true);
    for (final wk in weeks) {
      final count = notifier.state.mealSlots
          .where((s) => !s.deleted && s.weekKey == wk)
          .length;
      expect(count, equals(21));
    }

    // Copy week 1 into a fresh future week 4 and confirm leftover parent IDs remap
    await notifier.setWeekKey(weeks[0]);
    final clonedCount = await notifier.copyWeekToNext();
    expect(clonedCount, equals(21));
    final w2Slots = notifier.state.mealSlots
        .where((s) => !s.deleted && s.weekKey == weeks[1])
        .toList();
    final w2Ids = {for (final s in w2Slots) s.id};
    final leftovers = w2Slots.where((s) => s.isLeftover && s.note.startsWith('leftover:'));
    expect(leftovers, isNotEmpty);
    for (final lo in leftovers) {
      expect(w2Ids.contains(lo.note.substring('leftover:'.length)), isTrue);
    }
  });

  testWidgets('WeeklyPlanScreen applies 2-week Surprise Menu and switches via week strip',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Меню недели').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('🎲 Удиви меня').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('surprise_weeks_2')));
    await tester.pumpAndSettle();
    expect(find.text('Применить на 2 нед.'), findsOneWidget);

    await tester.tap(find.text('Применить на 2 нед.'));
    await tester.pumpAndSettle();

    // Switch to the second week via the multi-week pill strip
    final nextWk = upcomingWeekKeys(isoWeekKey(DateTime.now()), 2)[1];
    final nextPill = find.byKey(ValueKey('week_pill_$nextWk'));
    expect(nextPill, findsOneWidget);
    await tester.tap(nextPill);
    await tester.pumpAndSettle();

    // Verify next week has populated dishes that can be opened
    expect(find.byType(RecipePhotoThumb), findsWidgets);
  });

  testWidgets('RecipesScreen displays Любимые filter chip and Любимое блюдо badge',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    expect(find.text('❤️ Любимые'), findsOneWidget);
    expect(find.text('❤️ Любимое блюдо'), findsWidgets);

    await tester.tap(find.text('❤️ Любимые'));
    await tester.pumpAndSettle();

    // Non-favorite dishes are filtered out, while favorite badge remains visible
    expect(find.text('❤️ Любимое блюдо'), findsWidgets);
  });

  test('FamilyStoreState.memberSelected is device-local and set by onboarding methods',
      () async {
    const s0 = FamilyStoreState();
    expect(s0.memberSelected, isFalse);
    expect(s0.toJson()['memberSelected'], isFalse);
    expect(s0.toSyncPayloadJson().containsKey('memberSelected'), isFalse);

    final parsed = FamilyStoreState.fromJson(const {'memberSelected': true});
    expect(parsed.memberSelected, isTrue);

    final notifier = FamilyStoreNotifier(skipDiskIo: true);
    expect(notifier.state.memberSelected, isFalse);
    await notifier.setActiveMember('dad');
    expect(notifier.state.memberSelected, isTrue);
    expect(notifier.state.activeMemberId, equals('dad'));

    final added = await notifier.addSelfAndSelect(
      name: 'Бабушка',
      emoji: '👵',
    );
    expect(notifier.state.memberSelected, isTrue);
    expect(notifier.state.activeMemberId, equals(added.id));
    expect(notifier.state.members.any((m) => m.name == 'Бабушка'), isTrue);
  });

  testWidgets('First launch gates on member picker, locks sidebar switcher, and allows switch in Settings',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(_testApp(memberSelected: false));
    await tester.pumpAndSettle();

    expect(find.text('Кто вы в семье?'), findsOneWidget);
    expect(find.text('Меню недели'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('onboarding_member_dad')));
    await tester.pumpAndSettle();

    expect(find.text('Кто вы в семье?'), findsNothing);
    expect(find.text('Меню недели'), findsOneWidget);
    expect(find.text('Папа'), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsNothing);

    // Switch active member inside Settings -> Семья и синхр.
    await tester.tap(find.text('Семья и синхр.').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Мама (Меню-шеф)').first);
    await tester.pumpAndSettle();

    expect(find.text('Это вы ✓'), findsOneWidget);
    expect(find.text('Мама (Меню-шеф)'), findsWidgets);
  });

  testWidgets('First launch allows adding self to family and entering app',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(_testApp(memberSelected: false));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('onboarding_add_self_toggle')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('onboarding_name_field')),
      'Бабушка',
    );
    await tester.tap(find.byKey(const ValueKey('onboarding_add_self_submit')));
    await tester.pumpAndSettle();

    expect(find.text('Кто вы в семье?'), findsNothing);
    expect(find.text('Меню недели'), findsOneWidget);
    expect(find.text('Бабушка'), findsOneWidget);
  });

  test('Public shell starts with 5 starter recipes and CookbookShareService handles embedded data-URI photos',
      () async {
    final notifier = FamilyStoreNotifier(skipDiskIo: true);
    expect(notifier.state.recipes.length, equals(5));

    const pngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
    final pack = CookbookShareService.buildPack(
      bookTitle: 'Тест с фото',
      authorName: 'Тестер',
      selectedRecipes: [
        const Recipe(
          id: 'rec_photo_test',
          title: 'Тестовое блюдо с фото',
          category: RecipeCategory.mains,
          imagePath: pngDataUri,
          ingredients: [
            RecipeIngredient(
              id: 'i1',
              productId: 'egg',
              customName: 'Яйцо',
              amount: 2,
              unit: MeasureUnit.pcs,
            ),
          ],
          steps: ['Приготовить'],
        ),
      ],
      allProducts: kSeedProducts,
      seedProductIds: {for (final p in kSeedProducts) p.id},
    );

    expect(pack.recipes.single.imagePath, equals(pngDataUri));

    final jsonRaw = CookbookShareService.encodeJson(pack);
    final decodedFromJson = CookbookShareService.decodeFromAnyText(jsonRaw);
    expect(decodedFromJson.recipes.single.imagePath, equals(pngDataUri));

    // Threads text share code strips heavy base64 data URI to remain compact
    final code = CookbookShareService.encodeThreadsCode(pack);
    final decodedFromCode = CookbookShareService.decodeFromAnyText(code);
    expect(decodedFromCode.recipes.single.imagePath, isEmpty);

    final importedCount = await notifier.importCookbookPack(decodedFromJson);
    expect(importedCount, equals(1));
    expect(notifier.state.recipes.length, equals(6));
    expect(
      notifier.state.recipes.firstWhere((r) => r.title == 'Тестовое блюдо с фото').imagePath,
      equals(pngDataUri),
    );
  });

  test('CookbookShareService.buildPackWithPhotos embeds local, asset, and cached photos',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('chto_export_photos_');
    try {
      final localJpg = File(p.join(tempDir.path, 'dish.jpg'));
      await localJpg.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0, 10, 20], flush: true);
      final cachedJpg = File(p.join(tempDir.path, 'cached.jpg'));
      await cachedJpg.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0, 30, 40], flush: true);

      final pngStub = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]);
      final pack = await CookbookShareService.buildPackWithPhotos(
        bookTitle: 'Книга с фото',
        authorName: 'Папа',
        selectedRecipes: [
          Recipe(id: 'r1', title: 'Из файла', imagePath: localJpg.path),
          const Recipe(
            id: 'r2',
            title: 'Из ассета',
            imagePath: 'asset:assets/dishes/borscht.jpg',
          ),
          const Recipe(
            id: 'r3',
            title: 'Из кэша синка',
            imagePath: 'https://example.workers.dev/api/photos/0123456789abcdef0123456789abcdef',
          ),
          const Recipe(
            id: 'r4',
            title: 'Внешняя ссылка',
            imagePath: 'https://example.com/pic.jpg',
          ),
        ],
        allProducts: kSeedProducts,
        seedProductIds: {for (final p in kSeedProducts) p.id},
        loadAssetBytes: (_) async => pngStub,
        resolveCachedPhotoForUrl: (url) =>
            url.contains('0123456789abcdef') ? cachedJpg.path : null,
      );

      expect(pack.recipes[0].imagePath, startsWith('data:image/jpeg;base64,'));
      expect(pack.recipes[1].imagePath, startsWith('data:image/png;base64,'));
      expect(pack.recipes[2].imagePath, startsWith('data:image/jpeg;base64,'));
      expect(pack.recipes[3].imagePath, equals('https://example.com/pic.jpg'));
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('FamilyStoreNotifier.importCookbookPack deduplicates recipes and upgrades missing photos',
      () async {
    final notifier = FamilyStoreNotifier(
      skipDiskIo: true,
      initialRecipes: const [
        Recipe(id: 'r_existing', title: 'Мамин борщ', imagePath: '', updatedAt: 10),
      ],
    );

    final pack = CookbookPack(
      bookTitle: 'Импорт',
      exportedAt: 100,
      recipes: const [
        Recipe(
          id: 'r_from_other_phone',
          title: '  мамин   БОРЩ ',
          imagePath: 'https://chto-pozhrat-sync.dim-sotis.workers.dev/api/photos/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        ),
        Recipe(
          id: 'r_new_dish',
          title: 'Сырники',
          imagePath: 'https://example.com/syrniki.jpg',
        ),
      ],
    );

    // Note: normTitle collapses outer whitespace/case cleanly
    final exactTitlePack = CookbookPack(
      bookTitle: pack.bookTitle,
      exportedAt: pack.exportedAt,
      recipes: [
        pack.recipes[0].copyWith(title: ' мамин БОРЩ '),
        pack.recipes[1],
      ],
    );

    final changed1 = await notifier.importCookbookPack(exactTitlePack);
    expect(changed1, equals(2));
    expect(notifier.state.recipes.length, equals(2));
    expect(
      notifier.state.recipes.firstWhere((r) => r.id == 'r_existing').imagePath,
      equals(
        'https://chto-pozhrat-sync.dim-sotis.workers.dev/api/photos/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      ),
    );

    // Second import of the same cookbook creates 0 changes and 0 duplicates
    final changed2 = await notifier.importCookbookPack(exactTitlePack);
    expect(changed2, equals(0));
    expect(notifier.state.recipes.length, equals(2));
  });

  test('hasUsableRecipePhoto distinguishes bundled starter assets from unbundled assets',
      () {
    expect(hasUsableRecipePhoto('asset:assets/dishes/borscht.jpg'), isTrue);
    expect(
      hasUsableRecipePhoto('asset:assets/dishes/rec_psyllium_flatbread.jpg'),
      isFalse,
    );
    expect(hasUsableRecipePhoto('data:image/png;base64,iVBORw0='), isTrue);
    expect(hasUsableRecipePhoto('https://example.com/photo.jpg'), isTrue);
    expect(hasUsableRecipePhoto(''), isFalse);
    expect(hasUsableRecipePhoto('C:\\missing\\nonexistent_dish.jpg'), isFalse);
  });

  test('FamilyStoreNotifier.importCookbookPack upgrades unbundled asset photos without touching bundled ones',
      () async {
    const pngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aW1sAAAAASUVORK5CYII=';

    final notifier = FamilyStoreNotifier(
      skipDiskIo: true,
      initialRecipes: const [
        Recipe(
          id: 'rec_psyllium_flatbread',
          title: 'ПП-лепёшка на псиллиуме',
          imagePath: 'asset:assets/dishes/rec_psyllium_flatbread.jpg',
          updatedAt: 10,
        ),
        Recipe(
          id: 'rec_borscht',
          title: 'Домашний борщ на говядине',
          imagePath: 'asset:assets/dishes/borscht.jpg',
          updatedAt: 10,
        ),
      ],
    );

    const incomingPack = CookbookPack(
      bookTitle: 'Семейная книга с фото',
      exportedAt: 200,
      recipes: [
        Recipe(
          id: 'rec_psyllium_flatbread',
          title: 'ПП-лепёшка на псиллиуме',
          imagePath: pngDataUri,
        ),
        Recipe(
          id: 'rec_borscht',
          title: 'Домашний борщ на говядине',
          imagePath: pngDataUri,
        ),
      ],
    );

    final changed = await notifier.importCookbookPack(incomingPack);
    expect(changed, equals(1));
    expect(
      notifier.state.recipes
          .firstWhere((r) => r.id == 'rec_psyllium_flatbread')
          .imagePath,
      equals(pngDataUri),
    );
    expect(
      notifier.state.recipes.firstWhere((r) => r.id == 'rec_borscht').imagePath,
      equals('asset:assets/dishes/borscht.jpg'),
    );
  });

  testWidgets('CookbookShareDialog auto-selects existing recipes missing usable photos and skips new-recipe limit for upgrades',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    const pngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aW1sAAAAASUVORK5CYII=';

    final store = FamilyStoreState(
      currentWeekKey: '2026-W50',
      lang: 'ru',
      supporterUnlocked: false,
      products: kSeedProducts,
      members: kStarterMembers,
      recipes: const [
        Recipe(
          id: 'rec_borscht',
          title: 'Домашний борщ на говядине',
          imagePath: 'asset:assets/dishes/borscht.jpg',
        ),
        Recipe(
          id: 'rec_psyllium_flatbread',
          title: 'ПП-лепёшка на псиллиуме',
          imagePath: 'asset:assets/dishes/rec_psyllium_flatbread.jpg',
        ),
      ],
    );

    final incomingJson = CookbookShareService.encodeJson(
      const CookbookPack(
        bookTitle: 'Импорт фото',
        exportedAt: 300,
        recipes: [
          Recipe(
            id: 'rec_borscht',
            title: 'Домашний борщ на говядине',
            imagePath: pngDataUri,
          ),
          Recipe(
            id: 'rec_psyllium_flatbread',
            title: 'ПП-лепёшка на псиллиуме',
            imagePath: pngDataUri,
          ),
          Recipe(
            id: 'rec_brand_new',
            title: 'Новое блюдо',
            imagePath: pngDataUri,
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CookbookShareDialog(
            store: store,
            initialTab: 1,
            onImport: (_, __) async => 2,
            onOpenSupporter: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, incomingJson);
    await tester.pumpAndSettle();

    expect(
      find.text('Блюд в книге: 3 · выбрано к импорту: 2'),
      findsOneWidget,
    );
    expect(find.textContaining('обновит фото'), findsOneWidget);
    expect(find.textContaining('уже есть в книге'), findsOneWidget);
  });

  testWidgets(
      'WeeklyPlanScreen mobile day card uses compact thumbnail rows and unified bottom sheet with meal switcher',
      (tester) async {
    tester.view.physicalSize = const Size(400, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.calendar_view_week_rounded).first);
    await tester.pumpAndSettle();

    // Scroll Monday card cleanly into view on compact mobile viewport and tap day-level + button
    final mondayAddBtn = find.byKey(const ValueKey('day_add_btn_0'));
    await tester.scrollUntilVisible(
      mondayAddBtn,
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(mondayAddBtn);
    await tester.pumpAndSettle();
    await tester.tap(mondayAddBtn);
    await tester.pumpAndSettle();

    // Unified bottom sheet shows meal switcher, search with count, and photo thumbnails
    expect(find.text('Какой приём пищи'), findsOneWidget);
    expect(find.byKey(const ValueKey('picker_meal_dinner')), findsOneWidget);
    expect(find.textContaining('Поиск среди '), findsOneWidget);
    expect(find.byType(RecipePhotoThumb), findsWidgets);

    // Switch meal type to Dinner (which auto-expands Основные -> Домашний борщ is inside Супы or Курица...)
    await tester.tap(find.byKey(const ValueKey('picker_meal_dinner')));
    await tester.pumpAndSettle();

    // Expand Soups and tap Borscht
    await tester.tap(find.byKey(const ValueKey('picker_cat_soups')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Домашний борщ на говядине').first);
    await tester.pumpAndSettle();

    // Verify compact horizontal card appears under Monday with photo thumbnail & meal subtitle
    expect(find.text('Домашний борщ на говядине'), findsWidgets);
    expect(find.textContaining('Ужин · '), findsOneWidget);
    expect(find.byType(RecipePhotoThumb), findsWidgets);
  });

  testWidgets('RecipesScreen switches cleanly between Grid view and Compact List view',
      (tester) async {
    tester.view.physicalSize = const Size(400, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(RecipePhotoThumb), findsNothing);

    await tester.tap(find.byKey(const ValueKey('recipes_view_list')));
    await tester.pumpAndSettle();

    expect(find.byType(GridView), findsNothing);
    expect(find.byType(RecipePhotoThumb), findsWidgets);
    expect(find.text('Домашний борщ на говядине'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('recipes_view_grid')));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
  });

  testWidgets('RecipesScreen displays total and filtered recipe counts on main header',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    expect(find.text('Всего: 5 рецептов'), findsOneWidget);
    expect(find.text('📖 Рецепты · 5'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'борщ');
    await tester.pumpAndSettle();

    expect(find.text('Показано: 1 из 5 рецептов'), findsOneWidget);
  });

  test('Shopping check attribution, simple cloud family codes, and live badge',
      () async {
    expect(extractFamilyCode('Код семьи: abcd-efgh — заходи!'), 'ABCD-EFGH');
    expect(extractFamilyCode('  wxyz-1234-9999 '), 'WXYZ-1234-9999');
    expect(extractFamilyCode('Код семьи: 442420'), '442420');

    final notifier = FamilyStoreNotifier(skipDiskIo: true);
    addTearDown(notifier.dispose);
    final code = await notifier.createCloudFamily();
    expect(code.length, 9);
    expect(notifier.state.syncConfig.mode, SyncMode.cloud);

    await notifier.toggleShoppingCheck('auto_test_milk');
    final flag = notifier.state.shoppingCheckFlags['auto_test_milk'];
    expect(flag?.checked, isTrue);
    expect(flag?.checkedBy, contains('Мама'));

    final entries = ShoppingListBuilder.buildForWeek(
      weekKey: notifier.state.currentWeekKey,
      includedDays: const {0, 1, 2, 3, 4, 5, 6},
      mealSlots: const [],
      recipes: notifier.state.recipes,
      products: notifier.state.products,
      manualItems: [
        ShoppingItem(
          id: 'auto_test_milk',
          weekKey: notifier.state.currentWeekKey,
          name: 'Молоко',
          category: ProductCategory.dairy,
          amount: 1000,
          unit: MeasureUnit.ml,
          isManual: true,
        ),
      ],
      checkFlags: notifier.state.shoppingCheckFlags,
      hidePantry: false,
      isRu: true,
    );
    expect(entries.single.isChecked, isTrue);
    expect(entries.single.checkedBy, contains('Мама'));
  });

  test('Day-targeted guest scaling updates Thursday only without altering Mon-Wed',
      () async {
    final notifier = FamilyStoreNotifier(skipDiskIo: true);
    // Assign 4-serving borscht on Monday (dayIndex 0) and Thursday (dayIndex 3)
    await notifier.assignMealSlot(
      dayIndex: 0,
      mealType: MealType.lunch,
      recipeId: 'rec_borscht',
      servings: 4,
    );
    await notifier.assignMealSlot(
      dayIndex: 3,
      mealType: MealType.dinner,
      recipeId: 'rec_chicken_veg_bake',
      servings: 4,
    );

    await notifier.setDayServings(dayIndex: 3, perMealServings: 8);

    final mon = notifier.state.mealSlots.firstWhere((s) => s.dayIndex == 0);
    final thu = notifier.state.mealSlots.firstWhere((s) => s.dayIndex == 3);
    expect(mon.servings, 4);
    expect(thu.servings, 8);

    // Idempotent holiday shopping export (4 -> 8 guests replaces without duplicates)
    await notifier.exportHolidayShoppingItems([
      (
        key: 'beef',
        name: 'Говядина',
        category: ProductCategory.meat,
        amount: 800,
        unit: MeasureUnit.g,
      ),
    ]);
    await notifier.exportHolidayShoppingItems([
      (
        key: 'beef',
        name: 'Говядина',
        category: ProductCategory.meat,
        amount: 1600,
        unit: MeasureUnit.g,
      ),
    ]);
    final activeHolidayItems = notifier.state.shoppingManualItems
        .where((i) => !i.deleted && i.id.startsWith('hol_'))
        .toList();
    expect(activeHolidayItems.length, 1);
    expect(activeHolidayItems.single.amount, 1600);
  });

  testWidgets('Recipe note editing, desktop maximize toggle, and local theme color persistence',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final notifier = FamilyStoreNotifier(
      skipDiskIo: true,
      initialMemberSelected: true,
    );
    await notifier.setThemeSeedColor(0xFF059669);
    expect(notifier.state.themeSeedColor, 0xFF059669);

    // Theme seed color remains local when merging remote sync state
    final merged = mergeFamilyStates(
      notifier.state,
      FamilyStoreState(
        updatedAt: notifier.state.updatedAt + 5000,
        themeSeedColor: 0xFFBE185D,
      ),
    );
    expect(merged.themeSeedColor, 0xFF059669);
    expect(
      AppThemePalette.fromSeed(0xFF059669).accent,
      isNot(AppThemePalette.fromSeed(0).accent),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [familyStoreProvider.overrideWith((_) => notifier)],
        child: const ChtoPozhratApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Open first recipe details dialog
    await tester.tap(find.text('Домашний борщ на говядине'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('recipe_note_card')), findsOneWidget);
    expect(find.byKey(const ValueKey('recipe_dialog_maximize')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('recipe_note_edit_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('recipe_note_input')),
      'Добавить чеснок за 2 минуты до готовности',
    );
    await tester.tap(find.byKey(const ValueKey('recipe_note_save_btn')));
    await tester.pumpAndSettle();

    expect(
      notifier.state.recipes.firstWhere((r) => r.id == 'rec_borscht').note,
      'Добавить чеснок за 2 минуты до готовности',
    );

    await tester.tap(find.byKey(const ValueKey('recipe_dialog_maximize')));
    await tester.pumpAndSettle();
    expect(notifier.state.recipeDialogWidth, greaterThan(1000));
  });

  testWidgets('FamilySyncScreen allows clearing old family code and joining with a new code',
      (tester) async {
    tester.view.physicalSize = const Size(430, 920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final notifier = FamilyStoreNotifier(
      skipDiskIo: true,
      initialMemberSelected: true,
    );
    await notifier.updateSyncConfig(
      const SyncConfig(mode: SyncMode.offline, familyCode: '442420'),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [familyStoreProvider.overrideWith((_) => notifier)],
        child: const ChtoPozhratApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.hub_outlined).first);
    await tester.pumpAndSettle();

    final codeFinder = find.byKey(const ValueKey('sync_join_code_input'));
    await tester.scrollUntilVisible(
      codeFinder,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final initialField = tester.widget<TextField>(codeFinder);
    expect(initialField.controller?.text, '442420');

    // Deleting text down to empty must NOT restore '442420'.
    await tester.tap(codeFinder);
    await tester.enterText(codeFinder, '');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(codeFinder).controller?.text, '');

    // Typing a new code and tapping Join switches state to cloud with the new code.
    await tester.enterText(codeFinder, 'NEW1-CODE');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sync_code_clear_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sync_join_family_btn')));
    await tester.pumpAndSettle();

    expect(notifier.state.syncConfig.mode, SyncMode.cloud);
    expect(notifier.state.syncConfig.familyCode, 'NEW1-CODE');
    expect(find.text('NEW1-CODE'), findsOneWidget);
    expect(find.text('442420'), findsNothing);
  });
}
