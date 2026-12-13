import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';

import '../../../core/config/supabase_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/media.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/widgets/media_picker_box.dart';
import '../../../core/widgets/small_widgets.dart';
import '../../auth/viewmodels/auth_view_model.dart';
import '../../common/models/models.dart';

/// Areas of Pir Mahal offered as quick choices (a seller can also type their own).
const kAreas = ['Islam Pura', 'Main Bazaar', 'Model Town', 'Qazi Wala', 'Railway Road', 'Jamia Masjid Road', 'Outer villages'];

Future<String?> pickArea(BuildContext context, {String? current}) {
  final custom = TextEditingController();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cream,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Choose your area', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final a in kAreas) AppChip(a, selected: a == current, onTap: () => Navigator.pop(ctx, a))]),
          const SizedBox(height: 16),
          AppTextField(label: 'Or type your own', hint: 'e.g. Mohalla Qazi Wala', controller: custom, icon: Icons.edit_location_alt_outlined),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: AppButton(label: 'Use this area', onPressed: () => custom.text.trim().isEmpty ? null : Navigator.pop(ctx, custom.text.trim()))),
        ],
      ),
    ),
  );
}

/// Seller sign-up step 2: business details (sent to the admin for approval).
class SellerApplyScreen extends StatefulWidget {
  const SellerApplyScreen({super.key});

  @override
  State<SellerApplyScreen> createState() => _SellerApplyScreenState();
}

