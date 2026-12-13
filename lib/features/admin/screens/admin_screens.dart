import 'package:home_crave/core/i18n/language_button.dart';
import 'package:home_crave/core/i18n/language.dart';
import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/widgets/small_widgets.dart';
import '../../auth/viewmodels/auth_view_model.dart';
import '../../common/models/models.dart';
import '../../common/order_widgets.dart';
import '../../notifications/notifications_view_model.dart';
import '../viewmodels/admin_view_model.dart';

void _toast(BuildContext context, String? error, String ok) {
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? ok)));
}

Future<void> _toastF(BuildContext context, Future<String?> result, String ok) async {
  final error = await result;
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? ok)));
}

Widget _search(String hint, ValueChanged<String> onChanged) => TextField(
      onChanged: onChanged,
      decoration: InputDecoration(hintText: tr(hint), prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.muted), isDense: true),
    );

Widget _list<T>(AdminViewModel vm, List<T> items, Future<void> Function() reload, Widget Function(T) build, {required String emptyTitle, String? emptyText, IconData icon = Icons.inbox_outlined}) {
  return RefreshIndicator(
    color: AppColors.terracotta,
    onRefresh: reload,
    child: vm.loading && items.isEmpty
        ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
        : items.isEmpty
            ? ListView(children: [SizedBox(height: 360, child: EmptyState(icon: icon, title: vm.error == null ? emptyTitle : 'Could not load', message: vm.error ?? emptyText))])
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) => build(items[i]),
              ),
  );
}

// ------------------------------------------------------------------ dashboard

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AdminViewModel>();
    final unread = context.watch<NotificationsViewModel>().unreadCount;
    final st = vm.stats;
    String n(String k) => '${st[k] ?? 0}';
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.terracotta,
          onRefresh: vm.loadAll,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
            Row(children: [
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('HomeCrave admin', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, fontSize: 12)), Text('Dashboard', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800))])),
              RoundIconButton(icon: Icons.notifications_none, badge: unread, onTap: () => context.push('/notifications')),
            ]),
            const SizedBox(height: 14),
            if (vm.pendingSellers > 0)
              AppCard(
                color: AppColors.warningTint,
                borderColor: AppColors.warningTint,
                onTap: () => context.go('/admin/sellers'),
                child: Row(children: [
                  const Icon(Icons.storefront_outlined, color: AppColors.warning, size: 24),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${vm.pendingSellers} seller application${vm.pendingSellers == 1 ? '' : 's'} waiting', style: const TextStyle(fontWeight: FontWeight.w800)), const Text('Review them to let chefs start selling', style: TextStyle(color: AppColors.muted, fontSize: 12))])),
                  const Icon(Icons.chevron_right, color: AppColors.muted),
                ]),
              ),
            const SizedBox(height: 14),
            GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 1.7, children: [
              _Stat('Customers', n('customers'), Icons.people_outline, false),
              _Stat('Sellers', n('sellers'), Icons.storefront_outlined, false),
              _Stat('Approved sellers', n('approved_sellers'), Icons.check, true),
              _Stat('Pending requests', n('pending_sellers'), Icons.schedule, false),
              _Stat('Total orders', n('orders'), Icons.receipt_long_outlined, false),
              _Stat('Completed', n('completed_orders'), Icons.check_circle_outline, true),
            ]),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.terracotta, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                Expanded(child: _Mini('Commission accrued', rs(toNum(st['commission_accrued'])))),
                const SizedBox(width: 10),
                Expanded(child: _Mini('Outstanding', rs(toNum(st['commission_outstanding'])))),
              ]),
            ),
            if (vm.error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(vm.error!, style: const TextStyle(color: AppColors.error))),
          ]),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool green;
  const _Stat(this.label, this.value, this.icon, this.green);

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, fontSize: 12))),
          Container(width: 26, height: 26, decoration: BoxDecoration(color: green ? AppColors.greenTint : AppColors.terracottaTint, shape: BoxShape.circle), child: Icon(icon, size: 14, color: green ? AppColors.herbGreen : AppColors.terracotta)),
        ]),
        Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class _Mini extends StatelessWidget {
  final String label;
  final String value;
  const _Mini(this.label, this.value);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFE88257), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Color(0xFFFBE9E1), fontSize: 11, fontWeight: FontWeight.w600)),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
        ]),
      );
}

// ------------------------------------------------------------------ sellers

class AdminSellersScreen extends StatefulWidget {
  const AdminSellersScreen({super.key});

  @override
  State<AdminSellersScreen> createState() => _AdminSellersScreenState();
}

