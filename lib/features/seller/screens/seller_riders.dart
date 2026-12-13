import 'package:latlong2/latlong.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/config/supabase_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_text.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/widgets/live_rider_map.dart';
import '../../../core/widgets/small_widgets.dart';
import '../../auth/viewmodels/auth_view_model.dart';
import '../../common/models/models.dart';
import '../viewmodels/seller_view_models.dart';

class RiderRow {
  final String id;
  final String name;
  final String phone;
  final String email;
  const RiderRow(this.id, this.name, this.phone, this.email);
}

Future<List<RiderRow>> loadMyRiders() async {
  final rows = await supabase.rpc('my_riders') as List;
  return rows.map((r) => RiderRow(r['rider_id'] as String, (r['full_name'] as String?) ?? '', (r['phone'] as String?) ?? '', (r['email'] as String?) ?? '')).toList();
}

/// The chef's own riders.
class SellerRidersScreen extends StatefulWidget {
  const SellerRidersScreen({super.key});

  @override
  State<SellerRidersScreen> createState() => _SellerRidersScreenState();
}

class _SellerRidersScreenState extends State<SellerRidersScreen> {
  final _email = TextEditingController();
  List<RiderRow> _riders = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await loadMyRiders();
      if (mounted) setState(() => _riders = r);
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    var message = done;
    try {
      await action();
    } catch (e) {
      message = friendlyError(e);
    }
    await _load();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppTopBar('My riders'),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        const AppCard(color: AppColors.sand, borderColor: AppColors.sand, child: Text('Ask your rider to open HomeCrave, choose "Create a customer account" and then the "Deliver" tab. Add them here with the same e-mail.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4))),
        const SizedBox(height: 12),
        AppTextField(label: 'Rider e-mail', hint: 'rider@example.com', icon: Icons.mail_outline, controller: _email, keyboardType: TextInputType.emailAddress),
        const SizedBox(height: 10),
        AppButton(
          label: 'Add rider',
          icon: Icons.person_add_alt,
          loading: _busy,
          onPressed: () => _run(() async {
            await supabase.rpc('add_rider', params: {'p_email': _email.text});
            _email.clear();
          }, 'Rider added'),
        ),
        const SizedBox(height: 18),
        for (final r in _riders)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              child: Row(children: [
                Avatar(r.name, size: 40),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800)), Text(r.phone.isEmpty ? r.email : '${r.phone}  -  ${r.email}', style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
                IconButton(icon: const Icon(Icons.delete_outline, color: AppColors.error), onPressed: () => _run(() async => supabase.rpc('remove_rider', params: {'p_rider': r.id}), 'Rider removed')),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// On the chef's order screen: choose the rider, then watch them on the map.
class SellerRiderCard extends StatelessWidget {
  final Order order;
  const SellerRiderCard({super.key, required this.order});

  Future<void> _choose(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final orders = context.read<SellerOrdersViewModel>();
    final List<RiderRow> riders;
    try {
      riders = await loadMyRiders();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
      return;
    }
    if (!context.mounted) return;
    if (riders.isEmpty) {
      context.push('/seller/riders');
      return;
    }
    final picked = await showModalBottomSheet<RiderRow>(
      context: context,
      backgroundColor: AppColors.cream,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
          const Text('Who will deliver?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          for (final r in riders) Padding(padding: const EdgeInsets.only(bottom: 8), child: AppCard(onTap: () => Navigator.pop(ctx, r), child: Row(children: [Avatar(r.name, size: 36), const SizedBox(width: 10), Expanded(child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800)))]))),
        ]),
      ),
    );
    if (picked == null) return;
    try {
      await supabase.rpc('assign_rider', params: {'p_order': order.id, 'p_rider': picked.id});
      await orders.load(silent: true);
      messenger.showSnackBar(SnackBar(content: Text('${picked.name} will deliver this order')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    if (!o.isDelivery) return const SizedBox.shrink();
    final canChoose = o.status == OrderStatus.accepted || o.status == OrderStatus.preparing;
    if (o.status == OrderStatus.outForDelivery && o.riderId != null) {
      final a = o.address;
      final s = context.watch<AuthViewModel>().seller;
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: LiveRiderMap(
          orderId: o.id,
          riderName: o.riderName,
          riderPhone: o.riderPhone,
          destination: a != null && a['lat'] is num && a['lng'] is num ? LatLng((a['lat'] as num).toDouble(), (a['lng'] as num).toDouble()) : null,
          kitchen: s != null && s.hasLocation ? LatLng(s.lat!, s.lng!) : null,
        ),
      );
    }
    if (!canChoose) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Row(children: [
          const Icon(Icons.delivery_dining, color: AppColors.terracotta),
          const SizedBox(width: 10),
          Expanded(child: Text(o.riderId == null ? 'No rider chosen. You can also deliver it yourself.' : 'Rider: ${o.riderName}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
          const SizedBox(width: 8),
          AppButton(label: o.riderId == null ? 'Choose' : 'Change', small: true, kind: AppButtonKind.secondary, onPressed: () => _choose(context)),
        ]),
      ),
    );
  }
}
