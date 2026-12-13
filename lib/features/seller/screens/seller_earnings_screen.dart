import 'package:intl/intl.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../../../core/config/supabase_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_text.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/brand_widgets.dart';

class _Point {
  final DateTime start;
  final int orders;
  final num sales;
  final num commission;
  const _Point(this.start, this.orders, this.sales, this.commission);
}

/// Sales and commission for the chef: last 14 days, 12 weeks or 12 months.
class SellerEarningsScreen extends StatefulWidget {
  const SellerEarningsScreen({super.key});

  @override
  State<SellerEarningsScreen> createState() => _SellerEarningsScreenState();
}

class _SellerEarningsScreenState extends State<SellerEarningsScreen> {
  static const _periods = [('day', 14), ('week', 12), ('month', 12)];
  int _tab = 0;
  List<_Point> _points = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (period, count) = _periods[_tab];
      final rows = await supabase.rpc('seller_sales_report', params: {'p_period': period, 'p_count': count}) as List;
      _points = rows.map((r) => _Point(DateTime.parse(r['period_start'] as String), toNum(r['orders']).toInt(), toNum(r['sales']), toNum(r['commission']))).toList();
    } catch (e) {
      _error = friendlyError(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  String _label(DateTime d) => switch (_tab) {
        0 => DateFormat('d').format(d),
        1 => DateFormat('d MMM').format(d),
        _ => DateFormat('MMM').format(d),
      };

  String _longLabel(DateTime d) => switch (_tab) {
        0 => DateFormat('EEE d MMM').format(d),
        1 => 'Week of ${DateFormat('d MMM').format(d)}',
        _ => DateFormat('MMMM yyyy').format(d),
      };

  @override
  Widget build(BuildContext context) {
    final sales = _points.fold<num>(0, (s, p) => s + p.sales);
    final orders = _points.fold<int>(0, (s, p) => s + p.orders);
    final commission = _points.fold<num>(0, (s, p) => s + p.commission);
    final maxSales = _points.fold<num>(0, (m, p) => p.sales > m ? p.sales : m);
    return Scaffold(
      appBar: const AppTopBar('Earnings'),
      body: RefreshIndicator(
        color: AppColors.terracotta,
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
          SegmentTabs(
            labels: const ['Days', 'Weeks', 'Months'],
            index: _tab,
            onChanged: (i) {
              setState(() => _tab = i);
              _load();
            },
          ),
          const SizedBox(height: 14),
          if (_loading && _points.isEmpty)
            const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator(color: AppColors.terracotta)))
          else if (_error != null)
            Padding(padding: const EdgeInsets.only(top: 60), child: Center(child: Text(_error!, style: const TextStyle(color: AppColors.error))))
          else ...[
            Row(children: [
              for (final (l, v, c) in [('Sales', rs(sales), AppColors.terracotta), ('Orders', '$orders', AppColors.brown), ('Commission', rs(commission), AppColors.error), ('You keep', rs(sales - commission), AppColors.herbGreen)]) ...[
                Expanded(child: AppCard(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: c))), Text(l, style: const TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w600))]))),
                if (l != 'You keep') const SizedBox(width: 6),
              ],
            ]),
            const SizedBox(height: 14),
            AppCard(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Sales (completed orders)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 150,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (final p in _points)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: maxSales == 0 ? 0.02 : (p.sales / maxSales).clamp(0.02, 1.0).toDouble(),
                                  child: Container(decoration: BoxDecoration(color: p.sales > 0 ? AppColors.terracotta : AppColors.border, borderRadius: const BorderRadius.vertical(top: Radius.circular(5)))),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(_label(p.start), maxLines: 1, overflow: TextOverflow.clip, style: const TextStyle(fontSize: 8, color: AppColors.muted)),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            const Text('Details', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            for (final p in _points.reversed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(_longLabel(p.start), style: const TextStyle(fontWeight: FontWeight.w800)), Text('${p.orders} order${p.orders == 1 ? '' : 's'}  -  commission ${rs(p.commission)}', style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
                    Text(rs(p.sales), style: TextStyle(fontWeight: FontWeight.w800, color: p.sales > 0 ? AppColors.terracotta : AppColors.muted)),
                  ]),
                ),
              ),
            const Text('Sales are the food price after any promo. Only completed orders count.', style: TextStyle(color: AppColors.muted, fontSize: 11)),
          ],
        ]),
      ),
    );
  }
}