class _AdminSellersScreenState extends State<AdminSellersScreen> {
  int _tab = 0;
  static const _tabs = ['Submitted', 'Under review', 'Approved', 'Rejected', 'Suspended'];
  static const _statuses = [ApprovalStatus.submitted, ApprovalStatus.underReview, ApprovalStatus.approved, ApprovalStatus.rejected, ApprovalStatus.suspended];

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AdminViewModel>();
    int count(ApprovalStatus s) => vm.sellers.where((x) => x.profile.status == s).length;
    final labels = [for (var i = 0; i < _tabs.length; i++) count(_statuses[i]) > 0 ? '${_tabs[i]} (${count(_statuses[i])})' : _tabs[i]];
    final list = vm.sellers.where((s) => s.profile.status == _statuses[_tab]).toList();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Text('Seller requests', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800))),
            const SizedBox(height: 12),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: ChipRow(labels: labels, index: _tab, onChanged: (i) => setState(() => _tab = i))),
            const SizedBox(height: 12),
            Expanded(
              child: _list<AdminSeller>(vm, list, () => vm.loadSellers(), (s) => _SellerCard(s), emptyTitle: 'Nothing here', emptyText: 'Sellers with this status will show up here.', icon: Icons.storefront_outlined),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SellerCard extends StatelessWidget {
  final AdminSeller s;
  const _SellerCard(this.s);

  @override
  Widget build(BuildContext context) {
    final p = s.profile;
    return AppCard(
      onTap: () => context.push('/admin/seller/${p.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(p.businessName, size: 44),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.businessName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)), Text('${s.ownerName}  -  ${p.neighbourhood}', style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
          StatusBadge(p.status.label, p.status.tone),
        ]),
        if (p.categories.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(p.categories.join(', '), style: const TextStyle(color: AppColors.muted, fontSize: 12))),
        const Divider(height: 20),
        Row(children: [Expanded(child: Text('Applied ${timeAgo(s.createdAt)}', style: const TextStyle(color: AppColors.muted, fontSize: 11))), AppButton(label: 'Review', kind: AppButtonKind.secondary, small: true, onPressed: () => context.push('/admin/seller/${p.id}'))]),
      ]),
    );
  }
}

class AdminSellerScreen extends StatefulWidget {
  final String sellerId;
  const AdminSellerScreen({super.key, required this.sellerId});

  @override
  State<AdminSellerScreen> createState() => _AdminSellerScreenState();
}

class _AdminSellerScreenState extends State<AdminSellerScreen> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _decide(ApprovalStatus s) async {
    final err = await context.read<AdminViewModel>().reviewSeller(widget.sellerId, s, _note.text);
    if (!mounted) return;
    _toast(context, err, s == ApprovalStatus.approved ? 'Seller approved' : (s == ApprovalStatus.rejected ? 'Seller rejected' : 'Marked under review'));
    if (err == null && mounted && s != ApprovalStatus.underReview) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AdminViewModel>();
    final s = vm.sellerById(widget.sellerId);
    if (s == null) return Scaffold(appBar: const AppTopBar('Seller'), body: const EmptyState(icon: Icons.storefront_outlined, title: 'Seller not found'));
    final p = s.profile;
    final reviewing = p.status == ApprovalStatus.submitted || p.status == ApprovalStatus.underReview;
    return Scaffold(
      appBar: AppTopBar(reviewing ? 'Application review' : 'Seller details'),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            FoodPhoto(path: p.profilePath, width: 56, height: 56, radius: 28, emoji: '🍳'),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.businessName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                Text(s.ownerName, style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 6),
                Row(children: [StatusBadge(p.status.label, p.status.tone), if (p.ratingCount > 0) ...[const SizedBox(width: 6), StatusBadge('${p.rating.toStringAsFixed(1)} rating', Tone.warn)]]),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(children: [
            InfoLine('Phone', s.ownerPhone.isEmpty ? '-' : s.ownerPhone),
            InfoLine('Email', s.ownerEmail),
            InfoLine('Neighbourhood', p.neighbourhood.isEmpty ? '-' : p.neighbourhood),
            InfoLine('Address', p.address.isEmpty ? '-' : p.address),
            InfoLine('Food categories', p.categories.isEmpty ? '-' : p.categories.join(', ')),
            InfoLine('Delivery', p.deliveryEnabled ? 'Enabled' : 'Off'),
            InfoLine('Pickup', p.pickupEnabled ? 'Enabled' : 'Off'),
            InfoLine('Applied', dayAndTime(s.createdAt)),
          ]),
        ),
        if (p.description.isNotEmpty) ...[
          const SizedBox(height: 12),
          AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('About the kitchen', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800, fontSize: 12)), const SizedBox(height: 4), Text(p.description, style: const TextStyle(height: 1.4))])),
        ],
        if (p.profilePath != null || p.coverPath != null) ...[
          const SizedBox(height: 12),
          Row(children: [
            if (p.profilePath != null) Expanded(child: FoodPhoto(path: p.profilePath, height: 100, radius: 14)),
            if (p.profilePath != null && p.coverPath != null) const SizedBox(width: 10),
            if (p.coverPath != null) Expanded(child: FoodPhoto(path: p.coverPath, height: 100, radius: 14)),
          ]),
        ],
        if (!reviewing && (p.status == ApprovalStatus.approved || p.status == ApprovalStatus.suspended)) ...[
          const SizedBox(height: 12),
          AppCard(child: Row(children: [
            const Icon(Icons.verified, color: AppColors.herbGreen),
            const SizedBox(width: 10),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Verified kitchen', style: TextStyle(fontWeight: FontWeight.w800)), Text('Show the green tick after you have seen the kitchen', style: TextStyle(color: AppColors.muted, fontSize: 11))])),
            AppSwitch(value: p.verified, onChanged: (v) => _toastF(context, vm.setVerified(p.id, v), v ? 'Kitchen verified' : 'Verification removed')),
          ])),
        ],
        if (reviewing) ...[
          const SizedBox(height: 12),
          AppTextField(label: 'Review note (optional)', hint: 'Add a note for the seller', icon: Icons.edit_note, controller: _note, maxLength: 300),
        ],
      ]),
      bottomNavigationBar: BottomActionBar(
        child: reviewing
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                if (p.status == ApprovalStatus.submitted) ...[AppButton(label: 'Mark as under review', kind: AppButtonKind.secondary, onPressed: () => _decide(ApprovalStatus.underReview)), const SizedBox(height: 8)],
                Row(children: [
                  Expanded(child: AppButton(label: 'Reject', kind: AppButtonKind.danger, onPressed: () => _decide(ApprovalStatus.rejected))),
                  const SizedBox(width: 12),
                  Expanded(child: AppButton(label: 'Approve seller', kind: AppButtonKind.green, icon: Icons.check, onPressed: () => _decide(ApprovalStatus.approved))),
                ]),
              ])
            : p.status == ApprovalStatus.suspended
                ? AppButton(label: 'Reactivate seller', kind: AppButtonKind.green, onPressed: () async => _toastF(context, vm.setSuspension(p.id, false), 'Seller reactivated'))
                : p.status == ApprovalStatus.approved
                    ? AppButton(
                        label: 'Suspend seller',
                        kind: AppButtonKind.danger,
                        onPressed: () async {
                          final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: Text('Suspend ${p.businessName}?'), content: const Text('Their storefront will be hidden from customers.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Suspend', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w800)))]));
                          if (yes == true && context.mounted) _toastF(context, vm.setSuspension(p.id, true), 'Seller suspended');
                        },
                      )
                    : const Text('This application was rejected. The seller can update and apply again.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
      ),
    );
  }
}

