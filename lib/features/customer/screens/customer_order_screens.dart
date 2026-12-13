import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/phone_launcher.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/widgets/small_widgets.dart';
import '../../auth/viewmodels/auth_view_model.dart';
import '../../common/models/models.dart';
import '../../common/order_widgets.dart';
import '../../common/report_dialog.dart';
import '../viewmodels/customer_view_models.dart';
import '../../../core/utils/geo.dart';
import '../../../core/utils/media.dart';
import 'rewards_screen.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/widgets/live_rider_map.dart';
import '../../../core/widgets/media_picker_box.dart';

void _toast(BuildContext context, String? error, String ok) {
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? ok)));
}

Future<void> _toastF(BuildContext context, Future<String?> result, String ok) async {
  final error = await result;
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? ok)));
}

// ------------------------------------------------------------------ cart

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartViewModel>();
    final cat = context.watch<CatalogViewModel>();
    final seller = cart.sellerId == null ? null : cat.sellerById(cart.sellerId!);
    return Scaffold(
      appBar: AppTopBar('My cart', actions: [
        if (!cart.isEmpty)
          RoundIconButton(
            icon: Icons.delete_outline,
            onTap: () async {
              final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Clear your cart?'), content: const Text('All items will be removed.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w800)))]));
              if (yes == true) cart.clear();
            },
          ),
      ]),
      body: cart.isEmpty
          ? EmptyState(icon: Icons.shopping_bag_outlined, title: 'Your cart is empty', message: 'Add food from a home chef to get started.', action: AppButton(label: 'Browse food', small: true, onPressed: () => context.go('/home')))
          : ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
              AppCard(
                padding: const EdgeInsets.all(12),
                onTap: seller == null ? null : () => context.push('/seller-shop/${seller.id}'),
                child: Row(children: [
                  Avatar(cart.sellerName, size: 40),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Ordering from', style: TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w600)), Text(cart.sellerName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))])),
                  if (seller != null) StatusBadge(seller.openNow ? 'Open' : 'Closed', seller.openNow ? Tone.green : Tone.gray),
                ]),
              ),
              const SizedBox(height: 12),
              AppCard(
                child: Column(children: [
                  for (var i = 0; i < cart.lines.length; i++) ...[
                    if (i > 0) const Divider(height: 24),
                    Row(children: [
                      FoodPhoto(path: cart.lines[i].food.imagePath, width: 60, height: 60, radius: 12),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(cart.lines[i].food.name, style: const TextStyle(fontWeight: FontWeight.w800)), Text(rs(cart.lines[i].food.price), style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800, fontSize: 13))])),
                      Container(
                        height: 36,
                        decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
                        child: Row(children: [
                          IconButton(padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 34), onPressed: () => cart.decrease(cart.lines[i].food.id), icon: const Icon(Icons.remove, size: 16)),
                          Text('${cart.lines[i].quantity}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          IconButton(padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 34), onPressed: () => cart.increase(cart.lines[i].food.id), icon: const Icon(Icons.add, size: 16, color: AppColors.terracotta)),
                        ]),
                      ),
                    ]),
                  ],
                ]),
              ),
              const SizedBox(height: 12),
              const AppCard(color: AppColors.warningTint, borderColor: AppColors.warningTint, padding: EdgeInsets.all(12), child: Row(children: [Icon(Icons.info_outline, size: 18, color: AppColors.warning), SizedBox(width: 10), Expanded(child: Text('One cart = one seller. To order from another chef, finish or clear this cart first.', style: TextStyle(fontSize: 12, height: 1.4)))])),
              const SizedBox(height: 12),
              AppCard(padding: const EdgeInsets.all(16), child: Column(children: [InfoLine('Food subtotal', rs(cart.subtotal)), const InfoLine('Delivery fee', 'Chosen at checkout'), const Divider(height: 18), InfoLine('Food total', rs(cart.subtotal), big: true)])),
            ]),
      bottomNavigationBar: cart.isEmpty ? null : BottomActionBar(child: AppButton(label: 'Proceed to checkout', onPressed: () => context.push('/checkout'))),
    );
  }
}

