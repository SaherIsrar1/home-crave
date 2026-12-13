import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../utils/media.dart';

enum Tone { green, terra, warn, error, gray }

/// A small coloured label, e.g. "Pending", "Available".
class StatusBadge extends StatelessWidget {
  final String label;
  final Tone tone;
  const StatusBadge(this.label, this.tone, {super.key});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      Tone.green => (AppColors.greenTint, AppColors.herbGreen),
      Tone.terra => (AppColors.terracottaTint, AppColors.terracottaDark),
      Tone.warn => (AppColors.warningTint, AppColors.warning),
      Tone.error => (AppColors.errorTint, AppColors.error),
      Tone.gray => (AppColors.sand, AppColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w800)),
    );
  }
}

/// A rounded filter chip.
class AppChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  const AppChip(this.label, {super.key, this.selected = false, this.onTap, this.icon});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.terracotta : AppColors.white,
          borderRadius: BorderRadius.circular(20),
          border: selected ? null : Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 14, color: selected ? Colors.white : AppColors.muted), const SizedBox(width: 6)],
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.brown)),
          ],
        ),
      ),
    );
  }
}

/// A food/seller picture from Supabase Storage. Falls back to a warm gradient with an emoji.
class FoodPhoto extends StatelessWidget {
  final String? path;
  final double? width;
  final double height;
  final double radius;
  final String emoji;
  const FoodPhoto({super.key, this.path, this.width, required this.height, this.radius = 14, this.emoji = '🍽️'});

  @override
  Widget build(BuildContext context) {
    final url = mediaUrl(path);
    final fallback = Container(
      width: width,
      height: height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF6C99A), Color(0xFFE58B5A)]),
      ),
      alignment: Alignment.center,
      child: Text(emoji, style: TextStyle(fontSize: (height * 0.45).clamp(16, 64).toDouble())),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url == null
          ? fallback
          : Image.network(url, width: width, height: height, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback,
              loadingBuilder: (c, child, p) => p == null ? child : fallback),
    );
  }
}

/// A circle with the first letter of a name.
class Avatar extends StatelessWidget {
  final String name;
  final double size;
  final bool filled;
  const Avatar(this.name, {super.key, this.size = 44, this.filled = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: filled ? AppColors.terracotta : AppColors.terracottaTint, shape: BoxShape.circle),
      child: Text(initialOf(name),
          style: TextStyle(fontSize: size * 0.4, fontWeight: FontWeight.w800, color: filled ? Colors.white : AppColors.terracotta)),
    );
  }
}

/// A small round button with an icon (and an optional number badge).
class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final int badge;
  final Color? color;
  const RoundIconButton({super.key, required this.icon, this.onTap, this.badge = 0, this.color});

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: AppColors.white,
      shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 21, color: color ?? AppColors.brown)),
      ),
    );
    if (badge <= 0) return button;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        Positioned(
          top: -4,
          right: -4,
          child: Container(
            constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.terracotta,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: Text(badge > 99 ? '99+' : '$badge', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }
}

/// Switch styled like the design (green when on).
class AppSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  const AppSwitch({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Switch(
      value: value,
      onChanged: onChanged,
      activeThumbColor: Colors.white,
      activeTrackColor: AppColors.herbGreen,
      inactiveThumbColor: Colors.white,
      inactiveTrackColor: const Color(0xFFD9CFC2),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    );
  }
}

/// Centered message for empty lists and errors.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(color: AppColors.terracottaTint, shape: BoxShape.circle),
              child: Icon(icon, size: 34, color: AppColors.terracotta),
            ),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.5)),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

/// Shows an error text with a retry button, or nothing.
class LoadingOrError extends StatelessWidget {
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  const LoadingOrError({super.key, required this.loading, this.error, this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: AppColors.terracotta));
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'Could not load',
      message: error,
      action: onRetry == null ? null : TextButton(onPressed: onRetry, child: const Text('Try again')),
    );
  }
}
