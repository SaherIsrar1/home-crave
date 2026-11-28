import 'package:supabase_flutter/supabase_flutter.dart';

/// Shortcut used by every repository: `supabase.from('services')...`, `supabase.auth...`.
/// Supabase is connected once in main.dart before the app starts.
SupabaseClient get supabase => Supabase.instance.client;
