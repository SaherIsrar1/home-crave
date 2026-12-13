import 'package:material_ui/material_ui.dart' as m;

import 'language.dart';

/// Drop-in replacement for Flutter's `Text` that shows the chosen language.
/// Screens import material_ui with `hide Text` and this file instead.
class Text extends m.StatelessWidget {
  final String? data;
  final m.InlineSpan? span;
  final m.TextStyle? style;
  final m.TextAlign? textAlign;
  final int? maxLines;
  final m.TextOverflow? overflow;

  const Text(String this.data, {super.key, this.style, this.textAlign, this.maxLines, this.overflow}) : span = null;
  const Text.rich(m.InlineSpan this.span, {super.key, this.style, this.textAlign, this.maxLines, this.overflow}) : data = null;

  @override
  m.Widget build(m.BuildContext context) => span != null
      ? m.Text.rich(span!, style: style, textAlign: textAlign, maxLines: maxLines, overflow: overflow)
      : m.Text(tr(data!), style: style, textAlign: textAlign, maxLines: maxLines, overflow: overflow);
}
