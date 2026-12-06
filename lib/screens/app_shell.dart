import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/platform_helper.dart';
import '../services/store_repository.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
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
    final isWindowsDesktop = !kIsWeb && Platform.isWindows;

    return Container(
      decoration: isWindowsDesktop
          ? BoxDecoration(
              color: AppColors.desktopGlassVeil,
              border: Border.all(color: const Color(0x1EFFFFFF)),
            )
          : const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.mobileBgTop, AppColors.mobileBgBottom],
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
                child: wide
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
                                // Active family member switcher
                                _MemberPickerPill(
                                  members: visibleMembers,
                                  active: activeMember,
                                  onSelect: (id) => notifier.setActiveMember(id),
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
                                      _MemberPickerPill(
                                        members: visibleMembers,
                                        active: activeMember,
                                        compact: true,
                                        onSelect: (id) =>
                                            notifier.setActiveMember(id),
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

class _MemberPickerPill extends StatelessWidget {
  final List<FamilyMember> members;
  final FamilyMember active;
  final bool compact;
  final ValueChanged<String> onSelect;

  const _MemberPickerPill({
    required this.members,
    required this.active,
    required this.onSelect,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: onSelect,
      color: AppColors.cardElevated,
      itemBuilder: (_) => [
        for (final m in members)
          PopupMenuItem(
            value: m.id,
            child: Text('${m.emoji} ${m.name}'),
          ),
      ],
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
            const Icon(Icons.expand_more_rounded, size: 16, color: AppColors.textMuted),
          ],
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