// ------------------------------------------------------------------ checkout

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  bool _delivery = true;
  String? _addressId;
  List<DeliveryZone> _zones = [];
  bool _zonesLoaded = false;
  final _notes = TextEditingController();
  final _promo = TextEditingController();
  bool _busy = false;
  DateTime? _scheduled; // null = as soon as possible
  num _discount = 0;
  String? _promoApplied;
  String? _promoMsg;
  bool _promoBusy = false;
  List<RewardRow> _rewards = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
    _promo.addListener(() {
      if (_promoApplied != null && _promo.text.trim().toUpperCase() != _promoApplied) {
        setState(() {
          _discount = 0;
          _promoApplied = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _promo.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final cart = context.read<CartViewModel>();
    final cat = context.read<CatalogViewModel>();
    final sid = cart.sellerId;
    if (sid == null) return;
    final s = cat.sellerById(sid);
    if (s != null) _delivery = s.deliveryEnabled;
    try {
      _zones = await cat.zonesFor(sid, refresh: true);
    } catch (_) {}
    try {
      _rewards = (await loadRewards()).where((r) => !r.used).toList();
    } catch (_) {}
    if (mounted) setState(() => _zonesLoaded = true);
  }

  /// The seller's zone that covers an address (matched by the neighbourhood name), or null.
  DeliveryZone? _zoneFor(CustomerAddress? a) {
    if (a == null || _zones.isEmpty) return null;
    final n = a.neighbourhood.trim().toLowerCase();
    for (final z in _zones) {
      final areas = z.areas.toLowerCase();
      if (areas.isEmpty) return z; // a zone with no listed areas covers everything
      if (n.isNotEmpty && (areas.contains(n) || z.name.toLowerCase() == n)) return z;
    }
    return null;
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: _scheduled ?? now, firstDate: now, lastDate: now.add(const Duration(days: 7)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_scheduled ?? now.add(const Duration(hours: 2))));
    if (t == null || !mounted) return;
    final dt = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    if (dt.isBefore(now.add(const Duration(minutes: 30)))) {
      _toast(context, 'Choose a time at least 30 minutes from now', '');
      return;
    }
    setState(() => _scheduled = dt);
  }

  Future<void> _applyPromo(num subtotal) async {
    final code = _promo.text.trim();
    if (code.isEmpty) return;
    setState(() => _promoBusy = true);
    final (d, err) = await context.read<CustomerOrdersViewModel>().checkPromo(code, subtotal);
    if (!mounted) return;
    setState(() {
      _promoBusy = false;
      _discount = d ?? 0;
      _promoApplied = err == null ? code.toUpperCase() : null;
      _promoMsg = err;
    });
  }

  Future<void> _place(CartViewModel cart, CustomerAddress? address, DeliveryZone? zone) async {
    setState(() => _busy = true);
    final res = await context.read<CustomerOrdersViewModel>().place(
          sellerId: cart.sellerId!,
          delivery: _delivery,
          lines: cart.lines,
          address: address,
          zoneId: zone?.id,
          notes: _notes.text,
          scheduledFor: _scheduled,
          promo: _promoApplied,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) return _toast(context, res.error, '');
    cart.clear();
    context.go('/order-placed/${res.orderId}?no=${res.number}');
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartViewModel>();
    final cat = context.watch<CatalogViewModel>();
    final addrs = context.watch<AddressesViewModel>();
    final auth = context.watch<AuthViewModel>();
    if (cart.isEmpty) return Scaffold(appBar: const AppTopBar('Checkout'), body: const EmptyState(icon: Icons.shopping_bag_outlined, title: 'Your cart is empty'));
    final seller = cat.sellerById(cart.sellerId!);
    final canDeliver = seller?.deliveryEnabled ?? false;
    final canPickup = seller?.pickupEnabled ?? false;
    final delivery = _delivery && canDeliver || (!canPickup && canDeliver);
    final address = addrs.addresses.where((a) => a.id == _addressId).firstOrNull ?? addrs.defaultAddress;
    final zone = delivery ? _zoneFor(address) : null;
    final fee = delivery ? (zone?.fee ?? 0) : 0;
    final disc = _promoApplied == null ? 0 : _discount;
    final total = cart.subtotal - disc + fee;
    final double? km = (delivery && seller != null && seller.hasLocation && address != null && address.hasLocation) ? distanceKm(seller.lat!, seller.lng!, address.lat!, address.lng!) : null;
    final outsideRadius = km != null && seller != null && km > seller.maxRadiusKm;
    final blocked = delivery && (address == null || zone == null || outsideRadius);
    final noPhone = auth.phone.trim().isEmpty;
    return Scaffold(
      appBar: const AppTopBar('Checkout'),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        if (!canDeliver && !canPickup) const AppCard(color: AppColors.errorTint, borderColor: AppColors.errorTint, child: Text('This seller is not taking delivery or pickup orders right now.', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700))),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: AppColors.sand, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            for (final (label, icon, isDelivery, enabled) in [('Delivery', Icons.local_shipping_outlined, true, canDeliver), ('Pickup', Icons.storefront_outlined, false, canPickup)])
              Expanded(
                child: GestureDetector(
                  onTap: enabled ? () => setState(() => _delivery = isDelivery) : null,
                  child: Opacity(
                    opacity: enabled ? 1 : 0.4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(color: delivery == isDelivery ? AppColors.terracotta : null, borderRadius: BorderRadius.circular(12)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(icon, size: 16, color: delivery == isDelivery ? Colors.white : AppColors.muted), const SizedBox(width: 6), Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: delivery == isDelivery ? Colors.white : AppColors.muted))]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        if (delivery) ...[
          const Text('Delivery address', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          if (addrs.addresses.isEmpty)
            AppCard(onTap: () => context.push('/address/new'), child: const Row(children: [Icon(Icons.add_location_alt_outlined, color: AppColors.terracotta), SizedBox(width: 12), Expanded(child: Text('Add a delivery address', style: TextStyle(fontWeight: FontWeight.w800))), Icon(Icons.chevron_right, color: AppColors.muted)]))
          else ...[
            for (final a in addrs.addresses)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  borderColor: a.id == address?.id ? AppColors.terracotta : null,
                  onTap: () => setState(() => _addressId = a.id),
                  child: Row(children: [
                    Container(width: 40, height: 40, decoration: const BoxDecoration(color: AppColors.terracottaTint, shape: BoxShape.circle), child: Icon(a.label == 'Home' ? Icons.home_outlined : Icons.place_outlined, size: 20, color: AppColors.terracotta)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(a.label, style: const TextStyle(fontWeight: FontWeight.w800)), Text('${a.text}${a.neighbourhood.isEmpty ? '' : ', ${a.neighbourhood}'}', style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4))])),
                    if (a.id == address?.id) const Icon(Icons.check_circle, color: AppColors.terracotta),
                  ]),
                ),
              ),
            TextButton.icon(onPressed: () => context.push('/address/new'), icon: const Icon(Icons.add, size: 18), label: const Text('Add another address')),
          ],
          if (delivery && km != null && seller != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                color: outsideRadius ? AppColors.errorTint : AppColors.greenTint,
                borderColor: outsideRadius ? AppColors.errorTint : AppColors.greenTint,
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Icon(outsideRadius ? Icons.block : Icons.near_me_outlined, size: 18, color: outsideRadius ? AppColors.error : AppColors.herbGreen),
                  const SizedBox(width: 8),
                  Expanded(child: Text(outsideRadius ? 'You are ${kmText(km)} from this kitchen. The chef delivers within ${seller.maxRadiusKm.toStringAsFixed(seller.maxRadiusKm % 1 == 0 ? 0 : 1)} km.' : '${kmText(km)} from the kitchen (delivers within ${seller.maxRadiusKm.toStringAsFixed(seller.maxRadiusKm % 1 == 0 ? 0 : 1)} km)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: outsideRadius ? AppColors.error : AppColors.herbGreen))),
                ]),
              ),
            )
          else if (delivery && address != null && !address.hasLocation && seller != null && seller.hasLocation)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: AppCard(onTap: () => context.push('/address/${address.id}'), color: AppColors.warningTint, borderColor: AppColors.warningTint, padding: const EdgeInsets.all(12), child: const Row(children: [Icon(Icons.add_location_alt_outlined, size: 18, color: AppColors.warning), SizedBox(width: 8), Expanded(child: Text('Pin this address on the map so we can check the distance. Tap to pin.', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)))]))),
          if (address != null && _zonesLoaded)
            AppCard(
              color: zone != null ? AppColors.greenTint : AppColors.errorTint,
              borderColor: zone != null ? AppColors.greenTint : AppColors.errorTint,
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Icon(zone != null ? Icons.check_circle_outline : Icons.block, size: 18, color: zone != null ? AppColors.herbGreen : AppColors.error),
                const SizedBox(width: 8),
                Expanded(child: Text(zone != null ? 'Inside delivery area: ${zone.name}  -  ${rs(zone.fee)}' : (canPickup ? 'Your area is outside this chef\'s delivery zones. Choose pickup, or another address.' : 'Your area is outside this chef\'s delivery zones.'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: zone != null ? AppColors.herbGreen : AppColors.error))),
              ]),
            ),
        ] else
          AppCard(color: AppColors.greenTint, borderColor: AppColors.greenTint, child: Row(children: [const Icon(Icons.storefront_outlined, color: AppColors.herbGreen), const SizedBox(width: 10), Expanded(child: Text('Pick up from ${cart.sellerName}${(seller?.address ?? '').isEmpty ? '' : '\n${seller!.address}'}', style: const TextStyle(fontWeight: FontWeight.w700, height: 1.4)))])),
        const SizedBox(height: 16),
        const Text('When do you want it?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: AppChip('As soon as possible', selected: _scheduled == null, onTap: () => setState(() => _scheduled = null))),
          const SizedBox(width: 8),
          Expanded(child: AppChip(_scheduled == null ? 'Schedule for later' : dayAndTime(_scheduled!), selected: _scheduled != null, onTap: _pickTime)),
        ]),
        if (_scheduled != null) const Padding(padding: EdgeInsets.only(top: 6), child: Text('The chef will prepare it for this time. Tap the chip to change it.', style: TextStyle(color: AppColors.muted, fontSize: 12))),
        const SizedBox(height: 16),
        AppTextField(label: 'Order notes (optional)', hint: 'e.g. less spicy, call at the gate', icon: Icons.edit_note, controller: _notes, maxLength: 300),
        const SizedBox(height: 16),
        const Text('Promo code', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: AppTextField(label: '', hint: 'e.g. WELCOME50', icon: Icons.local_offer_outlined, controller: _promo)),
          const SizedBox(width: 10),
          Padding(padding: const EdgeInsets.only(top: 4), child: AppButton(label: 'Apply', small: true, loading: _promoBusy, onPressed: () => _applyPromo(cart.subtotal))),
        ]),
        if (_rewards.isNotEmpty && _promoApplied == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 8, runSpacing: 6, children: [
              for (final r in _rewards)
                ActionChip(
                  avatar: const Icon(Icons.card_giftcard, size: 16, color: AppColors.terracotta),
                  label: Text('${r.code}  -  ${rs(r.amount)} off', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  onPressed: () {
                    _promo.text = r.code;
                    _applyPromo(cart.subtotal);
                  },
                ),
            ]),
          ),
        if (_promoApplied != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Code $_promoApplied applied: you save ${rs(_discount)}', style: const TextStyle(color: AppColors.herbGreen, fontWeight: FontWeight.w700, fontSize: 13)))
        else if (_promoMsg != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_promoMsg!, style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w700, fontSize: 13))),
        const SizedBox(height: 16),
        const Text('Payment', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 8),
        const AppCard(
          borderColor: AppColors.terracotta,
          child: Row(children: [
            CircleAvatar(radius: 20, backgroundColor: AppColors.greenTint, child: Icon(Icons.payments_outlined, color: AppColors.herbGreen)),
            SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Cash on delivery / pickup', style: TextStyle(fontWeight: FontWeight.w800)), Text('Pay the seller when you get your food', style: TextStyle(color: AppColors.muted, fontSize: 12))])),
            Icon(Icons.check_circle, color: AppColors.terracotta),
          ]),
        ),
        const SizedBox(height: 16),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            for (final l in cart.lines) InfoLine('${l.quantity} x ${l.food.name}', rs(l.food.price * l.quantity)),
            const Divider(height: 18),
            InfoLine('Food subtotal', rs(cart.subtotal)),
            if (disc > 0) InfoLine('Promo $_promoApplied', '- ${rs(disc)}'),
            InfoLine('Delivery fee', delivery ? (zone == null ? '-' : rs(fee)) : 'Free (pickup)'),
            const Divider(height: 18),
            InfoLine('Total to pay', rs(total), big: true),
          ]),
        ),
        const SizedBox(height: 8),
        Text('Ordering as ${auth.name}  -  ${auth.phone}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ]),
      bottomNavigationBar: BottomActionBar(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (noPhone)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(onTap: () => context.push('/profile/edit'), child: const Text('Add your phone number first so the chef can reach you. Tap here.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700, fontSize: 13))),
            )
          else if (seller != null && !seller.openNow && _scheduled == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('This kitchen is closed now. Opening hours: ${seller.hours}. Choose Schedule for later to order for opening time.', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w700, fontSize: 13)),
            )
          else if (blocked)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(address == null ? 'Add a delivery address to continue.' : (zone == null ? 'Your area is outside this chef\'s delivery zones.' : 'Your address is too far for delivery.'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          AppButton(
            label: 'Confirm order  -  ${rs(total)}',
            loading: _busy,
            onPressed: (noPhone || blocked || (!canDeliver && !canPickup) || (seller != null && !seller.openNow && _scheduled == null)) ? null : () => _place(cart, address, zone),
          ),
        ]),
      ),
    );
  }
}

