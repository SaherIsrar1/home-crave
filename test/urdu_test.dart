import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_crave/core/i18n/language.dart';

/// Every literal that screens put on the display, taken from the source code.
Iterable<(String, String)> screenTexts() sync* {
  const str = r"'((?:\\.|\$\{(?:[^{}]|\{[^{}]*\})*\}|[^'\\\n])*)'";
  final places = [
    r"Text\(\s*" + str,
    r"(?:label|title|hint|message|emptyTitle|emptyText):\s*" + str,
    r"(?:AppTopBar|AppChip|StatusBadge|InfoLine|SectionHeader)\(\s*" + str,
  ].map(RegExp.new).toList();
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
    if (!f.path.endsWith('.dart') || f.path.contains('i18n') || f.path.endsWith('receipt_pdf.dart')) continue;
    final source = f.readAsStringSync();
    for (final p in places) {
      for (final m in p.allMatches(source)) {
        yield (m.group(1)!, f.uri.pathSegments.last);
      }
    }
  }
}

/// Turns source code into what would be displayed: interpolations become a number.
String shown(String literal) => literal
    .replaceAll(RegExp(r'\$\{(?:[^{}]|\{[^{}]*\})*\}|\$[A-Za-z_]\w*'), '5')
    .replaceAll(r"\'", "'")
    .replaceAll(r'\n', '\n');

void main() {
  setUp(() => Language.instance.urduForTest = true);
  tearDown(() => Language.instance.urduForTest = false);

  test('plain and changing sentences are translated', () {
    expect(tr('Log in'), 'لاگ اِن کریں');
    expect(tr('Only 3 left today'), 'آج صرف 3 باقی');
    expect(tr('Only 2 portion(s) of Biryani left today'), 'آج Biryani کی صرف 2 پلیٹ باقی ہیں');
    expect(tr('Amna kitchen'), 'Amna kitchen'); // names stay as written
    expect(tr('2 seller applications waiting'), '2 شیف کی درخواستیں منتظر');
    expect(tr('Replying to yourself'), 'اپنے پیغام کا جواب');
    expect(tr('3 orders  -  commission Rs. 90'), '3 آرڈر - کمیشن Rs. 90');
    Language.instance.urduForTest = false;
    expect(tr('Log in'), 'Log in');
  });

  test('no screen text is left in English', () {
    final missing = <String>{};
    for (final (literal, file) in screenTexts()) {
      // Plural code ("? '' : 's'") is covered by the template test; e-mail/phone examples stay as they are.
      if (literal.contains("? '") || literal.contains('@') || literal.startsWith('03XX') || literal.startsWith('OpenStreetMap')) continue;
      final text = shown(literal);
      // Numbers, symbols, brand and map credit need no translation.
      if (!RegExp('[A-Za-z]{2}').hasMatch(text.replaceAll(RegExp(r'Rs\.?|HomeCrave|OpenStreetMap|km|MB|English'), ''))) continue;
      if (tr(text) == text) missing.add('$file: $literal');
    }
    expect(missing, isEmpty, reason: missing.join('\n'));
  });
}
