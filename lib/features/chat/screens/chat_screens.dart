import 'package:material_ui/material_ui.dart' as raw;
import 'package:home_crave/core/i18n/language.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/widgets/small_widgets.dart';
import '../../common/models/models.dart';
import '../viewmodels/chat_view_models.dart';

/// Chat about one order. `title` is the other person's name.
class ChatScreen extends StatelessWidget {
  final String conversationId;
  final String title;
  final String subtitle;
  const ChatScreen({super.key, required this.conversationId, required this.title, this.subtitle = ''});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(create: (_) => ChatViewModel(conversationId), child: _ChatBody(title: title, subtitle: subtitle));
  }
}

class _ChatBody extends StatelessWidget {
  final String title;
  final String subtitle;
  const _ChatBody({required this.title, required this.subtitle});

  Future<void> _clear(BuildContext context) async {
    final chat = context.read<ChatViewModel>();
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear this chat?'),
        content: const Text('The messages disappear from YOUR phone only. The other person still has them.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear chat', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w800))),
        ],
      ),
    );
    if (yes != true) return;
    final error = await chat.clearChat();
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? 'Chat cleared')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        leading: Padding(padding: const EdgeInsets.all(8), child: RoundIconButton(icon: Icons.arrow_back, onTap: () => context.pop())),
        title: Row(children: [
          Avatar(title, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              if (subtitle.isNotEmpty) Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.herbGreen, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (v) {
              if (v == 'clear') _clear(context);
            },
            itemBuilder: (_) => const [PopupMenuItem(value: 'clear', child: Text('Clear chat'))],
          ),
        ],
      ),
      body: const Column(children: [Expanded(child: _MessageList()), _ReplyBar(), _InputBar()]),
    );
  }
}

// ---------------------------------------------------------------- list

class _MessageList extends StatelessWidget {
  const _MessageList();

  @override
  Widget build(BuildContext context) {
    context.select<ChatViewModel, int>((c) => c.revision); // rebuild only when the messages change
    final chat = context.read<ChatViewModel>();
    final msgs = chat.messages;
    final me = chat.me;
    if (chat.isLoading && msgs.isEmpty) return const Center(child: CircularProgressIndicator(color: AppColors.terracotta));
    if (msgs.isEmpty) {
      return EmptyState(icon: Icons.chat_bubble_outline, title: chat.error == null ? 'No messages yet' : 'Could not load', message: chat.error ?? 'Say hello and ask about your order.');
    }
    // reverse: true starts at the BOTTOM like WhatsApp: the newest message sits above the box.
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 400) chat.loadOlder();
        return false;
      },
      child: ListView.builder(
        reverse: true,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        itemCount: msgs.length,
        findChildIndexCallback: (key) {
          if (key is ValueKey<String>) {
            final i = msgs.indexWhere((m) => m.id == key.value);
            return i < 0 ? null : msgs.length - 1 - i;
          }
          return null;
        },
        itemBuilder: (_, i) {
          final m = msgs[msgs.length - 1 - i];
          return _SwipeToReply(key: ValueKey(m.id), onReply: () => chat.setReply(m), child: _Bubble(message: m, mine: m.senderId == me, me: me));
        },
      ),
    );
  }
}

