import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_client.dart';
import '../../../core/utils/error_text.dart';
import '../../../core/utils/media.dart';
import '../../common/models/models.dart';

const orderSelect = '*, order_items(*), order_status_history(*), conversations(id), seller_profiles(business_name)';

/// A seller's menu, delivery zones and business details.
class SellerStoreViewModel extends ChangeNotifier {
  String? _sellerId;
  List<FoodItem> _foods = [];
  List<DeliveryZone> _zones = [];
  List<FoodCategory> _categories = [];
  bool _loading = false;
  String? _error;

  List<FoodItem> get foods => _foods;
  List<DeliveryZone> get zones => _zones;
  List<FoodCategory> get categories => _categories;
  bool get isLoading => _loading;
  String? get error => _error;

  FoodCategory? categoryById(String? id) {
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  void bindSeller(String? sellerId) {
    if (sellerId == _sellerId) return;
    _sellerId = sellerId;
    Future.microtask(() {
      _foods = [];
      _zones = [];
      notifyListeners();
      if (sellerId != null) load();
    });
  }

  Future<void> load() async {
    final id = _sellerId;
    if (id == null) return;
    _loading = true;
    notifyListeners();
    try {
      final f = await supabase.from('food_items').select().eq('seller_id', id).order('created_at', ascending: true);
      final z = await supabase.from('seller_delivery_zones').select().eq('seller_id', id).order('fee', ascending: true);
      final c = await supabase.from('categories').select().eq('active', true).order('display_order', ascending: true);
      _foods = f.map(FoodItem.fromMap).toList();
      _zones = z.map(DeliveryZone.fromMap).toList();
      _categories = c.map(FoodCategory.fromMap).toList();
      _error = null;
    } catch (e) {
      _error = friendlyError(e);
    }
    _loading = false;
    notifyListeners();
  }

  // ---- food (each returns an error message or null) ----

  Future<String?> saveFood({
    String? id,
    required String name,
    required String description,
    required String? categoryId,
    required num price,
    required bool available,
    PickedMedia? image,
    PickedMedia? video,
    String? oldImage,
    String? oldVideo,
    bool removeVideo = false,
    int? dailyLimit,
  }) async {
    final sid = _sellerId;
    if (sid == null) return 'No seller account';
    try {
      final imagePath = image == null ? oldImage : await uploadMedia(image, 'food');
      final videoPath = video != null ? await uploadMedia(video, 'food') : (removeVideo ? null : oldVideo);
      final data = {
        'seller_id': sid,
        'name': name.trim(),
        'description': description.trim(),
        'category_id': categoryId,
        'price': price,
        'is_available': available,
        'image_path': imagePath,
        'video_path': videoPath,
        'daily_limit': dailyLimit,
      };
      if (id == null) {
        await supabase.from('food_items').insert(data);
      } else {
        await supabase.from('food_items').update(data).eq('id', id);
      }
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> setAvailable(FoodItem f, bool v) async {
    try {
      await supabase.from('food_items').update({'is_available': v}).eq('id', f.id);
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> deleteFood(FoodItem f) async {
    try {
      await supabase.from('food_items').delete().eq('id', f.id);
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  // ---- delivery zones ----

  Future<String?> saveZone({String? id, required String name, required String areas, required num fee}) async {
    final sid = _sellerId;
    if (sid == null) return 'No seller account';
    try {
      final data = {'seller_id': sid, 'zone_name': name.trim(), 'areas': areas.trim(), 'fee': fee};
      if (id == null) {
        await supabase.from('seller_delivery_zones').insert(data);
      } else {
        await supabase.from('seller_delivery_zones').update(data).eq('id', id);
      }
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> setZoneActive(DeliveryZone z, bool v) async {
    try {
      await supabase.from('seller_delivery_zones').update({'active': v}).eq('id', z.id);
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> deleteZone(DeliveryZone z) async {
    try {
      await supabase.from('seller_delivery_zones').delete().eq('id', z.id);
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  // ---- business profile ----

  Future<String?> saveBusiness(Map<String, dynamic> fields, {PickedMedia? profile, PickedMedia? cover}) async {
    final sid = _sellerId;
    if (sid == null) return 'No seller account';
    try {
      final data = Map<String, dynamic>.from(fields);
      if (profile != null) data['profile_path'] = await uploadMedia(profile, 'profile');
      if (cover != null) data['cover_path'] = await uploadMedia(cover, 'cover');
      await supabase.from('seller_profiles').update(data).eq('id', sid);
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }
}

/// A seller's orders, sales numbers and commission records.
class SellerOrdersViewModel extends ChangeNotifier {
  String? _sellerId;
  List<Order> _orders = [];
  List<LedgerEntry> _ledger = [];
  List<Settlement> _settlements = [];
  List<Review> _reviews = [];
  num _accrued = 0, _settled = 0, _outstanding = 0;
  bool _loading = false;
  String? _error;
  RealtimeChannel? _channel;

  List<Order> get orders => _orders;
  List<LedgerEntry> get ledger => _ledger;
  List<Settlement> get settlements => _settlements;
  List<Review> get reviews => _reviews;
  num get accrued => _accrued;
  num get settled => _settled;
  num get outstanding => _outstanding;
  bool get isLoading => _loading;
  String? get error => _error;

  Order? byId(String id) {
    for (final o in _orders) {
      if (o.id == id) return o;
    }
    return null;
  }

  List<Order> get newOrders => _orders.where((o) => o.status == OrderStatus.pending).toList();
  List<Order> get activeOrders => _orders.where((o) => o.status.isActive && o.status != OrderStatus.pending).toList();
  List<Order> get pastOrders => _orders.where((o) => !o.status.isActive).toList();
  int get completedCount => _orders.where((o) => o.status == OrderStatus.completed).length;
  num get totalSales => _orders.where((o) => o.status == OrderStatus.completed).fold<num>(0, (s, o) => s + o.subtotal);

  void bindSeller(String? sellerId) {
    if (sellerId == _sellerId) return;
    _sellerId = sellerId;
    Future.microtask(() {
      _channel?.unsubscribe();
      _channel = null;
      _orders = [];
      notifyListeners();
      if (sellerId != null) {
        load();
        _channel = supabase
            .channel('seller-orders-$sellerId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'orders',
              filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'seller_id', value: sellerId),
              callback: (_) => load(silent: true),
            )
            .subscribe();
      }
    });
  }

  Future<void> load({bool silent = false}) async {
    final id = _sellerId;
    if (id == null) return;
    if (!silent) {
      _loading = true;
      notifyListeners();
    }
    try {
      final rows = await supabase.from('orders').select(orderSelect).eq('seller_id', id).order('created_at', ascending: false).limit(120);
      _orders = rows.map(Order.fromMap).toList();
      final s = await supabase.rpc('seller_commission_summary', params: {'p_seller_id': id}) as List;
      if (s.isNotEmpty) {
        _accrued = (s.first['accrued'] as num?) ?? 0;
        _settled = (s.first['settled'] as num?) ?? 0;
        _outstanding = (s.first['outstanding'] as num?) ?? 0;
      }
      final l = await supabase.from('commission_ledger').select('*, orders(order_no, food_subtotal)').eq('seller_id', id).order('created_at', ascending: false).limit(100);
      _ledger = l.map(LedgerEntry.fromMap).toList();
      final st = await supabase.from('commission_settlements').select().eq('seller_id', id).order('received_at', ascending: false).limit(50);
      _settlements = st.map(Settlement.fromMap).toList();
      final r = await supabase.from('reviews').select('*, orders(customer_name)').eq('seller_id', id).order('created_at', ascending: false).limit(50);
      _reviews = r.map(Review.fromMap).toList();
      _error = null;
    } catch (e) {
      _error = friendlyError(e);
    }
    _loading = false;
    notifyListeners();
  }

  Future<String?> replyToReview(Review r, String text) async {
    try {
      await supabase.rpc('reply_to_review', params: {'p_review_id': r.id, 'p_reply': text.trim()});
      await load(silent: true);
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> setStatus(Order o, OrderStatus s, {String reason = ''}) async {
    try {
      await supabase.rpc('set_order_status', params: {'p_order_id': o.id, 'p_status': s.db, 'p_reason': reason});
      await load(silent: true);
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }
}
