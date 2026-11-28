import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns any error into a short sentence that is safe to show to the user.
/// The database functions raise readable messages (e.g. "That time is no longer available"),
/// so those are passed through as they are.
String friendlyError(Object error) {
  if (error is PostgrestException) {
    if (error.code == '42501' || error.message.contains('permission denied')) {
      return 'You do not have permission to do that.';
    }
    if (error.message.contains('row-level security')) {
      return 'That action is not allowed.';
    }
    return error.message;
  }
  if (error is AuthException) return error.message;
  if (error is StorageException) return error.message;
  final text = error.toString();
  if (text.contains('SocketException') || text.contains('ClientException') || text.contains('Failed host lookup')) {
    return 'No internet connection. Please check your network and try again.';
  }
  return 'Something went wrong. Please try again.';
}
