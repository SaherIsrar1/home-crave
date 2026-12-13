import 'package:material_ui/material_ui.dart' as raw;
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../theme/app_colors.dart';
import '../utils/geo.dart';
import 'app_button.dart';
import 'brand_widgets.dart';
import 'small_widgets.dart';

/// Free OpenStreetMap tiles (no key, no billing). The credit line is required by their licence.
const _tiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _userAgent = 'com.example.home_crave';

class _Credit extends StatelessWidget {
  const _Credit();

  @override
  Widget build(BuildContext context) => const SimpleAttributionWidget(source: raw.Text('OpenStreetMap contributors', style: TextStyle(fontSize: 10)));
}

/// A small map with one pin. Not draggable: use it to show where something is.
class MiniMap extends StatelessWidget {
  final double lat;
  final double lng;
  final double height;
  final String? label;
  const MiniMap({super.key, required this.lat, required this.lng, this.height = 150, this.label});

  @override
  Widget build(BuildContext context) {
    final point = LatLng(lat, lng);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: height,
        child: Stack(children: [
          FlutterMap(
            options: MapOptions(initialCenter: point, initialZoom: 15, interactionOptions: const InteractionOptions(flags: InteractiveFlag.none)),
            children: [
              TileLayer(urlTemplate: _tiles, userAgentPackageName: _userAgent),
              MarkerLayer(markers: [Marker(point: point, width: 44, height: 52, alignment: Alignment.topCenter, child: const Icon(Icons.location_on, size: 44, color: AppColors.terracotta))]),
              const _Credit(),
            ],
          ),
          if (label != null)
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(12)),
                child: Text(label!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Map with the kitchen, the delivery address and (when known) the rider. It follows the rider.
class TrackingMap extends StatefulWidget {
  final LatLng? rider;
  final LatLng? destination;
  final LatLng? kitchen;
  final double height;
  const TrackingMap({super.key, this.rider, this.destination, this.kitchen, this.height = 240});

  @override
  State<TrackingMap> createState() => _TrackingMapState();
}

class _TrackingMapState extends State<TrackingMap> {
  final _controller = MapController();
  bool _ready = false;

  List<LatLng> get _points => [?widget.rider, ?widget.destination, ?widget.kitchen];

  void _fit() {
    if (!_ready) return;
    final p = _points;
    if (p.length > 1) {
      _controller.fitCamera(CameraFit.coordinates(coordinates: p, padding: const EdgeInsets.all(48), maxZoom: 16));
    } else if (p.length == 1) {
      _controller.move(p.first, 15);
    }
  }

  @override
  void didUpdateWidget(TrackingMap old) {
    super.didUpdateWidget(old);
    if (old.rider != widget.rider) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _fit() : null);
  }

  Marker _pin(LatLng point, IconData icon, Color color) => Marker(
        point: point,
        width: 40,
        height: 40,
        child: Container(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
          child: Icon(icon, size: 20, color: Colors.white),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: widget.height,
        child: FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: _points.isEmpty ? kPirMahal : _points.first,
            initialZoom: 14,
            onMapReady: () {
              _ready = true;
              _fit();
            },
          ),
          children: [
            TileLayer(urlTemplate: _tiles, userAgentPackageName: _userAgent),
            MarkerLayer(markers: [
              if (widget.kitchen != null) _pin(widget.kitchen!, Icons.storefront, AppColors.herbGreen),
              if (widget.destination != null) _pin(widget.destination!, Icons.home, AppColors.brown),
              if (widget.rider != null) _pin(widget.rider!, Icons.delivery_dining, AppColors.terracotta),
            ]),
            const _Credit(),
          ],
        ),
      ),
    );
  }
}

/// Full-screen map where you move the map under a fixed pin, then confirm.
/// Opens with `context.push<LatLng>('/map-picker', extra: LatLng?)` and returns the chosen point.
class MapPickerScreen extends StatefulWidget {
  final LatLng? initial;
  final String title;
  const MapPickerScreen({super.key, this.initial, this.title = 'Choose location'});

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  final _controller = MapController();
  late LatLng _center = widget.initial ?? kPirMahal;
  bool _locating = false;

  Future<void> _useMyLocation() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        messenger.showSnackBar(const SnackBar(content: Text('Please turn on your phone\'s location.')));
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        messenger.showSnackBar(const SnackBar(content: Text('Location permission is off. You can still move the map by hand.')));
        return;
      }
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
      final here = LatLng(p.latitude, p.longitude);
      _controller.move(here, 17);
      setState(() => _center = here);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not get your location. Move the map by hand.')));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: _center,
            initialZoom: widget.initial == null ? 14 : 17,
            onPositionChanged: (camera, _) => _center = camera.center,
          ),
          children: [
            TileLayer(urlTemplate: _tiles, userAgentPackageName: _userAgent),
            const _Credit(),
          ],
        ),
        // The pin stays in the middle; the tip of the pin marks the chosen spot.
        const IgnorePointer(child: Center(child: Padding(padding: EdgeInsets.only(bottom: 44), child: Icon(Icons.location_on, size: 48, color: AppColors.terracotta)))),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              RoundIconButton(icon: Icons.arrow_back, onTap: () => context.pop()),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.95), borderRadius: BorderRadius.circular(14)),
                  child: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ]),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 120,
          child: FloatingActionButton(
            heroTag: 'locate',
            backgroundColor: Colors.white,
            foregroundColor: AppColors.terracotta,
            onPressed: _locating ? null : _useMyLocation,
            child: _locating ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.terracotta)) : const Icon(Icons.my_location),
          ),
        ),
      ]),
      bottomNavigationBar: BottomActionBar(child: AppButton(label: 'Confirm this location', icon: Icons.check, onPressed: () => context.pop(_center))),
    );
  }
}
