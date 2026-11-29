import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_client.dart';
import '../../../core/utils/error_text.dart';
import '../../common/models/models.dart';
import '../../seller/viewmodels/seller_view_models.dart' show orderSelect;

/// A seller business plus the person who owns it (for the admin lists).
class AdminSeller {
  final SellerProfile profile;
  final String ownerName;
  final String ownerPhone;
  final String ownerEmail;
  final DateTime createdAt;
  const AdminSeller({required this.profile, required this.ownerName, required this.ownerPhone, required this.ownerEmail, required this.createdAt});

  factory AdminSeller.fromMap(Map<String, dynamic> m) {
    final p = (m['profiles'] as Map?) ?? const {};
    return AdminSeller(
      profile: SellerProfile.fromMap(m),
      ownerName: (p['full_name'] as String?) ?? '',
      ownerPhone: (p['phone'] as String?) ?? '',
      ownerEmail: (p['email'] as String?) ?? '',
      createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
    );
  }
}

class AppSettingsRow {
  final num commission;
  final String supportPhone;
  final String supportEmail;
  final String city;
  final bool sellerSignupOpen;
  final bool orderingOpen;
  final bool promoActive;
  final String promoTitle;
  final String promoText;
  final String promoEmoji;
  const AppSettingsRow({required this.commission, required this.supportPhone, required this.supportEmail, required this.city, required this.sellerSignupOpen, required this.orderingOpen, required this.promoActive, required this.promoTitle, required this.promoText, required this.promoEmoji});
  factory AppSettingsRow.fromMap(Map<String, dynamic> m) => AppSettingsRow(
        commission: (m['commission_percent'] as num?) ?? 10,
        supportPhone: (m['support_phone'] as String?) ?? '',
        supportEmail: (m['support_email'] as String?) ?? '',
        city: (m['launch_city'] as String?) ?? 'Pir Mahal',
        sellerSignupOpen: (m['seller_signup_open'] as bool?) ?? true,
        orderingOpen: (m['ordering_open'] as bool?) ?? true,
        promoActive: (m['promo_active'] as bool?) ?? true,
        promoTitle: (m['promo_title'] as String?) ?? '',
        promoText: (m['promo_text'] as String?) ?? '',
        promoEmoji: (m['promo_emoji'] as String?) ?? '',
      );
}

class PromoRow {
  final String code;
  final int? percent;
  final num? amount;
  final num minOrder;
  final int? maxUses;
  final bool active;
  const PromoRow({required this.code, this.percent, this.amount, required this.minOrder, this.maxUses, required this.active});
  factory PromoRow.fromMap(Map<String, dynamic> m) => PromoRow(
        code: m['code'] as String,
        percent: (m['percent_off'] as num?)?.toInt(),
        amount: m['amount_off'] as num?,
        minOrder: (m['min_order'] as num?) ?? 0,
        maxUses: (m['max_uses'] as num?)?.toInt(),
        active: (m['active'] as bool?) ?? true,
      );
  String get offText => percent != null ? '$percent% off' : 'Rs. ${amount?.toStringAsFixed(0)} off';
}

/// Everything the admin console needs. Each screen asks for what it shows.
class AdminViewModel extends ChangeNotifier {
  String? _userId;
  RealtimeChannel? _channel;

  Map<String, dynamic> stats = {};
  List<AdminSeller> sellers = [];
  List<CustomerRow> customers = [];
  List<Order> orders = [];
  List<FoodCategory> categories = [];
  List<CommissionBalance> balances = [];
  List<ReportRow> reports = [];
  List<Review> reviews = [];
  List<PromoRow> promos = [];
  AppSettingsRow? settings;
  bool loading = false;
  String? error;

  int get pendingSellers => sellers.where((s) => s.profile.status == ApprovalStatus.submitted || s.profile.status == ApprovalStatus.underReview).length;

  AdminSeller? sellerById(String id) {
    for (final s in sellers) {
      if (s.profile.id == id) return s;
    }
    return null;
  }

