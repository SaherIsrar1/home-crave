import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_client.dart';
import '../../../core/utils/error_text.dart';
import '../../../core/utils/formatters.dart';
import '../../common/models/models.dart';

/// One order's chat between a customer and the seller. Created by the chat screen itself.
/// New messages, "seen" ticks and deletions arrive live and are applied one by one,
/// so the chat never reloads everything (reloading everything is what made chats lag).
class ChatViewModel extends ChangeNotifier {
  ChatViewModel(this.conversationId) {
    _start();
  }

  static const _pageSize = 60;

  final String conversationId;
  RealtimeChannel? _channel;
  List<ChatMessage> _messages = [];
  bool _loading = true;
  String? _error;
  bool _hasMore = false;
  bool _loadingOlder = false;
  DateTime? _clearedAt;
  ChatMessage? _replyingTo;
  Timer? _readTimer;
  int _revision = 0;

  String get me => supabase.auth.currentUser?.id ?? '';
  List<ChatMessage> get messages => _messages;
  bool get isLoading => _loading;
  String? get error => _error;
  bool get hasMore => _hasMore;
  ChatMessage? get replyingTo => _replyingTo;

  /// Goes up on every change of the list (the screen rebuilds only the list from it).
  int get revision => _revision;

  void _changed() {
    _revision++;
    notifyListeners();
  }

