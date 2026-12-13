import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:url_launcher/url_launcher.dart';

/// Pir Mahal (the launch city): where maps open when there is no pin yet.
const kPirMahal = LatLng(30.7667, 72.4333);

/// Straight-line distance in km between two points (the database uses the same formula).
double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  double rad(double d) => d * math.pi / 180;
  final a = math.pow(math.sin(rad(lat2 - lat1) / 2), 2) + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(rad(lng2 - lng1) / 2), 2);
  return 2 * 6371 * math.asin(math.sqrt(a));
}

String kmText(double km) => km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';

/// Opens the phone's own maps app with directions to a point (free: no map SDK or key needed).
Future<void> openDirections(BuildContext context, double lat, double lng, String label) async {
  final messenger = ScaffoldMessenger.of(context);
  final uris = [
    Uri.parse('geo:$lat,$lng?q=$lat,$lng(${Uri.encodeComponent(label)})'),
    Uri.parse('https://www.openstreetmap.org/directions?to=$lat%2C$lng'),
  ];
  for (final u in uris) {
    try {
      if (await launchUrl(u, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
  }
  messenger.showSnackBar(const SnackBar(content: Text('Could not open a maps app.')));
}
