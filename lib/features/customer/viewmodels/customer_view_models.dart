import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_client.dart';
import '../../../core/utils/error_text.dart';
import '../../../core/utils/formatters.dart' show toNum;
import '../../../core/utils/media.dart';
import '../../common/models/models.dart';
import '../../seller/viewmodels/seller_view_models.dart' show orderSelect;

/// Categories, approved sellers, available food and the customer's favourites.
class CatalogViewModel extends ChangeNotifier {
  List<FoodCategory> categories = [];
  List<SellerProfile> sellers = [];
  List<FoodItem> foods = [];
  final Set<String> favFood = {};
  final Set<String> favSeller = {};
  final Map<String, List<DeliveryZone>> _zones = {};
  final Map<String, int> _left = {};
  String supportPhone = '';
  String supportEmail = '';
  bool promoActive = true;
  String promoTitle = 'Fresh from home kitchens';
  String promoText = 'Order from neighbours who cook with love';
  String promoEmoji = '🍲';
  bool loading = false;
  String? error;
  String? _userId;

  void bindUser(String? userId, {required bool isCustomer}) {
    final key = isCustomer ? userId : null;
    if (key == _userId) return;
    _userId = key;
    Future.microtask(() {
      categories = [];
      sellers = [];
      foods = [];
      favFood.clear();
      favSeller.clear();
      _zones.clear();
      notifyListeners();
      if (key != null) load();
    });
  }