// ------------------------------------------------------------------ customers

class AdminCustomersScreen extends StatefulWidget {
  const AdminCustomersScreen({super.key});

  @override
  State<AdminCustomersScreen> createState() => _AdminCustomersScreenState();
}

class _AdminCustomersScreenState extends State<AdminCustomersScreen> {
  String _q = '';
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AdminViewModel>().loadCustomers());
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AdminViewModel>();
    final q = _q.toLowerCase();
    var list = vm.customers.where((c) => q.isEmpty || c.name.toLowerCase().contains(q) || c.phone.contains(q) || c.email.toLowerCase().contains(q)).toList();
    if (_tab == 1) list = list.where((c) => c.suspended).toList();
    return Scaffold(
      appBar: const AppTopBar('Customers'),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: _search('Search name, phone or email', (v) => setState(() => _q = v))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: ChipRow(labels: ['All (${vm.customers.length})', 'Suspended (${vm.customers.where((c) => c.suspended).length})'], index: _tab, onChanged: (i) => setState(() => _tab = i))),
        const SizedBox(height: 10),
        Expanded(
          child: _list<CustomerRow>(vm, list, vm.loadCustomers, (c) {
            return AppCard(
              child: Row(children: [
                Avatar(c.name, size: 44),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(c.name.isEmpty ? '(no name)' : c.name, style: const TextStyle(fontWeight: FontWeight.w800)), Text('${c.phone}  -  ${c.email}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
                if (c.suspended) const StatusBadge('Suspended', Tone.error),
                PopupMenuButton<bool>(
                  icon: const Icon(Icons.more_vert, color: AppColors.muted),
                  onSelected: (suspend) async => _toastF(context, vm.setAccountStatus(c.id, suspend), suspend ? 'Account suspended' : 'Account reactivated'),
                  itemBuilder: (_) => [PopupMenuItem(value: !c.suspended, child: Text(c.suspended ? 'Reactivate account' : 'Suspend account'))],
                ),
              ]),
            );
          }, emptyTitle: 'No customers', icon: Icons.people_outline),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ orders

class AdminOrdersScreen extends StatefulWidget {
  const AdminOrdersScreen({super.key});

  @override
  State<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends State<AdminOrdersScreen> {
  String _q = '';
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AdminViewModel>().loadOrders());
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AdminViewModel>();
    final q = _q.toLowerCase();
    var list = vm.orders.where((o) => q.isEmpty || '${o.number}'.contains(q) || o.customerName.toLowerCase().contains(q) || o.sellerName.toLowerCase().contains(q)).toList();
    list = switch (_tab) {
      1 => list.where((o) => o.status == OrderStatus.pending).toList(),
      2 => list.where((o) => o.status.isActive && o.status != OrderStatus.pending).toList(),
      3 => list.where((o) => o.status == OrderStatus.completed).toList(),
      4 => list.where((o) => o.status == OrderStatus.cancelled || o.status == OrderStatus.rejected).toList(),
      _ => list,
    };
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Text('Orders', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800))),
            const SizedBox(height: 10),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: _search('Order number, customer or seller', (v) => setState(() => _q = v))),
            const SizedBox(height: 10),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: ChipRow(labels: const ['All', 'Pending', 'Active', 'Completed', 'Cancelled'], index: _tab, onChanged: (i) => setState(() => _tab = i))),
            const SizedBox(height: 10),
            Expanded(
              child: _list<Order>(vm, list, vm.loadOrders, (o) {
                return AppCard(
                  onTap: () => showModalBottomSheet<void>(context: context, isScrollControlled: true, backgroundColor: AppColors.cream, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))), builder: (_) => _AdminOrderSheet(order: o)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Expanded(child: Text('#${o.number}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))), orderBadge(o.status)]),
                    const SizedBox(height: 6),
                    InfoLine('Customer', o.customerName),
                    InfoLine('Seller', o.sellerName),
                    Row(children: [Expanded(child: Text(o.paymentStatus == 'paid' ? 'Paid (cash)' : 'Unpaid', style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600))), Text(rs(o.total), style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800, fontSize: 16))]),
                  ]),
                );
              }, emptyTitle: 'No orders', emptyText: 'Orders placed by customers appear here.', icon: Icons.receipt_long_outlined),
            ),
          ]),
        ),
      ),
    );
  }
}

