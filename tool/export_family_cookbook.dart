// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:chto_pozhrat/data/seed_products.dart';
import 'package:chto_pozhrat/data/seed_recipes.dart';
import 'package:chto_pozhrat/models/models.dart';
import 'package:chto_pozhrat/services/cookbook_share_service.dart';

String _mimeForPath(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}

Future<void> main() async {
  final outDir = Directory('cookbooks');
  await outDir.create(recursive: true);

  final seedProductIds = {for (final p in kSeedProducts) p.id};
  final fullRecipes = <Recipe>[];
  final liteRecipes = <Recipe>[];
  var embeddedPhotos = 0;

  for (final r in kSeedRecipes) {
    if (r.deleted) continue;
    var fullImagePath = r.imagePath;
    if (fullImagePath.startsWith('asset:')) {
      final relPath = fullImagePath.substring('asset:'.length);
      final file = File(relPath);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        final mime = _mimeForPath(relPath);
        fullImagePath = 'data:$mime;base64,${base64Encode(bytes)}';
        embeddedPhotos++;
      } else {
        fullImagePath = '';
      }
    }

    fullRecipes.add(
      r.copyWith(
        imagePath: fullImagePath,
        chefSecretIds: const [],
        isPlusPack: false,
      ),
    );
    liteRecipes.add(
      r.copyWith(
        imagePath: '',
        chefSecretIds: const [],
        isPlusPack: false,
      ),
    );
  }

  final fullPack = CookbookShareService.buildPack(
    bookTitle: 'Семейная книга рецептов (полная)',
    authorName: 'DiM-SoTiS',
    selectedRecipes: fullRecipes,
    allProducts: kSeedProducts,
    seedProductIds: seedProductIds,
    includeDataPhotos: true,
  );
  final litePack = CookbookShareService.buildPack(
    bookTitle: 'Семейная книга рецептов (без фото)',
    authorName: 'DiM-SoTiS',
    selectedRecipes: liteRecipes,
    allProducts: kSeedProducts,
    seedProductIds: seedProductIds,
    includeDataPhotos: false,
  );

  final fullFile = File('cookbooks/family-cookbook.chtobook.json');
  final liteFile = File('cookbooks/family-cookbook-lite.chtobook.json');
  await fullFile.writeAsString(CookbookShareService.encodeJson(fullPack));
  await liteFile.writeAsString(CookbookShareService.encodeJson(litePack));

  // Verify round-trip decoding
  final decodedFull = CookbookShareService.decodeFromAnyText(await fullFile.readAsString());
  final decodedLite = CookbookShareService.decodeFromAnyText(await liteFile.readAsString());

  print(
    'Exported ${decodedFull.recipes.length} recipes ($embeddedPhotos embedded photos) -> ${fullFile.path} (${(await fullFile.length()) ~/ 1024} KB)',
  );
  print(
    'Exported ${decodedLite.recipes.length} recipes (lite) -> ${liteFile.path} (${(await liteFile.length()) ~/ 1024} KB)',
  );
}
