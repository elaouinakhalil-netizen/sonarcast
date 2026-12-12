import '../settings/legal_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/sonar_palette.dart';
import '../../shared/widgets/app_background.dart';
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

/// Bottom-navigation shell: Today · Map · Fish · Community.
/// Tides and Moon open from Today.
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
        context.read<ForecastController>().ensureLoaded();
        context.read<SpotsController>().ensureLocated();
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
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: AppBackground()),
          PopScope(
        // Android back from the Tides page returns to Today instead of closing the app.
        canPop: tab != AppTab.tides,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) shell.go(AppTab.home);
        },
        child: IndexedStack(
          index: tab.index,
          children: const [HomeScreen(), ForecastScreen(), MapScreen(), LibraryScreen(), CommunityScreen()],
        ),
      ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.glassBorder)),
          boxShadow: [BoxShadow(color: p.accent.withValues(alpha: 0.08), blurRadius: 24)],
        ),
        child: NavigationBar(
          // Four simple places. Tides and Moon open from Home (the Tides
          // screen still lives in the stack so any screen can jump to it).
          selectedIndex: switch (tab) {
            AppTab.home || AppTab.tides => 0,
            AppTab.map => 1,
            AppTab.library => 2,
            AppTab.community => 3,
          },
          onDestinationSelected: (i) {
            const order = [AppTab.home, AppTab.map, AppTab.library, AppTab.community];
            final next = order[i];
            if (next != tab) HapticFeedback.selectionClick();
            shell.go(next);
          },
          backgroundColor: p.backgroundDeep.withValues(alpha: 0.97),
          indicatorColor: p.accent.withValues(alpha: 0.18),
          surfaceTintColor: Colors.transparent,
          height: 66,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            dest(Icons.wb_sunny_outlined, Icons.wb_sunny_rounded, l.t(F.today)),
            dest(Icons.map_outlined, Icons.map_rounded, l.t(M.navMap)),
            dest(Icons.set_meal_outlined, Icons.set_meal_rounded, l.t(P.navLibrary)),
            dest(Icons.forum_outlined, Icons.forum_rounded, l.t(P.navCommunity)),
          ],
        ),
      ),
    );
  }
}
