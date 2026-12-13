import 'package:home_crave/core/i18n/language_button.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_client.dart';
import '../../core/services/rider_tracker.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/geo.dart';
import '../../core/utils/phone_launcher.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/brand_widgets.dart';
import '../../core/widgets/map_widgets.dart';
import '../../core/widgets/small_widgets.dart';
import '../auth/viewmodels/auth_view_model.dart';
import '../common/models/models.dart';
import '../common/order_widgets.dart';
import '../notifications/notifications_view_model.dart';

/// A delivery as the rider sees it: the order plus the kitchen it starts from.
class Delivery {
  final Order order;
  final SellerProfile? kitchen;
  const Delivery(this.order, this.kitchen);

  LatLng? get kitchenPoint => kitchen != null && kitchen!.hasLocation ? LatLng(kitchen!.lat!, kitchen!.lng!) : null;
  LatLng? get destination {
    final a = order.address;
    return a != null && a['lat'] is num && a['lng'] is num ? LatLng((a['lat'] as num).toDouble(), (a['lng'] as num).toDouble()) : null;
  }
}

Future<List<Delivery>> _loadDeliveries() async {
  final uid = supabase.auth.currentUser!.id;
  final rows = await supabase.from('orders').select('*, order_items(*), order_status_history(*), seller_profiles(*)').eq('rider_id', uid).order('created_at', ascending: false).limit(60);
  return rows.map((r) => Delivery(Order.fromMap(r), r['seller_profiles'] is Map<String, dynamic> ? SellerProfile.fromMap(r['seller_profiles'] as Map<String, dynamic>) : null)).toList();
}

/// Home of a rider: deliveries assigned by chefs.
class RiderHomeScreen extends StatefulWidget {
  const RiderHomeScreen({super.key});

  @override
  State<RiderHomeScreen> createState() => _RiderHomeScreenState();
}

class _RiderHomeScreenState extends State<RiderHomeScreen> {
  List<Delivery> _all = [];
  bool _loading = true;
  String? _error;
  int _tab = 0;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    final uid = supabase.auth.currentUser!.id;
    _channel = supabase
        .channel('rider-orders-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'rider_id', value: uid),
          callback: (_) => _load(),
        )
        .subscribe();
  }

  @override
  void dispose() {
    if (_channel != null) supabase.removeChannel(_channel!);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _all = await _loadDeliveries();
      _error = null;
      // If the app was closed during a delivery, carry on sharing the location.
      final onTheWay = _all.where((d) => d.order.status == OrderStatus.outForDelivery).toList();
      if (onTheWay.isNotEmpty && RiderTracker.instance.orderId == null) await RiderTracker.instance.start(onTheWay.first.order.id);
    } catch (e) {
      _error = friendlyError(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final unread = context.watch<NotificationsViewModel>().unreadCount;
    final active = _all.where((d) => d.order.status.isActive).toList();
    final done = _all.where((d) => !d.order.status.isActive).toList();
    final list = _tab == 0 ? active : done;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('My deliveries', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  Text(auth.name, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ]),
              ),
              const LanguageButton(),
              const SizedBox(width: 8),
              RoundIconButton(icon: Icons.notifications_none, badge: unread, onTap: () => context.push('/notifications')),
              const SizedBox(width: 8),
              RoundIconButton(
                icon: Icons.logout,
                onTap: () async {
                  await RiderTracker.instance.stop();
                  await auth.signOut();
                },
              ),
            ]),
            const SizedBox(height: 14),
            SegmentTabs(labels: ['To deliver (${active.length})', 'Done'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
            const SizedBox(height: 12),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.terracotta,
                onRefresh: _load,
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
                    : list.isEmpty
                        ? ListView(children: [
                            SizedBox(
                              height: 320,
                              child: EmptyState(
                                icon: Icons.delivery_dining,
                                title: _error != null ? 'Could not load' : (_tab == 0 ? 'No deliveries right now' : 'Nothing delivered yet'),
                                message: _error ?? (_tab == 0 ? 'Ask your chef to add you as a rider with this e-mail: ${auth.email}' : 'Finished deliveries appear here.'),
                              ),
                            ),
                          ])
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 20),
                            itemCount: list.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (_, i) {
                              final d = list[i];
                              final o = d.order;
                              return AppCard(
                                onTap: () async {
                                  await context.push('/rider/order/${o.id}');
                                  _load();
                                },
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Expanded(child: Text('#${o.number}  -  ${o.customerName}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                                    orderBadge(o.status),
                                  ]),
                                  const SizedBox(height: 6),
                                  Text('From ${o.sellerName}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                                  Text(o.addressText, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                                  const SizedBox(height: 6),
                                  Text('Collect ${rs(o.total)} cash', style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800)),
                                ]),
                              );
                            },
                          ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// One delivery: map, contacts and the two big buttons (Start, Delivered).
