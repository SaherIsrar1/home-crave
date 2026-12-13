import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/widgets/map_widgets.dart';
import '../../../core/utils/media.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/widgets/media_picker_box.dart';
import '../../../core/widgets/small_widgets.dart';
import '../../auth/viewmodels/auth_view_model.dart';
import '../../common/models/models.dart';
import '../viewmodels/seller_view_models.dart';
import 'seller_onboarding_screens.dart' show pickArea;

void _toast(BuildContext context, String? error, String ok) {
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? ok)));
}

Future<void> _toastF(BuildContext context, Future<String?> result, String ok) async {
  final error = await result;
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? ok)));
}

Future<bool> _confirm(BuildContext context, String title, String message, String action) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action, style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w800))),
      ],
    ),
  );
  return yes == true;
}

// ------------------------------------------------------------------ menu

class SellerMenuScreen extends StatefulWidget {
  const SellerMenuScreen({super.key});

  @override
  State<SellerMenuScreen> createState() => _SellerMenuScreenState();
}

class _SellerMenuScreenState extends State<SellerMenuScreen> {
  int _cat = 0;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SellerStoreViewModel>();
    final cats = vm.categories.where((c) => vm.foods.any((f) => f.categoryId == c.id)).toList();
    final shown = _cat == 0 || _cat > cats.length ? vm.foods : vm.foods.where((f) => f.categoryId == cats[_cat - 1].id).toList();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.terracotta,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/seller/food/new'),
        icon: const Icon(Icons.add),
        label: const Text('Add food', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [const Expanded(child: Text('My menu', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800))), StatusBadge('${vm.foods.length} items', Tone.gray)]),
              const SizedBox(height: 12),
              if (cats.isNotEmpty) ChipRow(labels: ['All', ...cats.map((c) => c.name)], index: _cat, onChanged: (i) => setState(() => _cat = i)),
              const SizedBox(height: 12),
              Expanded(
                child: RefreshIndicator(
                  color: AppColors.terracotta,
                  onRefresh: vm.load,
                  child: vm.isLoading && vm.foods.isEmpty
                      ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
                      : shown.isEmpty
                          ? ListView(children: [SizedBox(height: 340, child: EmptyState(icon: Icons.restaurant_menu, title: 'Your menu is empty', message: vm.error ?? 'Add your first dish with a picture, a price and a short description.'))])
                          : ListView.separated(
                              padding: const EdgeInsets.only(bottom: 90),
                              itemCount: shown.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, i) => _MenuRow(food: shown[i]),
                            ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final FoodItem food;
  const _MenuRow({required this.food});

  @override
  Widget build(BuildContext context) {
    final vm = context.read<SellerStoreViewModel>();
    return AppCard(
      padding: const EdgeInsets.all(10),
      onTap: () => context.push('/seller/food/${food.id}'),
      child: Row(children: [
        FoodPhoto(path: food.imagePath, width: 76, height: 76),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(food.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Text(rs(food.price), style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Row(children: [StatusBadge(food.available ? 'Available' : 'Unavailable', food.available ? Tone.green : Tone.gray), if (food.videoPath != null) ...[const SizedBox(width: 6), const Icon(Icons.videocam_outlined, size: 16, color: AppColors.muted)]]),
          ]),
        ),
        Column(children: [
          AppSwitch(value: food.available, onChanged: (v) async => _toastF(context, vm.setAvailable(food, v), v ? 'Marked available' : 'Hidden from customers')),
          GestureDetector(
            onTap: () async {
              if (await _confirm(context, 'Delete ${food.name}?', 'This removes it from your menu. Past orders keep their details.', 'Delete') && context.mounted) {
                _toastF(context, vm.deleteFood(food), 'Deleted');
              }
            },
            child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.delete_outline, size: 20, color: AppColors.error)),
          ),
        ]),
      ]),
    );
  }
}

class FoodEditScreen extends StatefulWidget {
  final String? foodId;
  const FoodEditScreen({super.key, this.foodId});

