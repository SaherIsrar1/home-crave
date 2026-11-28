import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_client.dart';
import '../../core/utils/error_text.dart';
import '../common/models/models.dart';

/// In-app notifications (the Edge Function also pushes them to the phone).
class NotificationsViewModel extends ChangeNotifier {
  List<AppNotification> _items = [];
  bool _loading = false;
  String? _error;
  String? _userId;
  RealtimeChannel? _channel;

  List<AppNotification> get items => _items;
  bool get isLoading => _loading;
  String? get error => _error;
  int get unreadCount => _items.where((n) => n.unread).length;

  void bindUser(String? userId) {
    if (userId == _userId) return;
    _userId = userId;
    Future.microtask(() {
      _channel?.unsubscribe();
      _channel = null;
      _items = [];
      notifyListeners();
      if (userId != null) {
        load();
        _channel = supabase
            .channel('notif-$userId')
            .onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'notifications',
              filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: userId),
              callback: (_) => load(silent: true),
            )
            .subscribe();
      }
    });
  }

  Future<void> load({bool silent = false}) async {
    if (_userId == null) return;
    if (!silent) {
      _loading = true;
      notifyListeners();
    }
    try {
      final rows = await supabase.from('notifications').select().order('created_at', ascending: false).limit(60);
      _items = rows.map(AppNotification.fromMap).toList();
      _error = null;
    } catch (e) {
      _error = friendlyError(e);
    }
    _loading = false;
    notifyListeners();
  }

  Future<void> markAllRead() async {
    if (unreadCount == 0) return;
    try {
      await supabase.from('notifications').update({'is_read': true}).eq('is_read', false);
      _items = _items.map((n) => AppNotification(id: n.id, type: n.type, title: n.title, body: n.body, relatedId: n.relatedId, at: n.at, unread: false)).toList();
      notifyListeners();
    } catch (_) {}
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }
}
