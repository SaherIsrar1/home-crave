import 'package:home_crave/core/i18n/language_button.dart';
import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_launcher.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/widgets/small_widgets.dart';
import '../../auth/viewmodels/auth_view_model.dart';
import '../../common/models/models.dart';
import '../../seller/screens/seller_onboarding_screens.dart' show pickArea;
import '../viewmodels/customer_view_models.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/widgets/map_widgets.dart';
import 'customer_browse_screens.dart';

void _toast(BuildContext context, String? error, String ok) {
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? ok)));
}

// ------------------------------------------------------------------ favourites

class FavouritesScreen extends StatefulWidget {
  const FavouritesScreen({super.key});

  @override
  State<FavouritesScreen> createState() => _FavouritesScreenState();
}

class _FavouritesScreenState extends State<FavouritesScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final cat = context.watch<CatalogViewModel>();
    final foods = cat.foods.where((f) => cat.favFood.contains(f.id)).toList();
    final sellers = cat.sellers.where((s) => cat.favSeller.contains(s.id)).toList();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Favourites', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            SegmentTabs(labels: ['Food (${foods.length})', 'Home chefs (${sellers.length})'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
            const SizedBox(height: 12),
            Expanded(
              child: (_tab == 0 ? foods.isEmpty : sellers.isEmpty)
                  ? const EmptyState(icon: Icons.favorite_border, title: 'Nothing saved yet', message: 'Tap the heart on food or a chef to save it here.')
                  : ListView(padding: const EdgeInsets.only(bottom: 20), children: [
                      if (_tab == 0) for (final f in foods) Padding(padding: const EdgeInsets.only(bottom: 10), child: FoodRowCard(food: f)) else for (final s in sellers) Padding(padding: const EdgeInsets.only(bottom: 10), child: SellerRowCard(seller: s)),
                    ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ profile

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final cat = context.watch<CatalogViewModel>();
    Widget row(IconData icon, String label, VoidCallback onTap) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(children: [
              Container(width: 36, height: 36, decoration: const BoxDecoration(color: AppColors.terracottaTint, shape: BoxShape.circle), child: Icon(icon, size: 18, color: AppColors.terracotta)),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ]),
          ),
        );
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
          const Row(children: [Expanded(child: Text('Profile', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800))), LanguageButton()]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.terracottaTint, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Avatar(auth.name, size: 64, filled: true),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(auth.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)), if (auth.phone.isNotEmpty) Text(auth.phone, style: const TextStyle(color: AppColors.muted, fontSize: 13)), Text(auth.email, style: const TextStyle(color: AppColors.muted, fontSize: 13))])),
              IconButton(icon: const Icon(Icons.edit_outlined, color: AppColors.terracotta), onPressed: () => context.push('/profile/edit')),
            ]),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              row(Icons.person_outline, 'Edit profile', () => context.push('/profile/edit')),
              const Divider(),
              row(Icons.place_outlined, 'Saved addresses', () => context.push('/addresses')),
              const Divider(),
              row(Icons.receipt_long_outlined, 'Order history', () => context.go('/orders')),
              const Divider(),
              row(Icons.card_giftcard_outlined, 'Invite friends and rewards', () => context.push('/rewards')),
              const Divider(),
              row(Icons.notifications_none, 'Notifications', () => context.push('/notifications')),
              const Divider(),
              row(Icons.headset_mic_outlined, 'Customer support', () => _support(context, cat)),
            ]),
          ),
          const SizedBox(height: 16),
          AppButton(label: 'Log out', kind: AppButtonKind.danger, icon: Icons.logout, onPressed: () async {
            final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Sign out?'), content: const Text('You will need to sign in again to use your account.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay signed in')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w800)))]));
            if (yes == true) await auth.signOut();
          }),
          const SizedBox(height: 14),
          const Center(child: Text('HomeCrave v1.0  -  Pir Mahal', style: TextStyle(color: AppColors.muted, fontSize: 12))),
        ]),
      ),
    );
  }

  void _support(BuildContext context, CatalogViewModel cat) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Customer support', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('Problem with an order? You can also use "Report a problem" inside the order.', style: TextStyle(color: AppColors.muted, height: 1.4)),
          const SizedBox(height: 14),
          AppCard(child: Row(children: [const Icon(Icons.phone_outlined, color: AppColors.terracotta), const SizedBox(width: 12), Expanded(child: Text(cat.supportPhone.isEmpty ? 'Phone number coming soon' : cat.supportPhone, style: const TextStyle(fontWeight: FontWeight.w700))), if (cat.supportPhone.isNotEmpty) AppButton(label: 'Call', small: true, onPressed: () => callNumber(context, cat.supportPhone))])),
          const SizedBox(height: 10),
          AppCard(child: Row(children: [const Icon(Icons.mail_outline, color: AppColors.terracotta), const SizedBox(width: 12), Expanded(child: Text(cat.supportEmail.isEmpty ? 'Email coming soon' : cat.supportEmail, style: const TextStyle(fontWeight: FontWeight.w700)))])),
        ]),
      ),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final AuthViewModel _auth = context.read<AuthViewModel>();
  late final _name = TextEditingController(text: _auth.name);
  late final _phone = TextEditingController(text: _auth.phone);
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppTopBar('Edit profile'),
      body: ListView(padding: const EdgeInsets.fromLTRB(24, 4, 24, 24), children: [
        Center(child: Avatar(_auth.name, size: 88, filled: true)),
        const SizedBox(height: 20),
        AppTextField(label: 'Full name', icon: Icons.person_outline, controller: _name),
        const SizedBox(height: 14),
        AppTextField(label: 'Email address', icon: Icons.mail_outline, controller: TextEditingController(text: _auth.email), readOnly: true),
        const SizedBox(height: 14),
        AppTextField(label: 'Phone number', icon: Icons.phone_outlined, controller: _phone, keyboardType: TextInputType.phone),
        const SizedBox(height: 22),
        SizedBox(
          width: double.infinity,
          child: AppButton(
            label: 'Save changes',
            loading: _busy,
            onPressed: () async {
              if (_name.text.trim().isEmpty) return _toast(context, 'Please enter your name.', '');
              setState(() => _busy = true);
              final err = await _auth.updateProfile(_name.text, _phone.text);
              if (!context.mounted) return;
              setState(() => _busy = false);
              _toast(context, err, 'Profile updated');
              if (err == null) context.pop();
            },
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ addresses

class AddressesScreen extends StatelessWidget {
  const AddressesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AddressesViewModel>();
    return Scaffold(
      appBar: const AppTopBar('Saved addresses'),
      body: vm.addresses.isEmpty
          ? EmptyState(icon: Icons.place_outlined, title: vm.loading ? 'Loading...' : 'No saved addresses', message: 'Add an address to order with delivery.')
          : ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
              for (final a in vm.addresses)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    borderColor: a.isDefault ? AppColors.terracotta : null,
                    onTap: () => context.push('/address/${a.id}'),
                    child: Row(children: [
                      Container(width: 40, height: 40, decoration: const BoxDecoration(color: AppColors.terracottaTint, shape: BoxShape.circle), child: Icon(a.label == 'Home' ? Icons.home_outlined : Icons.place_outlined, size: 20, color: AppColors.terracotta)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [Text(a.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)), if (a.isDefault) ...[const SizedBox(width: 6), const StatusBadge('Default', Tone.green)]]),
                          Text(a.text, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4)),
                          if (a.neighbourhood.isNotEmpty) Text('Area: ${a.neighbourhood}', style: const TextStyle(color: AppColors.terracottaDark, fontSize: 11, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                      const Icon(Icons.edit_outlined, size: 18, color: AppColors.muted),
                    ]),
                  ),
                ),
            ]),
      bottomNavigationBar: BottomActionBar(child: AppButton(label: 'Add new address', icon: Icons.add, onPressed: () => context.push('/address/new'))),
    );
  }
}

