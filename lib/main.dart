import 'package:home_crave/core/i18n/language.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/supabase_config.dart';
import 'core/services/push_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Connect the app to Supabase before anything else runs.
  // The saved login (if any) is restored here, so people stay signed in.
  await Supabase.initialize(url: SupabaseConfig.url, publishableKey: SupabaseConfig.publishableKey);
  await PushService.init();
  await Language.instance.load();

  runApp(const HomeCraveApp());
}