  @override
  State<FoodEditScreen> createState() => _FoodEditScreenState();
}

class _FoodEditScreenState extends State<FoodEditScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _desc = TextEditingController();
  final _price = TextEditingController();
  final _limit = TextEditingController();
  String? _categoryId;
  bool _available = true;
  PickedMedia? _image;
  PickedMedia? _video;
  bool _removeVideo = false;
  FoodItem? _existing;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final vm = context.read<SellerStoreViewModel>();
    if (widget.foodId != null) {
      for (final f in vm.foods) {
        if (f.id == widget.foodId) _existing = f;
      }
      final f = _existing;
      if (f != null) {
        _name.text = f.name;
        _desc.text = f.description;
        _price.text = f.price.toString();
        _limit.text = f.dailyLimit?.toString() ?? '';
        _categoryId = f.categoryId;
        _available = f.available;
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _price.dispose();
    _limit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final err = await context.read<SellerStoreViewModel>().saveFood(
          id: _existing?.id,
          name: _name.text,
          description: _desc.text,
          categoryId: _categoryId,
          price: num.parse(_price.text.trim()),
          available: _available,
          image: _image,
          video: _video,
          oldImage: _existing?.imagePath,
          oldVideo: _existing?.videoPath,
          removeVideo: _removeVideo,
          dailyLimit: int.tryParse(_limit.text.trim()),
        );
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(context, err, 'Saved');
    if (err == null) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final cats = context.watch<SellerStoreViewModel>().categories;
    return Scaffold(
      appBar: AppTopBar(_existing == null ? 'Add food item' : 'Edit food item'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: MediaPickerBox(label: 'Food picture', picked: _image, existingPath: _existing?.imagePath, onPicked: (m) => setState(() => _image = m))),
              const SizedBox(width: 10),
              Expanded(
                child: MediaPickerBox(
                  label: 'Short video',
                  video: true,
                  picked: _video,
                  existingPath: _removeVideo ? null : _existing?.videoPath,
                  onPicked: (m) => setState(() {
                    _video = m;
                    _removeVideo = false;
                  }),
                  onRemove: () => setState(() {
                    _video = null;
                    _removeVideo = true;
                  }),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            AppTextField(label: 'Food name', hint: 'e.g. Chicken Biryani', icon: Icons.sell_outlined, controller: _name, validator: (v) => (v == null || v.trim().length < 2) ? 'Please enter the food name' : null),
            const SizedBox(height: 14),
            AppTextField(label: 'Description', hint: 'Describe the food, portion size, ingredients...', controller: _desc, maxLines: 3, maxLength: 600),
            const SizedBox(height: 14),
            const Text('Category', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: cats.any((c) => c.id == _categoryId) ? _categoryId : null,
              hint: const Text('Choose category'),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.list_alt_outlined, size: 20, color: AppColors.muted)),
              items: [for (final c in cats) DropdownMenuItem(value: c.id, child: Text('${c.emoji}  ${c.name}'))],
              onChanged: (v) => setState(() => _categoryId = v),
              validator: (v) => v == null ? 'Please choose a category' : null,
            ),
            const SizedBox(height: 14),
            AppTextField(
              label: 'Price (Rs.)',
              hint: '0',
              icon: Icons.payments_outlined,
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: (v) {
                final n = num.tryParse((v ?? '').trim());
                return (n == null || n < 0 || n > 1000000) ? 'Enter a valid price' : null;
              },
            ),
            const SizedBox(height: 14),
            AppTextField(
              label: 'Portions per day (optional)',
              hint: 'e.g. 10  -  leave empty for no limit',
              icon: Icons.restaurant_outlined,
              controller: _limit,
              keyboardType: TextInputType.number,
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return null;
                final n = int.tryParse(t);
                return (n == null || n < 1 || n > 500) ? 'Enter a number from 1 to 500' : null;
              },
            ),
            const Padding(padding: EdgeInsets.only(top: 4), child: Text('When this many portions are ordered in a day, the food shows as sold out until tomorrow.', style: TextStyle(color: AppColors.muted, fontSize: 11))),
            const SizedBox(height: 14),
            AppCard(
              child: Row(children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Available to order', style: TextStyle(fontWeight: FontWeight.w800)), Text('Customers can only order available food', style: TextStyle(color: AppColors.muted, fontSize: 11))])),
                AppSwitch(value: _available, onChanged: (v) => setState(() => _available = v)),
              ]),
            ),
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, child: AppButton(label: 'Save food item', onPressed: _save, loading: _busy)),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ delivery

