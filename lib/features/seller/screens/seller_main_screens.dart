import 'package:home_crave/core/i18n/language_button.dart';
import 'package:home_crave/core/i18n/language.dart';
import 'package:go_router/go_router.dart';
import '../../../core/utils/receipt_pdf.dart';
import 'seller_riders.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/geo.dart';
import '../../../core/utils/phone_launcher.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/widgets/small_widgets.dart';
import '../../auth/viewmodels/auth_view_model.dart';
import '../../chat/screens/chat_screens.dart';
import '../../chat/viewmodels/chat_view_models.dart';
import '../../common/models/models.dart';
import '../../common/order_widgets.dart';
import '../../common/report_dialog.dart';
import '../../notifications/notifications_view_model.dart';
import '../viewmodels/seller_view_models.dart';

Future<void> _toastResult(BuildContext context, String? error, String ok) async {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? ok)));
}

// ------------------------------------------------------------------ dashboard

class SellerDashboardScreen extends StatelessWidget {
  const SellerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final vm = context.watch<SellerOrdersViewModel>();
    final unread = context.watch<NotificationsViewModel>().unreadCount;
    final s = auth.seller;
    final isOpen = s?.isOpen ?? true;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.terracotta,
          onRefresh: () async {
            await vm.load(silent: true);
            await auth.refreshSeller();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Assalam o Alaikum,', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, fontSize: 12)),
                    Text(s?.businessName ?? 'Your kitchen', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  ]),
                ),
                RoundIconButton(icon: Icons.notifications_none, badge: unread, onTap: () => context.push('/notifications')),
              ]),
              const SizedBox(height: 14),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                color: isOpen ? AppColors.greenTint : AppColors.sand,
                borderColor: isOpen ? AppColors.greenTint : AppColors.sand,
                child: Row(children: [
                  Icon(isOpen ? Icons.storefront : Icons.storefront_outlined, color: isOpen ? AppColors.herbGreen : AppColors.muted),
                  const SizedBox(width: 10),
                  Expanded(child: Text(isOpen ? 'Your kitchen is open for orders' : 'Your kitchen is closed', style: const TextStyle(fontWeight: FontWeight.w800))),
                  AppSwitch(
                    value: isOpen,
                    onChanged: (v) async {
                      final err = await context.read<SellerStoreViewModel>().saveBusiness({'open_status': v});
                      if (!context.mounted) return;
                      await auth.refreshSeller();
                      if (err != null && context.mounted) _toastResult(context, err, '');
                    },
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.7,
                children: [
                  _Stat('Pending orders', '${vm.newOrders.length}', Icons.schedule, false),
                  _Stat('Accepted / active', '${vm.activeOrders.length}', Icons.check, true),
                  _Stat('Completed', '${vm.completedCount}', Icons.inventory_2_outlined, true),
                  _Stat('Total orders', '${vm.orders.length}', Icons.receipt_long_outlined, false),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.terracotta, borderRadius: BorderRadius.circular(20)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Total food sales', style: TextStyle(color: Color(0xFFFBE9E1), fontWeight: FontWeight.w600, fontSize: 12)),
                  Text(rs(vm.totalSales), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _Mini('Commission accrued', rs(vm.accrued))),
                    const SizedBox(width: 10),
                    Expanded(child: _Mini('Outstanding', rs(vm.outstanding))),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _Quick(Icons.add, 'Add food', () => context.push('/seller/food/new'))),
                const SizedBox(width: 10),
                Expanded(child: _Quick(Icons.inventory_2_outlined, 'Menu', () => context.go('/seller/menu'))),
                const SizedBox(width: 10),
                Expanded(child: _Quick(Icons.local_shipping_outlined, 'Delivery', () => context.push('/seller/delivery'))),
              ]),
              if (vm.newOrders.isNotEmpty) ...[
                const SizedBox(height: 18),
                SectionHeader('New orders', action: 'See all', onAction: () => context.go('/seller/orders')),
                const SizedBox(height: 10),
                for (final o in vm.newOrders.take(3)) Padding(padding: const EdgeInsets.only(bottom: 10), child: SellerOrderCard(order: o)),
              ],
              if (vm.error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(vm.error!, style: const TextStyle(color: AppColors.error))),
            ],
          ),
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
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: const Color(0xFFE88257), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Color(0xFFFBE9E1), fontSize: 11, fontWeight: FontWeight.w600)),
        Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
      ]),
    );
  }
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Quick(this.icon, this.label, this.onTap);

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(children: [
        Container(width: 36, height: 36, decoration: const BoxDecoration(color: AppColors.terracottaTint, shape: BoxShape.circle), child: Icon(icon, size: 18, color: AppColors.terracotta)),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
      ]),
    );
  }
}

