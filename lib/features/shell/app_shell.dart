import '../settings/legal_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/sonar_palette.dart';
import '../forecast/forecast_controller.dart';
import '../forecast/forecast_screen.dart';
import '../home/home_screen.dart';
import '../community/community_controller.dart';
import '../community/community_screen.dart';
import '../library/library_controller.dart';
import '../library/library_screen.dart';
import '../map/map_screen.dart';
import '../map/spots_controller.dart';
import 'shell_controller.dart';

/// Bottom-navigation shell: Home · Tides · Map · Library · Community.
/// The Moon screen opens from Home and from the Tides header.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppTab? _lastTab;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) SafetyNotice.showIfNeeded(context);
    });
  }

  void _onTabShown(AppTab tab) {
    switch (tab) {
      case AppTab.tides:
        context.read<ForecastController>().ensureLoaded();
      case AppTab.map:
        context.read<SpotsController>().ensureLocated();
      case AppTab.library:
        context.read<LibraryController>().ensureHemisphere();
      case AppTab.community:
        context.read<CommunityController>().ensureLoaded();
      case AppTab.home:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final shell = context.watch<ShellController>();
    final l = context.l10n;
    final p = context.palette;
    final tab = shell.tab;

    if (_lastTab != tab) {
      _lastTab = tab;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onTabShown(tab);
      });
    }

    NavigationDestination dest(IconData icon, IconData selected, String label) => NavigationDestination(
          icon: Icon(icon, color: p.textSecondary),
          selectedIcon: Icon(selected, color: p.accent),
          label: label,
        );

    return Scaffold(
      body: IndexedStack(
        index: tab.index,
        children: const [HomeScreen(), ForecastScreen(), MapScreen(), LibraryScreen(), CommunityScreen()],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.glassBorder)),
          boxShadow: [BoxShadow(color: p.accent.withValues(alpha: 0.08), blurRadius: 24)],
        ),
        child: NavigationBar(
          selectedIndex: tab.index,
          onDestinationSelected: (i) {
            if (i != tab.index) HapticFeedback.selectionClick();
            shell.go(AppTab.values[i]);
          },
          backgroundColor: p.backgroundDeep.withValues(alpha: 0.96),
          indicatorColor: p.accent.withValues(alpha: 0.18),
          surfaceTintColor: Colors.transparent,
          height: 68,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            dest(Icons.radar_outlined, Icons.radar, l.t(F.navHome)),
            dest(Icons.waves_outlined, Icons.waves_rounded, l.t(F.navTides)),
            dest(Icons.map_outlined, Icons.map_rounded, l.t(M.navMap)),
            dest(Icons.menu_book_outlined, Icons.menu_book_rounded, l.t(P.navLibrary)),
            dest(Icons.forum_outlined, Icons.forum_rounded, l.t(P.navCommunity)),
          ],
        ),
      ),
    );
  }
}
