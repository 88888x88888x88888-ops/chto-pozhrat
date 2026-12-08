import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/seed_products.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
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
  final int initialTab;

  const CookbookShareDialog({
    super.key,
    required this.store,
    required this.onImport,
    required this.onOpenSupporter,
    this.initialTab = 0,
  });

  @override
  State<CookbookShareDialog> createState() => _CookbookShareDialogState();
}

class _CookbookShareDialogState extends State<CookbookShareDialog> {
  late int _tab; // 0 = Export / Share, 1 = Import

  // Export state
  late final TextEditingController _bookTitleCtrl;
  late final TextEditingController _authorCtrl;
  int _scope = 0; // 0 = All, 1 = Favorites, 2 = By Category, 3 = Manual
  RecipeCategory _filterCat = RecipeCategory.mains;
  late Set<String> _manualSelectedIds;

  // Import state
  final _importCtrl = TextEditingController();
  CookbookPack? _decodedPack;
  Set<String> _importSelectedIds = {};
  String _importError = '';
  String _loadedFileSummary = '';

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 1);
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
  }

  @override
  void dispose() {
    _bookTitleCtrl.dispose();
    _authorCtrl.dispose();
    _importCtrl.dispose();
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
                  ? 'Пост с кодом книги скопирован — можно публиковать в Threads!'
                  : 'Threads post with cookbook code copied!'),
        ),
      ),
    );
  }

  Future<void> _saveJsonFile() async {
    final isRu = widget.store.lang == 'ru';
    final selected = _selectedExportRecipes;
    if (selected.isEmpty) return;
    final seedIds = {for (final p in kSeedProducts) p.id};
    final pack = await CookbookShareService.buildPackWithPhotos(
      bookTitle: _bookTitleCtrl.text,
      authorName: _authorCtrl.text,
      selectedRecipes: selected,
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

  void _decodeIncoming(String raw, {String? fileSummary}) {
    if (raw.trim().isEmpty) {
      setState(() {
        _decodedPack = null;
        _importSelectedIds = {};
        _importError = '';
        _loadedFileSummary = '';
      });
      return;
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

  @override
  Widget build(BuildContext context) {
    final isRu = widget.store.lang == 'ru';
    final s = S(isRu);
    final selectedExport = _selectedExportRecipes;
    final byId = _activeById;
    final byTitle = _activeByTitle;

    return Dialog(
      backgroundColor: AppColors.cardElevated,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 740),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
              child: Row(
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
                  FilterChipPill(
                    label: isRu ? 'Поделиться' : 'Share Book',
                    active: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                  const SizedBox(width: 8),
                  FilterChipPill(
                    label: isRu ? 'Импорт книги' : 'Import Book',
                    active: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: AppColors.textMeta),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _tab == 0
                  ? ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        Text(
                          isRu
                              ? 'Упакуйте блюда вашей семьи в компактный код для Threads/мессенджеров или в файл .chtobook.json, чтобы обмениваться подборками с другими семьями.'
                              : 'Pack your family recipes into a compact code for Threads/chats or a .chtobook.json file to swap cookbooks with other families.',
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
                                  labelText: isRu ? 'От кого (ник/имя)' : 'Author',
                                ),
                              ),
                            ),
                          ],
                        ),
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
                                height: 220,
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
                                        final checked =
                                            _manualSelectedIds.contains(r.id);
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
                                                fontSize: 13),
                                          ),
                                          subtitle: Text(
                                            s.recipeCatName(r.category),
                                            style: const TextStyle(
                                                color: AppColors.textMeta,
                                                fontSize: 11),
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
                                              fontSize: 12.5),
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
                    )
                  : ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                isRu
                                    ? 'Вставьте пост с кодом CHTOBOOK1:... или загрузите файл (.chtobook.json, Word .docx, .txt):'
                                    : 'Paste a Threads post with CHTOBOOK1:... or open a file (.chtobook.json, Word .docx, .txt):',
                                style: const TextStyle(
                                  color: AppColors.textMeta,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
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
                                    (await Clipboard.getData(Clipboard.kTextPlain))
                                            ?.text ??
                                        '';
                                _importCtrl.text = text;
                                _decodeIncoming(text);
                              },
                            ),
                            ActionPillButton(
                              label: isRu ? '📂 Файл .chtobook.json' : '📂 Open .json',
                              accent: AppColors.amber,
                              onTap: () async {
                                final raw = await PlatformHelper.pickCookbookJsonContent();
                                if (raw == null) return;
                                final mb =
                                    (raw.length / (1024 * 1024)).toStringAsFixed(1);
                                _importCtrl.clear();
                                _decodeIncoming(
                                  raw,
                                  fileSummary: isRu
                                      ? 'Файл загружен ($mb МБ)'
                                      : 'File loaded ($mb MB)',
                                );
                              },
                            ),
                            ActionPillButton(
                              key: const ValueKey('import_docx_btn'),
                              label: isRu
                                  ? '📄 Из Word (.docx) / TXT'
                                  : '📄 From Word (.docx) / TXT',
                              accent: AppColors.emerald,
                              onTap: _importFromDocument,
                            ),
                          ],
                        ),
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
                        const SizedBox(height: 10),
                        TextField(
                          controller: _importCtrl,
                          maxLines: 4,
                          onChanged: _decodeIncoming,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12.5,
                            fontFamily: 'Consolas',
                          ),
                          decoration: InputDecoration(
                            hintText: 'CHTOBOOK1:H4sI...  или  {"type":"chto_pozhrat_cookbook",...}',
                          ),
                        ),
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
                                        final upgradesPhoto =
                                            _willUpgradePhoto(r, existing);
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
                                                fontSize: 13),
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
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                children: [
                  ActionPillButton(
                    label: s.cancel,
                    accent: AppColors.textMeta,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  if (_tab == 0) ...[
                    ActionPillButton(
                      label: isRu ? '💾 Сохранить .json' : '💾 Save .json',
                      accent: AppColors.cyan,
                      onTap: selectedExport.isEmpty ? () {} : _saveJsonFile,
                    ),
                    const SizedBox(width: 8),
                    ActionPillButton(
                      label: isRu ? '🧵 Скопировать для Threads' : '🧵 Copy for Threads',
                      accent: AppColors.emerald,
                      filled: true,
                      onTap: selectedExport.isEmpty ? () {} : _copyForThreads,
                    ),
                  ] else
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
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