class DeliverySettingsScreen extends StatefulWidget {
  const DeliverySettingsScreen({super.key});

  @override
  State<DeliverySettingsScreen> createState() => _DeliverySettingsScreenState();
}

class _DeliverySettingsScreenState extends State<DeliverySettingsScreen> {
  late final _radius = TextEditingController(text: '${context.read<AuthViewModel>().seller?.maxRadiusKm ?? 5}');

  @override
  void dispose() {
    _radius.dispose();
    super.dispose();
  }

  Future<void> _update(Map<String, dynamic> fields) async {
    final auth = context.read<AuthViewModel>();
    final err = await context.read<SellerStoreViewModel>().saveBusiness(fields);
    await auth.refreshSeller();
    if (mounted && err != null) _toast(context, err, '');
  }

  Future<void> _zoneDialog([DeliveryZone? z]) async {
    final name = TextEditingController(text: z?.name ?? '');
    final areas = TextEditingController(text: z?.areas ?? '');
    final fee = TextEditingController(text: z == null ? '' : '${z.fee}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(z == null ? 'Add delivery zone' : 'Edit zone'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppTextField(label: 'Zone name', hint: 'e.g. Nearby Area', controller: name),
            const SizedBox(height: 12),
            AppTextField(label: 'Areas covered', hint: 'e.g. Islam Pura, Main Bazaar', controller: areas),
            const SizedBox(height: 12),
            AppTextField(label: 'Delivery fee (Rs.)', hint: '50', controller: fee, keyboardType: TextInputType.number),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))],
      ),
    );
    final (n, a, f) = (name.text, areas.text, num.tryParse(fee.text.trim()));
    name.dispose();
    areas.dispose();
    fee.dispose();
    if (ok != true || !mounted) return;
    if (n.trim().length < 2 || f == null || f < 0) return _toast(context, 'Please enter a zone name and a valid fee.', '');
    final err = await context.read<SellerStoreViewModel>().saveZone(id: z?.id, name: n, areas: a, fee: f);
    if (mounted) _toast(context, err, 'Zone saved');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AuthViewModel>().seller;
    final vm = context.watch<SellerStoreViewModel>();
    return Scaffold(
      appBar: const AppTopBar('Delivery and pickup'),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            _SwitchRow(Icons.local_shipping_outlined, 'Home delivery', 'You deliver orders yourself', s?.deliveryEnabled ?? true, (v) => _update({'delivery_enabled': v})),
            const Divider(),
            _SwitchRow(Icons.storefront_outlined, 'Customer pickup', 'Customers collect from your kitchen', s?.pickupEnabled ?? true, (v) => _update({'pickup_enabled': v})),
          ]),
        ),
        const SizedBox(height: 14),
        AppTextField(
          label: 'Maximum delivery radius (km)',
          icon: Icons.place_outlined,
          controller: _radius,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: (v) {
            final n = double.tryParse(v);
            if (n != null && n >= 0 && n <= 100) _update({'max_radius_km': n});
          },
          action: TextInputAction.done,
        ),
        const SizedBox(height: 18),
        Row(children: [
          const Expanded(child: Text('Delivery zones', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
          TextButton(onPressed: _zoneDialog, child: const Text('+ Add zone', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.terracotta))),
        ]),
        if (vm.zones.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('No zones yet. Add a zone with its fee so customers can choose delivery.', style: TextStyle(color: AppColors.muted, height: 1.4))),
        for (final z in vm.zones)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              onTap: () => _zoneDialog(z),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(z.name, style: const TextStyle(fontWeight: FontWeight.w800)), if (z.areas.isNotEmpty) Text(z.areas, style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(rs(z.fee), style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800, fontSize: 15)),
                  AppSwitch(value: z.active, onChanged: (v) async => _toastF(context, vm.setZoneActive(z, v), 'Updated')),
                ]),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: AppColors.error, size: 20),
                  onPressed: () async {
                    if (await _confirm(context, 'Delete ${z.name}?', 'Customers will no longer be able to choose this zone.', 'Delete') && context.mounted) {
                      _toastF(context, vm.deleteZone(z), 'Deleted');
                    }
                  },
                ),
              ]),
            ),
          ),
        const AppCard(color: AppColors.sand, borderColor: AppColors.sand, child: Row(children: [Icon(Icons.info_outline, size: 16, color: AppColors.muted), SizedBox(width: 8), Expanded(child: Text('Customers outside your zones can only choose pickup.', style: TextStyle(color: AppColors.muted, fontSize: 12)))])),
      ]),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchRow(this.icon, this.title, this.sub, this.value, this.onChanged);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        Container(width: 36, height: 36, decoration: const BoxDecoration(color: AppColors.terracottaTint, shape: BoxShape.circle), child: Icon(icon, size: 18, color: AppColors.terracotta)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 11))])),
        AppSwitch(value: value, onChanged: onChanged),
      ]),
    );
  }
}

