import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/nutrition_calculator.dart';
import '../services/platform_helper.dart';
import '../services/recipe_parser.dart';
import '../services/threads_importer.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';
import 'recipe_photo.dart';

class RecipeEditorSheet extends StatefulWidget {
  final List<ProductItem> products;
  final String authorMemberId;
  final bool isRu;
  final Recipe? initialRecipe;
  final ValueChanged<Recipe> onSave;
  final bool supporterUnlocked;
  final VoidCallback? onRequestSupporter;

  const RecipeEditorSheet({
    super.key,
    required this.products,
    required this.authorMemberId,
    required this.isRu,
    required this.onSave,
    this.initialRecipe,
    this.supporterUnlocked = true,
    this.onRequestSupporter,
  });

  @override
  State<RecipeEditorSheet> createState() => _RecipeEditorSheetState();
}

class _RecipeEditorSheetState extends State<RecipeEditorSheet> {
  static const _uuid = Uuid();
  int _tab = 0; // 0 = Builder, 1 = Text + Photo, 2 = Threads

  late final TextEditingController _titleCtrl;
  late final TextEditingController _stepsCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _photoCtrl;
  late final TextEditingController _sourceAuthorCtrl;
  final _prodSearchCtrl = TextEditingController();
  final _amountCtrl = TextEditingController(text: '200');
  final _pasteCtrl = TextEditingController();
  final _threadsUrlCtrl = TextEditingController();
  final _threadsTextCtrl = TextEditingController();

  late RecipeCategory _category;
  late int _servings;
  late int _prepMin;
  late int _cookMin;
  late List<String> _tags;
  late List<RecipeIngredient> _ingredients;
  MeasureUnit _selectedUnit = MeasureUnit.g;
  ProductItem? _selectedProduct;
  bool _amountEditedByUser = false;
  ParsedRecipeResult? _parsedPreview;
  ThreadsImportResult? _threadsPreview;
  bool _threadsBusy = false;
  String _threadsStatus = '';

  @override
  void initState() {
    super.initState();
    final r = widget.initialRecipe;
    _titleCtrl = TextEditingController(text: r?.title ?? '');
    _stepsCtrl = TextEditingController(text: r == null ? '' : r.steps.join('\n'));
    _noteCtrl = TextEditingController(text: r?.note ?? '');
    _photoCtrl = TextEditingController(text: r?.imagePath ?? '');
    _sourceAuthorCtrl = TextEditingController(text: r?.sourceAuthor ?? '');
    _category = r?.category ?? RecipeCategory.mains;
    _servings = r?.servings ?? 4;
    _prepMin = r?.prepMinutes ?? 10;
    _cookMin = r?.cookMinutes ?? 25;
    _tags = [...(r?.tags ?? const ['Семейное'])];
    _ingredients = [...(r?.ingredients ?? const [])];
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _stepsCtrl.dispose();
    _noteCtrl.dispose();
    _photoCtrl.dispose();
    _sourceAuthorCtrl.dispose();
    _prodSearchCtrl.dispose();
    _amountCtrl.dispose();
    _pasteCtrl.dispose();
    _threadsUrlCtrl.dispose();
    _threadsTextCtrl.dispose();
    super.dispose();
  }

  Map<String, ProductItem> get _prodMap => {
        for (final p in widget.products)
          if (!p.deleted) p.id: p,
      };

  double _defaultQuickAmount(ProductItem p) => switch (p.defaultUnit) {
        MeasureUnit.pcs => p.id == 'egg' ? 2.0 : 1.0,
        MeasureUnit.tbsp ||
        MeasureUnit.tsp ||
        MeasureUnit.cup ||
        MeasureUnit.pinch =>
          1.0,
        MeasureUnit.ml || MeasureUnit.g => 200.0,
      };

  double _stepForUnit(MeasureUnit u, double current) => switch (u) {
        MeasureUnit.g || MeasureUnit.ml => 50.0,
        _ => (current - current.roundToDouble()).abs() > 0.01 ? 0.5 : 1.0,
      };

