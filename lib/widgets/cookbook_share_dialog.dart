import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/seed_products.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/cookbook_cloud_service.dart';
import '../services/cookbook_share_service.dart';
import '../services/docx_cookbook_importer.dart';
import '../services/platform_helper.dart';
import '../services/store_repository.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';

class CookbookShareDialog extends StatefulWidget {
  final FamilyStoreState store;
  final Future<int> Function(CookbookPack pack, Set<String> selectedIds) onImport;
  final VoidCallback onOpenSupporter;
  final Future<void> Function(PublishedCookbookRecord record)?
      onSavePublishedBook;
  final Future<void> Function(String code)? onRemovePublishedBook;
  final CookbookCloudService? cloudService;
  final int initialTab;

  const CookbookShareDialog({
    super.key,
    required this.store,
    required this.onImport,
    required this.onOpenSupporter,
    this.onSavePublishedBook,
    this.onRemovePublishedBook,
    this.cloudService,
    this.initialTab = 0,
  });

  @override
  State<CookbookShareDialog> createState() => _CookbookShareDialogState();
}

class _CookbookShareDialogState extends State<CookbookShareDialog> {
  late int _tab; // 0 = Export / Publish, 1 = Import, 2 = Catalog
  late final CookbookCloudService _cloud;

  // Export / Publish state
  late final TextEditingController _bookTitleCtrl;
  late final TextEditingController _authorCtrl;
  final _descCtrl = TextEditingController();
  bool _publishPublic = false;
  int _scope = 0; // 0 = All, 1 = Favorites, 2 = By Category, 3 = Manual
  RecipeCategory _filterCat = RecipeCategory.mains;
  late Set<String> _manualSelectedIds;
  bool _publishingCloud = false;
  String _publishProgressText = '';
  String _publishError = '';
  PublishedCookbookRecord? _justPublished;
  late List<PublishedCookbookRecord> _publishedBooks;

  // Import state
  final _importCtrl = TextEditingController();
  CookbookPack? _decodedPack;
  Set<String> _importSelectedIds = {};
  String _importError = '';
  String _loadedFileSummary = '';
  bool _downloadingRemote = false;

  // Catalog state
  final _catalogSearchCtrl = TextEditingController();
  String _catalogSort = 'popular';
  bool _catalogLoading = false;
  bool _catalogLoadedOnce = false;
  String _catalogError = '';
  List<PublicCookbookSummary> _catalogItems = const [];
  String? _loadingCatalogCode;

