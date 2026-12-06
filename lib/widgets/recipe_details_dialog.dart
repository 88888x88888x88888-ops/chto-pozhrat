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
/// preparation steps, KBJU per serving/100g, culinary secrets, and log-cooked action.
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

  @override
  void initState() {
    super.initState();
    _servings = (widget.initialServings ?? widget.recipe.servings).clamp(1, 50);
    _isFavorite = widget.recipe.isFavorite;
  }

  static String _formatAmount(double raw) {
    final rounded1 = (raw * 10).round() / 10.0;
    if ((rounded1 - rounded1.roundToDouble()).abs() < 0.05) {
      return rounded1.round().toString();
    }
    return rounded1.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final recipe = widget.recipe;
    final store = widget.store;
    final notifier = widget.notifier;
    final prodMap = widget.prodMap;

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

    return Dialog(
      backgroundColor: AppColors.cardElevated,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
        child: Column(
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
                                  if (recipe.sourceAuthor.isNotEmpty) recipe.sourceAuthor,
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
                      if (MediaQuery.of(context).size.width >= 540) ...[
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
                  if (MediaQuery.of(context).size.width < 540) ...[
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
            Expanded(
              child: SingleChildScrollView(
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
                    Wrap(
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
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
                                onTap: _servings > 1
                                    ? () => setState(() => _servings--)
                                    : null,
                                borderRadius: BorderRadius.circular(999),
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: Icon(
                                    Icons.remove_rounded,
                                    size: 16,
                                    color: _servings > 1
                                        ? AppColors.cyan
                                        : AppColors.textMuted,
                                  ),
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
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
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              InkWell(
                                key: const ValueKey('recipe_servings_plus'),
                                onTap: _servings < 50
                                    ? () => setState(() => _servings++)
                                    : null,
                                borderRadius: BorderRadius.circular(999),
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: Icon(
                                    Icons.add_rounded,
                                    size: 16,
                                    color: _servings < 50
                                        ? AppColors.cyan
                                        : AppColors.textMuted,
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
                    ),
                    const SizedBox(height: 14),
                    FrostedCard(
                      padding: const EdgeInsets.all(14),
                      borderColor: AppColors.emerald.withValues(alpha: 0.3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${s.perServing} (~${nut.perServing.grams.round()} ${s.unitShort(MeasureUnit.g)}):',
                            style: const TextStyle(
                              color: AppColors.textMeta,
                              fontSize: 12,
                            ),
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
                            style: const TextStyle(
                              color: AppColors.textBody,
                              fontSize: 12.5,
                            ),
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
                    ),
                    if (linkedSecrets.isNotEmpty) ...[
                      const SizedBox(height: 14),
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
                    if (recipe.substitutions.isNotEmpty) ...[
                      const SizedBox(height: 8),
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
                                style: const TextStyle(
                                  color: AppColors.textBody,
                                  fontSize: 12.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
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
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (recipe.steps.isNotEmpty) ...[
                      const SizedBox(height: 16),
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
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
