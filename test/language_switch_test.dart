import 'package:flutter_test/flutter_test.dart';
import 'package:home_crave/core/i18n/language.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:shared_preferences/shared_preferences.dart';

/// Fixed widgets, like much of the login screen: Flutter would not rebuild them by itself.
class _Fixed extends StatelessWidget {
  const _Fixed();
  @override
  Widget build(BuildContext context) => const Column(children: [Text('Forgot password?'), Text('Admin sign-in')]);
}

void main() {
  testWidgets('switching language redraws fixed widgets too, both ways', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Language.instance.urduForTest = false;
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: _Fixed())));
    expect(find.text('Forgot password?'), findsOneWidget);

    await Language.instance.toggle();
    await tester.pump();
    expect(find.text('پاس ورڈ بھول گئے؟'), findsOneWidget);
    expect(find.text('ایڈمن لاگ اِن'), findsOneWidget);

    await Language.instance.toggle();
    await tester.pump();
    expect(find.text('Forgot password?'), findsOneWidget);
  });
}