class _AdminOrderSheet extends StatelessWidget {
  final Order order;
  const _AdminOrderSheet({required this.order});

  @override
  Widget build(BuildContext context) {
    final o = order;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (_, controller) => ListView(controller: controller, padding: const EdgeInsets.all(20), children: [
        Row(children: [Expanded(child: Text('Order #${o.number}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))), orderBadge(o.status)]),
        const SizedBox(height: 4),
        Text(dayAndTime(o.createdAt), style: const TextStyle(color: AppColors.muted)),
        const SizedBox(height: 12),
        AppCard(child: Column(children: [InfoLine('Customer', o.customerName), InfoLine('Phone', o.customerPhone), InfoLine('Seller', o.sellerName), InfoLine('Type', o.isDelivery ? 'Delivery' : 'Pickup'), if (o.addressText.isNotEmpty) InfoLine('Address', o.addressText)])),
        const SizedBox(height: 12),
        StatusTimeline(order: o),
        const SizedBox(height: 12),
        OrderTotals(order: o, showCommission: true),
      ]),
    );
  }
}

// ------------------------------------------------------------------ categories

class AdminCategoriesScreen extends StatelessWidget {
  const AdminCategoriesScreen({super.key});

  Future<void> _edit(BuildContext context, [FoodCategory? c]) async {
    final name = TextEditingController(text: c?.name ?? '');
    final emoji = TextEditingController(text: c?.emoji ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(c == null ? 'Add category' : 'Edit category'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          AppTextField(label: 'Name', hint: 'e.g. Biryani and Rice', controller: name),
          const SizedBox(height: 12),
          AppTextField(label: 'Emoji', hint: '🍛', controller: emoji, maxLength: 4),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))],
      ),
    );
    final (n, e) = (name.text, emoji.text);
    name.dispose();
    emoji.dispose();
    if (ok != true || !context.mounted) return;
    if (n.trim().length < 2) return _toast(context, 'Please enter a category name.', '');
    _toastF(context, context.read<AdminViewModel>().saveCategory(id: c?.id, name: n, emoji: e, active: c?.active ?? true), 'Saved');
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AdminViewModel>();
    return Scaffold(
      appBar: const AppTopBar('Food categories'),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        const AppCard(color: AppColors.sand, borderColor: AppColors.sand, padding: EdgeInsets.all(10), child: Row(children: [Icon(Icons.swap_vert, size: 16, color: AppColors.muted), SizedBox(width: 8), Expanded(child: Text('Use the arrows to change the order customers see.', style: TextStyle(color: AppColors.muted, fontSize: 12)))])),
        const SizedBox(height: 10),
        for (var i = 0; i < vm.categories.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(children: [
                Column(mainAxisSize: MainAxisSize.min, children: [
                  GestureDetector(onTap: () async => _toastF(context, vm.moveCategory(i, -1), 'Moved'), child: Icon(Icons.keyboard_arrow_up, color: i == 0 ? AppColors.border : AppColors.muted)),
                  GestureDetector(onTap: () async => _toastF(context, vm.moveCategory(i, 1), 'Moved'), child: Icon(Icons.keyboard_arrow_down, color: i == vm.categories.length - 1 ? AppColors.border : AppColors.muted)),
                ]),
                const SizedBox(width: 6),
                Container(width: 40, height: 40, alignment: Alignment.center, decoration: const BoxDecoration(color: AppColors.terracottaTint, shape: BoxShape.circle), child: Text(vm.categories[i].emoji, style: const TextStyle(fontSize: 20))),
                const SizedBox(width: 12),
                Expanded(child: Text(vm.categories[i].name, style: const TextStyle(fontWeight: FontWeight.w800))),
                AppSwitch(value: vm.categories[i].active, onChanged: (v) async => _toastF(context, vm.setCategoryActive(vm.categories[i], v), 'Updated')),
                IconButton(icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.muted), onPressed: () => _edit(context, vm.categories[i])),
              ]),
            ),
          ),
      ]),
      bottomNavigationBar: BottomActionBar(child: AppButton(label: 'Add category', icon: Icons.add, onPressed: () => _edit(context))),
    );
  }
}