class _SellerApplyScreenState extends State<SellerApplyScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _description = TextEditingController();
  String _area = '';
  final _selected = <String>{};
  List<FoodCategory> _categories = [];
  PickedMedia? _picture;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<AuthViewModel>().seller; // set when re-applying after a rejection
    if (s != null) {
      _name.text = s.businessName;
      _address.text = s.address;
      _description.text = s.description;
      _area = s.neighbourhood;
      _selected.addAll(s.categories);
    }
    supabase.from('categories').select().eq('active', true).order('display_order', ascending: true).then((rows) {
      if (mounted) setState(() => _categories = rows.map(FoodCategory.fromMap).toList());
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_area.isEmpty) return _toast('Please choose your area.');
    if (_selected.isEmpty) return _toast('Choose at least one kind of food you cook.');
    setState(() => _busy = true);
    String? path;
    try {
      if (_picture != null) path = await uploadMedia(_picture!, 'profile');
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        _toast('Could not upload the picture. Try again.');
      }
      return;
    }
    if (!mounted) return;
    final error = await context.read<AuthViewModel>().submitSellerApplication(
          businessName: _name.text,
          description: _description.text,
          address: _address.text,
          neighbourhood: _area,
          categories: _selected.toList(),
          profilePath: path,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) _toast(error); // on success the router opens the status screen
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppTopBar('Your food business', showBack: false),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                for (var i = 0; i < 2; i++) Expanded(child: Container(height: 5, margin: EdgeInsets.only(right: i == 0 ? 6 : 0), decoration: BoxDecoration(color: AppColors.terracotta, borderRadius: BorderRadius.circular(3)))),
              ]),
              const SizedBox(height: 8),
              const Text('Step 2 of 2  -  Business details', style: TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800, fontSize: 13)),
              const SizedBox(height: 16),
              AppTextField(label: 'Business name', hint: "e.g. Ayesha's Kitchen", icon: Icons.storefront_outlined, controller: _name, validator: (v) => (v == null || v.trim().length < 2) ? 'Please enter your business name' : null),
              const SizedBox(height: 14),
              AppTextField(label: 'Business address', hint: 'House / street, Pir Mahal', icon: Icons.place_outlined, controller: _address, validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter your address' : null),
              const SizedBox(height: 14),
              AppTextField(
                label: 'Neighbourhood',
                hint: _area.isEmpty ? 'Choose your area' : _area,
                icon: Icons.list_alt_outlined,
                readOnly: true,
                controller: TextEditingController(text: _area),
                onTap: () async {
                  final a = await pickArea(context, current: _area);
                  if (a != null) setState(() => _area = a);
                },
              ),
              const SizedBox(height: 14),
              AppTextField(label: 'About your cooking', hint: 'Tell customers about your food...', controller: _description, maxLines: 3, maxLength: 600),
              const SizedBox(height: 14),
              const Text('What do you cook?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in _categories) AppChip(c.name, selected: _selected.contains(c.name), onTap: () => setState(() => _selected.contains(c.name) ? _selected.remove(c.name) : _selected.add(c.name))),
              ]),
              const SizedBox(height: 14),
              MediaPickerBox(label: 'Add business picture', picked: _picture, onPicked: (m) => setState(() => _picture = m), height: 100),
              const SizedBox(height: 20),
              SizedBox(width: double.infinity, child: AppButton(label: 'Submit for approval', onPressed: _submit, loading: _busy)),
              const SizedBox(height: 8),
              Center(child: TextButton(onPressed: () => context.read<AuthViewModel>().signOut(), child: const Text('Log out', style: TextStyle(color: AppColors.muted)))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown to a seller until the admin approves the application.
class SellerStatusScreen extends StatefulWidget {
  const SellerStatusScreen({super.key});

  @override
  State<SellerStatusScreen> createState() => _SellerStatusScreenState();
}

class _SellerStatusScreenState extends State<SellerStatusScreen> {
  String _note = '';

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final auth = context.read<AuthViewModel>();
    await auth.refreshSeller();
    final s = auth.seller;
    if (s == null) return;
    try {
      final rows = await supabase.from('seller_applications').select('review_note').eq('seller_id', s.id).order('submitted_at', ascending: false).limit(1);
      if (mounted && rows.isNotEmpty) setState(() => _note = (rows.first['review_note'] as String?) ?? '');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final s = auth.seller;
    final status = s?.status ?? ApprovalStatus.submitted;
    final (icon, color, bg, title, text) = switch (status) {
      ApprovalStatus.rejected => (Icons.info_outline, AppColors.error, AppColors.errorTint, 'Application not approved', 'Sorry, we could not approve your kitchen this time. You can update your details and apply again.'),
      ApprovalStatus.suspended => (Icons.pause_circle_outline, AppColors.error, AppColors.errorTint, 'Your storefront is suspended', 'Please contact HomeCrave support to find out why and how to continue.'),
      ApprovalStatus.underReview => (Icons.hourglass_top, AppColors.warning, AppColors.warningTint, 'Your application is under review', 'Thank you for applying! We will let you know as soon as your home kitchen is approved. You cannot sell yet.'),
      _ => (Icons.schedule, AppColors.warning, AppColors.warningTint, 'Your application is submitted', 'Thank you for applying! The HomeCrave team will review it soon. You cannot sell yet.'),
    };
    final stage = switch (status) { ApprovalStatus.submitted => 0, ApprovalStatus.underReview => 1, _ => 1 };
    return Scaffold(
      appBar: const AppTopBar('Application status', showBack: false),
      body: RefreshIndicator(
        color: AppColors.terracotta,
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            const SizedBox(height: 8),
            Center(child: Container(width: 92, height: 92, decoration: BoxDecoration(color: bg, shape: BoxShape.circle), child: Icon(icon, size: 44, color: color))),
            const SizedBox(height: 18),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.5)),
            if (_note.isNotEmpty) ...[
              const SizedBox(height: 14),
              AppCard(color: AppColors.sand, borderColor: AppColors.sand, child: Text('Note from HomeCrave: $_note', style: const TextStyle(fontWeight: FontWeight.w600))),
            ],
            const SizedBox(height: 18),
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                _Dot('Submitted', s == null ? '' : 'Business: ${s.businessName}', true, false),
                _Dot('Under Review', stage >= 1 ? 'In progress' : 'Waiting', stage >= 1, status == ApprovalStatus.underReview),
                _Dot(status == ApprovalStatus.rejected ? 'Rejected' : 'Approved', status == ApprovalStatus.rejected ? 'Please update your details' : 'Pending', status == ApprovalStatus.rejected, false, last: true, error: status == ApprovalStatus.rejected),
              ]),
            ),
            const SizedBox(height: 22),
            if (status == ApprovalStatus.rejected) ...[
              AppButton(label: 'Update details and apply again', onPressed: () => context.go('/seller/apply')),
              const SizedBox(height: 10),
            ],
            AppButton(label: 'Check again', kind: AppButtonKind.secondary, onPressed: _refresh),
            const SizedBox(height: 10),
            AppButton(label: 'Log out', kind: AppButtonKind.ghost, onPressed: () => auth.signOut()),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final String title;
  final String sub;
  final bool done;
  final bool current;
  final bool last;
  final bool error;
  const _Dot(this.title, this.sub, this.done, this.current, {this.last = false, this.error = false});

  @override
  Widget build(BuildContext context) {
    final c = error ? AppColors.error : (current ? AppColors.warning : AppColors.herbGreen);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Column(children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: done ? c : AppColors.white, shape: BoxShape.circle, border: done ? null : Border.all(color: AppColors.border, width: 2)),
            child: done ? Icon(error ? Icons.close : (current ? Icons.hourglass_top : Icons.check), size: 14, color: Colors.white) : null,
          ),
          if (!last) Expanded(child: Container(width: 2, color: done ? c : AppColors.border)),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: done ? AppColors.brown : AppColors.muted)),
              if (sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
        ),
      ]),
    );
  }
}