class OrderPlacedScreen extends StatelessWidget {
  final String orderId;
  final String number;
  const OrderPlacedScreen({super.key, required this.orderId, required this.number});

  @override
  Widget build(BuildContext context) {
    final o = context.watch<CustomerOrdersViewModel>().byId(orderId);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(width: 110, height: 110, decoration: const BoxDecoration(color: AppColors.greenTint, shape: BoxShape.circle), child: Center(child: Container(width: 76, height: 76, decoration: const BoxDecoration(color: AppColors.herbGreen, shape: BoxShape.circle), child: const Icon(Icons.check, color: Colors.white, size: 44)))),
            const SizedBox(height: 18),
            const Text('Order placed!', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('${o?.sellerName ?? 'The seller'} has received your order and will accept it shortly. We will notify you.', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.5)),
            const SizedBox(height: 18),
            AppCard(padding: const EdgeInsets.all(16), child: Column(children: [InfoLine('Order number', '#$number'), const InfoLine('Status', 'Pending'), const InfoLine('Payment', 'Cash'), if (o != null) ...[const Divider(height: 18), InfoLine('Total', rs(o.total), big: true)]])),
            const SizedBox(height: 12),
            const AppCard(color: AppColors.warningTint, borderColor: AppColors.warningTint, padding: EdgeInsets.all(12), child: Row(children: [Icon(Icons.schedule, size: 16, color: AppColors.warning), SizedBox(width: 8), Expanded(child: Text('You can cancel this order while it is still Pending.', style: TextStyle(fontSize: 12)))])),
            const Spacer(),
            SizedBox(width: double.infinity, child: AppButton(label: 'Track my order', onPressed: () => context.go('/order/$orderId'))),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: AppButton(label: 'Back to home', kind: AppButtonKind.secondary, onPressed: () => context.go('/home'))),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ orders

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<CustomerOrdersViewModel>();
    final list = _tab == 0 ? vm.active : vm.past;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('My orders', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            SegmentTabs(labels: ['Active (${vm.active.length})', 'Past orders'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
            const SizedBox(height: 12),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.terracotta,
                onRefresh: () => vm.load(silent: true),
                child: vm.loading && vm.orders.isEmpty
                    ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
                    : list.isEmpty
                        ? ListView(children: [SizedBox(height: 340, child: EmptyState(icon: Icons.receipt_long_outlined, title: vm.error == null ? (_tab == 0 ? 'No active orders' : 'No past orders yet') : 'Could not load', message: vm.error ?? 'Your orders will appear here.'))])
                        : ListView.separated(padding: const EdgeInsets.only(bottom: 20), itemCount: list.length, separatorBuilder: (_, _) => const SizedBox(height: 10), itemBuilder: (_, i) => _OrderCard(order: list[i])),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final Order order;
  const _OrderCard({required this.order});

  @override
  Widget build(BuildContext context) {
    final o = order;
    final vm = context.watch<CustomerOrdersViewModel>();
    return AppCard(
      onTap: () => context.push('/order/${o.id}'),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(o.sellerName, size: 40),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(o.sellerName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)), Text('#${o.number}  -  ${dayAndTime(o.createdAt)}', style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
          orderBadge(o.status),
        ]),
        ScheduleBanner(order: o),
        const SizedBox(height: 8),
        Text(o.itemsSummary, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.4)),
        const Divider(height: 22),
        Row(children: [
          Expanded(child: Text(rs(o.total), style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800, fontSize: 16))),
          if (o.status == OrderStatus.pending)
            AppButton(
              label: 'Cancel',
              kind: AppButtonKind.danger,
              small: true,
              onPressed: () async {
                if (await confirmCancel(context, o) && context.mounted) _toastF(context, context.read<CustomerOrdersViewModel>().cancel(o), 'Order cancelled');
              },
            )
          else if (o.status == OrderStatus.completed && !vm.reviewed.contains(o.id)) ...[
            AppButton(label: 'Rate', kind: AppButtonKind.soft, small: true, onPressed: () => context.push('/review/${o.id}')),
            const SizedBox(width: 8),
            AppButton(label: 'Order again', small: true, onPressed: () => reorderFrom(context, o)),
          ] else if (!o.status.isActive)
            AppButton(label: 'Order again', kind: AppButtonKind.soft, small: true, onPressed: () => reorderFrom(context, o)),
        ]),
      ]),
    );
  }
}

