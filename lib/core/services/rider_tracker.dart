import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../config/supabase_client.dart';

/// Shares the rider's position for ONE order while it is out for delivery.
/// Android shows a permanent notification while this runs, so it keeps working with the screen off
/// or while the rider is using the maps app, and the rider always knows it is on.
class RiderTracker extends ChangeNotifier {
  RiderTracker._();
  static final RiderTracker instance = RiderTracker._();

  StreamSubscription<Position>? _sub;
  String? orderId;
  Position? last;
  DateTime? _sentAt;

  bool isSharing(String id) => orderId == id && _sub != null;

  /// Asks for location permission. Returns null when it is fine, otherwise what to tell the rider.
  Future<String?> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return 'Turn on location (GPS) first.';
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return 'Allow location for HomeCrave to share your position.';
    return null;
  }

  Future<String?> start(String id) async {
    if (isSharing(id)) return null;
    final problem = await ensurePermission();
    if (problem != null) return problem;
    await stop();
    orderId = id;
    _sub = Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        intervalDuration: const Duration(seconds: 6),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'HomeCrave delivery',
          notificationText: 'Sharing your location until the order is delivered',
          enableWakeLock: true,
        ),
      ),
    ).listen(_send, onError: (_) {});
    // Send where we are right away, without waiting for the rider to move.
    try {
      _send(await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15))));
    } catch (_) {}
    notifyListeners();
    return null;
  }

  Future<void> _send(Position p) async {
    final id = orderId;
    if (id == null) return;
    last = p;
    notifyListeners();
    final now = DateTime.now();
    if (_sentAt != null && now.difference(_sentAt!) < const Duration(seconds: 5)) return;
    _sentAt = now;
    try {
      await supabase.rpc('update_rider_location', params: {'p_order': id, 'p_lat': p.latitude, 'p_lng': p.longitude});
    } catch (e) {
      // Delivered, cancelled or reassigned: stop sharing. A network blip just waits for the next point.
      if ('$e'.contains('not out for delivery') || '$e'.contains('Not your delivery')) await stop();
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    orderId = null;
    _sentAt = null;
    notifyListeners();
  }
}