  void bindUser(String? userId, {required bool isAdmin}) {
    final key = isAdmin ? userId : null;
    if (key == _userId) return;
    _userId = key;
    Future.microtask(() {
      _channel?.unsubscribe();
      _channel = null;
      if (key == null) {
        stats = {};
        sellers = [];
        customers = [];
        orders = [];
        notifyListeners();
        return;
      }
      loadAll();
      _channel = supabase
          .channel('admin-watch')
          .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'seller_profiles', callback: (_) => loadSellers(silent: true))
          .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'orders', callback: (_) => loadOrders(silent: true))
          .subscribe();
    });
  }

  Future<void> loadAll() async {
    loading = true;
    notifyListeners();
    await Future.wait([loadStats(), loadSellers(silent: true), loadCategories(), loadSettings()]);
    loading = false;
    notifyListeners();
  }

  Future<T?> _guard<T>(Future<T> Function() f) async {
    try {
      final r = await f();
      error = null;
      return r;
    } catch (e) {
      error = friendlyError(e);
      return null;
    }
  }

  Future<void> loadStats() async {
    final r = await _guard(() => supabase.rpc('admin_stats'));
    if (r is Map) stats = Map<String, dynamic>.from(r);
    notifyListeners();
  }

  Future<void> loadSellers({bool silent = false}) async {
    if (!silent) {
      loading = true;
      notifyListeners();
    }
    final rows = await _guard(() => supabase.from('seller_profiles').select('*, profiles(full_name, phone, email)').order('created_at', ascending: false));
    if (rows != null) sellers = rows.map(AdminSeller.fromMap).toList();
    loading = false;
    notifyListeners();
    loadStats();
  }

  Future<void> loadCustomers() async {
    loading = true;
    notifyListeners();
    final rows = await _guard(() => supabase.from('profiles').select().eq('role', 'customer').order('created_at', ascending: false).limit(300));
    if (rows != null) customers = rows.map(CustomerRow.fromMap).toList();
    loading = false;
    notifyListeners();
  }

  Future<void> loadOrders({bool silent = false}) async {
    if (!silent) {
      loading = true;
      notifyListeners();
    }
    final rows = await _guard(() => supabase.from('orders').select(orderSelect).order('created_at', ascending: false).limit(150));
    if (rows != null) orders = rows.map(Order.fromMap).toList();
    loading = false;
    notifyListeners();
  }

  Future<void> loadCategories() async {
    final rows = await _guard(() => supabase.from('categories').select().order('display_order', ascending: true));
    if (rows != null) categories = rows.map(FoodCategory.fromMap).toList();
    notifyListeners();
  }

  Future<void> loadPromos() async {
    final rows = await _guard(() => supabase.from('promo_codes').select().order('created_at', ascending: false));
    if (rows != null) promos = rows.map(PromoRow.fromMap).toList();
    notifyListeners();
  }

  Future<void> loadBalances() async {
    loading = true;
    notifyListeners();
    final rows = await _guard(() => supabase.rpc('commission_balances'));
    if (rows is List) balances = rows.map((r) => CommissionBalance.fromMap(r as Map<String, dynamic>)).toList();
    loading = false;
    notifyListeners();
  }

  Future<void> loadReports() async {
    loading = true;
    notifyListeners();
    final rows = await _guard(() => supabase.from('reports').select().order('created_at', ascending: false).limit(100));
    if (rows != null) reports = rows.map(ReportRow.fromMap).toList();
    loading = false;
    notifyListeners();
  }

  Future<void> loadSettings() async {
    final row = await _guard(() => supabase.from('app_settings').select().eq('id', 1).single());
    if (row != null) settings = AppSettingsRow.fromMap(row);
    notifyListeners();
  }

  // ---- actions: each returns an error message or null ----

  Future<String?> _act(Future<dynamic> Function() f, {List<Future<void> Function()> reload = const []}) async {
    try {
      await f();
      for (final r in reload) {
        await r();
      }
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> reviewSeller(String sellerId, ApprovalStatus status, String note) => _act(
        () => supabase.rpc('review_seller_application', params: {'p_seller_id': sellerId, 'p_status': status.db, 'p_note': note}),
        reload: [() => loadSellers(silent: true)],
      );

  Future<String?> setVerified(String sellerId, bool v) => _act(() => supabase.rpc('set_seller_verified', params: {'p_seller_id': sellerId, 'p_verified': v}), reload: [() => loadSellers(silent: true)]);

  Future<String?> setSuspension(String sellerId, bool suspend) =>
      _act(() => supabase.rpc('set_seller_suspension', params: {'p_seller_id': sellerId, 'p_suspend': suspend}), reload: [() => loadSellers(silent: true)]);

  Future<String?> setAccountStatus(String userId, bool suspend) =>
      _act(() => supabase.rpc('set_account_status', params: {'p_user_id': userId, 'p_status': suspend ? 'suspended' : 'active'}), reload: [loadCustomers]);

  Future<String?> saveCategory({String? id, required String name, required String emoji, required bool active}) => _act(() async {
        if (id == null) {
          final next = categories.isEmpty ? 1 : categories.map((c) => c.order).reduce((a, b) => a > b ? a : b) + 1;
          await supabase.from('categories').insert({'name': name.trim(), 'emoji': emoji.trim(), 'active': active, 'display_order': next});
        } else {
          await supabase.from('categories').update({'name': name.trim(), 'emoji': emoji.trim(), 'active': active}).eq('id', id);
        }
      }, reload: [loadCategories]);

  Future<String?> setCategoryActive(FoodCategory c, bool v) => _act(() => supabase.from('categories').update({'active': v}).eq('id', c.id), reload: [loadCategories]);

  Future<String?> moveCategory(int index, int delta) async {
    final to = index + delta;
    if (to < 0 || to >= categories.length) return null;
    final a = categories[index], b = categories[to];
    return _act(() async {
      await supabase.from('categories').update({'display_order': b.order}).eq('id', a.id);
      await supabase.from('categories').update({'display_order': a.order}).eq('id', b.id);
    }, reload: [loadCategories]);
  }

  Future<String?> addPromo({required String code, int? percent, num? amount, required num minOrder, int? maxUses}) => _act(
        () => supabase.from('promo_codes').insert({'code': code.trim().toUpperCase(), 'percent_off': percent, 'amount_off': amount, 'min_order': minOrder, 'max_uses': maxUses}),
        reload: [loadPromos],
      );

  Future<String?> setPromoActive(PromoRow p, bool v) => _act(() => supabase.from('promo_codes').update({'active': v}).eq('code', p.code), reload: [loadPromos]);

  Future<String?> deletePromo(PromoRow p) => _act(() => supabase.from('promo_codes').delete().eq('code', p.code), reload: [loadPromos]);

  Future<String?> recordSettlement(String sellerId, num amount, DateTime date, String note) => _act(
        () => supabase.rpc('record_settlement', params: {'p_seller_id': sellerId, 'p_amount': amount, 'p_date': date.toIso8601String().substring(0, 10), 'p_note': note}),
        reload: [loadBalances, loadStats],
      );

  Future<String?> saveSettings({required num commission, required String phone, required String email, required String city, required bool signupOpen, required bool orderingOpen, required bool promoActive, required String promoTitle, required String promoText, required String promoEmoji}) => _act(
        () => supabase.from('app_settings').update({
          'commission_percent': commission,
          'support_phone': phone.trim(),
          'support_email': email.trim(),
          'launch_city': city.trim(),
          'seller_signup_open': signupOpen,
          'ordering_open': orderingOpen,
          'promo_active': promoActive,
          'promo_title': promoTitle.trim(),
          'promo_text': promoText.trim(),
          'promo_emoji': promoEmoji.trim(),
        }).eq('id', 1),
        reload: [loadSettings],
      );

  Future<void> loadReviews() async {
    loading = true;
    notifyListeners();
    final rows = await _guard(() => supabase.from('reviews').select('*, orders(customer_name), seller_profiles(business_name)').order('created_at', ascending: false).limit(150));
    if (rows != null) reviews = rows.map(Review.fromMap).toList();
    loading = false;
    notifyListeners();
  }

  Future<String?> moderateReview(String id, String status) => _act(() => supabase.rpc('moderate_review', params: {'p_review_id': id, 'p_status': status}), reload: [loadReviews]);

  Future<String?> resolveReport(String id, String status) => _act(() => supabase.rpc('resolve_report', params: {'p_id': id, 'p_status': status}), reload: [loadReports]);

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }
}
