import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../theme/app_colors.dart';

/// Wraps the tab screens. The phone's Back button then:
///  1. goes to the first tab when you are on another tab, and
///  2. asks "Exit the app?" when you are already on the first tab.
/// (Pages opened on top of the tabs, like chat or details, still just go back.)
class ExitGuard extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  final Widget child;
  const ExitGuard({super.key, required this.navigationShell, required this.child});

  Future<void> _ask(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Exit HomeCrave?'),
        content: const Text('Do you want to close the app?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Exit'),
          ),
        ],
      ),
    );
    if (yes == true) SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (navigationShell.currentIndex != 0) {
          navigationShell.goBranch(0);
        } else {
          _ask(context);
        }
      },
      child: child,
    );
  }
}
