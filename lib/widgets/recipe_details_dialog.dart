import 'package:flutter/material.dart';

import '../data/seed_secrets.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/nutrition_calculator.dart';
import '../services/store_repository.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';
import 'recipe_photo.dart';

/// Opens a dialog showing recipe photo, dynamically scaled ingredients by servings,
/// preparation steps, KBJU per serving/100g, culinary secrets, family notes,
/// and log-cooked action. On wide screens, supports mouse edge/corner resizing.
Future<void> showRecipeDetailsDialog({
  required BuildContext context,
  required Recipe recipe,
  required FamilyStoreState store,
  required FamilyStoreNotifier notifier,
  required Map<String, ProductItem> prodMap,
  int? initialServings,
  VoidCallback? onEdit,
  VoidCallback? onDelete,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _RecipeDetailsDialog(
      recipe: recipe,
      store: store,
      notifier: notifier,
      prodMap: prodMap,
      initialServings: initialServings,
      onEdit: onEdit,
      onDelete: onDelete,
    ),
  );
}

class _RecipeDetailsDialog extends StatefulWidget {
  final Recipe recipe;
  final FamilyStoreState store;
  final FamilyStoreNotifier notifier;
  final Map<String, ProductItem> prodMap;
  final int? initialServings;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _RecipeDetailsDialog({
    required this.recipe,
    required this.store,
    required this.notifier,
    required this.prodMap,
    this.initialServings,
    this.onEdit,
    this.onDelete,
  });

  @override
  State<_RecipeDetailsDialog> createState() => _RecipeDetailsDialogState();
}

class _RecipeDetailsDialogState extends State<_RecipeDetailsDialog> {
  late int _servings;
  late bool _isFavorite;
  late String _note;
  late final TextEditingController _noteCtrl;
  bool _editingNote = false;

  bool _sizeInitialized = false;
  double _width = 700;
  double _height = 740;
  bool _isMaximized = false;
  double _restoreWidth = 700;
  double _restoreHeight = 740;