// ------------------------------------------------------------------ orders

class SellerOrdersScreen extends StatefulWidget {
  const SellerOrdersScreen({super.key});

  @override
  State<SellerOrdersScreen> createState() => _SellerOrdersScreenState();
}

class _SellerOrdersScreenState extends State<SellerOrdersScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SellerOrdersViewModel>();
    final list = [vm.newOrders, vm.activeOrders, vm.pastOrders][_tab];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Orders', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              SegmentTabs(labels: ['New (${vm.newOrders.length})', 'Active (${vm.activeOrders.length})', 'Past'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
              const SizedBox(height: 12),
              Expanded(
                child: RefreshIndicator(
                  color: AppColors.terracotta,
                  onRefresh: () => vm.load(silent: true),
                  child: vm.isLoading && vm.orders.isEmpty
                      ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
                      : list.isEmpty
                          ? ListView(children: [SizedBox(height: 340, child: EmptyState(icon: Icons.receipt_long_outlined, title: vm.error == null ? 'No orders here' : 'Could not load', message: vm.error ?? 'New orders from customers will appear here.'))])
                          : ListView.separated(
                              padding: const EdgeInsets.only(bottom: 24),
                              itemCount: list.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, i) => SellerOrderCard(order: list[i]),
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

Future<void> confirmReject(BuildContext context, Order o) async {
  final reason = TextEditingController();
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Reject order #${o.number}?'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('The customer will be told. You can add a short reason.'),
        const SizedBox(height: 12),
        TextField(controller: reason, maxLength: 120, decoration: InputDecoration(hintText: tr('Reason (optional)'))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Back')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reject', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w800))),
      ],
    ),
  );
  final why = reason.text;
  reason.dispose();
  if (yes != true || !context.mounted) return;
  final err = await context.read<SellerOrdersViewModel>().setStatus(o, OrderStatus.rejected, reason: why);
  if (context.mounted) _toastResult(context, err, 'Order rejected');
}

class SellerOrderCard extends StatelessWidget {
  final Order order;
  const SellerOrderCard({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final o = order;
    return AppCard(
      onTap: () => context.push('/seller/order/${o.id}'),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('#${o.number}  -  ${o.customerName}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              Text(timeAgo(o.createdAt), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
          StatusBadge(o.isDelivery ? 'Delivery' : 'Pickup', Tone.terra),
        ]),
        ScheduleBanner(order: o),
        const SizedBox(height: 8),
        Text(o.itemsSummary, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.4)),
        const Divider(height: 22),
        Row(children: [
          Expanded(child: Text(rs(o.total), style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800, fontSize: 16))),
          if (o.status == OrderStatus.pending) ...[
            AppButton(label: 'Reject', kind: AppButtonKind.danger, small: true, onPressed: () => confirmReject(context, o)),
            const SizedBox(width: 8),
            AppButton(
              label: 'Accept',
              kind: AppButtonKind.green,
              small: true,
              onPressed: () async {
                final err = await context.read<SellerOrdersViewModel>().setStatus(o, OrderStatus.accepted);
                if (context.mounted) _toastResult(context, err, 'Order accepted');
              },
            ),
          ] else
            orderBadge(o.status),
        ]),
      ]),
    );
  }
}

