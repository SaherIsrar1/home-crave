import 'package:home_crave/core/i18n/language.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'brand_widgets.dart';
import 'exit_guard.dart';

/// The frame around a role's bottom-navigation tabs. GoRouter gives us [navigationShell].
class RoleShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  final List<NavDestinationInfo> items;
  const RoleShell({super.key, required this.navigationShell, required this.items});

  @override
  Widget build(BuildContext context) {
    return ExitGuard(
      navigationShell: navigationShell,
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (i) => navigationShell.goBranch(i, initialLocation: i == navigationShell.currentIndex),
          destinations: [
            for (final d in items) NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: tr(d.label)),
          ],
        ),
      ),
    );
  }
}
