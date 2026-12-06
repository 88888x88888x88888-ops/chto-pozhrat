import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/nutrition_calculator.dart';
import '../services/platform_helper.dart';
import '../services/recipe_parser.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';
import 'recipe_photo.dart';

class RecipeEditorSheet extends StatefulWidget {
  final List<ProductItem> products;
  final String authorMemberId;
  final bool isRu;
  final Recipe? initialRecipe;
  final ValueChanged<Recipe> onSave;

  const RecipeEditorSheet({
    super.key,
    required this.products,
    required this.authorMemberId,
    required this.isRu,
    required this.onSave,
    this.initialRecipe,
  });

  @override
  State<RecipeEditorSheet> createState() => _RecipeEditorSheetState();
}

class _RecipeEditorSheetState extends State<RecipeEditorSheet> {
  static const _uuid = Uuid();
  int _tab = 0; // 0 = Builder, 1 = Smart Paste

  late final TextEditingController _titleCtrl;
  late final TextEditingController _stepsCtrl;
  late final TextEditingController _photoCtrl;
  final _prodSearchCtrl = TextEditingController();
  final _amountCtrl = TextEditingController(text: '200');
  final _pasteCtrl = TextEditingController();

  late RecipeCategory _category;
  late int _servings;
  late int _prepMin;
  late int _cookMin;
  late List<String> _tags;
  late List<RecipeIngredient> _ingredients;
  MeasureUnit _selectedUnit = MeasureUnit.g;
  ProductItem? _selectedProduct;
  ParsedRecipeResult? _parsedPreview;

  @override
  void initState() {
    super.initState();
    final r = widget.initialRecipe;
    _titleCtrl = TextEditingController(text: r?.title ?? '');
    _stepsCtrl = TextEditingController(text: r == null ? '' : r.steps.join('\n'));
    _photoCtrl = TextEditingController(text: r?.imagePath ?? '');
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
    _photoCtrl.dispose();
    _prodSearchCtrl.dispose();
    _amountCtrl.dispose();
    _pasteCtrl.dispose();
    super.dispose();
  }

  Map<String, ProductItem> get _prodMap => {
        for (final p in widget.products)
          if (!p.deleted) p.id: p,
      };

  void _addProductIngredient(ProductItem p) {
    final amt = double.tryParse(_amountCtrl.text.replaceAll(',', '.')) ??
        (p.defaultUnit == MeasureUnit.pcs || p.defaultUnit == MeasureUnit.tbsp
            ? 2
            : 150);
    setState(() {
      _ingredients = [
        ..._ingredients,
        RecipeIngredient(
          id: 'ing_${_uuid.v4().substring(0, 8)}',
          productId: p.id,
          customName: p.displayName(widget.isRu),
          amount: amt,
          unit: p.defaultUnit == MeasureUnit.g ? _selectedUnit : p.defaultUnit,
        ),
      ];
      _prodSearchCtrl.clear();
      _selectedProduct = null;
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
    });
  }

  void _onPasteChanged(String val) {
    setState(() {
      _parsedPreview = val.trim().isEmpty
          ? null
          : RecipeParser.parseText(val, widget.products);
    });
  }

  void _loadParsedIntoBuilder(ParsedRecipeResult p) {
    setState(() {
      _titleCtrl.text = p.title;
      _category = p.category;
      _servings = p.servings;
      _prepMin = p.prepMinutes;
      _cookMin = p.cookMinutes;
      _tags = [...p.tags];
      _ingredients = [...p.ingredients];
      _stepsCtrl.text = p.steps.join('\n');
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
      imagePath: _photoCtrl.text.trim(),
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
                    onTap: () => setState(() => _tab = 0),
                  ),
                  const SizedBox(width: 8),
                  FilterChipPill(
                    label: s.smartPasteTab,
                    active: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                  const SizedBox(width: 8),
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
                          Row(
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
                                          onTap: () async {
                                            final path =
                                                await PlatformHelper.pickAndCopyDishPhoto();
                                            if (path != null && mounted) {
                                              setState(() => _photoCtrl.text = path);
                                            }
                                          },
                                        ),
                                        if (_photoCtrl.text.trim().isNotEmpty)
                                          ActionPillButton(
                                            label: s.removePhoto,
                                            accent: AppColors.rose,
                                            onTap: () =>
                                                setState(() => _photoCtrl.clear()),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _photoCtrl,
                                      onChanged: (_) => setState(() {}),
                                      style: const TextStyle(
                                          color: AppColors.textBody, fontSize: 12),
                                      decoration: InputDecoration(
                                        isDense: true,
                                        hintText: s.photoUrlHint,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                width: 200,
                                child: DropdownButtonFormField<RecipeCategory>(
                                  initialValue: _category,
                                  dropdownColor: AppColors.cardElevated,
                                  items: [
                                    for (final c in RecipeCategory.values)
                                      DropdownMenuItem(
                                        value: c,
                                        child: Text(s.recipeCatName(c)),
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
                                  onTap: () => _addProductIngredient(fp),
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
                                  keyboardType: const TextInputType.numberWithOptions(
                                      decimal: true),
                                  decoration: InputDecoration(
                                    hintText: widget.isRu ? 'Кол-во' : 'Qty',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 88,
                                child: DropdownButtonFormField<MeasureUnit>(
                                  initialValue: _selectedUnit,
                                  dropdownColor: AppColors.cardElevated,
                                  items: [
                                    for (final u in MeasureUnit.values)
                                      DropdownMenuItem(
                                        value: u,
                                        child: Text(s.unitShort(u)),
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
                                    onPressed: () {
                                      setState(() {
                                        _selectedProduct = sg;
                                        _selectedUnit = sg.defaultUnit;
                                        _amountCtrl.text =
                                            sg.defaultUnit == MeasureUnit.pcs ||
                                                    sg.defaultUnit == MeasureUnit.tbsp
                                                ? '2'
                                                : '200';
                                      });
                                      _addProductIngredient(sg);
                                    },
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
                                  Text(
                                    '${_ingredients[i].amount} ${s.unitShort(_ingredients[i].unit)}',
                                    style: const TextStyle(
                                      color: AppColors.cyan,
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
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
                                  '${s.perServing} (${liveNut.perServing.grams.round()} ${s.unitShort(MeasureUnit.g)}):',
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
                                child: Text(
                                  widget.isRu
                                      ? 'Вставьте текст рецепта из чата/сайта — приложение само разберёт продукты и КБЖУ:'
                                      : 'Paste any recipe text — products & KBJU will be matched automatically:',
                                  style: const TextStyle(
                                    color: AppColors.textBody,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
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
                            maxLines: 8,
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
                            FrostedCard(
                              padding: const EdgeInsets.all(14),
                              borderColor: AppColors.cyan.withValues(alpha: 0.4),
                              child: Builder(builder: (_) {
                                final parsed = _parsedPreview!;
                                final previewNut = NutritionCalculator.recipeNutrition(
                                  parsed.toRecipe(),
                                  _prodMap,
                                );
                                return Column(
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
                                    const SizedBox(height: 10),
                                    Text(
                                      parsed.ingredients
                                          .map((i) => '• ${i.customName} — ${i.amount} ${s.unitShort(i.unit)}')
                                          .join('\n'),
                                      style: const TextStyle(
                                        color: AppColors.textBody,
                                        fontSize: 12.5,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                );
                              }),
                            ),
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
                      onTap: () => _loadParsedIntoBuilder(_parsedPreview!),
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
                        widget.onSave(p.toRecipe(authorMemberId: widget.authorMemberId));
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
}