// ------------------------------------------------------------------ commission

class AdminCommissionScreen extends StatefulWidget {
  const AdminCommissionScreen({super.key});

  @override
  State<AdminCommissionScreen> createState() => _AdminCommissionScreenState();
}

class _AdminCommissionScreenState extends State<AdminCommissionScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final vm = context.read<AdminViewModel>();
      vm.loadBalances();
      vm.loadSettings();
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AdminViewModel>();
    final rate = vm.settings?.commission ?? 10;
    num sum(num Function(CommissionBalance) f) => vm.balances.fold<num>(0, (s, b) => s + f(b));
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.terracotta,
          onRefresh: vm.loadBalances,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
            const Text('Commission', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.terracotta, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Platform commission', style: TextStyle(color: Color(0xFFFBE9E1), fontWeight: FontWeight.w600, fontSize: 12)), Text('$rate% of food subtotal', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)), const Text('Delivery fees are not included', style: TextStyle(color: Color(0xFFFBE9E1), fontSize: 11))])),
                IconButton(style: IconButton.styleFrom(backgroundColor: const Color(0xFFE88257)), icon: const Icon(Icons.edit_outlined, color: Colors.white), onPressed: () => context.push('/admin/settings')),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              for (final (l, v, red) in [('Accrued', sum((b) => b.accrued), false), ('Settled', sum((b) => b.settled), false), ('Owed', sum((b) => b.outstanding), true)]) ...[
                Expanded(child: AppCard(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(rs(v), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: red ? AppColors.error : AppColors.terracotta)), Text(l, style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w600))]))),
                if (l != 'Owed') const SizedBox(width: 8),
              ],
            ]),
            const SizedBox(height: 16),
            const Text('Seller balances', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (vm.balances.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(vm.loading ? 'Loading...' : (vm.error ?? 'No approved sellers yet.'), style: const TextStyle(color: AppColors.muted)))),
            for (final b in vm.balances)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(b.name, style: const TextStyle(fontWeight: FontWeight.w800)), Text('Accrued ${rs(b.accrued)}  -  Settled ${rs(b.settled)}', style: const TextStyle(color: AppColors.muted, fontSize: 11))])),
                    Text(rs(b.outstanding), style: TextStyle(fontWeight: FontWeight.w800, color: b.outstanding > 0 ? AppColors.terracotta : AppColors.herbGreen)),
                    const SizedBox(width: 8),
                    AppButton(label: 'Settle', kind: AppButtonKind.secondary, small: true, onPressed: b.outstanding > 0 ? () => context.push('/admin/settle/${b.sellerId}') : null),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class RecordSettlementScreen extends StatefulWidget {
  final String sellerId;
  const RecordSettlementScreen({super.key, required this.sellerId});

  @override
  State<RecordSettlementScreen> createState() => _RecordSettlementScreenState();
}

class _RecordSettlementScreenState extends State<RecordSettlementScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  CommissionBalance? get _balance {
    for (final b in context.read<AdminViewModel>().balances) {
      if (b.sellerId == widget.sellerId) return b;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final b = _balance;
      if (b != null) _amount.text = '${b.outstanding}';
    });
  }

  Future<void> _save() async {
    final amount = num.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) return _toast(context, 'Enter a valid amount.', '');
    setState(() => _busy = true);
    final err = await context.read<AdminViewModel>().recordSettlement(widget.sellerId, amount, _date, _note.text);
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(context, err, 'Settlement recorded');
    if (err == null) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final b = _balance;
    return Scaffold(
      appBar: const AppTopBar('Record settlement'),
      body: ListView(padding: const EdgeInsets.fromLTRB(24, 4, 24, 24), children: [
        AppCard(child: Row(children: [Avatar(b?.name ?? '?', size: 44), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(b?.name ?? 'Seller', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)), Text('Outstanding: ${rs(b?.outstanding ?? 0)}', style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w700, fontSize: 12))]))])),
        const SizedBox(height: 14),
        AppTextField(label: 'Amount received (Rs.)', icon: Icons.payments_outlined, controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 14),
        AppTextField(
          label: 'Settlement date',
          icon: Icons.event_outlined,
          readOnly: true,
          controller: TextEditingController(text: shortDate(_date)),
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2026), lastDate: DateTime.now());
            if (d != null) setState(() => _date = d);
          },
        ),
        const SizedBox(height: 14),
        AppTextField(label: 'Payment reference or note', hint: 'e.g. Easypaisa ref 12345', icon: Icons.edit_note, controller: _note, maxLength: 80),
        const SizedBox(height: 14),
        const AppCard(color: AppColors.greenTint, borderColor: AppColors.greenTint, child: Row(children: [Icon(Icons.verified_user_outlined, size: 16, color: AppColors.herbGreen), SizedBox(width: 8), Expanded(child: Text('Recorded under your admin account. The same reference cannot be recorded twice.', style: TextStyle(color: AppColors.herbGreen, fontWeight: FontWeight.w700, fontSize: 12)))])),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: AppButton(label: 'Record settlement', onPressed: _save, loading: _busy)),
      ]),
    );
  }
}