/// Puts the same food in the cart again and opens it.
void reorderFrom(BuildContext context, Order o) {
  final n = context.read<CartViewModel>().reorder(o, context.read<CatalogViewModel>());
  if (n == 0) return _toast(context, 'Those items are not available right now.', '');
  if (n < o.items.length) _toast(context, 'Some items are no longer available.', '');
  context.push('/cart');
}

Future<bool> confirmCancel(BuildContext context, Order o) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Cancel order #${o.number}?'),
      content: const Text('The seller has not accepted it yet, so you can still cancel. This cannot be undone.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep order')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cancel order', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w800)))],
    ),
  );
  return yes == true;
}

class OrderDetailsScreen extends StatelessWidget {
  final String orderId;
  const OrderDetailsScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<CustomerOrdersViewModel>();
    final cat = context.watch<CatalogViewModel>();
    final o = vm.byId(orderId);
    if (o == null) return Scaffold(appBar: const AppTopBar('Order'), body: vm.loading ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta)) : const EmptyState(icon: Icons.receipt_long_outlined, title: 'Order not found'));
    final seller = cat.sellerById(o.sellerId);
    final headline = switch (o.status) {
      OrderStatus.pending => 'Waiting for the seller to accept',
      OrderStatus.accepted => 'Your order was accepted',
      OrderStatus.preparing => 'Your food is being prepared',
      OrderStatus.readyForPickup => 'Ready for pickup',
      OrderStatus.outForDelivery => 'Out for delivery',
      OrderStatus.completed => 'Order completed',
      OrderStatus.rejected => 'The seller could not accept this order',
      OrderStatus.cancelled => 'Order cancelled',
    };
    final bad = o.status == OrderStatus.rejected || o.status == OrderStatus.cancelled;
    return Scaffold(
      appBar: AppTopBar('Order #${o.number}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: bad ? AppColors.error : AppColors.terracotta, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(headline, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)), const SizedBox(height: 4), Text('${o.sellerName}  -  ${dayAndTime(o.createdAt)}', style: const TextStyle(color: Color(0xFFFBE9E1), fontSize: 13))]),
        ),
        const SizedBox(height: 12),
        if (o.scheduledFor != null) ScheduleBanner(order: o),
        const SizedBox(height: 12),
        if (o.status == OrderStatus.outForDelivery && o.riderId != null) ...[
          LiveRiderMap(
            orderId: o.id,
            riderName: o.riderName,
            riderPhone: o.riderPhone,
            destination: o.address?['lat'] is num && o.address?['lng'] is num ? LatLng((o.address!['lat'] as num).toDouble(), (o.address!['lng'] as num).toDouble()) : null,
            kitchen: seller != null && seller.hasLocation ? LatLng(seller.lat!, seller.lng!) : null,
          ),
          const SizedBox(height: 12),
        ],
        StatusTimeline(order: o),
        const SizedBox(height: 12),
        OrderTotals(order: o),
        const SizedBox(height: 12),
        if (o.isDelivery && o.addressText.isNotEmpty) AppCard(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.place_outlined, color: AppColors.terracotta), const SizedBox(width: 10), Expanded(child: Text(o.addressText, style: const TextStyle(height: 1.4)))])),
        if (o.status != OrderStatus.pending && o.status.isActive) ...[
          const SizedBox(height: 12),
          const AppCard(color: AppColors.sand, borderColor: AppColors.sand, padding: EdgeInsets.all(12), child: Row(children: [Icon(Icons.info_outline, size: 16, color: AppColors.muted), SizedBox(width: 8), Expanded(child: Text('Accepted orders cannot be cancelled here. Please contact the seller.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4)))])),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: AppButton(label: 'Support', kind: AppButtonKind.secondary, icon: Icons.headset_mic_outlined, onPressed: () => callNumber(context, cat.supportPhone))),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: AppButton(
              label: 'Chat with seller',
              icon: Icons.chat_bubble_outline,
              onPressed: o.conversationId == null ? null : () => context.push('/chat/${o.conversationId}?title=${Uri.encodeComponent(o.sellerName)}&sub=${Uri.encodeComponent('Order #${o.number}')}'),
            ),
          ),
        ]),
        if (seller != null) Padding(padding: const EdgeInsets.only(top: 4), child: TextButton(onPressed: () => context.push('/seller-shop/${seller.id}'), child: const Text('View storefront'))),
        if (o.status == OrderStatus.pending) ...[
          const SizedBox(height: 6),
          AppButton(
            label: 'Cancel order',
            kind: AppButtonKind.danger,
            onPressed: () async {
              if (await confirmCancel(context, o) && context.mounted) _toastF(context, vm.cancel(o), 'Order cancelled');
            },
          ),
        ],
        if (!o.status.isActive) ...[const SizedBox(height: 6), AppButton(label: 'Order again', icon: Icons.replay, onPressed: () => reorderFrom(context, o))],
        if (o.status == OrderStatus.completed && !vm.reviewed.contains(o.id)) ...[const SizedBox(height: 6), AppButton(label: 'Rate this order', kind: AppButtonKind.soft, icon: Icons.star_outline, onPressed: () => context.push('/review/${o.id}'))],
        Center(child: TextButton(onPressed: () => showReportDialog(context, targetType: 'order', targetId: o.id), child: const Text('Report a problem', style: TextStyle(color: AppColors.muted)))),
      ]),
    );
  }
}

