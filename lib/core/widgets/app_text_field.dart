import 'package:home_crave/core/i18n/language.dart';
import 'package:flutter/services.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../theme/app_colors.dart';

/// A labelled text field with an optional icon, like the Figma inputs.
class AppTextField extends StatefulWidget {
  final String? label;
  final String? hint;
  final IconData? icon;
  final TextEditingController? controller;
  final bool password;
  final TextInputType? keyboardType;
  final int maxLines;
  final int? maxLength;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? formatters;
  final bool readOnly;
  final VoidCallback? onTap;
  final TextInputAction? action;

  const AppTextField({
    super.key,
    this.label,
    this.hint,
    this.icon,
    this.controller,
    this.password = false,
    this.keyboardType,
    this.maxLines = 1,
    this.maxLength,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.formatters,
    this.readOnly = false,
    this.onTap,
    this.action,
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          Text(widget.label!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 6),
        ],
        TextFormField(
          controller: widget.controller,
          obscureText: widget.password && _hidden,
          keyboardType: widget.keyboardType,
          maxLines: widget.password ? 1 : widget.maxLines,
          maxLength: widget.maxLength,
          validator: widget.validator == null
              ? null
              : (v) {
                  final problem = widget.validator!(v);
                  return problem == null ? null : tr(problem);
                },
          onChanged: widget.onChanged,
          onFieldSubmitted: widget.onSubmitted,
          inputFormatters: widget.formatters,
          readOnly: widget.readOnly,
          onTap: widget.onTap,
          textInputAction: widget.action,
          buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
          style: const TextStyle(fontSize: 15),
          decoration: InputDecoration(
            hintText: widget.hint == null ? null : tr(widget.hint!),
            prefixIcon: widget.icon == null ? null : Icon(widget.icon, size: 20, color: AppColors.muted),
            suffixIcon: widget.password
                ? IconButton(
                    icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20, color: AppColors.muted),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}
