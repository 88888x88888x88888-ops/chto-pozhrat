import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/platform_helper.dart';
import '../services/store_repository.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import 'family_sync_screen.dart';
import 'nutrition_screen.dart';
import 'recipes_screen.dart';
import 'shopping_screen.dart';
import 'weekly_plan_screen.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _tabIndex = 0;
  bool _mobileTopBarVisible = true;
  double _mobileScrollAccum = 0;

  bool _handleMobileScroll(ScrollNotification n) {
    if (n is! ScrollUpdateNotification || n.metrics.axis != Axis.vertical) {
      return false;
    }
    final pixels = n.metrics.pixels;
    if (pixels < 0 || pixels > n.metrics.maxScrollExtent) return false;
    if (pixels <= 10) {
      if (!_mobileTopBarVisible) {
        setState(() {
          _mobileTopBarVisible = true;
          _mobileScrollAccum = 0;
        });
      }
      return false;
    }

    final delta = n.scrollDelta ?? 0;
    if (delta == 0) return false;
    if ((delta > 0 && _mobileScrollAccum < 0) ||
        (delta < 0 && _mobileScrollAccum > 0)) {
      _mobileScrollAccum = 0;
    }
    _mobileScrollAccum += delta;

    if (_mobileTopBarVisible && _mobileScrollAccum > 28 && pixels > 40) {
      setState(() {
        _mobileTopBarVisible = false;
        _mobileScrollAccum = 0;
      });
    } else if (!_mobileTopBarVisible && _mobileScrollAccum < -14) {
      setState(() {
        _mobileTopBarVisible = true;
        _mobileScrollAccum = 0;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(familyStoreProvider);
    final notifier = ref.read(familyStoreProvider.notifier);
    final isRu = store.lang == 'ru';
    final s = S(isRu);
    final wide = MediaQuery.of(context).size.width >= 860;

    final visibleMembers = store.members.where((m) => !m.deleted).toList();
    final activeMember = visibleMembers.firstWhere(
      (m) => m.id == store.activeMemberId,
      orElse: () => visibleMembers.isNotEmpty ? visibleMembers.first : store.members.first,
    );

    final navItems = [
      (icon: Icons.menu_book_rounded, label: s.navRecipes),
      (icon: Icons.calendar_view_week_rounded, label: s.navPlanner),
      (icon: Icons.shopping_cart_outlined, label: s.navShopping),
      (icon: Icons.monitor_heart_outlined, label: s.navKbju),
      (icon: Icons.hub_outlined, label: s.navFamily),
    ];

    final page = switch (_tabIndex) {
      0 => const RecipesScreen(),
      1 => WeeklyPlanScreen(onOpenShopping: () => setState(() => _tabIndex = 2)),
      2 => const ShoppingScreen(),
      3 => const NutritionScreen(),
      _ => const FamilySyncScreen(),
    };

    final syncActive = store.syncConfig.mode != SyncMode.offline;
    final isWindowsDesktop =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
    final palette = AppThemePalette.of(context);

    return Container(
      decoration: isWindowsDesktop
          ? BoxDecoration(
              color: palette.desktopGlassVeil,
              border: Border.all(color: const Color(0x1EFFFFFF)),
            )
          : BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [palette.mobileBgTop, palette.mobileBgBottom],
              ),
            ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              if (isWindowsDesktop)
                _FramelessTitleBar(title: s.appTitle, version: kAppVersion),
              Expanded(
                child: !store.memberSelected
                    ? _FirstLaunchMemberGate(
                        isRu: isRu,
                        s: s,
                        members: visibleMembers,
                        onSelectMember: (id) => notifier.setActiveMember(id),
                        onAddSelf: ({
                          required String name,
                          required String emoji,
                          required MemberRole role,
                        }) =>
                            notifier.addSelfAndSelect(
                          name: name,
                          emoji: emoji,
                          role: role,
                        ),
                        onToggleLang: (nextRu) =>
                            notifier.setLang(nextRu ? 'ru' : 'en'),
                      )
                    : wide
                    ? Row(
                        children: [
                          // Desktop 2-pane Frosted Glass sidebar matching reference
                          Container(
                            width: 224,
                            decoration: const BoxDecoration(
                              color: AppColors.sidebarBg,
                              border: Border(
                                right: BorderSide(color: AppColors.hairline),
                              ),
                            ),
                            padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!isWindowsDesktop) ...[
                                  Row(
                                    children: [
                                      const _AppIconEmblem(size: 24),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          s.appTitle,
                                          maxLines: 1,
                                          softWrap: false,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: AppColors.textTitle,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                // Active family member badge (locked; change only in Settings)
                                _ActiveMemberBadge(
                                  active: activeMember,
                                  hint: s.changeInSettingsHint,
                                ),
                                const SizedBox(height: 14),
                                for (var i = 0; i < navItems.length; i++)
                                  _SidebarNavItem(
                                    icon: navItems[i].icon,
                                    label: navItems[i].label,
                                    active: _tabIndex == i,
                                    onTap: () => setState(() => _tabIndex = i),
                                  ),
                                const Spacer(),
                                Row(
                                  children: [
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: syncActive
                                            ? AppColors.emerald
                                            : AppColors.textMuted,
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        syncActive ? 'Sync ON' : 'Offline',
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    _LangSegmentedPill(
                                      isRu: isRu,
                                      onToggle: (nextRu) =>
                                          notifier.setLang(nextRu ? 'ru' : 'en'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Expanded(child: page),
                        ],
                      )
                    : Column(
                        children: [
                          // Auto-hiding sticky mobile/narrow top bar
                          ClipRect(
                            child: AnimatedAlign(
                              alignment: Alignment.bottomCenter,
                              heightFactor: _mobileTopBarVisible ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              child: AnimatedOpacity(
                                opacity: _mobileTopBarVisible ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 180),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 10),
                                  decoration: const BoxDecoration(
                                    color: AppColors.sidebarBg,
                                    border: Border(
                                      bottom:
                                          BorderSide(color: AppColors.hairline),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      if (!isWindowsDesktop) ...[
                                        const _AppIconEmblem(size: 24),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            s.appTitle,
                                            maxLines: 1,
                                            softWrap: false,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: AppColors.textTitle,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ] else
                                        const Spacer(),
                                      _ActiveMemberBadge(
                                        active: activeMember,
                                        hint: s.changeInSettingsHint,
                                        compact: true,
                                      ),
                                      const SizedBox(width: 8),
                                      _LangSegmentedPill(
                                        isRu: isRu,
                                        onToggle: (nextRu) => notifier
                                            .setLang(nextRu ? 'ru' : 'en'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: NotificationListener<ScrollNotification>(
                              onNotification: _handleMobileScroll,
                              child: page,
                            ),
                          ),
                          Container(
                            decoration: const BoxDecoration(
                              color: AppColors.sidebarBg,
                              border: Border(
                                top: BorderSide(color: AppColors.hairline),
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 6),
                            child: Row(
                              children: [
                                for (var i = 0; i < navItems.length; i++)
                                  Expanded(
                                    child: InkWell(
                                      onTap: () => setState(() {
                                        _tabIndex = i;
                                        _mobileTopBarVisible = true;
                                        _mobileScrollAccum = 0;
                                      }),
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        padding:
                                            const EdgeInsets.symmetric(vertical: 6),
                                        decoration: BoxDecoration(
                                          color: _tabIndex == i
                                              ? const Color(0x1CFFFFFF)
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              navItems[i].icon,
                                              size: 20,
                                              color: _tabIndex == i
                                                  ? AppColors.textTitle
                                                  : AppColors.textMeta,
                                            ),
                                            const SizedBox(height: 3),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                navItems[i].label,
                                                maxLines: 1,
                                                softWrap: false,
                                                style: TextStyle(
                                                  color: _tabIndex == i
                                                      ? AppColors.textTitle
                                                      : AppColors.textMuted,
                                                  fontSize: 10.5,
                                                  fontWeight: _tabIndex == i
                                                      ? FontWeight.w600
                                                      : FontWeight.w400,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FramelessTitleBar extends StatelessWidget {
  final String title;
  final String version;

  const _FramelessTitleBar({required this.title, required this.version});

  @override
  Widget build(BuildContext context) {
    Widget winBtn({
      required IconData icon,
      required VoidCallback onTap,
      bool isClose = false,
    }) =>
        InkWell(
          onTap: onTap,
          hoverColor: isClose
              ? AppColors.rose.withValues(alpha: 0.25)
              : const Color(0x18FFFFFF),
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            width: 34,
            height: 28,
            child: Icon(
              icon,
              size: 16,
              color: AppColors.textMeta,
            ),
          ),
        );

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => PlatformHelper.windowStartDrag(),
      onDoubleTap: PlatformHelper.windowToggleMaximize,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.hairline)),
        ),
        child: Row(
          children: [
            const _AppIconEmblem(size: 24),
            const SizedBox(width: 9),
            Text(
              title,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                color: AppColors.textTitle,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              version,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                fontFamily: 'Consolas',
              ),
            ),
            const Spacer(),
            winBtn(
              icon: Icons.remove_rounded,
              onTap: PlatformHelper.windowMinimize,
            ),
            winBtn(
              icon: Icons.crop_square_rounded,
              onTap: PlatformHelper.windowToggleMaximize,
            ),
            winBtn(
              icon: Icons.close_rounded,
              isClose: true,
              onTap: PlatformHelper.windowClose,
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: active ? const Color(0x1CFFFFFF) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? AppColors.border : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 17,
                color: active ? AppColors.textTitle : AppColors.textMeta,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? AppColors.textTitle : AppColors.textBody,
                    fontSize: 13.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (active)
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.emerald,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveMemberBadge extends StatelessWidget {
  final FamilyMember active;
  final String hint;
  final bool compact;

  const _ActiveMemberBadge({
    required this.active,
    required this.hint,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: hint,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 9 : 12,
          vertical: compact ? 6 : 8,
        ),
        decoration: BoxDecoration(
          color: const Color(0x12FFFFFF),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          children: [
            Text(active.emoji, style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 6),
            if (compact)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 78),
                child: Text(
                  active.name.split(' ').first,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else
              Expanded(
                child: Text(
                  active.name,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FirstLaunchMemberGate extends StatefulWidget {
  final bool isRu;
  final S s;
  final List<FamilyMember> members;
  final Future<void> Function(String memberId) onSelectMember;
  final Future<FamilyMember> Function({
    required String name,
    required String emoji,
    required MemberRole role,
  }) onAddSelf;
  final ValueChanged<bool> onToggleLang;

  const _FirstLaunchMemberGate({
    required this.isRu,
    required this.s,
    required this.members,
    required this.onSelectMember,
    required this.onAddSelf,
    required this.onToggleLang,
  });

  @override
  State<_FirstLaunchMemberGate> createState() => _FirstLaunchMemberGateState();
}

class _FirstLaunchMemberGateState extends State<_FirstLaunchMemberGate> {
  static const _emojis = ['👩', '👨', '👧', '👦', '👵', '👴', '🧑', '🍽️'];
  final _nameCtrl = TextEditingController();
  bool _addingSelf = false;
  String _selectedEmoji = '🧑';
  MemberRole _selectedRole = MemberRole.member;
  String _error = '';

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitSelf() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() {
        _error = widget.isRu ? 'Введите ваше имя' : 'Enter your name';
      });
      return;
    }
    await widget.onAddSelf(
      name: name,
      emoji: _selectedEmoji,
      role: _selectedRole,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isRu = widget.isRu;
    final s = widget.s;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: FrostedCard(
            padding: const EdgeInsets.all(22),
            borderColor: AppColors.cyan.withValues(alpha: 0.35),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const _AppIconEmblem(size: 32),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        s.appTitle,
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
                    _LangSegmentedPill(
                      isRu: isRu,
                      onToggle: widget.onToggleLang,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  isRu ? 'ПЕРВЫЙ ЗАПУСК' : 'FIRST LAUNCH',
                  style: const TextStyle(
                    color: AppColors.cyan,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.whoAreYouTitle,
                  style: const TextStyle(
                    color: AppColors.textTitle,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.whoAreYouSubtitle,
                  style: const TextStyle(
                    color: AppColors.textMeta,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                for (final m in widget.members)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      key: ValueKey('onboarding_member_${m.id}'),
                      onTap: () => widget.onSelectMember(m.id),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x0EFFFFFF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Text(m.emoji, style: const TextStyle(fontSize: 22)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textTitle,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    m.role == MemberRole.planner
                                        ? (isRu ? 'Меню-шеф' : 'Chef Planner')
                                        : (isRu ? 'Участник' : 'Voter'),
                                    style: const TextStyle(
                                      color: AppColors.textMeta,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 16,
                              color: AppColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const Divider(height: 24),
                InkWell(
                  key: const ValueKey('onboarding_add_self_toggle'),
                  onTap: () => setState(() {
                    _addingSelf = !_addingSelf;
                    _error = '';
                  }),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(
                          _addingSelf
                              ? Icons.expand_less_rounded
                              : Icons.person_add_alt_1_rounded,
                          size: 18,
                          color: AppColors.emerald,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '+ ${s.addSelfToFamily}',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.emerald,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_addingSelf) ...[
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('onboarding_name_field'),
                    controller: _nameCtrl,
                    onChanged: (_) {
                      if (_error.isNotEmpty) setState(() => _error = '');
                    },
                    onSubmitted: (_) => _submitSelf(),
                    decoration: InputDecoration(
                      labelText: isRu ? 'Ваше имя' : 'Your name',
                      hintText: isRu
                          ? 'Например: Бабушка, Артём, Катя'
                          : 'e.g. Grandma, Alex, Kate',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final em in _emojis)
                        InkWell(
                          onTap: () => setState(() => _selectedEmoji = em),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: _selectedEmoji == em
                                  ? AppColors.emerald.withValues(alpha: 0.18)
                                  : const Color(0x0DFFFFFF),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: _selectedEmoji == em
                                    ? AppColors.emerald
                                    : AppColors.border,
                              ),
                            ),
                            child: Text(em, style: const TextStyle(fontSize: 16)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChipPill(
                        label: isRu ? 'Участник' : 'Voter',
                        active: _selectedRole == MemberRole.member,
                        onTap: () =>
                            setState(() => _selectedRole = MemberRole.member),
                      ),
                      FilterChipPill(
                        label: isRu ? 'Меню-шеф' : 'Chef Planner',
                        active: _selectedRole == MemberRole.planner,
                        onTap: () =>
                            setState(() => _selectedRole = MemberRole.planner),
                      ),
                    ],
                  ),
                  if (_error.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error,
                      style: const TextStyle(color: AppColors.rose, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ActionPillButton(
                    key: const ValueKey('onboarding_add_self_submit'),
                    label: s.addAndContinue,
                    icon: Icons.check_rounded,
                    accent: AppColors.emerald,
                    filled: true,
                    onTap: _submitSelf,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LangSegmentedPill extends StatelessWidget {
  final bool isRu;
  final ValueChanged<bool> onToggle;

  const _LangSegmentedPill({required this.isRu, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    Widget seg(String label, bool active, VoidCallback onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: active ? const Color(0xFFF4F7FB) : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: active ? const Color(0xFF0C1018) : AppColors.textMeta,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg('RU', isRu, () => onToggle(true)),
          seg('EN', !isRu, () => onToggle(false)),
        ],
      ),
    );
  }
}

class _AppIconEmblem extends StatelessWidget {
  final double size;

  const _AppIconEmblem({this.size = 24});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.asset(
        'assets/app_icon.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) => Icon(
          Icons.restaurant_menu_rounded,
          color: AppColors.textTitle,
          size: size * 0.75,
        ),
      ),
    );
  }
}