class ReviewScreen extends StatefulWidget {
  final String orderId;
  const ReviewScreen({super.key, required this.orderId});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  int _rating = 5;
  final _text = TextEditingController();
  PickedMedia? _photo;
  bool _busy = false;
  static const _words = ['', 'Poor', 'Fair', 'Good', 'Very good', 'Excellent'];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<CustomerOrdersViewModel>();
    final o = vm.byId(widget.orderId);
    return Scaffold(
      appBar: const AppTopBar('Rate your order'),
      body: ListView(padding: const EdgeInsets.fromLTRB(24, 4, 24, 24), children: [
        if (o != null) AppCard(child: Row(children: [Avatar(o.sellerName, size: 48), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(o.sellerName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), Text('${o.itemsSummary}  -  ${rs(o.total)}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12))]))])),
        const SizedBox(height: 22),
        const Text('How was your food?', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 1; i <= 5; i++) GestureDetector(onTap: () => setState(() => _rating = i), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: Icon(i <= _rating ? Icons.star : Icons.star_border, size: 42, color: i <= _rating ? AppColors.warning : const Color(0xFFD9CFC2))))]),
        const SizedBox(height: 6),
        Text(_words[_rating], textAlign: TextAlign.center, style: const TextStyle(color: AppColors.warning, fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        AppTextField(hint: 'Share your experience (optional)', controller: _text, maxLines: 4, maxLength: 800),
        const SizedBox(height: 12),
        SizedBox(height: 120, child: MediaPickerBox(label: 'Add a food photo (optional)', picked: _photo, existingPath: null, onPicked: (m) => setState(() => _photo = m), onRemove: () => setState(() => _photo = null))),
        const SizedBox(height: 12),
        const AppCard(color: AppColors.greenTint, borderColor: AppColors.greenTint, padding: EdgeInsets.all(12), child: Row(children: [Icon(Icons.check, size: 16, color: AppColors.herbGreen), SizedBox(width: 8), Expanded(child: Text('Only customers with a completed order can review a seller.', style: TextStyle(color: AppColors.herbGreen, fontSize: 12, fontWeight: FontWeight.w700)))])),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: AppButton(
            label: 'Submit review',
            loading: _busy,
            onPressed: o == null
                ? null
                : () async {
                    setState(() => _busy = true);
                    final err = await vm.review(o, _rating, _text.text, photo: _photo);
                    if (!context.mounted) return;
                    setState(() => _busy = false);
                    _toast(context, err, 'Thank you for your review!');
                    if (err == null) context.pop();
                  },
          ),
        ),
      ]),
    );
  }
}