class AddressFormScreen extends StatefulWidget {
  final String? addressId;
  const AddressFormScreen({super.key, this.addressId});

  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends State<AddressFormScreen> {
  final _text = TextEditingController();
  final _landmark = TextEditingController();
  String _label = 'Home';
  String _area = '';
  bool _default = false;
  bool _busy = false;
  double? _lat;
  double? _lng;
  CustomerAddress? _existing;

  Future<void> _pin() async {
    final picked = await context.push<LatLng>('/map-picker?title=${Uri.encodeComponent('Pin your address')}', extra: _lat == null ? null : LatLng(_lat!, _lng!));
    if (picked != null) {
      setState(() {
        _lat = picked.latitude;
        _lng = picked.longitude;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    for (final a in context.read<AddressesViewModel>().addresses) {
      if (a.id == widget.addressId) _existing = a;
    }
    final a = _existing;
    if (a != null) {
      _text.text = a.text;
      _landmark.text = a.landmark;
      _label = a.label;
      _area = a.neighbourhood;
      _default = a.isDefault;
      _lat = a.lat;
      _lng = a.lng;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _landmark.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.read<AddressesViewModel>();
    return Scaffold(
      appBar: AppTopBar(_existing == null ? 'Add address' : 'Edit address', actions: [
        if (_existing != null)
          RoundIconButton(icon: Icons.delete_outline, color: AppColors.error, onTap: () async {
            final err = await vm.remove(_existing!);
            if (!context.mounted) return;
            _toast(context, err, 'Address deleted');
            if (err == null) context.pop();
          }),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(24, 4, 24, 24), children: [
        Row(children: [for (final l in const ['Home', 'Work', 'Other']) Padding(padding: const EdgeInsets.only(right: 8), child: AppChip(l, selected: _label == l, icon: l == 'Home' ? Icons.home_outlined : (l == 'Work' ? Icons.work_outline : Icons.place_outlined), onTap: () => setState(() => _label = l)))]),
        const SizedBox(height: 16),
        AppTextField(label: 'Full address', hint: 'House no, street', icon: Icons.place_outlined, controller: _text),
        const SizedBox(height: 14),
        AppTextField(
          label: 'Neighbourhood',
          hint: 'Choose your area',
          icon: Icons.list_alt_outlined,
          readOnly: true,
          controller: TextEditingController(text: _area),
          onTap: () async {
            final a = await pickArea(context, current: _area);
            if (a != null) setState(() => _area = a);
          },
        ),
        const SizedBox(height: 14),
        AppTextField(label: 'Landmark (optional)', hint: 'e.g. near Jamia Masjid', icon: Icons.flag_outlined, controller: _landmark),
        const SizedBox(height: 14),
        const Text('Pin on the map', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 6),
        if (_lat != null) MiniMap(lat: _lat!, lng: _lng!, height: 140),
        if (_lat != null) const SizedBox(height: 8),
        AppButton(label: _lat == null ? 'Pin my address on the map' : 'Change pin', kind: AppButtonKind.secondary, icon: Icons.add_location_alt_outlined, onPressed: _pin),
        const SizedBox(height: 6),
        const Text('A pin helps the chef find you and lets us check that you are inside their delivery distance.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4)),
        const SizedBox(height: 14),
        AppCard(child: Row(children: [const Expanded(child: Text('Make this my default address', style: TextStyle(fontWeight: FontWeight.w700))), AppSwitch(value: _default, onChanged: (v) => setState(() => _default = v))])),
        const SizedBox(height: 14),
        const AppCard(color: AppColors.sand, borderColor: AppColors.sand, padding: EdgeInsets.all(12), child: Row(children: [Icon(Icons.info_outline, size: 16, color: AppColors.muted), SizedBox(width: 8), Expanded(child: Text('Sellers deliver to areas they cover. We check your area at checkout.', style: TextStyle(color: AppColors.muted, fontSize: 12)))])),
        const SizedBox(height: 22),
        SizedBox(
          width: double.infinity,
          child: AppButton(
            label: 'Save address',
            loading: _busy,
            onPressed: () async {
              if (_text.text.trim().length < 3) return _toast(context, 'Please enter the full address.', '');
              if (_area.isEmpty) return _toast(context, 'Please choose your area.', '');
              setState(() => _busy = true);
              final err = await vm.save(id: _existing?.id, label: _label, text: _text.text, neighbourhood: _area, landmark: _landmark.text, makeDefault: _default, lat: _lat, lng: _lng);
              if (!context.mounted) return;
              setState(() => _busy = false);
              _toast(context, err, 'Address saved');
              if (err == null) context.pop();
            },
          ),
        ),
      ]),
    );
  }
}
