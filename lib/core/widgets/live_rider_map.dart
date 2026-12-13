import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_client.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../utils/geo.dart';
import '../utils/phone_launcher.dart';
import 'app_card.dart';
import 'map_widgets.dart';

/// "Your rider is on the way": the rider's position, updating live, with the kitchen and the address.
class LiveRiderMap extends StatefulWidget {
  final String orderId;
  final String riderName;
  final String riderPhone;
  final LatLng? destination;
  final LatLng? kitchen;
  const LiveRiderMap({super.key, required this.orderId, required this.riderName, required this.riderPhone, this.destination, this.kitchen});

  @override
  State<LiveRiderMap> createState() => _LiveRiderMapState();
}

class _LiveRiderMapState extends State<LiveRiderMap> {
  LatLng? _rider;
  DateTime? _at;
  RealtimeChannel? _channel;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = supabase
        .channel('rider-${widget.orderId}-${identityHashCode(this)}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'rider_locations',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'order_id', value: widget.orderId),
          callback: (p) => _apply(p.newRecord),
        )
        .subscribe();
    // A backup in case the live connection drops on mobile data.
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    if (_channel != null) supabase.removeChannel(_channel!);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final row = await supabase.from('rider_locations').select().eq('order_id', widget.orderId).maybeSingle();
      if (row != null) _apply(row);
    } catch (_) {}
  }

  void _apply(Map<String, dynamic> m) {
    if (!mounted || m['lat'] == null || m['lng'] == null) return;
    setState(() {
      _rider = LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble());
      _at = toDate(m['updated_at']);
    });
  }

  @override
  Widget build(BuildContext context) {
    final away = _rider != null && widget.destination != null
        ? '${kmText(distanceKm(_rider!.latitude, _rider!.longitude, widget.destination!.latitude, widget.destination!.longitude))} from the address'
        : null;
    return AppCard(
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TrackingMap(rider: _rider, destination: widget.destination, kitchen: widget.kitchen, height: 240),
        const SizedBox(height: 10),
        Row(children: [
          const Icon(Icons.delivery_dining, color: AppColors.terracotta),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.riderName.isEmpty ? 'Your rider' : widget.riderName, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                _rider == null ? 'Waiting for the rider\'s location...' : '${away ?? 'On the way'}  -  updated ${timeAgo(_at!)}',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ]),
          ),
          if (widget.riderPhone.isNotEmpty) IconButton(icon: const Icon(Icons.phone_outlined, color: AppColors.terracotta), onPressed: () => callNumber(context, widget.riderPhone)),
        ]),
      ]),
    );
  }
}