  Future<void> _start() async {
    try {
      final clear = await supabase.from('chat_clears').select('cleared_at').eq('user_id', me).eq('conversation_id', conversationId).maybeSingle();
      if (clear != null) _clearedAt = DateTime.parse(clear['cleared_at'] as String);
      _messages = await _fetch();
      _scheduleRead();
      _channel = supabase
          .channel('chat-$conversationId')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'messages',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'conversation_id', value: conversationId),
            callback: (p) => _onInsert(p.newRecord),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'messages',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'conversation_id', value: conversationId),
            callback: (p) => _onUpdate(p.newRecord),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.delete,
            schema: 'public',
            table: 'messages',
            callback: (p) => _onDelete(p.oldRecord['id'] as String?),
          )
          .subscribe();
    } catch (e) {
      _error = friendlyError(e);
    }
    _loading = false;
    _changed();
  }

  Future<List<ChatMessage>> _fetch({DateTime? before}) async {
    var q = supabase.from('messages').select().eq('conversation_id', conversationId);
    if (_clearedAt != null) q = q.gt('created_at', _clearedAt!.toIso8601String());
    if (before != null) q = q.lt('created_at', before.toUtc().toIso8601String());
    // postgrest sorts DESCENDING unless told otherwise: newest first, then we flip the page.
    final rows = await q.order('created_at', ascending: false).limit(_pageSize);
    _hasMore = rows.length == _pageSize;
    return rows.map(ChatMessage.fromMap).toList().reversed.toList();
  }

  /// Called when the user scrolls to the top: shows older messages.
  Future<void> loadOlder() async {
    if (!_hasMore || _loadingOlder || _messages.isEmpty) return;
    _loadingOlder = true;
    try {
      final older = await _fetch(before: _messages.first.at);
      _messages = [...older, ..._messages];
      _changed();
    } catch (_) {/* try again on the next scroll */}
    _loadingOlder = false;
  }

  // ---- live events ----

  bool _contains(String id) => _messages.any((m) => m.id == id);

  void _onInsert(Map<String, dynamic> row) {
    if (row['id'] == null || _contains(row['id'] as String)) return;
    final m = ChatMessage.fromMap(row);
    if (_clearedAt != null && !m.at.isAfter(_clearedAt!.toLocal())) return;
    _messages = [..._messages, m];
    _changed();
    if (m.senderId != me) _scheduleRead(); // from the other person: mark it seen
  }

  void _onUpdate(Map<String, dynamic> row) {
    final id = row['id'] as String?;
    if (id == null) return;
    final i = _messages.indexWhere((m) => m.id == id);
    if (i < 0) return;
    final updated = ChatMessage.fromMap(row);
    if (updated.readAt == _messages[i].readAt) return;
    final copy = [..._messages];
    copy[i] = updated;
    _messages = copy;
    _changed();
  }

  void _onDelete(String? id) {
    if (id == null || !_contains(id)) return;
    _messages = _messages.where((m) => m.id != id).toList();
    _changed();
  }

  void _scheduleRead() {
    _readTimer?.cancel();
    _readTimer = Timer(const Duration(milliseconds: 500), () async {
      try {
        await supabase.rpc('mark_messages_read', params: {'p_conversation_id': conversationId});
      } catch (_) {}
    });
  }

  // ---- sending ----

  void setReply(ChatMessage? m) {
    _replyingTo = m;
    notifyListeners();
  }

  /// Returns an error message, or null when sent.
  Future<String?> send(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return null;
    try {
      final row = await supabase.from('messages').insert({
        'conversation_id': conversationId,
        'sender_id': me,
        'message_text': clean,
        if (_replyingTo != null) ...{'reply_to': _replyingTo!.id, 'reply_preview': _replyingTo!.previewText, 'reply_sender': _replyingTo!.senderId},
      }).select().single();
      _replyingTo = null;
      _onInsert(row); // show it at once; the live event for the same message is ignored
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  /// Deletes one of MY messages for both people.
  Future<String?> deleteMessage(ChatMessage m) async {
    try {
      final gone = await supabase.from('messages').delete().eq('id', m.id).select('id');
      if (gone.isEmpty) return 'You can only delete your own messages.';
      _onDelete(m.id);
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  /// "Clear chat": hides the messages that exist now, for me only (the other person keeps them).
  Future<String?> clearChat() async {
    try {
      await supabase.rpc('clear_chat', params: {'p_conversation': conversationId});
      _clearedAt = DateTime.now().toUtc();
      _messages = [];
      _hasMore = false;
      _replyingTo = null;
      _changed();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  @override
  void dispose() {
    _readTimer?.cancel();
    final c = _channel;
    if (c != null) supabase.removeChannel(c);
    super.dispose();
  }
}

class ConversationRow {
  final String id;
  final String orderId;
  final int orderNo;
  final String partnerName;
  final String lastMessage;
  final DateTime? lastAt;
  final int unread;
  const ConversationRow({required this.id, required this.orderId, required this.orderNo, required this.partnerName, required this.lastMessage, required this.lastAt, required this.unread});
}

/// The list of chats for the signed-in seller.
class ConversationsViewModel extends ChangeNotifier {
  List<ConversationRow> _rows = [];
  bool _loading = false;
  String? _error;
  String? _userId;
  bool _isSeller = false;
  RealtimeChannel? _channel;
  Timer? _debounce;

  List<ConversationRow> get rows => _rows;
  bool get isLoading => _loading;
  String? get error => _error;
  int get unreadTotal => _rows.fold(0, (s, r) => s + r.unread);

  void bindUser(String? userId, {required bool isSeller}) {
    if (userId == _userId && isSeller == _isSeller) return;
    _userId = userId;
    _isSeller = isSeller;
    Future.microtask(() {
      _channel?.unsubscribe();
      _channel = null;
      _rows = [];
      notifyListeners();
      if (userId != null) {
        load();
        _channel = supabase
            .channel('convs-$userId')
            .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'messages', callback: (_) => _loadSoon())
            .subscribe();
      }
    });
  }

  /// Many events can arrive together: reload the list once, a moment later.
  void _loadSoon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), () => load(silent: true));
  }

  Future<void> load({bool silent = false}) async {
    final me = _userId;
    if (me == null) return;
    if (!silent) {
      _loading = true;
      notifyListeners();
    }
    try {
      final convs = await supabase.from('conversations').select('id, order_id, orders(order_no, customer_name), seller_profiles(business_name)').order('created_at', ascending: false).limit(60);
      final ids = convs.map((c) => c['id'] as String).toList();
      final msgs = ids.isEmpty
          ? <Map<String, dynamic>>[]
          : await supabase.from('messages').select('conversation_id, sender_id, message_text, created_at, read_at').inFilter('conversation_id', ids).order('created_at', ascending: false).limit(400);
      final rows = <ConversationRow>[];
      for (final c in convs) {
        final mine = msgs.where((m) => m['conversation_id'] == c['id']).toList();
        final last = mine.isEmpty ? null : mine.first;
        final unread = mine.where((m) => m['sender_id'] != me && m['read_at'] == null).length;
        final partner = _isSeller ? (((c['orders'] as Map?)?['customer_name'] as String?) ?? 'Customer') : (((c['seller_profiles'] as Map?)?['business_name'] as String?) ?? 'Seller');
        rows.add(ConversationRow(
          id: c['id'] as String,
          orderId: c['order_id'] as String,
          orderNo: toNum((c['orders'] as Map?)?['order_no']).toInt(),
          partnerName: partner,
          lastMessage: last == null ? 'No messages yet' : (last['message_text'] as String),
          lastAt: last == null ? null : toDate(last['created_at']),
          unread: unread,
        ));
      }
      rows.sort((a, b) => (b.lastAt ?? DateTime(2000)).compareTo(a.lastAt ?? DateTime(2000)));
      _rows = rows;
      _error = null;
    } catch (e) {
      _error = friendlyError(e);
    }
    _loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _channel?.unsubscribe();
    super.dispose();
  }
}
