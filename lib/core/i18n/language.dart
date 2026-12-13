import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'urdu.dart';

/// The app's language: English (default) or Urdu. Remembered on the phone.
class Language extends ChangeNotifier {
  Language._();
  static final Language instance = Language._();
  static const _key = 'language';

  bool _urdu = false;
  bool get isUrdu => _urdu;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _urdu = p.getString(_key) == 'ur';
  }

  Future<void> toggle() async {
    _urdu = !_urdu;
    notifyListeners();
    _redrawEverything();
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, _urdu ? 'ur' : 'en');
  }

  /// Screens contain fixed (const) widgets that Flutter would not redraw by itself, so after a
  /// language change every widget on screen is asked to build again.
  void _redrawEverything() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }

  @visibleForTesting
  set urduForTest(bool v) => _urdu = v;
}

/// Sentences with changing parts, e.g. 'Only {} left today'. Longest first so the most exact wins.
final List<(RegExp, String)> _templates = () {
  final keys = urduText.keys.where((k) => k.contains('{}')).toList()
    ..sort((a, b) => b.replaceAll('{}', '').length.compareTo(a.replaceAll('{}', '').length));
  return [
    for (final k in keys) (RegExp('^${k.split('{}').map(RegExp.escape).join(r'([\s\S]*?)')}\$'), urduText[k]!),
  ];
}();

/// The text in the chosen language. Anything without a translation (names, food, messages typed by
/// people) comes back unchanged.
String tr(String text) {
  if (!Language.instance.isUrdu || text.isEmpty) return text;
  final exact = urduText[text];
  if (exact != null) return exact;
  for (final (pattern, urdu) in _templates) {
    final m = pattern.firstMatch(text);
    if (m == null) continue;
    var out = urdu;
    for (var i = 0; i < m.groupCount; i++) {
      // The changing part may itself be a known word, e.g. a status name.
      final part = m.group(i + 1)!;
      out = out.replaceAll('{$i}', urduText[part] ?? part);
    }
    return out;
  }
  return text;
}
