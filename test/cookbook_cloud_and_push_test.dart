import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chto_pozhrat/data/starter_recipes.dart';
import 'package:chto_pozhrat/models/models.dart';
import 'package:chto_pozhrat/services/cookbook_cloud_service.dart';
import 'package:chto_pozhrat/services/cookbook_share_service.dart';
import 'package:chto_pozhrat/services/sync_service.dart';
import 'package:chto_pozhrat/theme/app_theme.dart';
import 'package:chto_pozhrat/widgets/cookbook_share_dialog.dart';

class _RealHttpOverrides extends HttpOverrides {}

class _FakeCookbookCloudService extends CookbookCloudService {
  PublishedCookbookRecord? publishedRecord;
  String? lastFetchedCode;
  String? lastCatalogQuery;

  _FakeCookbookCloudService() : super(baseUrl: 'https://example.invalid');

  @override
  Future<CloudBookPublishResult> publishCookbook({
    required CookbookPack pack,
    String description = '',
    bool isPublic = false,
    String? existingCode,
    String? editToken,
    Future<Uint8List?> Function(String assetPath)? loadAssetBytes,
    void Function(int done, int total)? onPhotoProgress,
  }) async {
    onPhotoProgress?.call(1, 1);
    final rec = PublishedCookbookRecord(
      code: existingCode ?? 'BOOK-7K3M',
      editToken: editToken ?? 'edittoken123',
      title: pack.bookTitle,
      authorName: pack.authorName,
      description: description,
      recipeCount: pack.recipes.length,
      isPublic: isPublic,
      shareUrl: 'https://example.invalid/book/${existingCode ?? 'BOOK-7K3M'}',
      updatedAt: 1700000000000,
    );
    publishedRecord = rec;
    return CloudBookPublishResult(record: rec, photoCount: pack.recipes.length);
  }

  @override
  Future<List<PublicCookbookSummary>> fetchCatalog({
    String query = '',
    String sort = 'popular',
  }) async {
    lastCatalogQuery = query;
    return const [
      PublicCookbookSummary(
        code: 'BOOK-9Q2W',
        title: 'Домашняя классика',
        authorName: 'Мария',
        description: 'Любимые супы и ужины',
        tags: ['Супы', 'Ужин'],
        recipeCount: 2,
        photoCount: 1,
        downloads: 14,
      ),
    ];
  }

  @override
  Future<RemoteCookbookLoadResult> fetchByBookCode(String rawCode) async {
    lastFetchedCode = CookbookCloudService.extractBookCode(rawCode) ?? rawCode;
    return RemoteCookbookLoadResult(
      pack: CookbookPack(
        bookTitle: 'Книга из облака',
        authorName: 'Мария',
        exportedAt: 1700000000000,
        recipes: [
          kStarterShellRecipes.first.copyWith(
            id: 'rec_cloud_1',
            title: 'Облачный суп дня',
          ),
        ],
      ),
      sourceLabel: lastFetchedCode!,
    );
  }
}

