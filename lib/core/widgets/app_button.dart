import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../theme/app_colors.dart';

enum AppButtonKind { primary, secondary, green, danger, soft, ghost }

/// One button used everywhere, so every screen looks the same.
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final AppButtonKind kind;
  final IconData? icon;
  final bool small;
  final bool loading;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = AppButtonKind.primary,
    this.icon,
    this.small = false,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final (Color? bg, Color fg, Color? stroke) = switch (kind) {
      AppButtonKind.primary => (AppColors.terracotta, Colors.white, null),
      AppButtonKind.secondary => (AppColors.white, AppColors.terracotta, AppColors.terracotta),
      AppButtonKind.green => (AppColors.herbGreen, Colors.white, null),
      AppButtonKind.danger => (AppColors.white, AppColors.error, AppColors.error),
      AppButtonKind.soft => (AppColors.terracottaTint, AppColors.terracotta, null),
      AppButtonKind.ghost => (null, AppColors.terracotta, null),
    };
    final disabled = onPressed == null || loading;
    final radius = BorderRadius.circular(small ? 12 : 16);
    return Opacity(
      opacity: onPressed == null && !loading ? 0.5 : 1,
      child: Material(
        color: bg ?? Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: stroke == null ? BorderSide.none : BorderSide(color: stroke, width: 1.5),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: disabled ? null : onPressed,
          child: SizedBox(
            height: small ? 40 : 52,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: small ? 14 : 22),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading)
                    SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
                  else ...[
                    if (icon != null) ...[Icon(icon, size: small ? 16 : 20, color: fg), const SizedBox(width: 8)],
                    Flexible(
                      child: Text(label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: small ? 13 : 16)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
