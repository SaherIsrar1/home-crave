import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../theme/app_colors.dart';

/// "Deliver to" plus the city name shown at the top of Home. Uses the phone GPS and turns the position into a
/// place name (Android's own geocoder, free, no key). Tap it to refresh or to allow location.
class LocationHeader extends StatefulWidget {
  const LocationHeader({super.key});

  @override
  State<LocationHeader> createState() => _LocationHeaderState();
}

class _LocationHeaderState extends State<LocationHeader> {
  static String? _cached; // remembered while the app is open so Home does not flash
  String? _place = _cached;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_cached == null) _locate(askPermission: false);
  }

  Future<void> _locate({required bool askPermission}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (askPermission) await Geolocator.openLocationSettings();
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied && askPermission) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (askPermission && perm == LocationPermission.deniedForever) await Geolocator.openAppSettings();
        return;
      }
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)));
      final marks = await placemarkFromCoordinates(pos.latitude, pos.longitude);
      if (marks.isEmpty) return;
      final m = marks.first;
      String pick(String? s) => (s ?? '').trim();
      final city = [pick(m.locality), pick(m.subAdministrativeArea), pick(m.subLocality), pick(m.administrativeArea)].firstWhere((e) => e.isNotEmpty, orElse: () => '');
      if (city.isEmpty) return;
      _cached = city;
      if (mounted) setState(() => _place = city);
    } catch (_) {
      // No GPS / no internet: keep showing the last place.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _locate(askPermission: true),
      behavior: HitTestBehavior.opaque,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_place == null ? 'Your location' : 'Deliver to', style: const TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w600)),
        Row(children: [
          _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.terracotta))
              : const Icon(Icons.place_outlined, size: 16, color: AppColors.terracotta),
          const SizedBox(width: 4),
          Flexible(child: Text(_place ?? 'Tap to use my location', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
        ]),
      ]),
    );
  }
}
