import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/app_strings.dart';
import '../core/app_theme.dart';
import 'account/account_screen.dart';
import 'downloads/downloads_screen.dart';
import 'home/home_screen.dart';
import 'settings/settings_screen.dart';
import 'widgets/motion.dart';
import 'widgets/onboarding_sheet.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowOnboarding());
  }

  Future<void> _maybeShowOnboarding() async {
    if (!mounted) return;
    final AppServices services = AppScope.of(context);
    if (services.settings.onboardingSeen) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) => const OnboardingSheet(),
    );
    await services.settings.markOnboardingSeen();
  }

  void _goTo(int index) => setState(() => _index = index);

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: <Widget>[
          HomeScreen(
            onOpenDownloads: () => _goTo(1),
            onOpenSettings: () => _goTo(2),
          ),
          const DownloadsScreen(),
          const SettingsScreen(),
          const AccountScreen(),
        ],
      ),
      bottomNavigationBar: AnimatedBuilder(
        animation: services.downloads,
        builder: (BuildContext context, Widget? child) {
          return _PillNav(
            index: _index,
            hasActiveDownloads: services.downloads.hasActiveDownloads,
            onSelect: _goTo,
            items: <_PillItem>[
              _PillItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: s.t('home')),
              _PillItem(
                icon: Icons.download_outlined,
                activeIcon: Icons.download_rounded,
                label: s.t('downloads'),
                targetKey: NavTargets.downloads,
              ),
              _PillItem(icon: Icons.tune_outlined, activeIcon: Icons.tune_rounded, label: s.t('settings')),
              _PillItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: s.t('account')),
            ],
          );
        },
      ),
    );
  }
}

class _PillItem {
  const _PillItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.targetKey,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final GlobalKey? targetKey;
}

/// Floating glass pill bottom navigation, matching the design mockup.
class _PillNav extends StatelessWidget {
  const _PillNav({
    required this.index,
    required this.hasActiveDownloads,
    required this.onSelect,
    required this.items,
  });

  final int index;
  final bool hasActiveDownloads;
  final ValueChanged<int> onSelect;
  final List<_PillItem> items;

  @override
  Widget build(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    // Netlify's free-plan badge sits in the bottom-right corner of web pages;
    // lift the pill above it on web so the tabs stay tappable.
    final double bottomGap = kIsWeb ? 56 : 12;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, bottomGap),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              height: 68,
              decoration: BoxDecoration(
                color: dark
                    ? AppColors.surfaceDark.withValues(alpha: 0.82)
                    : Colors.white.withValues(alpha: 0.86),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: dark ? const Color(0x1FFFFFFF) : const Color(0x14000000),
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.35 : 0.10),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  for (int i = 0; i < items.length; i++) _button(context, items[i], i),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _button(BuildContext context, _PillItem item, int i) {
    final bool active = i == index;
    final TextTheme text = Theme.of(context).textTheme;
    final Widget icon = Badge(
      isLabelVisible: item.targetKey == NavTargets.downloads && hasActiveDownloads,
      smallSize: 8,
      child: Icon(active ? item.activeIcon : item.icon, size: 22, color: active ? Colors.white : null),
    );
    return Pressable(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelect(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: EdgeInsets.symmetric(horizontal: active ? 16 : 12, vertical: 8),
          decoration: BoxDecoration(
            gradient: active ? AppColors.heroGradient : null,
            borderRadius: BorderRadius.circular(20),
            boxShadow: active
                ? <BoxShadow>[
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Container(
            key: item.targetKey,
            color: Colors.transparent,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                icon,
                const SizedBox(height: 2),
                Text(
                  item.label,
                  style: text.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? Colors.white : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