class RiderDeliveryScreen extends StatefulWidget {
  final String orderId;
  const RiderDeliveryScreen({super.key, required this.orderId});

  @override
  State<RiderDeliveryScreen> createState() => _RiderDeliveryScreenState();
}

class _RiderDeliveryScreenState extends State<RiderDeliveryScreen> {
  Delivery? _d;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final all = await _loadDeliveries();
      _d = all.where((x) => x.order.id == widget.orderId).firstOrNull;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _setStatus(String status, String done) async {
    await supabase.rpc('set_order_status', params: {'p_order_id': widget.orderId, 'p_status': status});
    await _load();
    if (mounted) _say(done);
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      // Permission first, so an order is never "on the way" without a position to show.
      final problem = await RiderTracker.instance.ensurePermission();
      if (problem != null) {
        _say(problem);
      } else {
        await _setStatus('out_for_delivery', 'The customer can now see you on the map.');
        await RiderTracker.instance.start(widget.orderId);
      }
    } catch (e) {
      if (mounted) _say(friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delivered() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delivered?'),
        content: Text('Confirm that you handed over the food and collected ${rs(_d!.order.total)} in cash.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not yet')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes, delivered'))],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _setStatus('completed', 'Delivery finished. Well done!');
      await RiderTracker.instance.stop();
    } catch (e) {
      if (mounted) _say(friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return Scaffold(appBar: const AppTopBar('Delivery'), body: _loading ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta)) : const EmptyState(icon: Icons.delivery_dining, title: 'Delivery not found', message: 'It may have been given to someone else.'));
    final o = d.order;
    final target = d.destination;
    return Scaffold(
      appBar: AppTopBar('Order #${o.number}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        ListenableBuilder(
          listenable: RiderTracker.instance,
          builder: (context, _) {
            final p = RiderTracker.instance.isSharing(o.id) ? RiderTracker.instance.last : null;
            return TrackingMap(rider: p == null ? null : LatLng(p.latitude, p.longitude), destination: target, kitchen: d.kitchenPoint, height: 280);
          },
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Deliver to', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800, fontSize: 12)),
            const SizedBox(height: 4),
            Text(o.customerName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text(o.addressText, style: const TextStyle(height: 1.4)),
            if (o.notes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Note: ${o.notes}', style: const TextStyle(color: AppColors.muted, fontSize: 13))),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: AppButton(label: 'Call', small: true, kind: AppButtonKind.secondary, icon: Icons.phone_outlined, onPressed: () => callNumber(context, o.customerPhone))),
              if (target != null) ...[
                const SizedBox(width: 10),
                Expanded(child: AppButton(label: 'Directions', small: true, kind: AppButtonKind.secondary, icon: Icons.directions_outlined, onPressed: () => openDirections(context, target.latitude, target.longitude, o.customerName))),
              ],
            ]),
          ]),
        ),
        const SizedBox(height: 10),
        AppCard(
          child: Row(children: [
            const Icon(Icons.storefront_outlined, color: AppColors.herbGreen),
            const SizedBox(width: 10),
            Expanded(child: Text('Pick up from ${o.sellerName}${(d.kitchen?.address ?? '').isEmpty ? '' : '\n${d.kitchen!.address}'}', style: const TextStyle(fontWeight: FontWeight.w700, height: 1.4))),
            if (d.kitchenPoint != null) IconButton(icon: const Icon(Icons.directions_outlined, color: AppColors.herbGreen), onPressed: () => openDirections(context, d.kitchenPoint!.latitude, d.kitchenPoint!.longitude, o.sellerName)),
          ]),
        ),
        const SizedBox(height: 10),
        OrderTotals(order: o),
      ]),
      bottomNavigationBar: switch (o.status) {
        OrderStatus.preparing => BottomActionBar(child: AppButton(label: 'Picked up - start delivery', icon: Icons.delivery_dining, loading: _busy, onPressed: _start)),
        OrderStatus.outForDelivery => BottomActionBar(child: AppButton(label: 'Delivered - cash received', icon: Icons.check_circle_outline, kind: AppButtonKind.green, loading: _busy, onPressed: _delivered)),
        OrderStatus.accepted => const BottomActionBar(child: Text('Wait until the chef starts preparing the food.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700))),
        _ => null,
      },
    );
  }
}
