import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/small_widgets.dart';
import 'models/models.dart';

/// The steps an order goes through, as a vertical timeline (done / current / waiting).
class StatusTimeline extends StatelessWidget {
  final Order order;
  const StatusTimeline({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final steps = <OrderStatus>[
      OrderStatus.pending,
      OrderStatus.accepted,
      OrderStatus.preparing,
      order.isDelivery ? OrderStatus.outForDelivery : OrderStatus.readyForPickup,
      OrderStatus.completed,
    ];
    final ended = order.status == OrderStatus.rejected || order.status == OrderStatus.cancelled;
    final currentIndex = steps.indexOf(order.status);
    final labels = {
      OrderStatus.pending: 'Order placed',
      OrderStatus.accepted: 'Accepted',
      OrderStatus.preparing: 'Preparing',
      OrderStatus.outForDelivery: 'Out for delivery',
      OrderStatus.readyForPickup: 'Ready for pickup',
      OrderStatus.completed: 'Completed',
    };
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (var i = 0; i < steps.length; i++)
            _Step(
              label: labels[steps[i]]!,
              time: order.timeOf(steps[i]),
              done: !ended && i <= currentIndex || (ended && order.timeOf(steps[i]) != null),
              current: !ended && i == currentIndex,
              last: i == steps.length - 1 && !ended,
            ),
          if (ended)
            _Step(label: order.status.label, time: order.timeOf(order.status), done: true, current: true, last: true, error: true),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final String label;
  final DateTime? time;
  final bool done;
  final bool current;
  final bool last;
  final bool error;
  const _Step({required this.label, required this.time, required this.done, required this.current, required this.last, this.error = false});

  @override
  Widget build(BuildContext context) {
    final color = error ? AppColors.error : (done ? AppColors.herbGreen : AppColors.border);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(color: done ? color : AppColors.white, shape: BoxShape.circle, border: done ? null : Border.all(color: AppColors.border, width: 2)),
                child: done ? Icon(error ? Icons.close : Icons.check, size: 13, color: Colors.white) : null,
              ),
              if (!last) Expanded(child: Container(width: 2, color: done ? color : AppColors.border)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 16),
              child: Row(
                children: [
                  Expanded(child: Text(label, style: TextStyle(fontWeight: done || current ? FontWeight.w800 : FontWeight.w600, color: done || current ? AppColors.brown : AppColors.muted))),
                  if (time != null) Text(timeOnly(time!), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown when the customer asked for the food at a later time.
class ScheduleBanner extends StatelessWidget {
  final Order order;
  const ScheduleBanner({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final t = order.scheduledFor;
    if (t == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(color: AppColors.warningTint, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.schedule, size: 15, color: AppColors.warning), const SizedBox(width: 6), Flexible(child: Text('Scheduled for ${dayAndTime(t)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)))]),
    );
  }
}

/// Items, subtotal, delivery fee and total.
class OrderTotals extends StatelessWidget {
  final Order order;
  final bool showCommission;
  const OrderTotals({super.key, required this.order, this.showCommission = false});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Order summary', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          for (final i in order.items) InfoLine('${i.quantity} x ${i.name}', rs(i.lineTotal)),
          const Divider(height: 18),
          InfoLine('Food subtotal', rs(order.subtotal)),
          if (order.discount > 0) InfoLine('Promo ${order.promoCode ?? ''}', '- ${rs(order.discount)}'),
          InfoLine(order.isDelivery ? 'Delivery fee${order.zoneName.isEmpty ? '' : ' (${order.zoneName})'}' : 'Pickup', order.isDelivery ? rs(order.deliveryFee) : 'Free'),
          const Divider(height: 18),
          InfoLine(order.paymentStatus == 'paid' ? 'Paid in cash' : 'Total to pay (cash)', rs(order.total), big: true),
          if (showCommission) ...[
            const SizedBox(height: 8),
            AppCard(
              color: AppColors.greenTint,
              borderColor: AppColors.greenTint,
              child: Column(children: [
                InfoLine('Commission (${order.commissionRate}% of food)', rs(order.commission)),
                InfoLine('Your food proceeds', rs(order.subtotal - order.discount - order.commission)),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

/// The colour of a status badge for an order.
Widget orderBadge(OrderStatus s) => StatusBadge(s.label, s.tone);