  String _fmtAmt(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  void _stepIngredient(int idx, double delta) {
    final ing = _ingredients[idx];
    final minVal = (ing.unit == MeasureUnit.g || ing.unit == MeasureUnit.ml)
        ? 10.0
        : 0.5;
    final nextVal = (ing.amount + delta).clamp(minVal, 10000.0);
    setState(() {
      _ingredients = [
        for (var j = 0; j < _ingredients.length; j++)
          if (j == idx) ing.copyWith(amount: nextVal) else _ingredients[j],
      ];
    });
  }

  Future<void> _editIngredientQtyDialog(int idx) async {
    final ing = _ingredients[idx];
    final s = S(widget.isRu);
    final qtyCtrl = TextEditingController(text: _fmtAmt(ing.amount));
    var unit = ing.unit;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppColors.cardElevated,
          title: Text(
            ing.customName,
            style: const TextStyle(color: AppColors.textTitle, fontSize: 16),
          ),
          content: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: qtyCtrl,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    labelText: widget.isRu ? 'Количество' : 'Quantity',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 104,
                child: DropdownButtonFormField<MeasureUnit>(
                  initialValue: unit,
                  isExpanded: true,
                  dropdownColor: AppColors.cardElevated,
                  items: [
                    for (final u in MeasureUnit.values)
                      DropdownMenuItem(value: u, child: Text(s.unitShort(u))),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => unit = v);
                  },
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () {
                final parsed = double.tryParse(qtyCtrl.text.replaceAll(',', '.'));
                if (parsed != null && parsed > 0) {
                  setState(() {
                    _ingredients = [
                      for (var j = 0; j < _ingredients.length; j++)
                        if (j == idx)
                          ing.copyWith(amount: parsed, unit: unit)
                        else
                          _ingredients[j],
                    ];
                  });
                }
                Navigator.of(ctx).pop();
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    qtyCtrl.dispose();
  }

  void _addProductIngredient(ProductItem p, {bool useSmartDefault = false}) {
    final bool smart = useSmartDefault || !_amountEditedByUser;
    final unit = smart ? p.defaultUnit : _selectedUnit;
    final parsedAmt = double.tryParse(_amountCtrl.text.replaceAll(',', '.'));
    final amt = smart
        ? _defaultQuickAmount(p)
        : (parsedAmt != null && parsedAmt > 0
            ? parsedAmt
            : _defaultQuickAmount(p));
    setState(() {
      _ingredients = [
        ..._ingredients,
        RecipeIngredient(
          id: 'ing_${_uuid.v4().substring(0, 8)}',
          productId: p.id,
          customName: p.displayName(widget.isRu),
          amount: amt,
          unit: unit,
        ),
      ];
      _prodSearchCtrl.clear();
      _selectedProduct = null;
      _amountEditedByUser = false;
    });
  }

  void _addSelectedOrCustom() {
    if (_selectedProduct != null) {
      _addProductIngredient(_selectedProduct!);
      return;
    }
    final text = _prodSearchCtrl.text.trim();
    if (text.isEmpty) return;
    final matched = RecipeParser.matchProduct(text, widget.products);
    if (matched != null) {
      _addProductIngredient(matched);
      return;
    }
    final amt = double.tryParse(_amountCtrl.text.replaceAll(',', '.')) ?? 100;
    setState(() {
      _ingredients = [
        ..._ingredients,
        RecipeIngredient(
          id: 'ing_${_uuid.v4().substring(0, 8)}',
          productId: null,
          customName: text,
          amount: amt,
          unit: _selectedUnit,
        ),
      ];
      _prodSearchCtrl.clear();
      _amountEditedByUser = false;
    });
  }

  void _selectTab(int next) {
    if ((next == 1 || next == 2) && !widget.supporterUnlocked) {
      widget.onRequestSupporter?.call();
      return;
    }
    setState(() => _tab = next);
  }

  Future<void> _pickPhotoFile() async {
    final path = await PlatformHelper.pickAndCopyDishPhoto();
    if (path != null && mounted) {
      setState(() => _photoCtrl.text = path);
    }
  }

  Future<void> _pastePhotoFromClipboard() async {
    final path = await PlatformHelper.pasteClipboardDishPhoto();
    if (!mounted) return;
    if (path != null) {
      setState(() => _photoCtrl.text = path);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isRu
                ? 'В буфере обмена нет картинки или прямой ссылки на фото'
                : 'Clipboard does not contain an image or photo URL',
          ),
        ),
      );
    }
  }

  Future<void> _fetchThreadsUrl() async {
    final url = _threadsUrlCtrl.text.trim();
    if (url.isEmpty || _threadsBusy) return;
    setState(() {
      _threadsBusy = true;
      _threadsStatus = widget.isRu
          ? 'Загружаем ветку Threads...'
          : 'Loading Threads branch...';
    });
    final res = await ThreadsRecipeImporter.importFromUrl(url, widget.products);
    if (!mounted) return;
    setState(() {
      _threadsBusy = false;
      _threadsPreview = res;
      _threadsStatus = res.statusMessage;
      if (res.rawText.isNotEmpty) {
        _threadsTextCtrl.text = res.rawText;
      }
      if (res.localImagePath.isNotEmpty && _photoCtrl.text.trim().isEmpty) {
        _photoCtrl.text = res.localImagePath;
      }
      if (res.authorHandle.isNotEmpty) {
        _sourceAuthorCtrl.text = res.authorHandle;
      }
    });
  }

  void _onThreadsTextChanged(String val) {
    final author = _sourceAuthorCtrl.text.trim();
    final res = ThreadsRecipeImporter.parseThreadsText(
      val,
      widget.products,
      authorHandle: author,
      canonicalUrl: _threadsUrlCtrl.text.trim(),
      localImagePath: _photoCtrl.text.trim(),
    );
    setState(() {
      _threadsPreview = val.trim().isEmpty ? null : res;
      if (res.authorHandle.isNotEmpty && _sourceAuthorCtrl.text.trim().isEmpty) {
        _sourceAuthorCtrl.text = res.authorHandle;
      }
    });
  }

  Widget _buildPhotoPickerRow(S s) {
    return Row(
      children: [
        SizedBox(
          width: 128,
          child: RecipePhotoBanner(
            imagePath: _photoCtrl.text.trim(),
            category: _category,
            height: 76,
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionPillButton(
                    label: s.pickPhoto,
                    icon: Icons.photo_library_outlined,
                    accent: AppColors.cyan,
                    onTap: _pickPhotoFile,
                  ),
                  ActionPillButton(
                    label: s.pastePhotoClipboard,
                    icon: Icons.content_paste_rounded,
                    accent: AppColors.violet,
                    onTap: _pastePhotoFromClipboard,
                  ),
                  if (_photoCtrl.text.trim().isNotEmpty)
                    ActionPillButton(
                      label: s.removePhoto,
                      accent: AppColors.rose,
                      onTap: () => setState(() => _photoCtrl.clear()),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _photoCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: AppColors.textBody, fontSize: 12),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: s.photoUrlHint,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _onPasteChanged(String val) {
    setState(() {
      _parsedPreview = val.trim().isEmpty
          ? null
          : RecipeParser.parseText(val, widget.products);
    });
  }

  void _loadParsedIntoBuilder(ParsedRecipeResult p, {String sourceAuthor = ''}) {
    setState(() {
      _titleCtrl.text = p.title;
      _category = p.category;
      _servings = p.servings;
      _prepMin = p.prepMinutes;
      _cookMin = p.cookMinutes;
      _tags = [...p.tags];
      _ingredients = [...p.ingredients];
      _stepsCtrl.text = p.steps.join('\n');
      if (sourceAuthor.isNotEmpty) {
        _sourceAuthorCtrl.text = sourceAuthor;
      }
      _tab = 0;
    });
  }

  void _submitBuilder() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final steps = _stepsCtrl.text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final recipe = Recipe(
      id: widget.initialRecipe?.id ?? 'rec_${_uuid.v4().substring(0, 8)}',
      title: title,
      category: _category,
      tags: _tags,
      servings: _servings.clamp(1, 30),
      prepMinutes: _prepMin,
      cookMinutes: _cookMin,
      ingredients: _ingredients,
      steps: steps,
      note: _noteCtrl.text.trim(),
      imagePath: _photoCtrl.text.trim(),
      sourceAuthor: _sourceAuthorCtrl.text.trim(),
      isFavorite: widget.initialRecipe?.isFavorite ?? false,
      authorMemberId: widget.initialRecipe?.authorMemberId ?? widget.authorMemberId,
      createdAt: widget.initialRecipe?.createdAt ?? now,
      updatedAt: now,
    );
    widget.onSave(recipe);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S(widget.isRu);
    final freqProducts =
        widget.products.where((p) => !p.deleted && p.isFrequent).take(14).toList();

    final searchQuery = _prodSearchCtrl.text.trim().toLowerCase();
    final suggestions = searchQuery.isEmpty
        ? const <ProductItem>[]
        : widget.products
            .where((p) =>
                !p.deleted &&
                (p.nameRu.toLowerCase().contains(searchQuery) ||
                    p.nameEn.toLowerCase().contains(searchQuery) ||
                    p.aliases.any((a) => a.toLowerCase().contains(searchQuery))))
            .take(6)
            .toList();

    final draftRecipe = Recipe(
      id: 'draft',
      title: _titleCtrl.text,
      servings: _servings,
      ingredients: _ingredients,
    );
    final liveNut = NutritionCalculator.recipeNutrition(draftRecipe, _prodMap);

    return Dialog(
      backgroundColor: AppColors.cardElevated,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 740),
        child: Column(
          children: [
            // Header + mode switcher
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.initialRecipe == null ? s.newRecipe : s.edit,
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
                    label: s.builderTab,
                    active: _tab == 0,
                    onTap: () => _selectTab(0),
                  ),
                  const SizedBox(width: 6),
                  FilterChipPill(
                    label: s.textPhotoImportTab,
                    active: _tab == 1,
                    onTap: () => _selectTab(1),
                  ),
                  const SizedBox(width: 6),
                  FilterChipPill(
                    label: s.threadsImportTab,
                    active: _tab == 2,
                    onTap: () => _selectTab(2),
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
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _titleCtrl,
                            style: const TextStyle(color: AppColors.textTitle, fontSize: 15),
                            decoration: InputDecoration(
                              labelText: widget.isRu ? 'Название блюда' : 'Dish name',
                              hintText: widget.isRu
                                  ? 'Например: Сырники в духовке'
                                  : 'e.g. Baked chicken bowls',
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildPhotoPickerRow(s),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                width: 230,
                                child: DropdownButtonFormField<RecipeCategory>(
                                  initialValue: _category,
                                  isExpanded: true,
                                  dropdownColor: AppColors.cardElevated,
                                  items: [
                                    for (final c in RecipeCategory.values)
                                      DropdownMenuItem(
                                        value: c,
                                        child: Text(
                                          s.recipeCatName(c),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) setState(() => _category = v);
                                  },
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('${s.servingsWord}: ',
                                      style: const TextStyle(color: AppColors.textMeta)),
                                  IconButton(
                                    onPressed: () => setState(
                                        () => _servings = (_servings - 1).clamp(1, 30)),
                                    icon: const Icon(Icons.remove_circle_outline, size: 20),
                                  ),
                                  Text(
                                    '$_servings',
                                    style: const TextStyle(
                                      color: AppColors.textTitle,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => setState(
                                        () => _servings = (_servings + 1).clamp(1, 30)),
                                    icon: const Icon(Icons.add_circle_outline, size: 20),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // Quick frequent chips
                          Text(
                            s.frequentChips,
                            style: const TextStyle(
                              color: AppColors.textMeta,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final fp in freqProducts)
                                InkWell(
                                  onTap: () => _addProductIngredient(
                                    fp,
                                    useSmartDefault: true,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: AppColors.cyan.withValues(alpha: 0.11),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: AppColors.cyan.withValues(alpha: 0.28),
                                      ),
                                    ),
                                    child: Text(
                                      '+ ${fp.displayName(widget.isRu).split('(').first.trim()}',
                                      maxLines: 1,
                                      softWrap: false,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          // Ingredient input row
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: _prodSearchCtrl,
                                  onChanged: (_) => setState(() => _selectedProduct = null),
                                  decoration: InputDecoration(
                                    hintText: widget.isRu
                                        ? 'Начните вводить продукт...'
                                        : 'Type ingredient...',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 80,
                                child: TextField(
                                  controller: _amountCtrl,
                                  onChanged: (_) => _amountEditedByUser = true,
                                  keyboardType: const TextInputType.numberWithOptions(
                                      decimal: true),
                                  decoration: InputDecoration(
                                    hintText: widget.isRu ? 'Кол-во' : 'Qty',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 104,
                                child: DropdownButtonFormField<MeasureUnit>(
                                  initialValue: _selectedUnit,
                                  isExpanded: true,
                                  dropdownColor: AppColors.cardElevated,
                                  items: [
                                    for (final u in MeasureUnit.values)
                                      DropdownMenuItem(
                                        value: u,
                                        child: Text(
                                          s.unitShort(u),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) setState(() => _selectedUnit = v);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              ActionPillButton(
                                label: s.add,
                                icon: Icons.add_rounded,
                                filled: true,
                                onTap: _addSelectedOrCustom,
                              ),
                            ],
                          ),
                          if (suggestions.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final sg in suggestions)
                                  ActionChip(
                                    backgroundColor: const Color(0x18FFFFFF),
                                    label: Text(
                                      '${sg.displayName(widget.isRu)} (${sg.kcalPer100.round()} ${s.kcal})',
                                      maxLines: 1,
                                      softWrap: false,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 12,
                                      ),
                                    ),
                                    onPressed: () => _addProductIngredient(
                                      sg,
                                      useSmartDefault: !_amountEditedByUser,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          // Added ingredients list + quick inline qty adjust
                          for (var i = 0; i < _ingredients.length; i++)
                            Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0x0FFFFFFF),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.hairline),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    _ingredients[i].productId != null
                                        ? Icons.verified_outlined
                                        : Icons.edit_note_rounded,
                                    size: 16,
                                    color: _ingredients[i].productId != null
                                        ? AppColors.emerald
                                        : AppColors.amber,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _ingredients[i].customName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => _stepIngredient(
                                      i,
                                      -_stepForUnit(
                                        _ingredients[i].unit,
                                        _ingredients[i].amount,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.remove_rounded,
                                      size: 16,
                                      color: AppColors.textMeta,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  InkWell(
                                    onTap: () => _editIngredientQtyDialog(i),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 4),
                                      child: Text(
                                        '${_fmtAmt(_ingredients[i].amount)} ${s.unitShort(_ingredients[i].unit)}',
                                        style: const TextStyle(
                                          color: AppColors.cyan,
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => _stepIngredient(
                                      i,
                                      _stepForUnit(
                                        _ingredients[i].unit,
                                        _ingredients[i].amount,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 16,
                                      color: AppColors.textMeta,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  IconButton(
                                    onPressed: () => setState(() {
                                      _ingredients = [..._ingredients]..removeAt(i);
                                    }),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 17,
                                      color: AppColors.textMuted,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 10),
                          // Live KBJU preview
                          FrostedCard(
                            padding: const EdgeInsets.all(12),
                            borderColor: AppColors.emerald.withValues(alpha: 0.35),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.isRu
                                      ? 'Всё блюдо: ${liveNut.total.grams.round()} г · ${s.perServing} (из $_servings): ${liveNut.perServing.grams.round()} г'
                                      : 'Whole dish: ${liveNut.total.grams.round()} g · ${s.perServing} (of $_servings): ${liveNut.perServing.grams.round()} g',
                                  style: const TextStyle(
                                    color: AppColors.textMeta,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                MacroBadgeRow(
                                  kcal: liveNut.perServing.kcal,
                                  protein: liveNut.perServing.protein,
                                  fat: liveNut.perServing.fat,
                                  carbs: liveNut.perServing.carbs,
                                  isRu: widget.isRu,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _stepsCtrl,
                            maxLines: 4,
                            style: const TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                            decoration: InputDecoration(
                              labelText: '${s.stepsTitle} (по 1 шагу на строку)',
                              alignLabelWithHint: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const ValueKey('editor_note_input'),
                            controller: _noteCtrl,
                            maxLines: 3,
                            style: const TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                            decoration: InputDecoration(
                              labelText: widget.isRu
                                  ? '📝 Заметки семьи (секреты, замены, подача)'
                                  : '📝 Family notes (tips, swaps, serving)',
                              alignLabelWithHint: true,
                            ),
                          ),
                        ],
                      ),
                    )
                  : _tab == 1
                      ? SingleChildScrollView(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildPhotoPickerRow(s),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      widget.isRu
                                          ? 'Вставьте текст рецепта и фото (копипастом из буфера или файлом):'
                                          : 'Paste recipe text & photo (from clipboard or file):',
                                      style: const TextStyle(
                                        color: AppColors.textBody,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  ActionPillButton(
                                    label: widget.isRu ? 'Вставить текст' : 'Paste text',
                                    icon: Icons.content_paste_rounded,
                                    accent: AppColors.cyan,
                                    onTap: () async {
                                      final txt = (await Clipboard.getData(
                                                  Clipboard.kTextPlain))
                                              ?.text ??
                                          '';
                                      if (txt.isEmpty) return;
                                      _pasteCtrl.text = txt;
                                      _onPasteChanged(txt);
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  ActionPillButton(
                                    label: s.fillExample,
                                    icon: Icons.auto_fix_high_rounded,
                                    onTap: () {
                                      const sample = '''Куриные тефтели в томатном соусе
На 4 порции, время 35 мин
Ингредиенты:
- Фарш куриный 500 г
- Рис 80 г
- Яйцо 1 шт
- Лук репчатый 1 шт
- Морковь 1 шт
- Томатная паста 2 ст.л.
- Соль по вкусу
Приготовление:
1. Смешайте куриный фарш с отварным рисом, яйцом и мелко нарезанным луком.
2. Сформируйте тефтели и выложите в форму.
3. Разведите томатную пасту в 250 мл воды с морковью, залейте и запекайте 30 минут при 180 °C.''';
                                      _pasteCtrl.text = sample;
                                      _onPasteChanged(sample);
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _pasteCtrl,
                                maxLines: 7,
                                onChanged: _onPasteChanged,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13.5,
                                ),
                                decoration: InputDecoration(
                                  hintText: s.pasteHint,
                                  alignLabelWithHint: true,
                                ),
                              ),
                              if (_parsedPreview != null) ...[
                                const SizedBox(height: 14),
                                _buildParsedPreviewCard(_parsedPreview!, s),
                              ],
                            ],
                          ),
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _threadsUrlCtrl,
                                      style: const TextStyle(
                                          color: AppColors.textPrimary,
                                          fontSize: 13.5),
                                      decoration: InputDecoration(
                                        labelText: widget.isRu
                                            ? 'Ссылка на пост Threads (https://www.threads.com/...)'
                                            : 'Threads post URL (https://www.threads.com/...)',
                                        hintText: 'https://www.threads.com/share/...',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ActionPillButton(
                                    label: _threadsBusy
                                        ? '...'
                                        : (widget.isRu
                                            ? 'Загрузить ветку'
                                            : 'Fetch thread'),
                                    icon: Icons.cloud_download_outlined,
                                    accent: AppColors.cyan,
                                    filled: true,
                                    onTap: _threadsBusy ? null : _fetchThreadsUrl,
                                  ),
                                ],
                              ),
                              if (_threadsStatus.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  _threadsStatus,
                                  style: TextStyle(
                                    color: (_threadsPreview?.needsManualBranchPaste ??
                                            false)
                                        ? AppColors.amber
                                        : AppColors.emerald,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              _buildPhotoPickerRow(s),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _sourceAuthorCtrl,
                                style: const TextStyle(
                                    color: AppColors.textPrimary, fontSize: 13),
                                decoration: InputDecoration(
                                  isDense: true,
                                  labelText: widget.isRu
                                      ? 'Автор ветки (например @username)'
                                      : 'Thread author (@username)',
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      widget.isRu
                                          ? 'Текст ветки и комментариев автора (если рецепт разбит на 1/2, 2/2 — скопируйте целиком):'
                                          : 'Thread & author comments text:',
                                      style: const TextStyle(
                                          color: AppColors.textBody, fontSize: 12.5),
                                    ),
                                  ),
                                  ActionPillButton(
                                    label: widget.isRu
                                        ? 'Вставить из буфера'
                                        : 'Paste branch',
                                    icon: Icons.content_paste_rounded,
                                    accent: AppColors.violet,
                                    onTap: () async {
                                      final txt = (await Clipboard.getData(
                                                  Clipboard.kTextPlain))
                                              ?.text ??
                                          '';
                                      if (txt.isEmpty) return;
                                      _threadsTextCtrl.text = txt;
                                      _onThreadsTextChanged(txt);
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: _threadsTextCtrl,
                                maxLines: 6,
                                onChanged: _onThreadsTextChanged,
                                style: const TextStyle(
                                    color: AppColors.textPrimary, fontSize: 13.5),
                                decoration: InputDecoration(
                                  hintText: widget.isRu
                                      ? 'Вставьте скопированную ветку или ответы автора из Threads...'
                                      : 'Paste copied Threads post & replies...',
                                ),
                              ),
                              if (_threadsPreview != null) ...[
                                const SizedBox(height: 12),
                                _buildParsedPreviewCard(_threadsPreview!.parsed, s),
                              ],
                            ],
                          ),
                        ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ActionPillButton(
                    label: s.cancel,
                    accent: AppColors.textMeta,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  if (_tab == 1 && _parsedPreview != null) ...[
                    const SizedBox(width: 8),
                    ActionPillButton(
                      label: widget.isRu ? 'Доработать' : 'Edit in Builder',
                      accent: AppColors.violet,
                      onTap: () => _loadParsedIntoBuilder(
                        _parsedPreview!,
                        sourceAuthor: _sourceAuthorCtrl.text.trim(),
                      ),
                    ),
                  ],
                  if (_tab == 2 && _threadsPreview != null) ...[
                    const SizedBox(width: 8),
                    ActionPillButton(
                      label: widget.isRu ? 'Доработать' : 'Edit in Builder',
                      accent: AppColors.violet,
                      onTap: () => _loadParsedIntoBuilder(
                        _threadsPreview!.parsed,
                        sourceAuthor: _sourceAuthorCtrl.text.trim(),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  ActionPillButton(
                    label: s.addToCookbook,
                    icon: Icons.check_rounded,
                    accent: AppColors.emerald,
                    filled: true,
                    onTap: () {
                      if (_tab == 1) {
                        final p = _parsedPreview;
                        if (p == null) return;
                        widget.onSave(
                          p.toRecipe(authorMemberId: widget.authorMemberId).copyWith(
                                imagePath: _photoCtrl.text.trim(),
                                sourceAuthor: _sourceAuthorCtrl.text.trim(),
                              ),
                        );
                        Navigator.of(context).pop();
                      } else if (_tab == 2) {
                        final tp = _threadsPreview;
                        if (tp == null) return;
                        widget.onSave(
                          tp.parsed
                              .toRecipe(authorMemberId: widget.authorMemberId)
                              .copyWith(
                                imagePath: _photoCtrl.text.trim().isNotEmpty
                                    ? _photoCtrl.text.trim()
                                    : tp.localImagePath,
                                sourceAuthor: _sourceAuthorCtrl.text.trim().isNotEmpty
                                    ? _sourceAuthorCtrl.text.trim()
                                    : tp.authorHandle,
                              ),
                        );
                        Navigator.of(context).pop();
                      } else {
                        _submitBuilder();
                      }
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

  Widget _buildParsedPreviewCard(ParsedRecipeResult parsed, S s) {
    final previewNut = NutritionCalculator.recipeNutrition(
      parsed.toRecipe(),
      _prodMap,
    );
    return FrostedCard(
      padding: const EdgeInsets.all(14),
      borderColor: AppColors.cyan.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            parsed.title,
            style: const TextStyle(
              color: AppColors.textTitle,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${parsed.servings} ${s.servingsWord} · ${parsed.cookMinutes} ${s.minShort} · ${parsed.matchedProductsCount}/${parsed.ingredients.length} ${s.matchedCatalog}',
            style: const TextStyle(
              color: AppColors.emerald,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          MacroBadgeRow(
            kcal: previewNut.perServing.kcal,
            protein: previewNut.perServing.protein,
            fat: previewNut.perServing.fat,
            carbs: previewNut.perServing.carbs,
            isRu: widget.isRu,
          ),
          if (parsed.ingredients.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              parsed.ingredients
                  .map((i) =>
                      '• ${i.customName} — ${i.amount} ${s.unitShort(i.unit)}')
                  .join('\n'),
              style: const TextStyle(
                color: AppColors.textBody,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
