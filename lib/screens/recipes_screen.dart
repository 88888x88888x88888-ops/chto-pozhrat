import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/nutrition_calculator.dart';
import '../services/store_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/recipe_editor_sheet.dart';

class RecipesScreen extends ConsumerStatefulWidget {
  const RecipesScreen({super.key});

  @override
  ConsumerState<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends ConsumerState<RecipesScreen> {
  final _searchCtrl = TextEditingController();
  RecipeCategory? _selectedCat;
  bool _onlyWanted = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openEditor(FamilyStoreState store, {Recipe? initial}) {
    final notifier = ref.read(familyStoreProvider.notifier);
    showDialog(
      context: context,
      builder: (_) => RecipeEditorSheet(
        products: store.products,
        authorMemberId: store.activeMemberId,
        isRu: store.lang == 'ru',
        initialRecipe: initial,
        onSave: (r) => notifier.saveRecipe(r),
      ),
    );
  }

  void _openDetails(
    BuildContext context,
    Recipe recipe,
    FamilyStoreState store,
    Map<String, ProductItem> prodMap,
  ) {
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
    final notifier = ref.read(familyStoreProvider.notifier);

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.cardElevated,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680, maxHeight: 680),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        recipe.title,
                        style: const TextStyle(
                          color: AppColors.textTitle,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openEditor(store, initial: recipe);
                      },
                      icon: const Icon(Icons.edit_outlined, color: AppColors.cyan),
                      tooltip: s.edit,
                    ),
                    IconButton(
                      onPressed: () {
                        notifier.deleteRecipe(recipe.id);
                        Navigator.of(ctx).pop();
                      },
                      icon: const Icon(Icons.delete_outline, color: AppColors.rose),
                      tooltip: s.delete,
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded, color: AppColors.textMeta),
                    ),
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilterChipPill(
                            label: s.recipeCatName(recipe.category),
                            active: true,
                            onTap: () {},
                          ),
                          FilterChipPill(
                            label: '${recipe.servings} ${s.servingsWord}',
                            active: false,
                            onTap: () {},
                          ),
                          FilterChipPill(
                            label: '${recipe.totalMinutes} ${s.minShort}',
                            active: false,
                            onTap: () {},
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
                      ),
                      const SizedBox(height: 16),
                      Text(
                        s.ingredientsTitle,
                        style: const TextStyle(
                          color: AppColors.textTitle,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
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
                                '${ing.amount} ${s.unitShort(ing.unit)}',
                                style: const TextStyle(
                                  color: AppColors.textMeta,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(familyStoreProvider);
    final notifier = ref.read(familyStoreProvider.notifier);
    final isRu = store.lang == 'ru';
    final s = S(isRu);
    final prodMap = {
      for (final p in store.products)
        if (!p.deleted) p.id: p,
    };

    final query = _searchCtrl.text.trim().toLowerCase();
    final votesForWeek = store.votes
        .where((v) => !v.deleted && v.weekKey == store.currentWeekKey)
        .toList();

    final recipes = store.recipes.where((r) {
      if (r.deleted) return false;
      if (_selectedCat != null && r.category != _selectedCat) return false;
      if (_onlyWanted && !votesForWeek.any((v) => v.recipeId == r.id)) return false;
      if (query.isNotEmpty) {
        final matchTitle = r.title.toLowerCase().contains(query);
        final matchIng = r.ingredients
            .any((ing) => ing.customName.toLowerCase().contains(query));
        final matchTag = r.tags.any((t) => t.toLowerCase().contains(query));
        if (!matchTitle && !matchIng && !matchTag) return false;
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.navRecipes,
                      style: const TextStyle(
                        color: AppColors.textTitle,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${recipes.length} ${isRu ? 'блюд в семейной книге' : 'recipes in cookbook'}',
                      style: const TextStyle(color: AppColors.textMeta, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              ActionPillButton(
                label: s.newRecipe,
                icon: Icons.add_rounded,
                accent: AppColors.cyan,
                filled: true,
                onTap: () => _openEditor(store),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: s.search,
                    prefixIcon:
                        const Icon(Icons.search_rounded, color: AppColors.textMuted),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilterChipPill(
                label: isRu ? '👍 Семья хочет' : '👍 Wanted',
                active: _onlyWanted,
                onTap: () => setState(() => _onlyWanted = !_onlyWanted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            children: [
              FilterChipPill(
                label: s.all,
                active: _selectedCat == null,
                onTap: () => setState(() => _selectedCat = null),
              ),
              const SizedBox(width: 6),
              for (final cat in RecipeCategory.values) ...[
                FilterChipPill(
                  label: s.recipeCatName(cat),
                  active: _selectedCat == cat,
                  onTap: () => setState(() => _selectedCat = cat),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 980
                  ? 3
                  : (constraints.maxWidth >= 600 ? 2 : 1);
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 205,
                ),
                itemCount: recipes.length,
                itemBuilder: (_, idx) {
                  final r = recipes[idx];
                  final nut = NutritionCalculator.recipeNutrition(r, prodMap);
                  final recipeVotes =
                      votesForWeek.where((v) => v.recipeId == r.id).toList();
                  final votedByMe =
                      recipeVotes.any((v) => v.memberId == store.activeMemberId);

                  return InkWell(
                    onTap: () => _openDetails(context, r, store, prodMap),
                    borderRadius: BorderRadius.circular(14),
                    child: FrostedCard(
                      padding: const EdgeInsets.all(14),
                      borderColor: votedByMe
                          ? AppColors.emerald.withValues(alpha: 0.45)
                          : AppColors.border,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  r.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textTitle,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: () => notifier.toggleFavoriteRecipe(r.id),
                                icon: Icon(
                                  r.isFavorite
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  color: r.isFavorite
                                      ? AppColors.amber
                                      : AppColors.textMuted,
                                  size: 20,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${s.recipeCatName(r.category)} · ${r.totalMinutes} ${s.minShort} · ${r.servings} ${s.servingsWord}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textMeta, fontSize: 12),
                          ),
                          const Spacer(),
                          MacroBadgeRow(
                            kcal: nut.perServing.kcal,
                            protein: nut.perServing.protein,
                            fat: nut.perServing.fat,
                            carbs: nut.perServing.carbs,
                            isRu: isRu,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              ActionPillButton(
                                label: votedByMe
                                    ? '${s.wantedThisWeek} (${recipeVotes.length})'
                                    : '${s.wantThisWeek}${recipeVotes.isNotEmpty ? ' (${recipeVotes.length})' : ''}',
                                icon: votedByMe
                                    ? Icons.thumb_up_alt_rounded
                                    : Icons.thumb_up_off_alt_rounded,
                                accent: AppColors.emerald,
                                filled: votedByMe,
                                onTap: () => notifier.toggleVote(r.id),
                              ),
                              const Spacer(),
                              if (recipeVotes.isNotEmpty)
                                Row(
                                  children: [
                                    for (final v in recipeVotes.take(3))
                                      Text(
                                        store.members
                                                .where((m) => m.id == v.memberId)
                                                .map((m) => m.emoji)
                                                .firstOrNull ??
                                            '👍',
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