// ------------------------------------------------------------------ reports, more, settings

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AdminViewModel>().loadReports());
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AdminViewModel>();
    bool inTab(ReportRow r) => switch (_tab) { 1 => r.type == 'listing', 2 => r.type == 'review', _ => r.type != 'listing' && r.type != 'review' };
    final list = vm.reports.where(inTab).toList();
    int n(bool Function(ReportRow) f) => vm.reports.where((r) => r.status == 'open' && f(r)).length;
    return Scaffold(
      appBar: const AppTopBar('Reports'),
      body: Column(children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: ChipRow(labels: ['Complaints (${n((r) => r.type != 'listing' && r.type != 'review')})', 'Listings (${n((r) => r.type == 'listing')})', 'Reviews (${n((r) => r.type == 'review')})'], index: _tab, onChanged: (i) => setState(() => _tab = i))),
        const SizedBox(height: 10),
        Expanded(
          child: _list<ReportRow>(vm, list, vm.loadReports, (r) {
            final open = r.status == 'open' || r.status == 'in_review';
            return AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(width: 32, height: 32, decoration: const BoxDecoration(color: AppColors.errorTint, shape: BoxShape.circle), child: const Icon(Icons.flag_outlined, size: 16, color: AppColors.error)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r.reason, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                  StatusBadge(r.status.replaceAll('_', ' '), r.status == 'open' ? Tone.warn : (r.status == 'resolved' ? Tone.green : Tone.gray)),
                ]),
                const SizedBox(height: 6),
                Text('About: ${r.type}  -  ${timeAgo(r.at)}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                if (r.details.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(r.details, style: const TextStyle(height: 1.4, fontSize: 13))),
                if (open) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: AppButton(label: 'Dismiss', kind: AppButtonKind.secondary, small: true, onPressed: () async => _toastF(context, vm.resolveReport(r.id, 'dismissed'), 'Dismissed'))),
                    const SizedBox(width: 8),
                    Expanded(child: AppButton(label: 'Mark resolved', small: true, onPressed: () async => _toastF(context, vm.resolveReport(r.id, 'resolved'), 'Resolved'))),
                  ]),
                ],
              ]),
            );
          }, emptyTitle: 'No reports', emptyText: 'Complaints from customers and sellers will appear here.', icon: Icons.flag_outlined),
        ),
      ]),
    );
  }
}

class AdminMoreScreen extends StatelessWidget {
  const AdminMoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    Widget row(IconData icon, String label, String route) => InkWell(
          onTap: () => context.push(route),
          child: Padding(
            padding: const EdgeInsets.all(14),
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
          const Row(children: [Expanded(child: Text('More', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800))), LanguageButton()]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.terracottaTint, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Container(width: 56, height: 56, decoration: const BoxDecoration(color: AppColors.terracotta, shape: BoxShape.circle), child: const Icon(Icons.shield_outlined, color: Colors.white, size: 28)),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('HomeCrave Admin', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)), Text(auth.email, style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
            ]),
          ),
          const SizedBox(height: 16),
          AppCard(padding: EdgeInsets.zero, child: Column(children: [
            row(Icons.people_outline, 'Customers', '/admin/customers'),
            const Divider(),
            row(Icons.list_alt_outlined, 'Food categories', '/admin/categories'),
            const Divider(),
            row(Icons.flag_outlined, 'Reports and complaints', '/admin/reports'),
            const Divider(),
            row(Icons.star_outline, 'Customer reviews', '/admin/reviews'),
            row(Icons.local_offer_outlined, 'Promo codes', '/admin/promos'),
            const Divider(),
            row(Icons.notifications_none, 'Notifications', '/notifications'),
            const Divider(),
            row(Icons.tune, 'Settings', '/admin/settings'),
          ])),
          const SizedBox(height: 16),
          AppButton(label: 'Log out', kind: AppButtonKind.danger, icon: Icons.logout, onPressed: () async {
            final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Sign out?'), content: const Text('You will need to sign in again.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay signed in')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w800)))]));
            if (yes == true) await auth.signOut();
          }),
        ]),
      ),
    );
  }
}