  Future<void> load() async {
    if (_userId == null) return;
    loading = true;
    notifyListeners();
    try {
      final c = await supabase.from('categories').select().eq('active', true).order('display_order', ascending: true);
      final s = await supabase.from('seller_profiles').select().eq('approval_status', 'approved').order('rating_avg', ascending: false);
      final f = await supabase.from('food_items').select('*, seller_profiles(*)').eq('is_available', true).order('created_at', ascending: false).limit(300);
      final fav = await supabase.from('favourites').select();
      final st = await supabase.from('app_settings').select().eq('id', 1).maybeSingle();
      try {
        final av = await supabase.rpc('food_availability');
        _left
          ..clear()
          ..addEntries((av as List).map((r) => MapEntry(r['food_item_id'] as String, (r['remaining'] as num).toInt())));
      } catch (_) {}
      supportPhone = (st?['support_phone'] as String?) ?? '';
      supportEmail = (st?['support_email'] as String?) ?? '';
      promoActive = (st?['promo_active'] as bool?) ?? true;
      promoTitle = (st?['promo_title'] as String?) ?? promoTitle;
      promoText = (st?['promo_text'] as String?) ?? promoText;
      promoEmoji = (st?['promo_emoji'] as String?) ?? promoEmoji;
      categories = c.map(FoodCategory.fromMap).toList();
      sellers = s.map(SellerProfile.fromMap).toList();
      foods = f.map(FoodItem.fromMap).where((x) => x.seller?.status == ApprovalStatus.approved).toList();
      favFood
        ..clear()
        ..addAll(fav.where((r) => r['kind'] == 'food').map((r) => r['target_id'] as String));
      favSeller
        ..clear()
        ..addAll(fav.where((r) => r['kind'] == 'seller').map((r) => r['target_id'] as String));
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    loading = false;
    notifyListeners();
  }

  /// Latest visible reviews of a chef (shown on the storefront).
  Future<List<Review>> reviewsFor(String sellerId) async {
    final r = await supabase.from('reviews').select().eq('seller_id', sellerId).eq('moderation_status', 'visible').order('created_at', ascending: false).limit(10);
    return r.map(Review.fromMap).toList();
  }

  SellerProfile? sellerById(String id) {
    for (final s in sellers) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Portions left today for a limited item, or null when the chef set no limit.
  int? leftOf(FoodItem f) => f.dailyLimit == null ? null : (_left[f.id] ?? f.dailyLimit);
  bool soldOut(FoodItem f) => leftOf(f) == 0;

  FoodItem? foodById(String id) {
    for (final f in foods) {
      if (f.id == id) return f;
    }
    return null;
  }

  FoodCategory? categoryById(String? id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<FoodItem> foodsOf(String sellerId) => foods.where((f) => f.sellerId == sellerId).toList();
  List<FoodItem> foodsIn(String categoryId) => foods.where((f) => f.categoryId == categoryId).toList();

  /// Popular = best rated sellers' food first.
  List<FoodItem> get popular {
    final list = [...foods];
    list.sort((a, b) => (b.seller?.rating ?? 0).compareTo(a.seller?.rating ?? 0));
    return list.take(12).toList();
  }

  /// Search by food name, seller/business name and category name.
  List<FoodItem> searchFood(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return foods;
    return foods.where((f) => f.name.toLowerCase().contains(s) || (f.seller?.businessName.toLowerCase().contains(s) ?? false) || (categoryById(f.categoryId)?.name.toLowerCase().contains(s) ?? false)).toList();
  }

  List<SellerProfile> searchSellers(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return sellers;
    return sellers.where((x) => x.businessName.toLowerCase().contains(s) || x.categories.any((c) => c.toLowerCase().contains(s))).toList();
  }

  Future<List<DeliveryZone>> zonesFor(String sellerId, {bool refresh = false}) async {
    if (!refresh && _zones.containsKey(sellerId)) return _zones[sellerId]!;
    final rows = await supabase.from('seller_delivery_zones').select().eq('seller_id', sellerId).eq('active', true).order('fee', ascending: true);
    return _zones[sellerId] = rows.map(DeliveryZone.fromMap).toList();
  }

  bool isFav(String kind, String id) => kind == 'food' ? favFood.contains(id) : favSeller.contains(id);

  Future<String?> toggleFav(String kind, String id) async {
    final me = _userId;
    if (me == null) return 'Please sign in';
    final set = kind == 'food' ? favFood : favSeller;
    final had = set.contains(id);
    had ? set.remove(id) : set.add(id);
    notifyListeners();
    try {
      if (had) {
        await supabase.from('favourites').delete().eq('customer_id', me).eq('kind', kind).eq('target_id', id);
      } else {
        await supabase.from('favourites').insert({'customer_id': me, 'kind': kind, 'target_id': id});
      }
      return null;
    } catch (e) {
      had ? set.add(id) : set.remove(id);
      notifyListeners();
      return friendlyError(e);
    }
  }
}

class CartLine {
  final FoodItem food;
  int quantity;
  CartLine(this.food, this.quantity);
}

/// The cart lives on the phone. One cart = one seller.
class CartViewModel extends ChangeNotifier {
  String? _userId;
  String? sellerId;
  String sellerName = '';
  final Map<String, CartLine> _lines = {};

  /// A new person signing in starts with an empty cart.
  void bindUser(String? userId) {
    if (userId == _userId) return;
    _userId = userId;
    if (_lines.isNotEmpty) Future.microtask(clear);
  }

  List<CartLine> get lines => _lines.values.toList();
  bool get isEmpty => _lines.isEmpty;
  int get count => _lines.values.fold(0, (s, l) => s + l.quantity);
  num get subtotal => _lines.values.fold<num>(0, (s, l) => s + l.food.price * l.quantity);
  int quantityOf(String foodId) => _lines[foodId]?.quantity ?? 0;

  /// Returns false when the cart belongs to another seller (the screen then asks to clear it).
  bool add(FoodItem f, {int qty = 1}) {
    if (sellerId != null && sellerId != f.sellerId && _lines.isNotEmpty) return false;
    sellerId = f.sellerId;
    sellerName = f.seller?.businessName ?? sellerName;
    final line = _lines[f.id];
    if (line == null) {
      _lines[f.id] = CartLine(f, qty);
    } else {
      line.quantity = (line.quantity + qty).clamp(1, 50);
    }
    notifyListeners();
    return true;
  }

  /// Fills the cart again from an old order. Returns how many different items could be added.
  int reorder(Order o, CatalogViewModel cat) {
    clear();
    var added = 0;
    for (final i in o.items) {
      final f = i.foodItemId == null ? null : cat.foodById(i.foodItemId!);
      if (f == null || cat.soldOut(f)) continue;
      if (add(f, qty: i.quantity.clamp(1, 50))) added++;
    }
    return added;
  }

  void clearAndAdd(FoodItem f, {int qty = 1}) {
    clear();
    add(f, qty: qty);
  }

  void increase(String foodId) {
    final l = _lines[foodId];
    if (l != null && l.quantity < 50) {
      l.quantity++;
      notifyListeners();
    }
  }

  void decrease(String foodId) {
    final l = _lines[foodId];
    if (l == null) return;
    if (l.quantity <= 1) {
      remove(foodId);
    } else {
      l.quantity--;
      notifyListeners();
    }
  }

  void remove(String foodId) {
    _lines.remove(foodId);
    if (_lines.isEmpty) {
      sellerId = null;
      sellerName = '';
    }
    notifyListeners();
  }

  void clear() {
    _lines.clear();
    sellerId = null;
    sellerName = '';
    notifyListeners();
  }
}

/// The customer's orders (live), placing an order, cancelling, and which ones were reviewed.
class CustomerOrdersViewModel extends ChangeNotifier {
  List<Order> orders = [];
  final Set<String> reviewed = {};
  bool loading = false;
  String? error;
  String? _userId;
  RealtimeChannel? _channel;

  List<Order> get active => orders.where((o) => o.status.isActive).toList();
  List<Order> get past => orders.where((o) => !o.status.isActive).toList();

  Order? byId(String id) {
    for (final o in orders) {
      if (o.id == id) return o;
    }
    return null;
  }

  void bindUser(String? userId, {required bool isCustomer}) {
    final key = isCustomer ? userId : null;
    if (key == _userId) return;
    _userId = key;
    Future.microtask(() {
      _channel?.unsubscribe();
      _channel = null;
      orders = [];
      reviewed.clear();
      notifyListeners();
      if (key != null) {
        load();
        _channel = supabase
            .channel('cust-orders-$key')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'orders',
              filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'customer_id', value: key),
              callback: (_) => load(silent: true),
            )
            .subscribe();
      }
    });
  }

  Future<void> load({bool silent = false}) async {
    if (_userId == null) return;
    if (!silent) {
      loading = true;
      notifyListeners();
    }
    try {
      final rows = await supabase.from('orders').select(orderSelect).eq('customer_id', _userId!).order('created_at', ascending: false).limit(100);
      orders = rows.map(Order.fromMap).toList();
      final rv = await supabase.from('reviews').select('order_id').eq('customer_id', _userId!);
      reviewed
        ..clear()
        ..addAll(rv.map((r) => r['order_id'] as String));
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    loading = false;
    notifyListeners();
  }

  /// Returns the new order, or throws a friendly message string via [PlaceResult].
  Future<PlaceResult> place({
    required String sellerId,
    required bool delivery,
    required List<CartLine> lines,
    CustomerAddress? address,
    String? zoneId,
    String notes = '',
    DateTime? scheduledFor,
    String? promo,
  }) async {
    try {
      final res = await supabase.rpc('create_order', params: {
        'p_seller_id': sellerId,
        'p_fulfilment': delivery ? 'delivery' : 'pickup',
        'p_items': [for (final l in lines) {'food_item_id': l.food.id, 'quantity': l.quantity}],
        'p_address': delivery ? address?.toSnapshot() : null,
        'p_zone_id': delivery ? zoneId : null,
        'p_notes': notes.trim(),
        'p_scheduled': scheduledFor?.toUtc().toIso8601String(),
        'p_promo': (promo ?? '').trim().isEmpty ? null : promo!.trim(),
      });
      await load(silent: true);
      return PlaceResult(orderId: (res as Map)['id'] as String, number: (res['order_no'] as num).toInt());
    } catch (e) {
      return PlaceResult(error: friendlyError(e));
    }
  }

  /// Asks the server how much a promo code takes off. Returns (discount, null) or (null, message).
  Future<(num?, String?)> checkPromo(String code, num subtotal) async {
    try {
      final r = await supabase.rpc('check_promo', params: {'p_code': code.trim(), 'p_subtotal': subtotal});
      return (toNum(r), null);
    } catch (e) {
      return (null, friendlyError(e));
    }
  }

  Future<String?> cancel(Order o) async {
    try {
      await supabase.rpc('set_order_status', params: {'p_order_id': o.id, 'p_status': 'cancelled', 'p_reason': 'Cancelled by customer'});
      await load(silent: true);
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> review(Order o, int rating, String text, {PickedMedia? photo}) async {
    try {
      final photoPath = photo == null ? null : await uploadMedia(photo, 'review');
      await supabase.rpc('submit_review', params: {'p_order_id': o.id, 'p_rating': rating, 'p_text': text.trim(), 'p_photo': photoPath});
      reviewed.add(o.id);
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> report(String targetType, String? targetId, String reason, String details) async {
    try {
      await supabase.from('reports').insert({'reporter_id': _userId, 'target_type': targetType, 'target_id': targetId, 'reason': reason, 'details': details.trim()});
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

class PlaceResult {
  final String? orderId;
  final int? number;
  final String? error;
  const PlaceResult({this.orderId, this.number, this.error});
  bool get ok => error == null;
}

/// Saved delivery addresses.
class AddressesViewModel extends ChangeNotifier {
  List<CustomerAddress> addresses = [];
  bool loading = false;
  String? _userId;

  CustomerAddress? get defaultAddress {
    for (final a in addresses) {
      if (a.isDefault) return a;
    }
    return addresses.isEmpty ? null : addresses.first;
  }

  void bindUser(String? userId, {required bool isCustomer}) {
    final key = isCustomer ? userId : null;
    if (key == _userId) return;
    _userId = key;
    Future.microtask(() {
      addresses = [];
      notifyListeners();
      if (key != null) load();
    });
  }

  Future<void> load() async {
    if (_userId == null) return;
    loading = true;
    notifyListeners();
    try {
      final rows = await supabase.from('customer_addresses').select().order('is_default', ascending: false);
      addresses = rows.map(CustomerAddress.fromMap).toList();
    } catch (_) {}
    loading = false;
    notifyListeners();
  }

  Future<String?> save({String? id, required String label, required String text, required String neighbourhood, required String landmark, required bool makeDefault, double? lat, double? lng}) async {
    try {
      if (makeDefault || addresses.isEmpty) {
        await supabase.from('customer_addresses').update({'is_default': false}).eq('customer_id', _userId!);
      }
      final data = {'customer_id': _userId, 'label': label, 'address_text': text.trim(), 'neighbourhood': neighbourhood.trim(), 'landmark': landmark.trim(), 'is_default': makeDefault || addresses.isEmpty, 'lat': lat, 'lng': lng};
      if (id == null) {
        await supabase.from('customer_addresses').insert(data);
      } else {
        await supabase.from('customer_addresses').update(data).eq('id', id);
      }
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> remove(CustomerAddress a) async {
    try {
      await supabase.from('customer_addresses').delete().eq('id', a.id);
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }
}
