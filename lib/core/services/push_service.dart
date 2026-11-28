// ignore_for_file: deprecated_member_use
// (firebase_messaging marks getToken/onTokenRefresh as old; they still work and are the simplest way.)
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../firebase_options.dart';
import '../config/supabase_client.dart';

/// Push notifications.
///  - Asks permission (Android 13+ needs it) and saves this phone's Firebase token in Supabase.
///  - When the app is CLOSED or in the background, Android shows the push by itself.
///  - When the app is OPEN, Firebase shows nothing, so we show the pop-up ourselves.
/// A Supabase Edge Function sends the push whenever a row is added to `notifications`.
class PushService {
  static bool _ready = false;
  static final _local = FlutterLocalNotificationsPlugin();

  /// Must match the channel id the server sends and the one in AndroidManifest.xml.
  static const _channel = AndroidNotificationChannel(
    'homecrave_default',
    'HomeCrave',
    description: 'Order updates and messages',
    importance: Importance.high,
  );

  static Future<void> init() async {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      _ready = true;

      await _local.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      await _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(_channel);

      FirebaseMessaging.onMessage.listen(_showWhileOpen); // app is open: show the pop-up ourselves
      FirebaseMessaging.instance.onTokenRefresh.listen(_save);
      supabase.auth.onAuthStateChange.listen((data) {
        if (data.session != null) register();
      });
      if (supabase.auth.currentSession != null) register();
    } catch (e) {
      debugPrint('Push notifications are off: $e'); // the app still works without them
    }
  }

  static Future<void> _showWhileOpen(RemoteMessage m) async {
    final n = m.notification;
    if (n == null) return;
    await _local.show(
      m.hashCode,
      n.title,
      n.body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
    );
  }

  static Future<void> register() async {
    if (!_ready) return;
    try {
      // Android 13+: without this permission no notification is ever shown.
      await _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
      await FirebaseMessaging.instance.requestPermission();
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _save(token);
    } catch (e) {
      debugPrint('Could not register for push: $e');
    }
  }

  static Future<void> _save(String token) async {
    if (supabase.auth.currentSession == null) return;
    try {
      await supabase.rpc('register_device_token', params: {'p_token': token});
    } on PostgrestException catch (e) {
      debugPrint('Saving push token failed: ${e.message}');
    }
  }

  /// Call before signing out so the previous user stops getting this phone's pushes.
  static Future<void> unregister() async {
    if (!_ready) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await supabase.from('device_tokens').delete().eq('token', token);
    } catch (_) {}
  }
}