class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  final _commission = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _city = TextEditingController();
  final _promoTitle = TextEditingController();
  final _promoText = TextEditingController();
  final _promoEmoji = TextEditingController();
  bool _promoActive = true;
  bool _signup = true;
  bool _ordering = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<AdminViewModel>().settings;
    if (s != null) {
      _commission.text = '${s.commission}';
      _phone.text = s.supportPhone;
      _email.text = s.supportEmail;
      _city.text = s.city;
      _promoTitle.text = s.promoTitle;
      _promoText.text = s.promoText;
      _promoEmoji.text = s.promoEmoji;
      _promoActive = s.promoActive;
      _signup = s.sellerSignupOpen;
      _ordering = s.orderingOpen;
    }
  }

  @override
  void dispose() {
    _commission.dispose();
    _phone.dispose();
    _email.dispose();
    _city.dispose();
    _promoTitle.dispose();
    _promoText.dispose();
    _promoEmoji.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final c = num.tryParse(_commission.text.trim());
    if (c == null || c < 0 || c > 100) return _toast(context, 'Commission must be between 0 and 100.', '');
    setState(() => _busy = true);
    final err = await context.read<AdminViewModel>().saveSettings(commission: c, phone: _phone.text, email: _email.text, city: _city.text, signupOpen: _signup, orderingOpen: _ordering, promoActive: _promoActive, promoTitle: _promoTitle.text, promoText: _promoText.text, promoEmoji: _promoEmoji.text);
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(context, err, 'Settings saved');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppTopBar('Settings'),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        AppTextField(label: 'Commission percentage', icon: Icons.percent, controller: _commission, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 14),
        AppTextField(label: 'Support phone', icon: Icons.phone_outlined, controller: _phone, keyboardType: TextInputType.phone),
        const SizedBox(height: 14),
        AppTextField(label: 'Support email', icon: Icons.mail_outline, controller: _email, keyboardType: TextInputType.emailAddress),
        const SizedBox(height: 14),
        AppTextField(label: 'Launch city', icon: Icons.place_outlined, controller: _city),
        const SizedBox(height: 14),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Home banner', style: TextStyle(fontWeight: FontWeight.w800)), Text('Shown at the top of the customer home screen', style: TextStyle(color: AppColors.muted, fontSize: 11))])), AppSwitch(value: _promoActive, onChanged: (v) => setState(() => _promoActive = v))]),
            const SizedBox(height: 12),
            AppTextField(label: 'Banner title', controller: _promoTitle, maxLength: 60),
            const SizedBox(height: 10),
            AppTextField(label: 'Banner text', controller: _promoText, maxLength: 120),
            const SizedBox(height: 10),
            AppTextField(label: 'Emoji', controller: _promoEmoji, maxLength: 4),
          ]),
        ),
        const SizedBox(height: 14),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            Padding(padding: const EdgeInsets.all(14), child: Row(children: [const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('New seller registrations', style: TextStyle(fontWeight: FontWeight.w800)), Text('Allow chefs to apply', style: TextStyle(color: AppColors.muted, fontSize: 11))])), AppSwitch(value: _signup, onChanged: (v) => setState(() => _signup = v))])),
            const Divider(),
            Padding(padding: const EdgeInsets.all(14), child: Row(children: [const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Customer ordering', style: TextStyle(fontWeight: FontWeight.w800)), Text('Turn off to pause all new orders', style: TextStyle(color: AppColors.muted, fontSize: 11))])), AppSwitch(value: _ordering, onChanged: (v) => setState(() => _ordering = v))])),
          ]),
        ),
        const SizedBox(height: 14),
        const AppCard(color: AppColors.sand, borderColor: AppColors.sand, child: Row(children: [Icon(Icons.info_outline, size: 16, color: AppColors.muted), SizedBox(width: 8), Expanded(child: Text('A new commission rate applies only to future orders. Past orders keep their own rate.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4)))])),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: AppButton(label: 'Save settings', onPressed: _save, loading: _busy)),
      ]),
    );
  }
}

// ------------------------------------------------------------------ reviews moderation

class AdminReviewsScreen extends StatefulWidget {
  const AdminReviewsScreen({super.key});

