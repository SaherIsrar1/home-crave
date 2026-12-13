import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../../core/config/supabase_client.dart';
import '../../core/utils/error_text.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/small_widgets.dart';

/// "Report a problem": a customer or seller tells the admin about an order, a chef or a customer.
/// [targetType] is one of order, seller, customer, review or listing.
Future<void> showReportDialog(BuildContext context, {required String targetType, String? targetId, List<String>? reasons}) async {
  final options = reasons ?? const ['Late delivery', 'Wrong or missing item', 'Food quality', 'Rude behaviour', 'Other'];
  var reason = options.first;
  final details = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: const Text('Report a problem'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [for (final r in options) AppChip(r, selected: r == reason, onTap: () => setS(() => reason = r))]),
            const SizedBox(height: 12),
            AppTextField(hint: 'Tell us what happened (optional)', controller: details, maxLines: 3, maxLength: 500),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send report'))],
      ),
    ),
  );
  final text = details.text.trim();
  details.dispose();
  if (ok != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await supabase.from('reports').insert({'reporter_id': supabase.auth.currentUser!.id, 'target_type': targetType, 'target_id': targetId, 'reason': reason, 'details': text});
    messenger.showSnackBar(const SnackBar(content: Text('Thank you. HomeCrave will look into it.')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
  }
}