/// Drag a message to the right to reply (like WhatsApp).
class _SwipeToReply extends StatefulWidget {
  final Widget child;
  final VoidCallback onReply;
  const _SwipeToReply({super.key, required this.child, required this.onReply});

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> {
  double _dx = 0;
  bool _fired = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) {
        final v = (_dx + d.delta.dx).clamp(0.0, 70.0);
        if (v != _dx) setState(() => _dx = v);
        if (v >= 56 && !_fired) {
          _fired = true;
          HapticFeedback.lightImpact();
        }
      },
      onHorizontalDragEnd: (_) {
        if (_fired) widget.onReply();
        _fired = false;
        setState(() => _dx = 0);
      },
      onHorizontalDragCancel: () {
        _fired = false;
        setState(() => _dx = 0);
      },
      child: Stack(alignment: Alignment.centerLeft, children: [
        if (_dx > 8) Opacity(opacity: (_dx / 56).clamp(0.0, 1.0), child: const Icon(Icons.reply, color: AppColors.muted)),
        Transform.translate(offset: Offset(_dx, 0), child: widget.child),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage message;
  final bool mine;
  final String me;
  const _Bubble({required this.message, required this.mine, required this.me});

  Future<void> _actions(BuildContext context) async {
    final chat = context.read<ChatViewModel>();
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.reply), title: const Text('Reply'), onTap: () => Navigator.pop(ctx, 'reply')),
          ListTile(leading: const Icon(Icons.copy_outlined), title: const Text('Copy'), onTap: () => Navigator.pop(ctx, 'copy')),
          if (mine) ListTile(leading: const Icon(Icons.delete_outline, color: AppColors.error), title: const Text('Delete', style: TextStyle(color: AppColors.error)), onTap: () => Navigator.pop(ctx, 'delete')),
        ]),
      ),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'reply':
        chat.setReply(message);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.text));
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
      case 'delete':
        final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete this message?'),
            content: const Text('It will be removed for both of you.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w800))),
            ],
          ),
        );
        if (yes != true) return;
        final error = await chat.deleteMessage(message);
        if (error != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.of(context).size.width * 0.74;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onLongPress: () => _actions(context),
          child: Container(
            constraints: BoxConstraints(maxWidth: maxWidth),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            decoration: BoxDecoration(
              color: mine ? AppColors.terracotta : AppColors.white,
              border: mine ? null : Border.all(color: AppColors.border),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(mine ? 18 : 4),
                bottomRight: Radius.circular(mine ? 4 : 18),
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (message.isReply) _Quote(message: message, mine: mine, me: me),
              raw.Text(message.text, style: TextStyle(color: mine ? Colors.white : AppColors.brown, height: 1.4)),
              const SizedBox(height: 3),
              Align(
                alignment: Alignment.centerRight,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(timeOnly(message.at), style: TextStyle(color: mine ? Colors.white70 : AppColors.muted, fontSize: 10)),
                  if (mine) ...[
                    const SizedBox(width: 3),
                    // one tick = sent, two light-blue ticks = seen
                    Icon(message.isSeen ? Icons.done_all : Icons.done, size: 14, color: message.isSeen ? const Color(0xFFBFE9FF) : Colors.white70),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Quote extends StatelessWidget {
  final ChatMessage message;
  final bool mine;
  final String me;
  const _Quote({required this.message, required this.mine, required this.me});

  @override
  Widget build(BuildContext context) {
    final quotedMine = message.replySender == me;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
      decoration: BoxDecoration(
        color: mine ? Colors.black.withValues(alpha: 0.14) : AppColors.cream,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: mine ? Colors.white : AppColors.terracotta, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(quotedMine ? 'You' : 'Them', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: mine ? Colors.white : AppColors.terracottaDark)),
        raw.Text(message.replyPreview ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: mine ? Colors.white70 : AppColors.muted)),
      ]),
    );
  }
}

// ---------------------------------------------------------------- reply bar + input

class _ReplyBar extends StatelessWidget {
  const _ReplyBar();

  @override
  Widget build(BuildContext context) {
    final r = context.select<ChatViewModel, ChatMessage?>((c) => c.replyingTo);
    if (r == null) return const SizedBox.shrink();
    final mine = r.senderId == context.read<ChatViewModel>().me;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: const BoxDecoration(color: AppColors.terracottaTint, border: Border(top: BorderSide(color: AppColors.border))),
      child: Row(children: [
        Container(width: 3, height: 36, color: AppColors.terracotta),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Replying to ${mine ? 'yourself' : 'them'}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.terracottaDark)),
            raw.Text(r.previewText, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
        IconButton(icon: const Icon(Icons.close, size: 20), onPressed: () => context.read<ChatViewModel>().setReply(null)),
      ]),
    );
  }
}

class _InputBar extends StatefulWidget {
  const _InputBar();

  @override
  State<_InputBar> createState() => _InputBarState();
}

class _InputBarState extends State<_InputBar> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    _controller.clear();
    final error = await context.read<ChatViewModel>().send(text);
    if (error != null && mounted) {
      _controller.text = text; // give the text back so nothing is lost
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(color: AppColors.white, border: Border(top: BorderSide(color: AppColors.border))),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _controller,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            maxLength: 1000,
            minLines: 1,
            maxLines: 4,
            buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
            decoration: InputDecoration(
              hintText: tr('Type a message'),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: AppColors.border)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: AppColors.border)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Material(
          color: AppColors.terracotta,
          shape: const CircleBorder(),
          child: InkWell(customBorder: const CircleBorder(), onTap: _send, child: const SizedBox(width: 46, height: 46, child: Icon(Icons.send, color: Colors.white, size: 20))),
        ),
      ]),
    );
  }
}

/// List of chats (seller "Messages" tab; customers reach chats from their orders).
class ConversationsScreen extends StatelessWidget {
  const ConversationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ConversationsViewModel>();
    return Scaffold(
      appBar: const AppTopBar('Messages', showBack: false),
      body: RefreshIndicator(
        color: AppColors.terracotta,
        onRefresh: () => vm.load(silent: true),
        child: vm.isLoading && vm.rows.isEmpty
            ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
            : vm.rows.isEmpty
                ? ListView(children: [SizedBox(height: 420, child: EmptyState(icon: Icons.chat_bubble_outline, title: 'No conversations yet', message: vm.error ?? 'Chats start automatically when an order is placed.'))])
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    itemCount: vm.rows.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final r = vm.rows[i];
                      return AppCard(
                        onTap: () => context.push('/chat/${r.id}?title=${Uri.encodeComponent(r.partnerName)}&sub=${Uri.encodeComponent('Order #${r.orderNo}')}'),
                        child: Row(children: [
                          Avatar(r.partnerName, size: 46),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(r.partnerName, style: TextStyle(fontWeight: r.unread > 0 ? FontWeight.w800 : FontWeight.w700, fontSize: 15)),
                              Text(r.lastMessage, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: r.unread > 0 ? AppColors.brown : AppColors.muted)),
                              Text('Order #${r.orderNo}', style: const TextStyle(fontSize: 10, color: AppColors.terracottaDark, fontWeight: FontWeight.w700)),
                            ]),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            if (r.lastAt != null) Text(timeAgo(r.lastAt!), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                            if (r.unread > 0)
                              Container(
                                margin: const EdgeInsets.only(top: 6),
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: const BoxDecoration(color: AppColors.terracotta, shape: BoxShape.circle),
                                child: Text('${r.unread}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                              ),
                          ]),
                        ]),
                      );
                    },
                  ),
      ),
    );
  }
}
