import 'package:flutter/services.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:share_plus/share_plus.dart';

import '../../../core/config/supabase_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_text.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/brand_widgets.dart';

class RewardRow {
  final String code;
  final num amount;
  final num minOrder;
  final bool used;
  const RewardRow(this.code, this.amount, this.minOrder, this.used);
}

/// Loads the customer's own reward codes (used by the rewards screen and the checkout chips).
Future<List<RewardRow>> loadRewards() async {
  final rows = await supabase.rpc('my_rewards') as List;
  return rows.map((r) => RewardRow(r['code'] as String, toNum(r['amount_off']), toNum(r['min_order']), r['used'] as bool)).toList();
}

/// "Invite friends" and the customer's reward codes.
class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  String? _code;
  List<RewardRow> _rewards = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final uid = supabase.auth.currentUser!.id;
      final p = await supabase.from('profiles').select('referral_code').eq('id', uid).maybeSingle();
      _code = p?['referral_code'] as String?;
      _rewards = await loadRewards();
      _error = null;
    } catch (e) {
      _error = friendlyError(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _share() {
    SharePlus.instance.share(ShareParams(
      text: 'Order homemade food from home chefs in Pir Mahal on HomeCrave! Use my invite code $_code when you sign up and get a discount on your first order.',
    ));
  }

  @override
  Widget build(BuildContext context) {
    final open = _rewards.where((r) => !r.used).toList();
    final used = _rewards.where((r) => r.used).toList();
    return Scaffold(
      appBar: const AppTopBar('Invite and rewards'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
          : RefreshIndicator(
              color: AppColors.terracotta,
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
                if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error!, style: const TextStyle(color: AppColors.error))),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: AppColors.terracotta, borderRadius: BorderRadius.circular(20)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Invite a friend', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    const Text('Your friend gets a discount when they sign up with your code. When their first order is completed, you get one too.', style: TextStyle(color: Color(0xFFFBE9E1), fontSize: 12, height: 1.4)),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        Expanded(child: Text(_code ?? '------', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 3, color: AppColors.brown))),
                        IconButton(
                          icon: const Icon(Icons.copy, size: 20, color: AppColors.terracotta),
                          onPressed: _code == null
                              ? null
                              : () {
                                  Clipboard.setData(ClipboardData(text: _code!));
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copied')));
                                },
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(width: double.infinity, child: AppButton(label: 'Share invite', icon: Icons.share_outlined, kind: AppButtonKind.secondary, onPressed: _code == null ? null : _share)),
                  ]),
                ),
                const SizedBox(height: 18),
                const Text('My reward codes', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 8),
                if (_rewards.isEmpty) const AppCard(child: Text('No reward codes yet. Invite a friend to earn one.', style: TextStyle(color: AppColors.muted))),
                for (final r in [...open, ...used])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      child: Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.code, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: r.used ? AppColors.muted : AppColors.brown)), Text('${rs(r.amount)} off  -  on orders from ${rs(r.minOrder)}', style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
                        if (r.used) const Text('Used', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)) else IconButton(icon: const Icon(Icons.copy, size: 18, color: AppColors.terracotta), onPressed: () => Clipboard.setData(ClipboardData(text: r.code))),
                      ]),
                    ),
                  ),
                const SizedBox(height: 4),
                const Text('Enter a reward code at checkout under Promo code.', style: TextStyle(color: AppColors.muted, fontSize: 11)),
              ]),
            ),
    );
  }
}