  @override
  State<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends State<AdminReviewsScreen> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AdminViewModel>().loadReviews());
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AdminViewModel>();
    final list = _tab == 0 ? vm.reviews : vm.reviews.where((r) => r.status != 'visible').toList();
    return Scaffold(
      appBar: const AppTopBar('Customer reviews'),
      body: Column(children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: ChipRow(labels: ['All (${vm.reviews.length})', 'Hidden (${vm.reviews.where((r) => r.status != 'visible').length})'], index: _tab, onChanged: (i) => setState(() => _tab = i))),
        const SizedBox(height: 10),
        Expanded(
          child: _list<Review>(vm, list, vm.loadReviews, (r) {
            final hidden = r.status != 'visible';
            return AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(r.sellerName.isEmpty ? 'Seller' : r.sellerName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                  StatusBadge(hidden ? 'Hidden' : 'Visible', hidden ? Tone.gray : Tone.green),
                ]),
                const SizedBox(height: 4),
                Row(children: [for (var s = 1; s <= 5; s++) Icon(s <= r.rating ? Icons.star : Icons.star_border, size: 16, color: AppColors.warning), const SizedBox(width: 8), Text('${r.customerName.isEmpty ? 'Customer' : r.customerName}  -  ${shortDate(r.at)}', style: const TextStyle(color: AppColors.muted, fontSize: 12))]),
                if (r.text.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(r.text, style: const TextStyle(height: 1.4))),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppButton(
                    label: hidden ? 'Show review' : 'Hide review',
                    kind: hidden ? AppButtonKind.green : AppButtonKind.danger,
                    small: true,
                    onPressed: () => _toastF(context, vm.moderateReview(r.id, hidden ? 'visible' : 'hidden'), hidden ? 'Review is visible again' : 'Review hidden. The seller rating was updated.'),
                  ),
                ),
              ]),
            );
          }, emptyTitle: 'No reviews yet', emptyText: 'Customer reviews appear here so you can hide inappropriate ones.', icon: Icons.star_outline),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ promo codes

class AdminPromosScreen extends StatefulWidget {
  const AdminPromosScreen({super.key});

  @override
  State<AdminPromosScreen> createState() => _AdminPromosScreenState();
}

class _AdminPromosScreenState extends State<AdminPromosScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AdminViewModel>().loadPromos());
  }

  Future<void> _add() async {
    final code = TextEditingController();
    final value = TextEditingController();
    final min = TextEditingController();
    final uses = TextEditingController();
    var percent = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('New promo code'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AppTextField(label: 'Code', hint: 'e.g. WELCOME50', controller: code, maxLength: 20),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: AppChip('Percent off', selected: percent, onTap: () => set(() => percent = true))),
                const SizedBox(width: 8),
                Expanded(child: AppChip('Rs. off', selected: !percent, onTap: () => set(() => percent = false))),
              ]),
              const SizedBox(height: 8),
              AppTextField(label: percent ? 'Percent (1-100)' : 'Amount (Rs.)', hint: percent ? '10' : '100', controller: value, keyboardType: TextInputType.number),
              const SizedBox(height: 8),
              AppTextField(label: 'Minimum order (Rs.)', hint: '0', controller: min, keyboardType: TextInputType.number),
              const SizedBox(height: 8),
              AppTextField(label: 'Max total uses (optional)', hint: 'empty = unlimited', controller: uses, keyboardType: TextInputType.number),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create'))],
        ),
      ),
    );
    final (c, val, mn, us, pct) = (code.text.trim(), num.tryParse(value.text.trim()), num.tryParse(min.text.trim()) ?? 0, int.tryParse(uses.text.trim()), percent);
    code.dispose();
    value.dispose();
    min.dispose();
    uses.dispose();
    if (ok != true || !mounted) return;
    if (c.length < 3) return _toast(context, 'The code needs at least 3 letters or numbers.', '');
    if (val == null || val <= 0 || (pct && val > 100)) return _toast(context, 'Enter a valid discount.', '');
    _toastF(context, context.read<AdminViewModel>().addPromo(code: c, percent: pct ? val.toInt() : null, amount: pct ? null : val, minOrder: mn, maxUses: us), 'Promo code created');
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AdminViewModel>();
    return Scaffold(
      appBar: const AppTopBar('Promo codes'),
      body: RefreshIndicator(
        color: AppColors.terracotta,
        onRefresh: vm.loadPromos,
        child: vm.promos.isEmpty
            ? ListView(children: [SizedBox(height: 360, child: EmptyState(icon: Icons.local_offer_outlined, title: vm.error == null ? 'No promo codes yet' : 'Could not load', message: vm.error ?? 'Create a code like WELCOME50 to give customers a discount.'))])
            : ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
                const AppCard(color: AppColors.sand, borderColor: AppColors.sand, padding: EdgeInsets.all(10), child: Text('A code works once per customer. The discount comes off the food price and the chef pays commission on the lower amount.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4))),
                const SizedBox(height: 10),
                for (final p in vm.promos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.code, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            Text('${p.offText}${p.minOrder > 0 ? '  -  min Rs. ${p.minOrder.toStringAsFixed(0)}' : ''}${p.maxUses != null ? '  -  max ${p.maxUses} uses' : ''}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                          ]),
                        ),
                        AppSwitch(value: p.active, onChanged: (v) => _toastF(context, vm.setPromoActive(p, v), 'Updated')),
                        IconButton(icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error), onPressed: () => _toastF(context, vm.deletePromo(p), 'Deleted')),
                      ]),
                    ),
                  ),
              ]),
      ),
      bottomNavigationBar: BottomActionBar(child: AppButton(label: 'New promo code', icon: Icons.add, onPressed: _add)),
    );
  }
}