// ------------------------------------------------------------------ business profile

class BusinessProfileScreen extends StatefulWidget {
  const BusinessProfileScreen({super.key});

  @override
  State<BusinessProfileScreen> createState() => _BusinessProfileScreenState();
}

class _BusinessProfileScreenState extends State<BusinessProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final SellerProfile? _s = context.read<AuthViewModel>().seller;
  late final _name = TextEditingController(text: _s?.businessName ?? '');
  late final _desc = TextEditingController(text: _s?.description ?? '');
  late final _address = TextEditingController(text: _s?.address ?? '');
  late String _area = _s?.neighbourhood ?? '';
  late TimeOfDay _opens = _parse(_s?.opensAt ?? '09:00');
  late TimeOfDay _closes = _parse(_s?.closesAt ?? '22:00');
  late bool _open = _s?.isOpen ?? true;
  PickedMedia? _profile;
  PickedMedia? _cover;
  late double? _lat = _s?.lat;
  late double? _lng = _s?.lng;
  bool _busy = false;

  Future<void> _pickLocation() async {
    final picked = await context.push<LatLng>('/map-picker?title=${Uri.encodeComponent('Where is your kitchen?')}', extra: _lat == null ? null : LatLng(_lat!, _lng!));
    if (picked != null) {
      setState(() {
        _lat = picked.latitude;
        _lng = picked.longitude;
      });
    }
  }

  static TimeOfDay _parse(String hm) => TimeOfDay(hour: int.tryParse(hm.substring(0, 2)) ?? 9, minute: int.tryParse(hm.substring(3, 5)) ?? 0);
  static String _fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final auth = context.read<AuthViewModel>();
    final err = await context.read<SellerStoreViewModel>().saveBusiness({
      'business_name': _name.text.trim(),
      'description': _desc.text.trim(),
      'address': _address.text.trim(),
      'neighbourhood': _area,
      'opens_at': _fmt(_opens),
      'closes_at': _fmt(_closes),
      'open_status': _open,
      'lat': _lat,
      'lng': _lng,
    }, profile: _profile, cover: _cover);
    await auth.refreshSeller();
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(context, err, 'Profile saved');
    if (err == null) context.pop();
  }

  Future<void> _time(bool opens) async {
    final t = await showTimePicker(context: context, initialTime: opens ? _opens : _closes);
    if (t != null) setState(() => opens ? _opens = t : _closes = t);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppTopBar('Business profile'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Cover picture', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 6),
            MediaPickerBox(label: 'Add cover picture', picked: _cover, existingPath: _s?.coverPath, height: 130, onPicked: (m) => setState(() => _cover = m)),
            const SizedBox(height: 12),
            const Text('Profile picture', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 6),
            MediaPickerBox(label: 'Add profile picture', picked: _profile, existingPath: _s?.profilePath, height: 100, onPicked: (m) => setState(() => _profile = m)),
            const SizedBox(height: 14),
            AppTextField(label: 'Business name', icon: Icons.storefront_outlined, controller: _name, validator: (v) => (v == null || v.trim().length < 2) ? 'Please enter your business name' : null),
            const SizedBox(height: 14),
            AppTextField(label: 'About your kitchen', controller: _desc, maxLines: 3, maxLength: 600),
            const SizedBox(height: 14),
            AppTextField(label: 'Address', icon: Icons.place_outlined, controller: _address),
            const SizedBox(height: 14),
            AppTextField(
              label: 'Neighbourhood',
              icon: Icons.list_alt_outlined,
              readOnly: true,
              controller: TextEditingController(text: _area),
              onTap: () async {
                final a = await pickArea(context, current: _area);
                if (a != null) setState(() => _area = a);
              },
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: AppTextField(label: 'Opens', icon: Icons.schedule, readOnly: true, controller: TextEditingController(text: _opens.format(context)), onTap: () => _time(true))),
              const SizedBox(width: 10),
              Expanded(child: AppTextField(label: 'Closes', icon: Icons.schedule, readOnly: true, controller: TextEditingController(text: _closes.format(context)), onTap: () => _time(false))),
            ]),
            const SizedBox(height: 14),
            AppCard(
              child: Row(children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Storefront is open', style: TextStyle(fontWeight: FontWeight.w800)), Text('Turn off to pause new orders', style: TextStyle(color: AppColors.muted, fontSize: 11))])),
                AppSwitch(value: _open, onChanged: (v) => setState(() => _open = v)),
              ]),
            ),
            const SizedBox(height: 14),
            const Text('Kitchen location', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 6),
            if (_lat != null) MiniMap(lat: _lat!, lng: _lng!, height: 150),
            if (_lat != null) const SizedBox(height: 8),
            AppButton(label: _lat == null ? 'Pin your kitchen on the map' : 'Change location', kind: AppButtonKind.secondary, icon: Icons.add_location_alt_outlined, onPressed: _pickLocation),
            const SizedBox(height: 6),
            const Text('Customers see this on your storefront, and the delivery radius is measured from here.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4)),
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, child: AppButton(label: 'Save profile', onPressed: _save, loading: _busy)),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ commission + reviews

