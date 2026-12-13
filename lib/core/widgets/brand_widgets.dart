import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../theme/app_colors.dart';
import 'small_widgets.dart';

/// The HomeCrave house-and-heart logo (assets/brand/homecrave-logo.svg).
class HomeCraveLogo extends StatelessWidget {
  final double size;
  const HomeCraveLogo({super.key, this.size = 56});

  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/brand/homecrave-logo.svg', width: size, height: size);
}

/// "HomeCrave" in two colours.
class Wordmark extends StatelessWidget {
  final double size;
  const Wordmark({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    return Text.rich(TextSpan(children: [
      TextSpan(text: 'Home', style: TextStyle(color: AppColors.terracotta, fontSize: size, fontWeight: FontWeight.w800)),
      TextSpan(text: 'Crave', style: TextStyle(color: AppColors.brown, fontSize: size, fontWeight: FontWeight.w800)),
    ]));
  }
}

/// Screen title with a round back button, like the Figma app bars.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget> actions;
  final bool showBack;
  final Widget? bottom;
  const AppTopBar(this.title, {super.key, this.actions = const [], this.showBack = true, this.bottom});

  @override
  Size get preferredSize => Size.fromHeight(60 + (bottom == null ? 0 : 52));

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 60,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  if (showBack && context.canPop()) ...[
                    RoundIconButton(icon: Icons.arrow_back, onTap: () => context.pop()),
                    const SizedBox(width: 12),
                  ],
                  Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
                  for (final a in actions) ...[const SizedBox(width: 8), a],
                ],
              ),
            ),
          ),
          ?bottom,
        ],
      ),
    );
  }
}

/// Segmented switch like "Food | Chefs" or "New | Active | Past".
class SegmentTabs extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  const SegmentTabs({super.key, required this.labels, required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.sand, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i == index ? AppColors.white : null, borderRadius: BorderRadius.circular(11)),
                  child: Text(labels[i],
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: i == index ? AppColors.terracotta : AppColors.muted)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Horizontally scrolling row of chips.
class ChipRow extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  const ChipRow({super.key, required this.labels, required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => AppChip(labels[i], selected: i == index, onTap: () => onChanged(i)),
      ),
    );
  }
}

/// Fixed bar at the bottom of a screen holding the main action(s).
class BottomActionBar extends StatelessWidget {
  final Widget child;
  const BottomActionBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(color: AppColors.white, border: Border(top: BorderSide(color: AppColors.border))),
      child: child,
    );
  }
}

/// Tabbed frame used by every role (bottom navigation + exit guard in router).
class NavDestinationInfo {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  const NavDestinationInfo(this.icon, this.label, [IconData? selected]) : selectedIcon = selected ?? icon;
}
