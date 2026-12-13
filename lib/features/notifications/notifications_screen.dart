import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/brand_widgets.dart';
import '../../core/widgets/small_widgets.dart';
import '../auth/viewmodels/auth_view_model.dart';
import 'notifications_view_model.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    // Opening the screen counts as reading; keep the bold look for this visit.
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<NotificationsViewModel>().load(silent: true));
  }

  void _open(BuildContext context, String type, String? related) {
    final auth = context.read<AuthViewModel>();
    if (related == null) return;
    if (auth.isRider) {
      if (type == 'rider_assigned' || type.startsWith('order')) context.push('/rider/order/$related');
      return;
    }
    if (type == 'message') {
      context.push('/chat/$related?title=Chat');
      return;
    }
    if (type.startsWith('order') || type == 'review_new') {
      context.push(auth.isSeller ? '/seller/order/$related' : '/order/$related');
    } else if (type.startsWith('seller_application') && auth.isAdmin) {
      context.push('/admin/seller/$related');
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<NotificationsViewModel>();
    return Scaffold(
      appBar: AppTopBar('Notifications', actions: [
        if (vm.unreadCount > 0)
          TextButton(onPressed: vm.markAllRead, child: const Text('Mark all read', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.terracotta))),
      ]),
      body: RefreshIndicator(
        color: AppColors.terracotta,
        onRefresh: () => vm.load(silent: true),
        child: vm.isLoading && vm.items.isEmpty
            ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
            : vm.items.isEmpty
                ? ListView(children: [SizedBox(height: 420, child: EmptyState(icon: Icons.notifications_none, title: vm.error == null ? 'No notifications yet' : 'Could not load', message: vm.error ?? 'Order updates and messages will show up here.'))])
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    itemCount: vm.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final n = vm.items[i];
                      final danger = n.type.contains('rejected') || n.type.contains('cancel');
                      return AppCard(
                        onTap: () => _open(context, n.type, n.relatedId),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(color: danger ? AppColors.errorTint : AppColors.terracottaTint, shape: BoxShape.circle),
                              child: Icon(n.icon, size: 20, color: danger ? AppColors.error : AppColors.terracotta),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(n.title, style: TextStyle(fontWeight: n.unread ? FontWeight.w800 : FontWeight.w700)),
                                  if (n.body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(n.body, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4))),
                                  Padding(padding: const EdgeInsets.only(top: 4), child: Text(timeAgo(n.at), style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w600))),
                                ],
                              ),
                            ),
                            if (n.unread) Container(width: 10, height: 10, margin: const EdgeInsets.only(top: 4), decoration: const BoxDecoration(color: AppColors.terracotta, shape: BoxShape.circle)),
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