  @override
  void initState() {
    super.initState();
    _cloud = widget.cloudService ?? CookbookCloudService();
    _tab = widget.initialTab.clamp(0, 2);
    _publishedBooks = List<PublishedCookbookRecord>.from(widget.store.publishedBooks);
    final isRu = widget.store.lang == 'ru';
    final activeMember = widget.store.members.firstWhere(
      (m) => m.id == widget.store.activeMemberId,
      orElse: () => widget.store.members.first,
    );
    _bookTitleCtrl = TextEditingController(
      text: isRu ? 'Книга рецептов нашей семьи' : 'Our Family Cookbook',
    );
    _authorCtrl = TextEditingController(text: activeMember.name);
    _manualSelectedIds = {
      for (final r in widget.store.recipes)
        if (!r.deleted) r.id,
    };
    if (_tab == 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadCatalog());
      });
    }
  }

  @override
  void dispose() {
    _bookTitleCtrl.dispose();
    _authorCtrl.dispose();
    _descCtrl.dispose();
    _importCtrl.dispose();
    _catalogSearchCtrl.dispose();
    super.dispose();
  }

  List<Recipe> get _activeRecipes =>
      widget.store.recipes.where((r) => !r.deleted).toList();

  List<Recipe> get _selectedExportRecipes {
    final all = _activeRecipes;
    return switch (_scope) {
      1 => all.where((r) => r.isFavorite).toList(),
      2 => all.where((r) => r.category == _filterCat).toList(),
      3 => all.where((r) => _manualSelectedIds.contains(r.id)).toList(),
      _ => all,
    };
  }

  CookbookPack _buildCurrentPack() {
    final seedIds = {for (final p in kSeedProducts) p.id};
    return CookbookShareService.buildPack(
      bookTitle: _bookTitleCtrl.text,
      authorName: _authorCtrl.text,
      selectedRecipes: _selectedExportRecipes,
      allProducts: widget.store.products,
      seedProductIds: seedIds,
    );
  }

  Future<CookbookPack> _buildPackWithPhotos() {
    final seedIds = {for (final p in kSeedProducts) p.id};
    return CookbookShareService.buildPackWithPhotos(
      bookTitle: _bookTitleCtrl.text,
      authorName: _authorCtrl.text,
      selectedRecipes: _selectedExportRecipes,
      allProducts: widget.store.products,
      seedProductIds: seedIds,
      loadAssetBytes: (assetPath) async {
        try {
          final bd = await rootBundle.load(assetPath);
          return bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes);
        } catch (_) {
          return null;
        }
      },
      resolveCachedPhotoForUrl: PlatformHelper.cachedPhotoPathSync,
    );
  }

  Future<void> _publishToCloud({PublishedCookbookRecord? existing}) async {
    final isRu = widget.store.lang == 'ru';
    final selected = _selectedExportRecipes;
    if (selected.isEmpty || _publishingCloud) return;

    setState(() {
      _publishingCloud = true;
      _publishError = '';
      _publishProgressText =
          isRu ? 'Подготовка рецептов и фото...' : 'Preparing recipes and photos...';
    });

    try {
      final pack = await _buildPackWithPhotos();
      final res = await _cloud.publishCookbook(
        pack: pack,
        description: _descCtrl.text.trim().isNotEmpty
            ? _descCtrl.text.trim()
            : (existing?.description ?? ''),
        isPublic: existing != null ? existing.isPublic : _publishPublic,
        existingCode: existing?.code,
        editToken: existing?.editToken,
        onPhotoProgress: (done, total) {
          if (!mounted) return;
          setState(() {
            _publishProgressText = isRu
                ? 'Загрузка фото: $done из $total...'
                : 'Uploading photos: $done / $total...';
          });
        },
      );
      await widget.onSavePublishedBook?.call(res.record);
      final post = CookbookCloudService.formatCloudThreadsPost(
        code: res.record.code,
        title: res.record.title,
        authorName: res.record.authorName,
        previewTitles: [for (final r in selected) r.title],
        totalRecipes: res.record.recipeCount,
        photoCount: res.photoCount,
        shareUrl: res.record.shareUrl,
        isRu: isRu,
      );
      await Clipboard.setData(ClipboardData(text: post));
      if (!mounted) return;
      setState(() {
        _publishingCloud = false;
        _publishProgressText = '';
        _justPublished = res.record;
        _publishedBooks = [
          res.record,
          for (final b in _publishedBooks)
            if (b.code != res.record.code) b,
        ];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isRu
                ? 'Готово! Код ${res.record.code} и пост для Threads скопированы.'
                : 'Published! Code ${res.record.code} and Threads post copied.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      setState(() {
        _publishingCloud = false;
        _publishProgressText = '';
        _publishError = raw.startsWith('Bad state: ')
            ? raw.substring('Bad state: '.length)
            : raw;
      });
    }
  }

  Future<void> _deletePublished(PublishedCookbookRecord rec) async {
    final isRu = widget.store.lang == 'ru';
    try {
      await _cloud.deletePublishedBook(code: rec.code, editToken: rec.editToken);
      await widget.onRemovePublishedBook?.call(rec.code);
      if (!mounted) return;
      setState(() {
        _publishedBooks.removeWhere((b) => b.code == rec.code);
        if (_justPublished?.code == rec.code) _justPublished = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isRu ? 'Книга ${rec.code} удалена из облака' : 'Book ${rec.code} removed',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Future<void> _copyForThreads() async {
    final isRu = widget.store.lang == 'ru';
    final selected = _selectedExportRecipes;
    if (selected.isEmpty) return;

    final pack = _buildCurrentPack();
    final fullPost = CookbookShareService.formatThreadsPost(pack, isRu: isRu);
    final chunks = CookbookShareService.splitForThreads(fullPost);
    final toCopy = chunks.length > 1 ? chunks.join('\n\n---\n\n') : chunks.first;
    await Clipboard.setData(ClipboardData(text: toCopy));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          chunks.length > 1
              ? (isRu
                  ? 'Скопировано для Threads (${chunks.length} части по лимиту символов, разделитель ---)!'
                  : 'Copied for Threads (${chunks.length} parts, separated by ---)!')
              : (isRu
                  ? 'Текстовый код книги скопирован!'
                  : 'Text cookbook code copied!'),
        ),
      ),
    );
  }

  Future<void> _saveJsonFile() async {
    final isRu = widget.store.lang == 'ru';
    final selected = _selectedExportRecipes;
    if (selected.isEmpty) return;
    final pack = await _buildPackWithPhotos();
    final raw = CookbookShareService.encodeJson(pack);
    final savedPath = await PlatformHelper.saveCookbookJsonFile(
      raw,
      suggestedName: 'family-cookbook.chtobook.json',
    );
    if (!mounted || savedPath == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isRu ? 'Книга сохранена: $savedPath' : 'Cookbook saved: $savedPath',
        ),
      ),
    );
  }

  Map<String, Recipe> get _activeById => {
        for (final r in _activeRecipes) r.id: r,
      };

  Map<String, Recipe> get _activeByTitle {
    final map = <String, Recipe>{};
    for (final r in _activeRecipes) {
      final norm = r.title.trim().toLowerCase();
      if (norm.isNotEmpty) {
        map.putIfAbsent(norm, () => r);
      }
    }
    return map;
  }

  Recipe? _findExistingMatch(
    Recipe incoming, {
    required Map<String, Recipe> byId,
    required Map<String, Recipe> byTitle,
  }) {
    final normTitle = incoming.title.trim().toLowerCase();
    return byId[incoming.id] ?? (normTitle.isEmpty ? null : byTitle[normTitle]);
  }

  bool _willUpgradePhoto(Recipe incoming, Recipe? existing) =>
      existing != null &&
      !hasUsableRecipePhoto(existing.imagePath) &&
      incoming.imagePath.trim().isNotEmpty;

  void _applyDecodedPack(CookbookPack pack, {String? fileSummary}) {
    final byId = _activeById;
    final byTitle = _activeByTitle;
    setState(() {
      _decodedPack = pack;
      _importError = '';
      _loadedFileSummary = fileSummary ?? '';
      _importSelectedIds = {
        for (final r in pack.recipes)
          if (() {
            final existing =
                _findExistingMatch(r, byId: byId, byTitle: byTitle);
            return existing == null || _willUpgradePhoto(r, existing);
          }())
            r.id,
      };
    });
  }

  bool get _hasRemoteCodeOrUrl {
    final raw = _importCtrl.text.trim();
    if (raw.isEmpty || raw.startsWith('{') || raw.contains(CookbookShareService.codePrefix)) {
      return false;
    }
    return CookbookCloudService.extractBookCode(raw) != null ||
        CookbookCloudService.extractHttpUrl(raw) != null;
  }

  void _decodeIncoming(String raw, {String? fileSummary}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _decodedPack = null;
        _importSelectedIds = {};
        _importError = '';
        _loadedFileSummary = '';
      });
      return;
    }

    if (!trimmed.startsWith('{') &&
        !trimmed.contains(CookbookShareService.codePrefix)) {
      final code = CookbookCloudService.extractBookCode(trimmed);
      final url = CookbookCloudService.extractHttpUrl(trimmed);
      if (code != null || url != null) {
        setState(() {
          _importError = '';
        });
        return;
      }
    }

    try {
      final pack = CookbookShareService.decodeFromAnyText(raw);
      _applyDecodedPack(pack, fileSummary: fileSummary);
    } catch (e) {
      setState(() {
        _decodedPack = null;
        _importSelectedIds = {};
        _importError = e.toString();
        _loadedFileSummary = '';
      });
    }
  }

  Future<void> _loadFromCodeOrUrl([String? overrideInput]) async {
    final isRu = widget.store.lang == 'ru';
    final raw = (overrideInput ?? _importCtrl.text).trim();
    if (raw.isEmpty || _downloadingRemote) return;

    final code = CookbookCloudService.extractBookCode(raw);
    final url = CookbookCloudService.extractHttpUrl(raw);
    if (code == null && url == null) {
      _decodeIncoming(raw);
      return;
    }

    setState(() {
      _downloadingRemote = true;
      _importError = '';
    });

    try {
      final RemoteCookbookLoadResult res;
      if (code != null && (url == null || url.contains('/book/'))) {
        res = await _cloud.fetchByBookCode(code);
      } else {
        res = await _cloud.fetchFromUrl(url!, widget.store.products);
      }
      if (!mounted) return;
      setState(() => _downloadingRemote = false);
      if (res.pack.recipes.isEmpty) {
        setState(() {
          _decodedPack = null;
          _importSelectedIds = {};
          _loadedFileSummary = '';
          _importError = isRu
              ? 'Не удалось найти рецепты в «${res.sourceLabel}».'
              : 'No recipes found in "${res.sourceLabel}".';
        });
        return;
      }
      _applyDecodedPack(
        res.pack,
        fileSummary: isRu
            ? 'Загружено из ${res.sourceLabel} (${res.pack.recipes.length} рец.)'
            : 'Loaded from ${res.sourceLabel} (${res.pack.recipes.length} recipes)',
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      setState(() {
        _downloadingRemote = false;
        _decodedPack = null;
        _importSelectedIds = {};
        _loadedFileSummary = '';
        _importError = msg.startsWith('Bad state: ')
            ? msg.substring('Bad state: '.length)
            : msg;
      });
    }
  }

  Future<void> _importFromDocument() async {
    final isRu = widget.store.lang == 'ru';
    final picked = await PlatformHelper.pickDocumentFile();
    if (picked == null) return;
    final lower = picked.name.toLowerCase();
    try {
      late final CookbookPack pack;
      if (lower.endsWith('.docx')) {
        pack = DocxCookbookImporter.parseDocxBytes(
          picked.bytes,
          widget.store.products,
          bookTitle: picked.name.replaceAll(RegExp(r'\.docx$', caseSensitive: false), ''),
        );
      } else if (lower.endsWith('.json')) {
        final raw = utf8.decode(picked.bytes, allowMalformed: true);
        pack = CookbookShareService.decodeFromAnyText(raw);
      } else {
        final raw = utf8.decode(picked.bytes, allowMalformed: true);
        pack = DocxCookbookImporter.parseTextBundle(
          raw,
          widget.store.products,
          bookTitle: picked.name.replaceAll(RegExp(r'\.(txt|md)$', caseSensitive: false), ''),
        );
      }
      if (!mounted) return;
      if (pack.recipes.isEmpty) {
        setState(() {
          _decodedPack = null;
          _importSelectedIds = {};
          _loadedFileSummary = '';
          _importError = isRu
              ? 'В файле «${picked.name}» не найдено рецептов. Проверьте, чтобы у рецептов были ингредиенты или шаги.'
              : 'No recipes detected in "${picked.name}".';
        });
        return;
      }
      _importCtrl.clear();
      _applyDecodedPack(
        pack,
        fileSummary: isRu
            ? 'Загружен файл «${picked.name}» (${pack.recipes.length} рец.)'
            : 'Loaded "${picked.name}" (${pack.recipes.length} recipes)',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _decodedPack = null;
        _importSelectedIds = {};
        _loadedFileSummary = '';
        _importError = e.toString();
      });
    }
  }

  Future<void> _loadCatalog() async {
    if (_catalogLoading) return;
    setState(() {
      _catalogLoading = true;
      _catalogError = '';
      _catalogLoadedOnce = true;
    });
    try {
      final items = await _cloud.fetchCatalog(
        query: _catalogSearchCtrl.text,
        sort: _catalogSort,
      );
      if (!mounted) return;
      setState(() {
        _catalogLoading = false;
        _catalogItems = items;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      setState(() {
        _catalogLoading = false;
        _catalogError = msg.startsWith('Bad state: ')
            ? msg.substring('Bad state: '.length)
            : msg;
      });
    }
  }

  Future<void> _openCatalogBook(PublicCookbookSummary item) async {
    final isRu = widget.store.lang == 'ru';
    if (_loadingCatalogCode != null) return;
    setState(() {
      _loadingCatalogCode = item.code;
      _catalogError = '';
    });
    try {
      final res = await _cloud.fetchByBookCode(item.code);
      if (!mounted) return;
      setState(() {
        _loadingCatalogCode = null;
        _tab = 1;
        _importCtrl.text = item.code;
      });
      _applyDecodedPack(
        res.pack,
        fileSummary: isRu
            ? 'Книга ${item.code} из каталога (${res.pack.recipes.length} рец.)'
            : 'Book ${item.code} from catalog (${res.pack.recipes.length} recipes)',
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      setState(() {
        _loadingCatalogCode = null;
        _catalogError = msg.startsWith('Bad state: ')
            ? msg.substring('Bad state: '.length)
            : msg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRu = widget.store.lang == 'ru';
    final s = S(isRu);
    final selectedExport = _selectedExportRecipes;
    final byId = _activeById;
    final byTitle = _activeByTitle;

    return Dialog(
      backgroundColor: AppColors.cardElevated,
      insetPadding: const EdgeInsets.all(14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 760),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isRu ? '📖 Обмен книгами рецептов' : '📖 Cookbook Exchange',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textTitle,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, color: AppColors.textMeta),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChipPill(
                        key: const ValueKey('share_tab_export'),
                        label: isRu ? 'Поделиться' : 'Share Book',
                        active: _tab == 0,
                        onTap: () => setState(() => _tab = 0),
                      ),
                      FilterChipPill(
                        key: const ValueKey('share_tab_import'),
                        label: isRu ? 'Код / ссылка / файл' : 'Import Code / Link',
                        active: _tab == 1,
                        onTap: () => setState(() => _tab = 1),
                      ),
                      FilterChipPill(
                        key: const ValueKey('share_tab_catalog'),
                        label: isRu ? '🌐 Каталог книг' : '🌐 Catalog',
                        active: _tab == 2,
                        onTap: () {
                          setState(() => _tab = 2);
                          if (!_catalogLoadedOnce) {
                            unawaited(_loadCatalog());
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: switch (_tab) {
                0 => _buildShareTab(isRu, s, selectedExport),
                1 => _buildImportTab(isRu, s, byId, byTitle),
                _ => _buildCatalogTab(isRu),
              },
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionPillButton(
                      label: s.cancel,
                      accent: AppColors.textMeta,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    if (_tab == 0) ...[
                      ActionPillButton(
                        label: isRu ? '💾 .json' : '💾 .json',
                        accent: AppColors.cyan,
                        onTap: selectedExport.isEmpty ? () {} : _saveJsonFile,
                      ),
                      ActionPillButton(
                        label: isRu ? '🧵 Офлайн-код' : '🧵 Offline code',
                        accent: AppColors.violet,
                        onTap: selectedExport.isEmpty ? () {} : _copyForThreads,
                      ),
                      ActionPillButton(
                        key: const ValueKey('publish_cloud_book_btn'),
                        label: _publishingCloud
                            ? (isRu ? 'Публикую...' : 'Publishing...')
                            : (isRu
                                ? '☁️ Опубликовать по коду'
                                : '☁️ Publish & Get Code'),
                        accent: AppColors.emerald,
                        filled: true,
                        onTap: (selectedExport.isEmpty || _publishingCloud)
                            ? () {}
                            : () => _publishToCloud(),
                      ),
                    ] else if (_tab == 1)
                      ActionPillButton(
                        label: isRu
                            ? 'Импортировать (${_importSelectedIds.length})'
                            : 'Import (${_importSelectedIds.length})',
                        icon: Icons.download_done_rounded,
                        accent: AppColors.emerald,
                        filled: true,
                        onTap: (_decodedPack == null || _importSelectedIds.isEmpty)
                            ? () {}
                            : () async {
                                final currentCount = widget.store.activeRecipeCount;
                                final newCount = _decodedPack!.recipes
                                    .where((r) =>
                                        _importSelectedIds.contains(r.id) &&
                                        _findExistingMatch(
                                              r,
                                              byId: byId,
                                              byTitle: byTitle,
                                            ) ==
                                            null)
                                    .length;
                                final projected = currentCount + newCount;
                                if (!widget.store.supporterUnlocked &&
                                    projected > kFreeRecipeLimit) {
                                  Navigator.of(context).pop();
                                  widget.onOpenSupporter();
                                  return;
                                }
                                final imported = await widget.onImport(
                                  _decodedPack!,
                                  _importSelectedIds,
                                );
                                if (!context.mounted) return;
                                Navigator.of(context).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      isRu
                                          ? 'Импортировано блюд: $imported'
                                          : 'Imported $imported recipes',
                                    ),
                                  ),
                                );
                              },
                      )
                    else
                      ActionPillButton(
                        label: isRu ? '🔄 Обновить каталог' : '🔄 Refresh catalog',
                        accent: AppColors.cyan,
                        onTap: _catalogLoading ? () {} : _loadCatalog,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShareTab(bool isRu, S s, List<Recipe> selectedExport) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(
          isRu
              ? 'Опубликуйте книгу с фото в один клик: сервер присвоит короткий код (например BOOK-7K3M) для Threads — другие вставят его в программу и всё скачается само.'
              : 'Publish your cookbook with photos in one click: get a short code (e.g. BOOK-7K3M) and link to share in Threads.',
          style: const TextStyle(
            color: AppColors.textMeta,
            fontSize: 12.5,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: TextField(
                controller: _bookTitleCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: isRu ? 'Название книги' : 'Book title',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _authorCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: isRu ? 'Автор (ник)' : 'Author',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _descCtrl,
          maxLines: 2,
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            labelText: isRu
                ? 'Короткое описание (необязательно)'
                : 'Short description (optional)',
          ),
        ),
        const SizedBox(height: 6),
        Material(
          type: MaterialType.transparency,
          child: CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: _publishPublic,
            activeColor: AppColors.emerald,
            onChanged: (v) => setState(() => _publishPublic = v ?? false),
            title: Text(
              isRu
                  ? 'Показать в общем каталоге книг (другие пользователи смогут найти её без кода)'
                  : 'Show in public Cookbook Catalog (discoverable by everyone)',
              style: const TextStyle(color: AppColors.textBody, fontSize: 12.5),
            ),
          ),
        ),
        if (_publishProgressText.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _publishProgressText,
                  style: const TextStyle(color: AppColors.cyan, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
        if (_publishError.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            _publishError,
            style: const TextStyle(color: AppColors.rose, fontSize: 12),
          ),
        ],
        if (_justPublished != null) ...[
          const SizedBox(height: 10),
          FrostedCard(
            padding: const EdgeInsets.all(12),
            borderColor: AppColors.emerald.withValues(alpha: 0.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isRu
                      ? '✅ Книга опубликована! Код для Threads:'
                      : '✅ Published! Code for Threads:',
                  style: const TextStyle(
                    color: AppColors.emerald,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SelectableText(
                      _justPublished!.code,
                      style: const TextStyle(
                        color: AppColors.textTitle,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5,
                      ),
                    ),
                    SelectableText(
                      _justPublished!.shareUrl,
                      style: const TextStyle(color: AppColors.cyan, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChipPill(
              label: isRu ? 'Все блюда' : 'All dishes',
              active: _scope == 0,
              onTap: () => setState(() => _scope = 0),
            ),
            FilterChipPill(
              label: isRu ? '⭐ Избранные' : '⭐ Favorites',
              active: _scope == 1,
              onTap: () => setState(() => _scope = 1),
            ),
            FilterChipPill(
              label: isRu ? 'По категории' : 'By category',
              active: _scope == 2,
              onTap: () => setState(() => _scope = 2),
            ),
            FilterChipPill(
              label: isRu ? 'Выбрать вручную' : 'Pick manually',
              active: _scope == 3,
              onTap: () => setState(() => _scope = 3),
            ),
          ],
        ),
        if (_scope == 2) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in RecipeCategory.values)
                FilterChipPill(
                  label: s.recipeCatName(c),
                  active: _filterCat == c,
                  onTap: () => setState(() => _filterCat = c),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        FrostedCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isRu
                    ? 'В набор войдёт: ${selectedExport.length} блюд'
                    : 'Selected: ${selectedExport.length} dishes',
                style: const TextStyle(
                  color: AppColors.textTitle,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 180,
                child: Material(
                  type: MaterialType.transparency,
                  child: ListView.builder(
                    itemCount: _scope == 3
                        ? _activeRecipes.length
                        : selectedExport.length,
                    itemBuilder: (_, idx) {
                      final r = _scope == 3
                          ? _activeRecipes[idx]
                          : selectedExport[idx];
                      if (_scope == 3) {
                        final checked = _manualSelectedIds.contains(r.id);
                        return CheckboxListTile(
                          dense: true,
                          value: checked,
                          activeColor: AppColors.cyan,
                          onChanged: (v) {
                            setState(() {
                              if (v == true) {
                                _manualSelectedIds.add(r.id);
                              } else {
                                _manualSelectedIds.remove(r.id);
                              }
                            });
                          },
                          title: Text(
                            r.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            s.recipeCatName(r.category),
                            style: const TextStyle(
                              color: AppColors.textMeta,
                              fontSize: 11,
                            ),
                          ),
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          '• ${r.title} (${s.recipeCatName(r.category)})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textBody,
                            fontSize: 12.5,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_publishedBooks.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            isRu ? 'Ваши опубликованные книги:' : 'Your published books:',
            style: const TextStyle(
              color: AppColors.textTitle,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final rec in _publishedBooks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FrostedCard(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.emerald.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            rec.code,
                            style: const TextStyle(
                              color: AppColors.emerald,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          rec.title,
                          style: const TextStyle(
                            color: AppColors.textTitle,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '(${rec.recipeCount} · ${rec.isPublic ? (isRu ? 'в каталоге' : 'public') : (isRu ? 'по коду' : 'unlisted')})',
                          style: const TextStyle(
                            color: AppColors.textMeta,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ActionPillButton(
                          label: isRu ? 'Обновить' : 'Update',
                          accent: AppColors.cyan,
                          onTap: _publishingCloud
                              ? () {}
                              : () => _publishToCloud(existing: rec),
                        ),
                        ActionPillButton(
                          label: isRu ? '📋 Для Threads' : '📋 Copy post',
                          accent: AppColors.emerald,
                          onTap: () async {
                            final post = CookbookCloudService.formatCloudThreadsPost(
                              code: rec.code,
                              title: rec.title,
                              authorName: rec.authorName,
                              previewTitles: const [],
                              totalRecipes: rec.recipeCount,
                              photoCount: 0,
                              shareUrl: rec.shareUrl,
                              isRu: isRu,
                            );
                            await Clipboard.setData(ClipboardData(text: post));
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isRu
                                      ? 'Пост с кодом ${rec.code} скопирован'
                                      : 'Post with code ${rec.code} copied',
                                ),
                              ),
                            );
                          },
                        ),
                        ActionPillButton(
                          label: isRu ? 'Удалить' : 'Delete',
                          accent: AppColors.rose,
                          onTap: () => _deletePublished(rec),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildImportTab(
    bool isRu,
    S s,
    Map<String, Recipe> byId,
    Map<String, Recipe> byTitle,
  ) {
    final detectedCode = CookbookCloudService.extractBookCode(_importCtrl.text);
    final detectedUrl = CookbookCloudService.extractHttpUrl(_importCtrl.text);

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(
          isRu
              ? 'Вставьте номер книги (BOOK-XXXX), пост из Threads, ссылку (Яндекс.Диск / Google Диск / HTTPS) или откройте локальный файл:'
              : 'Paste a cookbook code (BOOK-XXXX), Threads post, link (Yandex Disk / Google Drive / HTTPS), or open a file:',
          style: const TextStyle(
            color: AppColors.textMeta,
            fontSize: 12.5,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionPillButton(
              label: isRu ? 'Вставить' : 'Paste',
              icon: Icons.content_paste_rounded,
              accent: AppColors.cyan,
              onTap: () async {
                final text =
                    (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
                _importCtrl.text = text;
                if (CookbookCloudService.extractBookCode(text) != null ||
                    CookbookCloudService.extractHttpUrl(text) != null) {
                  unawaited(_loadFromCodeOrUrl(text));
                } else {
                  _decodeIncoming(text);
                }
              },
            ),
            ActionPillButton(
              label: isRu ? '📂 Файл .chtobook.json' : '📂 Open .json',
              accent: AppColors.amber,
              onTap: () async {
                final raw = await PlatformHelper.pickCookbookJsonContent();
                if (raw == null) return;
                final mb = (raw.length / (1024 * 1024)).toStringAsFixed(1);
                _importCtrl.clear();
                _decodeIncoming(
                  raw,
                  fileSummary: isRu ? 'Файл загружен ($mb МБ)' : 'File loaded ($mb MB)',
                );
              },
            ),
            ActionPillButton(
              key: const ValueKey('import_docx_btn'),
              label: isRu ? '📄 Из Word (.docx) / TXT' : '📄 From Word (.docx) / TXT',
              accent: AppColors.emerald,
              onTap: _importFromDocument,
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('import_code_input'),
          controller: _importCtrl,
          maxLines: 3,
          onChanged: _decodeIncoming,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12.5,
            fontFamily: 'Consolas',
          ),
          decoration: InputDecoration(
            hintText: isRu
                ? 'BOOK-4829, ссылка Яндекс.Диск/Google Диск или CHTOBOOK1:...'
                : 'BOOK-4829, Yandex/Google Drive URL, or CHTOBOOK1:...',
          ),
        ),
        if (_hasRemoteCodeOrUrl || _downloadingRemote) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ActionPillButton(
                key: const ValueKey('import_cloud_or_url_btn'),
                label: _downloadingRemote
                    ? (isRu ? 'Скачиваю...' : 'Downloading...')
                    : (detectedCode != null
                        ? (isRu
                            ? '⬇️ Загрузить $detectedCode'
                            : '⬇️ Load $detectedCode')
                        : (isRu ? '⬇️ Скачать по ссылке' : '⬇️ Download from URL')),
                accent: AppColors.emerald,
                filled: true,
                onTap: _downloadingRemote ? () {} : () => _loadFromCodeOrUrl(),
              ),
              if (detectedCode == null && detectedUrl != null)
                Text(
                  detectedUrl,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textMeta, fontSize: 11.5),
                ),
            ],
          ),
        ],
        if (_loadedFileSummary.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _loadedFileSummary,
            style: const TextStyle(
              color: AppColors.cyan,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        if (_importError.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _importError,
            style: const TextStyle(color: AppColors.rose, fontSize: 12),
          ),
        ],
        if (_decodedPack != null) ...[
          const SizedBox(height: 12),
          FrostedCard(
            padding: const EdgeInsets.all(12),
            borderColor: AppColors.emerald.withValues(alpha: 0.4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '📖 ${_decodedPack!.bookTitle}${_decodedPack!.authorName.isNotEmpty ? ' · ${_decodedPack!.authorName}' : ''}',
                  style: const TextStyle(
                    color: AppColors.textTitle,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isRu
                      ? 'Блюд в книге: ${_decodedPack!.recipes.length} · выбрано к импорту: ${_importSelectedIds.length}'
                      : 'Recipes: ${_decodedPack!.recipes.length} · selected: ${_importSelectedIds.length}',
                  style: const TextStyle(
                    color: AppColors.emerald,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 200,
                  child: Material(
                    type: MaterialType.transparency,
                    child: ListView.builder(
                      itemCount: _decodedPack!.recipes.length,
                      itemBuilder: (_, idx) {
                        final r = _decodedPack!.recipes[idx];
                        final existing = _findExistingMatch(
                          r,
                          byId: byId,
                          byTitle: byTitle,
                        );
                        final upgradesPhoto = _willUpgradePhoto(r, existing);
                        final dup = existing != null;
                        final checked = _importSelectedIds.contains(r.id);
                        return CheckboxListTile(
                          dense: true,
                          value: checked,
                          activeColor: AppColors.emerald,
                          onChanged: (v) {
                            setState(() {
                              if (v == true) {
                                _importSelectedIds.add(r.id);
                              } else {
                                _importSelectedIds.remove(r.id);
                              }
                            });
                          },
                          title: Text(
                            r.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            upgradesPhoto
                                ? (isRu
                                    ? '${s.recipeCatName(r.category)} · обновит фото'
                                    : '${s.recipeCatName(r.category)} · will restore photo')
                                : dup
                                    ? (isRu
                                        ? '${s.recipeCatName(r.category)} · уже есть в книге'
                                        : '${s.recipeCatName(r.category)} · already in book')
                                    : s.recipeCatName(r.category),
                            style: TextStyle(
                              color: upgradesPhoto
                                  ? AppColors.cyan
                                  : dup
                                      ? AppColors.amber
                                      : AppColors.textMeta,
                              fontSize: 11,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCatalogTab(bool isRu) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('catalog_search_input'),
                      controller: _catalogSearchCtrl,
                      onSubmitted: (_) => unawaited(_loadCatalog()),
                      style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: isRu
                            ? 'Поиск книг по названию, автору или тегу...'
                            : 'Search books by title, author, tag...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ActionPillButton(
                    label: isRu ? 'Найти' : 'Search',
                    accent: AppColors.cyan,
                    onTap: _catalogLoading ? () {} : _loadCatalog,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChipPill(
                    label: isRu ? '🔥 Популярные' : '🔥 Popular',
                    active: _catalogSort == 'popular',
                    onTap: () {
                      if (_catalogSort == 'popular') return;
                      setState(() => _catalogSort = 'popular');
                      unawaited(_loadCatalog());
                    },
                  ),
                  FilterChipPill(
                    label: isRu ? '🆕 Новые' : '🆕 Newest',
                    active: _catalogSort == 'newest',
                    onTap: () {
                      if (_catalogSort == 'newest') return;
                      setState(() => _catalogSort = 'newest');
                      unawaited(_loadCatalog());
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: _catalogLoading
              ? const Center(child: CircularProgressIndicator())
              : _catalogError.isNotEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          _catalogError,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.rose, fontSize: 13),
                        ),
                      ),
                    )
                  : _catalogItems.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              isRu
                                  ? 'В каталоге пока нет опубликованных книг — станьте первым во вкладке «Поделиться»!'
                                  : 'No public cookbooks yet — be the first to publish one!',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textMeta,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                          itemCount: _catalogItems.length,
                          itemBuilder: (_, idx) {
                            final item = _catalogItems[idx];
                            final loadingThis = _loadingCatalogCode == item.code;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: FrostedCard(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (item.coverPhotoUrl.isNotEmpty) ...[
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Image.network(
                                          item.coverPhotoUrl,
                                          width: 68,
                                          height: 68,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              _CatalogPlaceholderCover(),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                    ],
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title,
                                            style: const TextStyle(
                                              color: AppColors.textTitle,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${item.code}${item.authorName.isNotEmpty ? ' · ${item.authorName}' : ''} · 📖 ${item.recipeCount} · 📷 ${item.photoCount} · ⬇️ ${item.downloads}',
                                            style: const TextStyle(
                                              color: AppColors.cyan,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (item.description.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              item.description,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: AppColors.textBody,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                          if (item.tags.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: [
                                                for (final tag in item.tags.take(4))
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0x14FFFFFF),
                                                      borderRadius:
                                                          BorderRadius.circular(999),
                                                    ),
                                                    child: Text(
                                                      tag,
                                                      style: const TextStyle(
                                                        color: AppColors.textMeta,
                                                        fontSize: 10.5,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    ActionPillButton(
                                      key: ValueKey('catalog_open_${item.code}'),
                                      label: loadingThis
                                          ? '...'
                                          : (isRu ? 'Открыть' : 'Open'),
                                      accent: AppColors.emerald,
                                      filled: true,
                                      onTap: loadingThis
                                          ? () {}
                                          : () => _openCatalogBook(item),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}

class _CatalogPlaceholderCover extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        color: const Color(0x16FFFFFF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.menu_book_rounded, color: AppColors.textMeta),
    );
  }
}