  @override
  void initState() {
    super.initState();
    _servings = (widget.initialServings ?? widget.recipe.servings).clamp(1, 50);
    _isFavorite = widget.recipe.isFavorite;
    _note = widget.recipe.note;
    _noteCtrl = TextEditingController(text: _note);
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  static String _formatAmount(double raw) {
    final rounded1 = (raw * 10).round() / 10.0;
    if ((rounded1 - rounded1.roundToDouble()).abs() < 0.05) {
      return rounded1.round().toString();
    }
    return rounded1.toStringAsFixed(1);
  }

  void _initDialogSize(Size screen) {
    if (_sizeInitialized) return;
    _sizeInitialized = true;
    final maxW = (screen.width - 32).clamp(320.0, 2400.0);
    final maxH = (screen.height - 32).clamp(320.0, 1600.0);
    final savedW = widget.store.recipeDialogWidth;
    final savedH = widget.store.recipeDialogHeight;
    _width = (savedW > 100 ? savedW : 700.0).clamp(520.0, maxW);
    _height = (savedH > 100 ? savedH : 740.0).clamp(440.0, maxH);
    _restoreWidth = _width;
    _restoreHeight = _height;
  }

  void _toggleMaximize(Size screen) {
    final maxW = (screen.width - 32).clamp(520.0, 2400.0);
    final maxH = (screen.height - 32).clamp(440.0, 1600.0);
    setState(() {
      if (_isMaximized) {
        _isMaximized = false;
        _width = _restoreWidth.clamp(520.0, maxW);
        _height = _restoreHeight.clamp(440.0, maxH);
      } else {
        _restoreWidth = _width;
        _restoreHeight = _height;
        _isMaximized = true;
        _width = maxW;
        _height = maxH;
      }
    });
    widget.notifier.setRecipeDialogSize(_width, _height);
  }

  void _resizeBy({
    required double dx,
    required double dy,
    required Size screen,
  }) {
    final maxW = (screen.width - 32).clamp(520.0, 2400.0);
    final maxH = (screen.height - 32).clamp(440.0, 1600.0);
    setState(() {
      _isMaximized = false;
      _width = (_width + dx).clamp(520.0, maxW);
      _height = (_height + dy).clamp(440.0, maxH);
    });
  }

  Future<void> _saveNote() async {
    final next = _noteCtrl.text.trim();
    setState(() {
      _note = next;
      _editingNote = false;
    });
    await widget.notifier.updateRecipeNote(widget.recipe.id, next);
  }

  Widget _buildNoteCard(bool isRu) {
    return FrostedCard(
      key: const ValueKey('recipe_note_card'),
      padding: const EdgeInsets.all(12),
      borderColor: AppColors.cyan.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isRu ? '📝 Заметки семьи' : '📝 Family Notes',
                  style: const TextStyle(
                    color: AppColors.cyan,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!_editingNote)
                ActionPillButton(
                  key: const ValueKey('recipe_note_edit_btn'),
                  label: _note.isEmpty
                      ? (isRu ? 'Добавить заметку' : 'Add note')
                      : (isRu ? 'Изменить' : 'Edit'),
                  icon: Icons.edit_note_rounded,
                  accent: AppColors.cyan,
                  onTap: () {
                    _noteCtrl.text = _note;
                    setState(() => _editingNote = true);
                  },
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (_editingNote) ...[
            TextField(
              key: const ValueKey('recipe_note_input'),
              controller: _noteCtrl,
              maxLines: 3,
              autofocus: true,
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                hintText: isRu
                    ? 'Например: соли класть чуть меньше, дети любят со сметаной...'
                    : 'e.g. Use slightly less salt, kids love extra sour cream...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.cyan),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () {
                    _noteCtrl.text = _note;
                    setState(() => _editingNote = false);
                  },
                  child: Text(isRu ? 'Отмена' : 'Cancel'),
                ),
                const SizedBox(width: 8),
                ActionPillButton(
                  key: const ValueKey('recipe_note_save_btn'),
                  label: isRu ? 'Сохранить' : 'Save',
                  filled: true,
                  accent: AppColors.emerald,
                  onTap: _saveNote,
                ),
              ],
            ),
          ] else
            Text(
              _note.isNotEmpty
                  ? _note
                  : (isRu
                      ? 'Пока нет заметок — добавьте свои подсказки по вкусу, времени или заменам.'
                      : 'No notes yet — tap Add note to keep family cooking tips.'),
              style: TextStyle(
                color: _note.isNotEmpty ? AppColors.textPrimary : AppColors.textMuted,
                fontSize: 12.5,
                height: 1.4,
                fontStyle: _note.isEmpty ? FontStyle.italic : FontStyle.normal,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final recipe = widget.recipe;
    final store = widget.store;
    final notifier = widget.notifier;
    final prodMap = widget.prodMap;
    final palette = AppThemePalette.of(context);
    final screen = MediaQuery.of(context).size;
    final canResize = screen.width >= 760;
    _initDialogSize(screen);

    final isRu = store.lang == 'ru';
    final s = S(isRu);
    final nut = NutritionCalculator.recipeNutrition(recipe, prodMap);
    final activeMember = store.members.firstWhere(
      (m) => m.id == store.activeMemberId,
      orElse: () => store.members.first,
    );
    final targets = NutritionCalculator.computeDailyTargets(activeMember);
    final mealKcal = (targets.kcal * 0.35).clamp(250, 950).toDouble();
    final recGrams =
        NutritionCalculator.recommendedPortionGrams(recipe, prodMap, mealKcal);
    final linkedSecrets = kCulinarySecrets
        .where((sec) => recipe.chefSecretIds.contains(sec.id))
        .toList();

    final baseServings = recipe.servings > 0 ? recipe.servings : 1;
    final scale = _servings / baseServings;
    final twoColumns = canResize && _width >= 880;

    final chipsRow = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilterChipPill(
          label: s.recipeCatName(recipe.category),
          active: true,
          onTap: () {},
        ),
        FilterChipPill(
          label: s.proteinName(recipe.mainProtein),
          active: false,
          onTap: () {},
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0x18FFFFFF),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: _servings != baseServings
                  ? AppColors.cyan.withValues(alpha: 0.45)
                  : AppColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                key: const ValueKey('recipe_servings_minus'),
                onTap: _servings > 1 ? () => setState(() => _servings--) : null,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    Icons.remove_rounded,
                    size: 16,
                    color: _servings > 1 ? AppColors.cyan : AppColors.textMuted,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  _servings != baseServings
                      ? '$_servings ${s.servingsWord} (${isRu ? 'база' : 'base'}: $baseServings)'
                      : '$_servings ${s.servingsWord}',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: _servings != baseServings
                        ? AppColors.cyan
                        : AppColors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              InkWell(
                key: const ValueKey('recipe_servings_plus'),
                onTap: _servings < 50 ? () => setState(() => _servings++) : null,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    Icons.add_rounded,
                    size: 16,
                    color: _servings < 50 ? AppColors.cyan : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
        FilterChipPill(
          label: '${recipe.totalMinutes} ${s.minShort}',
          active: false,
          onTap: () {},
        ),
        ActionPillButton(
          label: '${s.cookedToday} ✓',
          icon: Icons.check_circle_outline_rounded,
          accent: AppColors.emerald,
          onTap: () {
            notifier.markRecipeCooked(recipe.id);
            Navigator.of(context).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  isRu
                      ? 'Отмечено в семейном журнале: ${recipe.title}'
                      : 'Logged in family log: ${recipe.title}',
                ),
              ),
            );
          },
        ),
      ],
    );

    final nutritionCard = FrostedCard(
      padding: const EdgeInsets.all(14),
      borderColor: AppColors.emerald.withValues(alpha: 0.3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${s.perServing} (~${nut.perServing.grams.round()} ${s.unitShort(MeasureUnit.g)}):',
            style: const TextStyle(color: AppColors.textMeta, fontSize: 12),
          ),
          const SizedBox(height: 6),
          MacroBadgeRow(
            kcal: nut.perServing.kcal,
            protein: nut.perServing.protein,
            fat: nut.perServing.fat,
            carbs: nut.perServing.carbs,
            isRu: isRu,
          ),
          const SizedBox(height: 10),
          Text(
            '${s.per100g}: ${nut.per100g.kcal.round()} ${s.kcal} · ${s.protShort} ${nut.per100g.protein.round()} · ${s.fatShort} ${nut.per100g.fat.round()} · ${s.carbShort} ${nut.per100g.carbs.round()}',
            style: const TextStyle(color: AppColors.textBody, fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          Text(
            '${activeMember.emoji} ${activeMember.name}: ${isRu ? 'рекомендуемая порция под обед/ужин' : 'recommended portion'} ≈ $recGrams ${s.unitShort(MeasureUnit.g)}',
            style: const TextStyle(
              color: AppColors.emerald,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    final secretsAndSubs = <Widget>[
      if (linkedSecrets.isNotEmpty) ...[
        for (final sec in linkedSecrets)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FrostedCard(
              padding: const EdgeInsets.all(12),
              borderColor: AppColors.amber.withValues(alpha: 0.4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('💡 ', style: TextStyle(fontSize: 16)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${s.chefSecretsTitle}: ${sec.title}',
                          style: const TextStyle(
                            color: AppColors.amber,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          sec.shortRule,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
      if (recipe.substitutions.isNotEmpty)
        FrostedCard(
          padding: const EdgeInsets.all(12),
          borderColor: AppColors.violet.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isRu ? '🔄 Замены и экономия:' : '🔄 Swaps & Tips:',
                style: const TextStyle(
                  color: AppColors.violet,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              for (final sub in recipe.substitutions)
                Text(
                  '• $sub',
                  style: const TextStyle(color: AppColors.textBody, fontSize: 12.5),
                ),
            ],
          ),
        ),
    ];

    final ingredientsSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              s.ingredientsTitle,
              style: const TextStyle(
                color: AppColors.textTitle,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_servings != baseServings) ...[
              const SizedBox(width: 8),
              Text(
                isRu
                    ? 'на $_servings ${s.servingsWord}'
                    : 'for $_servings ${s.servingsWord}',
                style: const TextStyle(
                  color: AppColors.cyan,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        for (final ing in recipe.ingredients)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Text('•  ', style: TextStyle(color: AppColors.cyan)),
                Expanded(
                  child: Text(
                    ing.customName,
                    style: const TextStyle(color: AppColors.textPrimary),
                  ),
                ),
                Text(
                  '${_formatAmount(ing.amount * scale)} ${s.unitShort(ing.unit)}',
                  style: TextStyle(
                    color: _servings != baseServings
                        ? AppColors.cyan
                        : AppColors.textMeta,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    final stepsSection = recipe.steps.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.stepsTitle,
                style: const TextStyle(
                  color: AppColors.textTitle,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < recipe.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        margin: const EdgeInsets.only(right: 10, top: 1),
                        decoration: BoxDecoration(
                          color: AppColors.cyan.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              color: AppColors.cyan,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          recipe.steps[i],
                          style: const TextStyle(
                            color: AppColors.textBody,
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );

    final contentBody = twoColumns
        ? SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                chipsRow,
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RecipePhotoBanner(
                            imagePath: recipe.imagePath,
                            category: recipe.category,
                            height: 230,
                          ),
                          const SizedBox(height: 12),
                          nutritionCard,
                          const SizedBox(height: 12),
                          _buildNoteCard(isRu),
                          const SizedBox(height: 14),
                          ingredientsSection,
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (recipe.steps.isNotEmpty) ...[
                            stepsSection,
                            const SizedBox(height: 14),
                          ],
                          ...secretsAndSubs,
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          )
        : SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RecipePhotoBanner(
                  imagePath: recipe.imagePath,
                  category: recipe.category,
                  height: 210,
                ),
                const SizedBox(height: 14),
                chipsRow,
                const SizedBox(height: 14),
                nutritionCard,
                const SizedBox(height: 12),
                _buildNoteCard(isRu),
                if (secretsAndSubs.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ...secretsAndSubs,
                ],
                const SizedBox(height: 16),
                ingredientsSection,
                if (recipe.steps.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  stepsSection,
                ],
              ],
            ),
          );

    final innerCard = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          recipe.title,
                          style: const TextStyle(
                            color: AppColors.textTitle,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (recipe.sourceAuthor.isNotEmpty || recipe.cookedCount > 0)
                          Text(
                            [
                              if (recipe.sourceAuthor.isNotEmpty)
                                recipe.sourceAuthor,
                              if (recipe.cookedCount > 0)
                                isRu
                                    ? 'готовили ${recipe.cookedCount} раз'
                                    : 'cooked ${recipe.cookedCount}×',
                            ].join(' · '),
                            style: const TextStyle(
                              color: AppColors.textMeta,
                              fontSize: 11.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (screen.width >= 540) ...[
                    ActionPillButton(
                      label: '❤️ ${s.favoriteDish}',
                      accent: AppColors.rose,
                      filled: _isFavorite,
                      onTap: () async {
                        setState(() => _isFavorite = !_isFavorite);
                        await notifier.toggleFavoriteRecipe(recipe.id);
                      },
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (canResize)
                    IconButton(
                      key: const ValueKey('recipe_dialog_maximize'),
                      tooltip: _isMaximized
                          ? (isRu ? 'Обычный размер' : 'Restore size')
                          : (isRu ? 'Развернуть по экрану' : 'Expand'),
                      onPressed: () => _toggleMaximize(screen),
                      icon: Icon(
                        _isMaximized
                            ? Icons.close_fullscreen_rounded
                            : Icons.open_in_full_rounded,
                        color: AppColors.textMeta,
                        size: 19,
                      ),
                    ),
                  if (widget.onEdit != null)
                    IconButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onEdit!();
                      },
                      icon: const Icon(Icons.edit_outlined, color: AppColors.cyan),
                      tooltip: s.edit,
                    ),
                  if (widget.onDelete != null)
                    IconButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onDelete!();
                      },
                      icon: const Icon(Icons.delete_outline, color: AppColors.rose),
                      tooltip: s.delete,
                    ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: AppColors.textMeta),
                  ),
                ],
              ),
              if (screen.width < 540) ...[
                const SizedBox(height: 8),
                ActionPillButton(
                  label: '❤️ ${s.favoriteDish}',
                  accent: AppColors.rose,
                  filled: _isFavorite,
                  onTap: () async {
                    setState(() => _isFavorite = !_isFavorite);
                    await notifier.toggleFavoriteRecipe(recipe.id);
                  },
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: contentBody),
      ],
    );

    return Dialog(
      backgroundColor: palette.cardElevated,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      child: canResize
          ? SizedBox(
              width: _width,
              height: _height,
              child: Stack(
                children: [
                  innerCard,
                  // Right edge resize handle
                  Positioned(
                    top: 12,
                    bottom: 18,
                    right: 0,
                    width: 8,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeLeftRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onPanUpdate: (d) =>
                            _resizeBy(dx: d.delta.dx * 2, dy: 0, screen: screen),
                        onPanEnd: (_) =>
                            notifier.setRecipeDialogSize(_width, _height),
                      ),
                    ),
                  ),
                  // Left edge resize handle
                  Positioned(
                    top: 12,
                    bottom: 18,
                    left: 0,
                    width: 8,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeLeftRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onPanUpdate: (d) =>
                            _resizeBy(dx: -d.delta.dx * 2, dy: 0, screen: screen),
                        onPanEnd: (_) =>
                            notifier.setRecipeDialogSize(_width, _height),
                      ),
                    ),
                  ),
                  // Bottom edge resize handle
                  Positioned(
                    left: 12,
                    right: 18,
                    bottom: 0,
                    height: 8,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeUpDown,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onPanUpdate: (d) =>
                            _resizeBy(dx: 0, dy: d.delta.dy * 2, screen: screen),
                        onPanEnd: (_) =>
                            notifier.setRecipeDialogSize(_width, _height),
                      ),
                    ),
                  ),
                  // Bottom-right corner resize grip
                  Positioned(
                    right: 2,
                    bottom: 2,
                    width: 20,
                    height: 20,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeUpLeftDownRight,
                      child: GestureDetector(
                        key: const ValueKey('recipe_dialog_resize_corner'),
                        behavior: HitTestBehavior.opaque,
                        onPanUpdate: (d) => _resizeBy(
                          dx: d.delta.dx * 2,
                          dy: d.delta.dy * 2,
                          screen: screen,
                        ),
                        onPanEnd: (_) =>
                            notifier.setRecipeDialogSize(_width, _height),
                        child: Icon(
                          Icons.south_east_rounded,
                          size: 14,
                          color: AppColors.textMuted.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
              child: innerCard,
            ),
    );
  }
}
