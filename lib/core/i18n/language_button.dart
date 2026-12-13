import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'language.dart';

/// Switches between English and Urdu. Shows the language you would switch TO.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: Language.instance.toggle,
      icon: const Icon(Icons.translate, size: 18),
      label: Text(Language.instance.isUrdu ? 'English' : 'اردو', style: const TextStyle(fontWeight: FontWeight.w800)),
      style: OutlinedButton.styleFrom(foregroundColor: AppColors.terracotta, side: const BorderSide(color: AppColors.border), visualDensity: VisualDensity.compact),
    );
  }
}