class SellerOrderDetailsScreen extends StatelessWidget {
  final String orderId;
  const SellerOrderDetailsScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SellerOrdersViewModel>();
    final o = vm.byId(orderId);
    if (o == null) {
      return Scaffold(appBar: const AppTopBar('Order'), body: vm.isLoading ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta)) : const EmptyState(icon: Icons.receipt_long_outlined, title: 'Order not found'));
    }
    final (label, next, icon) = switch (o.status) {
      OrderStatus.accepted => ('Start preparing', OrderStatus.preparing, Icons.soup_kitchen_outlined),
      OrderStatus.preparing => o.isDelivery ? ('Mark out for delivery', OrderStatus.outForDelivery, Icons.local_shipping_outlined) : ('Mark ready for pickup', OrderStatus.readyForPickup, Icons.shopping_bag_outlined),
      OrderStatus.outForDelivery || OrderStatus.readyForPickup => ('Mark completed (cash received)', OrderStatus.completed, Icons.check_circle_outline),
      _ => ('', null, Icons.check),
    };
    final (bannerBg, bannerFg) = switch (o.status.tone) {
      Tone.warn => (AppColors.warningTint, AppColors.warning),
      Tone.green => (AppColors.greenTint, AppColors.herbGreen),
      Tone.error => (AppColors.errorTint, AppColors.error),
      Tone.gray => (AppColors.sand, AppColors.muted),
      _ => (AppColors.terracottaTint, AppColors.terracottaDark),
    };
    return Scaffold(
      appBar: AppTopBar('Order #${o.number}', actions: [RoundIconButton(icon: Icons.phone_outlined, onTap: () => callNumber(context, o.customerPhone))]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          AppCard(
            color: bannerBg,
            borderColor: bannerBg,
            child: Row(children: [
              Icon(Icons.info_outline, color: bannerFg),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.status == OrderStatus.pending ? 'New order - waiting for you' : o.status.label, style: TextStyle(fontWeight: FontWeight.w800, color: bannerFg == AppColors.muted ? AppColors.brown : AppColors.brown)),
                  Text('Placed ${dayAndTime(o.createdAt)}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ]),
              ),
            ]),
          ),
          if (o.scheduledFor != null) ScheduleBanner(order: o),
          const SizedBox(height: 12),
          StatusTimeline(order: o),
          const SizedBox(height: 12),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Customer', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800, fontSize: 12)),
              const SizedBox(height: 6),
              InfoLine('Name', o.customerName),
              InfoLine('Phone', o.customerPhone.isEmpty ? '-' : o.customerPhone),
              InfoLine('Order type', o.isDelivery ? 'Home delivery' : 'Customer pickup'),
              if (o.isDelivery && o.addressText.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.place_outlined, size: 16, color: AppColors.terracotta), const SizedBox(width: 6), Expanded(child: Text('${o.addressText}${(o.address?['neighbourhood'] ?? '') == '' ? '' : '  (${o.address?['neighbourhood']})'}', style: const TextStyle(height: 1.4)))])),
              if (o.isDelivery && o.address?['lat'] is num && o.address?['lng'] is num)
                Padding(padding: const EdgeInsets.only(top: 8), child: AppButton(label: 'Directions to customer', small: true, kind: AppButtonKind.secondary, icon: Icons.directions_outlined, onPressed: () => openDirections(context, (o.address!['lat'] as num).toDouble(), (o.address!['lng'] as num).toDouble(), o.customerName))),
              if (o.notes.isNotEmpty)
                Container(margin: const EdgeInsets.only(top: 10), padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.sand, borderRadius: BorderRadius.circular(10)), child: Row(children: [const Icon(Icons.edit_note, size: 18, color: AppColors.muted), const SizedBox(width: 8), Expanded(child: Text('Note: ${o.notes}', style: const TextStyle(fontSize: 13)))])),
            ]),
          ),
          const SizedBox(height: 12),
          SellerRiderCard(order: o),
          const SizedBox(height: 12),
          OrderTotals(order: o, showCommission: true),
          const SizedBox(height: 12),
          AppButton(label: 'Print or save order slip (PDF)', kind: AppButtonKind.secondary, icon: Icons.print_outlined, onPressed: () => printOrderSlip(o, kitchenName: context.read<AuthViewModel>().seller?.businessName ?? '')),
          if (o.conversationId != null) ...[
            const SizedBox(height: 12),
            AppButton(label: 'Chat with customer', kind: AppButtonKind.secondary, icon: Icons.chat_bubble_outline, onPressed: () => context.push('/chat/${o.conversationId}?title=${Uri.encodeComponent(o.customerName)}&sub=${Uri.encodeComponent('Order #${o.number}')}')),
          ],
          Center(child: TextButton(onPressed: () => showReportDialog(context, targetType: 'customer', targetId: o.customerId, reasons: const ['Fake order', 'Rude behaviour', 'Did not pay', 'Other']), child: const Text('Report this customer', style: TextStyle(color: AppColors.muted)))),
        ],
      ),
      bottomNavigationBar: o.status == OrderStatus.pending
          ? BottomActionBar(
              child: Row(children: [
                Expanded(child: AppButton(label: 'Reject', kind: AppButtonKind.danger, onPressed: () => confirmReject(context, o))),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton(
                    label: 'Accept order',
                    kind: AppButtonKind.green,
                    icon: Icons.check,
                    onPressed: () async {
                      final err = await vm.setStatus(o, OrderStatus.accepted);
                      if (context.mounted) _toastResult(context, err, 'Order accepted');
                    },
                  ),
                ),
              ]),
            )
          : next == null
              ? null
              : BottomActionBar(
                  child: AppButton(
                    label: label,
                    icon: icon,
                    onPressed: () async {
                      final err = await vm.setStatus(o, next);
                      if (context.mounted) _toastResult(context, err, 'Updated: ${next.label}');
                    },
                  ),
                ),
    );
  }
}

