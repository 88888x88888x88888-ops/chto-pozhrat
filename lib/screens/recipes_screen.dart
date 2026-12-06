import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/seed_secrets.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/nutrition_calculator.dart';
import '../services/store_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/cookbook_share_dialog.dart';
import '../widgets/glass_card.dart';
import '../widgets/recipe_editor_sheet.dart';
import '../widgets/recipe_photo.dart';
import '../widgets/supporter_dialog.dart';

class RecipesScreen extends ConsumerStatefulWidget {
  const RecipesScreen({super.key});

  @override
  ConsumerState<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends ConsumerState<RecipesScreen> {
  final _searchCtrl = TextEditingController();
  final _searchFocusNode = FocusNode();
  int _mainTab = 0; // 0 = Recipes, 1 = Culinary Secrets
  RecipeCategory? _selectedCat;
  MainProtein? _selectedProtein;
  String? _selectedScenario;
  String? _secretTopic;
  bool _onlyWanted = false;
  bool _headerVisible = true;
  double _scrollAccum = 0;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool _handleScroll(ScrollNotification n) {
    if (n is! ScrollUpdateNotification || n.metrics.axis != Axis.vertical) {
      return false;
    }
    if (_searchFocusNode.hasFocus) {
      if (!_headerVisible) {
        setState(() {
          _headerVisible = true;
          _scrollAccum = 0;
        });
      }
      return false;
    }
    final pixels = n.metrics.pixels;
    if (pixels < 0 || pixels > n.metrics.maxScrollExtent) return false;
    if (pixels <= 10) {
      if (!_headerVisible) {
        setState(() {
          _headerVisible = true;
          _scrollAccum = 0;
        });
      }
      return false;
    }

    final delta = n.scrollDelta ?? 0;
    if (delta == 0) return false;
    if ((delta > 0 && _scrollAccum < 0) || (delta < 0 && _scrollAccum > 0)) {
      _scrollAccum = 0;
    }
    _scrollAccum += delta;

    if (_headerVisible && _scrollAccum > 28 && pixels > 40) {
      setState(() {
        _headerVisible = false;
        _scrollAccum = 0;
      });
    } else if (!_headerVisible && _scrollAccum < -14) {
      setState(() {
        _headerVisible = true;
        _scrollAccum = 0;
      });
    }
    return false;
  }

  void _openSupporterDialog(FamilyStoreState store) {
    final notifier = ref.read(familyStoreProvider.notifier);
    showDialog(
      context: context,
      builder: (_) => SupporterDialog(
        isRu: store.lang == 'ru',
        alreadyUnlocked: store.supporterUnlocked,
        currentKind: store.supporterKind,
        onUnlock: (kind) async {
          await notifier.unlockSupporter(kind);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                store.lang == 'ru'
                    ? 'Семейный Плюс открыт для всей семьи! Спасибо за тепло ✨'
                    : 'Family Plus unlocked for your whole family! Thank you ✨',
              ),
            ),
          );
        },
      ),
    );
  }

  void _openEditor(FamilyStoreState store, {Recipe? initial}) {
    if (initial == null && !store.canAddMoreRecipes) {
      _openSupporterDialog(store);
      return;
    }
    final notifier = ref.read(familyStoreProvider.notifier);
    showDialog(
      context: context,
      builder: (_) => RecipeEditorSheet(
        products: store.products,
        authorMemberId: store.activeMemberId,
        isRu: store.lang == 'ru',
        initialRecipe: initial,
        supporterUnlocked: store.supporterUnlocked,
        onRequestSupporter: () => _openSupporterDialog(store),
        onSave: (r) => notifier.saveRecipe(r),
      ),
    );
  }

  void _openShareDialog(FamilyStoreState store) {
    final notifier = ref.read(familyStoreProvider.notifier);
    showDialog(
      context: context,
      builder: (_) => CookbookShareDialog(
        store: store,
        onImport: (pack, ids) =>
            notifier.importCookbookPack(pack, selectedRecipeIds: ids),
        onOpenSupporter: () => _openSupporterDialog(store),
      ),
    );
  }

  bool _matchesScenario(Recipe r, String scenario) => switch (scenario) {
        'quick_15' => r.activeMinutes <= 15 || r.totalMinutes <= 20,
        'fit_pp' => r.category == RecipeCategory.fitLight ||
            r.tags.any((t) => t.contains('ПП') || t.contains('Высокий белок')),
        'holiday' => r.tags.any((t) => t.contains('Праздник')) || r.canPrepAhead,
        'prep_ahead' =>
            r.canPrepAhead || r.tags.any((t) => t.contains('На 2 дня') || t.contains('Заготовка')),
        'kids' => r.category == RecipeCategory.kids ||
            r.tags.any((t) => t.contains('Детям')),
        _ => true,
      };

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
    final linkedSecrets = kCulinarySecrets
        .where((sec) => recipe.chefSecretIds.contains(sec.id))
        .toList();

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
          constraints: const BoxConstraints(maxWidth: 680, maxHeight: 700),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                child: Row(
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
                      RecipePhotoBanner(
                        imagePath: recipe.imagePath,
                        category: recipe.category,
                        height: 210,
                      ),
                      const SizedBox(height: 14),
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
                            label: s.proteinName(recipe.mainProtein),
                            active: false,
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
                          ActionPillButton(
                            label: '${s.cookedToday} ✓',
                            icon: Icons.check_circle_outline_rounded,
                            accent: AppColors.emerald,
                            onTap: () {
                              notifier.markRecipeCooked(recipe.id);
                              Navigator.of(ctx).pop();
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

  Widget _buildFilterStrip(FamilyStoreState store, FamilyStoreNotifier notifier, S s) {
    final mode = store.cookbookViewMode;
    final scenarios = ['quick_15', 'fit_pp', 'holiday', 'prep_ahead', 'kids'];

    Widget rowCourses() => SizedBox(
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
        );

    Widget rowProteins() => SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            children: [
              FilterChipPill(
                label: s.all,
                active: _selectedProtein == null,
                onTap: () => setState(() => _selectedProtein = null),
              ),
              const SizedBox(width: 6),
              for (final prot in MainProtein.values) ...[
                FilterChipPill(
                  label: s.proteinName(prot),
                  active: _selectedProtein == prot,
                  onTap: () => setState(() => _selectedProtein = prot),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        );

    Widget rowScenarios() => SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            children: [
              FilterChipPill(
                label: s.all,
                active: _selectedScenario == null,
                onTap: () => setState(() => _selectedScenario = null),
              ),
              const SizedBox(width: 6),
              for (final sc in scenarios) ...[
                FilterChipPill(
                  label: s.scenarioName(sc),
                  active: _selectedScenario == sc,
                  onTap: () => setState(() => _selectedScenario = sc),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        );

    return switch (mode) {
      CookbookViewMode.byCourse => rowCourses(),
      CookbookViewMode.byProtein => rowProteins(),
      CookbookViewMode.byScenario => rowScenarios(),
      CookbookViewMode.hybrid => Column(
          children: [
            rowScenarios(),
            const SizedBox(height: 6),
            rowCourses(),
          ],
        ),
    };
  }

  Widget _buildSecretsTab(FamilyStoreState store, S s, Map<String, ProductItem> prodMap) {
    final topics = ['baking', 'meat', 'soups', 'breakfast', 'salads', 'sides', 'prep'];
    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = kCulinarySecrets.where((sec) {
      if (_secretTopic != null && sec.topic != _secretTopic) return false;
      if (query.isNotEmpty) {
        final hit = sec.title.toLowerCase().contains(query) ||
            sec.shortRule.toLowerCase().contains(query) ||
            sec.details.toLowerCase().contains(query);
        if (!hit) return false;
      }
      return true;
    }).toList();

    final recipeById = {
      for (final r in store.recipes)
        if (!r.deleted) r.id: r,
    };

    return Column(
      children: [
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            children: [
              FilterChipPill(
                label: s.all,
                active: _secretTopic == null,
                onTap: () => setState(() => _secretTopic = null),
              ),
              const SizedBox(width: 6),
              for (final t in topics) ...[
                FilterChipPill(
                  label: s.secretTopicName(t),
                  active: _secretTopic == t,
                  onTap: () => setState(() => _secretTopic = t),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
            itemCount: filtered.length,
            itemBuilder: (_, idx) {
              final sec = filtered[idx];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FrostedCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: AppColors.cyan.withValues(alpha: 0.25),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text('💡 ', style: TextStyle(fontSize: 16)),
                          Expanded(
                            child: Text(
                              sec.title,
                              style: const TextStyle(
                                color: AppColors.textTitle,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.cyan.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              s.secretTopicName(sec.topic),
                              maxLines: 1,
                              softWrap: false,
                              style: const TextStyle(
                                color: AppColors.cyan,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        sec.shortRule,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        sec.details,
                        style: const TextStyle(
                          color: AppColors.textBody,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                                sec.sourceAuthor,
                                style: const TextStyle(
                                  color: AppColors.textMeta,
                                  fontSize: 11.5,
                                ),
                              ),
                              for (final rid in sec.relatedRecipeIds)
                                if (recipeById.containsKey(rid))
                                  ActionPillButton(
                                    label: '→ ${recipeById[rid]!.title}',
                                    accent: AppColors.emerald,
                                    onTap: () => _openDetails(
                                      context,
                                      recipeById[rid]!,
                                      store,
                                      prodMap,
                                    ),
                                  ),
                            ],
                          ),
                      const SizedBox(height: 6),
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
      final mode = store.cookbookViewMode;
      if ((mode == CookbookViewMode.byCourse || mode == CookbookViewMode.hybrid) &&
          _selectedCat != null &&
          r.category != _selectedCat) {
        return false;
      }
      if (mode == CookbookViewMode.byProtein &&
          _selectedProtein != null &&
          r.mainProtein != _selectedProtein) {
        return false;
      }
      if ((mode == CookbookViewMode.byScenario || mode == CookbookViewMode.hybrid) &&
          _selectedScenario != null &&
          !_matchesScenario(r, _selectedScenario!)) {
        return false;
      }
      if (_onlyWanted && !votesForWeek.any((v) => v.recipeId == r.id)) return false;
      if (query.isNotEmpty) {
        final matchTitle = r.title.toLowerCase().contains(query);
        final matchIng =
            r.ingredients.any((ing) => ing.customName.toLowerCase().contains(query));
        final matchTag = r.tags.any((t) => t.toLowerCase().contains(query));
        if (!matchTitle && !matchIng && !matchTag) return false;
      }
      return true;
    }).toList();

    final narrow = MediaQuery.of(context).size.width < 600;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRect(
          child: AnimatedAlign(
            key: const ValueKey('recipes_sticky_header'),
            alignment: Alignment.bottomCenter,
            heightFactor: _headerVisible ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: _headerVisible ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: narrow
                        ? const EdgeInsets.fromLTRB(16, 10, 16, 8)
                        : const EdgeInsets.fromLTRB(22, 18, 22, 12),
                    child: EyebrowPageHeader(
                      eyebrow: _mainTab == 0
                          ? (isRu ? 'СЕМЕЙНАЯ КНИГА РЕЦЕПТОВ' : 'FAMILY COOKBOOK')
                          : (isRu ? 'КУЛИНАРНЫЕ ЛАЙФХАКИ' : 'CHEF SECRETS'),
                      title: _mainTab == 0 ? s.navRecipes : s.secretsSubTab,
                      trailing: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilterChipPill(
                            label: s.recipesSubTab,
                            active: _mainTab == 0,
                            onTap: () => setState(() {
                              _mainTab = 0;
                              _headerVisible = true;
                              _scrollAccum = 0;
                            }),
                          ),
                          FilterChipPill(
                            label: s.secretsSubTab,
                            active: _mainTab == 1,
                            onTap: () => setState(() {
                              _mainTab = 1;
                              _headerVisible = true;
                              _scrollAccum = 0;
                            }),
                          ),
                          if (_mainTab == 0)
                            PopupMenuButton<CookbookViewMode>(
                              tooltip: s.cookbookViewLabel,
                              color: AppColors.cardElevated,
                              onSelected: (v) {
                                setState(() {
                                  _selectedCat = null;
                                  _selectedProtein = null;
                                  _selectedScenario = null;
                                });
                                notifier.setCookbookViewMode(v);
                              },
                              itemBuilder: (_) => [
                                for (final v in CookbookViewMode.values)
                                  PopupMenuItem(
                                    value: v,
                                    child: Text(
                                      '${store.cookbookViewMode == v ? '✓ ' : '   '}${s.viewModeName(v)}',
                                      style: const TextStyle(
                                          color: AppColors.textPrimary),
                                    ),
                                  ),
                              ],
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 11, vertical: 7),
                                decoration: BoxDecoration(
                                  color: const Color(0x0EFFFFFF),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.view_carousel_outlined,
                                        size: 15, color: AppColors.textMeta),
                                    const SizedBox(width: 5),
                                    Text(
                                      s.viewModeName(store.cookbookViewMode),
                                      maxLines: 1,
                                      softWrap: false,
                                      style: const TextStyle(
                                        color: AppColors.textBody,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ActionPillButton(
                            label: s.shareCookbook,
                            icon: Icons.ios_share_rounded,
                            accent: AppColors.cyan,
                            onTap: () => _openShareDialog(store),
                          ),
                          ActionPillButton(
                            label: store.supporterUnlocked
                                ? (isRu ? 'Плюс ✓' : 'Plus ✓')
                                : s.supporterTitle,
                            accent: store.supporterUnlocked
                                ? AppColors.emerald
                                : AppColors.amber,
                            onTap: () => _openSupporterDialog(store),
                          ),
                          ActionPillButton(
                            label: s.newRecipe,
                            icon: Icons.add_rounded,
                            filled: true,
                            onTap: () => _openEditor(store),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: narrow ? 16 : 18),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            focusNode: _searchFocusNode,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(
                                color: AppColors.textPrimary, fontSize: 14),
                            decoration: InputDecoration(
                              hintText: s.search,
                              prefixIcon: const Icon(Icons.search_rounded,
                                  color: AppColors.textMuted),
                            ),
                          ),
                        ),
                        if (_mainTab == 0) ...[
                          const SizedBox(width: 8),
                          FilterChipPill(
                            label: isRu ? '👍 Семья хочет' : '👍 Wanted',
                            active: _onlyWanted,
                            onTap: () =>
                                setState(() => _onlyWanted = !_onlyWanted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_mainTab == 0) ...[
                    _buildFilterStrip(store, notifier, s),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _handleScroll,
            child: _mainTab == 1
                ? _buildSecretsTab(store, s, prodMap)
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final usableWidth =
                          (constraints.maxWidth - 36).clamp(240.0, 4000.0);
                      final cols =
                          ((usableWidth + 12) / 302).floor().clamp(1, 8);
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          mainAxisExtent: 332,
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
                        padding: EdgeInsets.zero,
                        borderColor: votedByMe
                            ? AppColors.emerald.withValues(alpha: 0.45)
                            : AppColors.border,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Stack(
                              children: [
                                RecipePhotoBanner(
                                  imagePath: r.imagePath,
                                  category: r.category,
                                  height: 124,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(13),
                                  ),
                                ),
                                if (r.chefSecretIds.isNotEmpty)
                                  Positioned(
                                    top: 8,
                                    left: 8,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xB80B101A),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                            color: AppColors.border),
                                      ),
                                      child: Text(
                                        '💡 ${r.chefSecretIds.length}',
                                        maxLines: 1,
                                        softWrap: false,
                                        style: const TextStyle(
                                          color: AppColors.amber,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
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
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              height: 1.24,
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
                                    const SizedBox(height: 2),
                                    Text(
                                      '${s.recipeCatName(r.category)} · ${r.totalMinutes} ${s.minShort} · ${r.servings} ${s.servingsWord}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: AppColors.textMeta, fontSize: 12),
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
                                        if (r.cookedCount > 0)
                                          Padding(
                                            padding: const EdgeInsets.only(right: 6),
                                            child: Text(
                                              '✓${r.cookedCount}',
                                              style: const TextStyle(
                                                color: AppColors.textMeta,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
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
        ),
      ],
    );
  }
}