class SellerCommissionScreen extends StatefulWidget {
  const SellerCommissionScreen({super.key});

  @override
  State<SellerCommissionScreen> createState() => _SellerCommissionScreenState();
}

class _SellerCommissionScreenState extends State<SellerCommissionScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SellerOrdersViewModel>();
    return Scaffold(
      appBar: const AppTopBar('Sales and commission'),
      body: RefreshIndicator(
        color: AppColors.terracotta,
        onRefresh: () => vm.load(silent: true),
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.terracotta, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Outstanding commission', style: TextStyle(color: Color(0xFFFBE9E1), fontWeight: FontWeight.w600, fontSize: 12)),
              Text(rs(vm.outstanding), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Row(children: [
                for (final (l, v) in [('Accrued', rs(vm.accrued)), ('Settled', rs(vm.settled)), ('Sales', rs(vm.totalSales))]) ...[
                  Expanded(child: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFE88257), borderRadius: BorderRadius.circular(12)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: const TextStyle(color: Color(0xFFFBE9E1), fontSize: 11, fontWeight: FontWeight.w600)), Text(v, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))]))),
                  if (l != 'Sales') const SizedBox(width: 8),
                ],
              ]),
            ]),
          ),
          const SizedBox(height: 14),
          SegmentTabs(labels: const ['Commission ledger', 'Settlements'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
          const SizedBox(height: 10),
          const AppCard(color: AppColors.greenTint, borderColor: AppColors.greenTint, padding: EdgeInsets.all(10), child: Row(children: [Icon(Icons.check_circle_outline, size: 16, color: AppColors.herbGreen), SizedBox(width: 8), Expanded(child: Text('Commission is counted on food only, when an order is Completed.', style: TextStyle(color: AppColors.herbGreen, fontSize: 11, fontWeight: FontWeight.w700)))])),
          const SizedBox(height: 10),
          if (_tab == 0) ...[
            if (vm.ledger.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No commission yet. It appears when orders are completed.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)))),
            for (final e in vm.ledger)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('#${e.orderNo}', style: const TextStyle(fontWeight: FontWeight.w800)), Text('Food ${rs(e.subtotal)}  -  ${shortDate(e.at)}', style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(rs(e.amount), style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800)), StatusBadge(e.settled ? 'Settled' : 'Accrued', e.settled ? Tone.green : Tone.warn)]),
                  ]),
                ),
              ),
          ] else ...[
            if (vm.settlements.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No settlements recorded yet.', style: TextStyle(color: AppColors.muted)))),
            for (final s in vm.settlements)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  child: Row(children: [
                    const Icon(Icons.account_balance_wallet_outlined, color: AppColors.herbGreen),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(rs(s.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), Text('${shortDate(s.date)}${s.note.isEmpty ? '' : '  -  ${s.note}'}', style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
                  ]),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}

class SellerReviewsScreen extends StatelessWidget {
  const SellerReviewsScreen({super.key});

  Future<void> _replyDialog(BuildContext context, SellerOrdersViewModel vm, Review r) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reply to review'),
        content: AppTextField(hint: 'Thank the customer or answer their feedback', controller: c, maxLines: 3, maxLength: 500),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send reply'))],
      ),
    );
    final text = c.text;
    c.dispose();
    if (ok != true || !context.mounted) return;
    final err = await vm.replyToReview(r, text);
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Reply sent')));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SellerOrdersViewModel>();
    final visible = vm.reviews.where((r) => r.status == 'visible').toList();
    return Scaffold(
      appBar: const AppTopBar('Customer reviews'),
      body: visible.isEmpty
          ? const EmptyState(icon: Icons.star_outline, title: 'No reviews yet', message: 'Customers can review you after a completed order.')
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: visible.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final r = visible[i];
                return AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(r.customerName.isEmpty ? 'Customer' : r.customerName, style: const TextStyle(fontWeight: FontWeight.w800))),
                      Text(shortDate(r.at), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [for (var s = 1; s <= 5; s++) Icon(s <= r.rating ? Icons.star : Icons.star_border, size: 16, color: AppColors.warning)]),
                    if (r.text.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(r.text, style: const TextStyle(height: 1.4))),
                    if (r.photoPath != null) Padding(padding: const EdgeInsets.only(top: 8), child: FoodPhoto(path: r.photoPath, height: 150, radius: 12)),
                    if (r.sellerReply != null && r.sellerReply!.isNotEmpty)
                      Container(width: double.infinity, margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.sand, borderRadius: BorderRadius.circular(10)), child: Text('Your reply: ${r.sellerReply}', style: const TextStyle(fontSize: 13, height: 1.4)))
                    else
                      Align(alignment: Alignment.centerRight, child: TextButton.icon(icon: const Icon(Icons.reply, size: 16), label: const Text('Reply'), onPressed: () => _replyDialog(context, vm, r))),
                  ]),
                );
              },
            ),
    );
  }
}