// ------------------------------------------------------------------ messages tab + profile

class SellerMessagesTab extends StatelessWidget {
  const SellerMessagesTab({super.key});

  @override
  Widget build(BuildContext context) => const ConversationsScreen();
}

class SellerProfileScreen extends StatelessWidget {
  const SellerProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final s = auth.seller;
    Widget row(IconData icon, String label, String route) => InkWell(
          onTap: () => context.push(route),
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
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            const Row(children: [Expanded(child: Text('Profile', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800))), LanguageButton()]),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.terracottaTint, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                Avatar(s?.businessName ?? auth.name, size: 64, filled: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s?.businessName ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    Text('${auth.name}  -  ${auth.phone}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    const SizedBox(height: 6),
                    Row(children: [StatusBadge(s?.status.label ?? '', s?.status.tone ?? Tone.gray), const SizedBox(width: 6), if ((s?.ratingCount ?? 0) > 0) StatusBadge('${s!.rating.toStringAsFixed(1)} rating', Tone.warn)]),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                row(Icons.storefront_outlined, 'Business profile', '/seller/business'),
                const Divider(),
                row(Icons.local_shipping_outlined, 'Delivery and pickup', '/seller/delivery'),
                const Divider(),
                row(Icons.delivery_dining, 'My riders', '/seller/riders'),
                const Divider(),
                row(Icons.show_chart, 'Earnings charts', '/seller/earnings'),
                const Divider(),
                row(Icons.percent, 'Sales and commission', '/seller/commission'),
                const Divider(),
                row(Icons.star_outline, 'Customer reviews', '/seller/reviews'),
                const Divider(),
                row(Icons.notifications_none, 'Notifications', '/notifications'),
              ]),
            ),
            const SizedBox(height: 16),
            AppButton(label: 'Log out', kind: AppButtonKind.danger, icon: Icons.logout, onPressed: () => _confirmLogout(context)),
          ],
        ),
      ),
    );
  }
}

Future<void> _confirmLogout(BuildContext context) async {
  final auth = context.read<AuthViewModel>();
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Sign out?'),
      content: const Text('You will need to sign in again to use your account.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay signed in')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w800))),
      ],
    ),
  );
  if (yes == true) await auth.signOut();
}

/// Shared "Sign out?" confirmation for every role.
Future<void> confirmLogout(BuildContext context) => _confirmLogout(context);

// Used by seller shell badge.
int sellerUnreadMessages(BuildContext context) => context.watch<ConversationsViewModel>().unreadTotal;