void main() {
  test('CookbookCloudService extracts codes, rewrites GDrive/GitHub URLs, and formats Threads posts', () {
    expect(CookbookCloudService.extractBookCode('book-7k3m'), 'BOOK-7K3M');
    expect(
      CookbookCloudService.extractBookCode(
        'Заходи в Threads — вставьте код BOOK-4829 в приложение!',
      ),
      'BOOK-4829',
    );
    expect(
      CookbookCloudService.extractBookCode(
        'https://chto-pozhrat-sync.dim-sotis.workers.dev/book/book-9q2w',
      ),
      'BOOK-9Q2W',
    );
    expect(CookbookCloudService.extractBookCode('просто текст без кода'), isNull);

    expect(
      CookbookCloudService.extractHttpUrl('Файл тут: https://disk.yandex.ru/d/abc123.'),
      'https://disk.yandex.ru/d/abc123',
    );
    expect(CookbookCloudService.isYandexDiskPublicUrl('https://disk.yandex.ru/d/xyz'), isTrue);
    expect(CookbookCloudService.isYandexDiskPublicUrl('https://yadi.sk/d/xyz'), isTrue);
    expect(CookbookCloudService.isYandexDiskPublicUrl('https://drive.google.com/file/d/1'), isFalse);

    expect(
      CookbookCloudService.rewriteDirectDownloadUrl(
        'https://drive.google.com/file/d/1ABCdef_99/view?usp=sharing',
      ),
      'https://drive.google.com/uc?export=download&id=1ABCdef_99',
    );
    expect(
      CookbookCloudService.rewriteDirectDownloadUrl(
        'https://drive.google.com/open?id=XYZ_123',
      ),
      'https://drive.google.com/uc?export=download&id=XYZ_123',
    );
    expect(
      CookbookCloudService.rewriteDirectDownloadUrl(
        'https://github.com/user/repo/blob/main/books/test.chtobook.json',
      ),
      'https://raw.githubusercontent.com/user/repo/main/books/test.chtobook.json',
    );

    final post = CookbookCloudService.formatCloudThreadsPost(
      code: 'BOOK-4829',
      title: 'Ужины за 20 минут',
      authorName: 'Аня',
      previewTitles: ['Паста', 'Салат'],
      totalRecipes: 12,
      photoCount: 10,
      shareUrl: 'https://example.org/book/BOOK-4829',
      isRu: true,
    );
    expect(post, contains('BOOK-4829'));
    expect(post, contains('https://example.org/book/BOOK-4829'));
  });

  test('PublishedCookbookRecord round-trips locally and is excluded from sync payload', () {
    const rec = PublishedCookbookRecord(
      code: 'BOOK-1A2B',
      editToken: 'secret_edit_token_123',
      title: 'Семейная книга',
      authorName: 'Мама',
      description: 'Проверенные рецепты',
      recipeCount: 42,
      isPublic: true,
      shareUrl: 'https://example.org/book/BOOK-1A2B',
      updatedAt: 1700000123000,
    );
    final decoded = PublishedCookbookRecord.fromJson(rec.toJson());
    expect(decoded.code, 'BOOK-1A2B');
    expect(decoded.editToken, 'secret_edit_token_123');
    expect(decoded.isPublic, isTrue);

    const state = FamilyStoreState(
      publishedBooks: [rec],
      updatedAt: 500,
    );
    final syncPayload = state.toSyncPayloadJson();
    expect(syncPayload.containsKey('publishedBooks'), isFalse);

    final localJson = state.toJson();
    expect(localJson.containsKey('publishedBooks'), isTrue);
    final restored = FamilyStoreState.fromJson(localJson);
    expect(restored.publishedBooks.single.editToken, 'secret_edit_token_123');
  });

  test('LanSyncServer pushes shopping_check WebSocket signal on POST /api/shopping/check', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      const familyCode = 'TEST-PUSH';
      ShoppingCheckFlag? serverObserved;
      final server = LanSyncServer(
        readState: () => const FamilyStoreState(updatedAt: 1),
        onMerge: (incoming) async => incoming,
        readFamilyCode: () => familyCode,
        onShoppingCheck: (flag) async {
          serverObserved = flag;
          return flag;
        },
      );
      final port = await server.start(0);
      addTearDown(() async => server.stop());

      final wsUrl = SyncClient.buildShoppingWsUrl('http://127.0.0.1:$port', familyCode);
      final ws1 = await WebSocket.connect(wsUrl);
      final ws2 = await WebSocket.connect(wsUrl);
      addTearDown(() async {
        await ws1.close();
        await ws2.close();
      });

      final msg1 = Completer<Map<String, dynamic>>();
      final msg2 = Completer<Map<String, dynamic>>();
      ws1.listen((data) {
        if (data is String && !msg1.isCompleted) {
          msg1.complete(jsonDecode(data) as Map<String, dynamic>);
        }
      });
      ws2.listen((data) {
        if (data is String && !msg2.isCompleted) {
          msg2.complete(jsonDecode(data) as Map<String, dynamic>);
        }
      });

      final client = SyncClient();
      const flag = ShoppingCheckFlag(
        id: 'milk_g',
        checked: true,
        checkedBy: '👩‍🍳 Мама',
        updatedAt: 1700000555000,
      );
      final sent = await client.sendShoppingCheckSignal(
        baseUrl: 'http://127.0.0.1:$port',
        familyCode: familyCode,
        flag: flag,
      );
      expect(sent, isTrue);
      expect(serverObserved?.id, 'milk_g');

      final received1 = await msg1.future.timeout(const Duration(seconds: 3));
      final received2 = await msg2.future.timeout(const Duration(seconds: 3));
      expect(received1['type'], 'shopping_check');
      expect(received1['itemKey'], 'milk_g');
      expect(received1['checked'], isTrue);
      expect(received1['checkedBy'], '👩‍🍳 Мама');
      expect(received2['itemKey'], 'milk_g');
    }, _RealHttpOverrides());
  });

  testWidgets('CookbookShareDialog supports Publish, Catalog open, and Code import on mobile without overflow',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });
    tester.view.physicalSize = const Size(412, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeCloud = _FakeCookbookCloudService();
    PublishedCookbookRecord? savedRecord;
    final store = FamilyStoreState(
      lang: 'ru',
      members: kStarterMembers,
      recipes: [
        for (final r in kStarterShellRecipes) r.copyWith(imagePath: ''),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCosmicFrostedTheme(),
        home: Scaffold(
          body: CookbookShareDialog(
            store: store,
            cloudService: fakeCloud,
            onImport: (pack, ids) async => ids.length,
            onSavePublishedBook: (rec) async {
              savedRecord = rec;
            },
            onOpenSupporter: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tab 0: publish cookbook by code
    await tester.tap(find.byKey(const ValueKey('publish_cloud_book_btn')));
    await tester.pumpAndSettle();
    expect(savedRecord?.code, 'BOOK-7K3M');
    expect(find.text('BOOK-7K3M'), findsWidgets);

    // Tab 2: browse catalog and open book -> switches to Import tab with preview
    await tester.tap(find.byKey(const ValueKey('share_tab_catalog')));
    await tester.pumpAndSettle();
    expect(find.text('Домашняя классика'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('catalog_open_BOOK-9Q2W')));
    await tester.pumpAndSettle();
    expect(fakeCloud.lastFetchedCode, 'BOOK-9Q2W');
    expect(find.text('Облачный суп дня'), findsOneWidget);

    // Tab 1: import directly by pasted BOOK-XXXX code
    await tester.enterText(
      find.byKey(const ValueKey('import_code_input')),
      'Попробуй код BOOK-55ZZ из Threads',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import_cloud_or_url_btn')));
    await tester.pumpAndSettle();
    expect(fakeCloud.lastFetchedCode, 'BOOK-55ZZ');
  });
}
