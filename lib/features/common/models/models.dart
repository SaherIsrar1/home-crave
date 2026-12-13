import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/widgets/small_widgets.dart';

// ---------------------------------------------------------------- order status

enum OrderStatus {
  pending('pending', 'Pending', Tone.warn),
  accepted('accepted', 'Accepted', Tone.terra),
  preparing('preparing', 'Preparing', Tone.terra),
  readyForPickup('ready_for_pickup', 'Ready for Pickup', Tone.green),
  outForDelivery('out_for_delivery', 'Out for Delivery', Tone.terra),
  completed('completed', 'Completed', Tone.green),
  rejected('rejected', 'Rejected', Tone.error),
  cancelled('cancelled', 'Cancelled', Tone.gray);

  final String db;
  final String label;
  final Tone tone;
  const OrderStatus(this.db, this.label, this.tone);

  static OrderStatus from(String v) => values.firstWhere((s) => s.db == v, orElse: () => pending);
  bool get isActive => !const {completed, rejected, cancelled}.contains(this);
}

enum ApprovalStatus {
  submitted('submitted', 'Submitted', Tone.warn),
  underReview('under_review', 'Under Review', Tone.terra),
  approved('approved', 'Approved', Tone.green),
  rejected('rejected', 'Rejected', Tone.error),
  suspended('suspended', 'Suspended', Tone.error);

  final String db;
  final String label;
  final Tone tone;
  const ApprovalStatus(this.db, this.label, this.tone);
  static ApprovalStatus from(String v) => values.firstWhere((s) => s.db == v, orElse: () => submitted);
}

// ---------------------------------------------------------------- catalog

class FoodCategory {
  final String id;
  final String name;
  final String emoji;
  final bool active;
  final int order;
  const FoodCategory({required this.id, required this.name, required this.emoji, required this.active, required this.order});
  factory FoodCategory.fromMap(Map<String, dynamic> m) => FoodCategory(
        id: m['id'] as String,
        name: m['name'] as String,
        emoji: (m['emoji'] as String?) ?? '',
        active: (m['active'] as bool?) ?? true,
        order: (m['display_order'] as num?)?.toInt() ?? 0,
      );
}

class SellerProfile {
  final String id;
  final String userId;
  final String businessName;
  final String description;
  final String address;
  final String neighbourhood;
  final String? profilePath;
  final String? coverPath;
  final List<String> categories;
  final ApprovalStatus status;
  final bool isOpen;
  final String opensAt;
  final String closesAt;
  final bool deliveryEnabled;
  final bool pickupEnabled;
  final double maxRadiusKm;
  final double rating;
  final int ratingCount;
  final double? lat;
  final double? lng;
  final bool verified;

  const SellerProfile({
    required this.id,
    required this.userId,
    required this.businessName,
    required this.description,
    required this.address,
    required this.neighbourhood,
    required this.profilePath,
    required this.coverPath,
    required this.categories,
    required this.status,
    required this.isOpen,
    required this.opensAt,
    required this.closesAt,
    required this.deliveryEnabled,
    required this.pickupEnabled,
    required this.maxRadiusKm,
    required this.rating,
    required this.ratingCount,
    this.lat,
    this.lng,
    this.verified = false,
  });

  factory SellerProfile.fromMap(Map<String, dynamic> m) => SellerProfile(
        id: m['id'] as String,
        userId: m['user_id'] as String,
        businessName: (m['business_name'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        address: (m['address'] as String?) ?? '',
        neighbourhood: (m['neighbourhood'] as String?) ?? '',
        profilePath: m['profile_path'] as String?,
        coverPath: m['cover_path'] as String?,
        categories: ((m['categories'] as List?) ?? const []).map((e) => '$e').toList(),
        status: ApprovalStatus.from((m['approval_status'] as String?) ?? 'submitted'),
        isOpen: (m['open_status'] as bool?) ?? true,
        opensAt: _hm(m['opens_at']),
        closesAt: _hm(m['closes_at']),
        deliveryEnabled: (m['delivery_enabled'] as bool?) ?? true,
        pickupEnabled: (m['pickup_enabled'] as bool?) ?? true,
        maxRadiusKm: toNum(m['max_radius_km']).toDouble(),
        rating: toNum(m['rating_avg']).toDouble(),
        ratingCount: toNum(m['rating_count']).toInt(),
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        verified: (m['verified'] as bool?) ?? false,
      );

  bool get hasLocation => lat != null && lng != null;

  /// Open right now = the storefront switch is on AND the time is inside the opening hours.
  /// Pakistan time (UTC+5) is used on every phone so the app agrees with the server.
  bool isOpenAt(DateTime nowUtc) {
    if (!isOpen || opensAt.length < 5 || closesAt.length < 5) return isOpen;
    final pk = nowUtc.toUtc().add(const Duration(hours: 5));
    final t = pk.hour * 60 + pk.minute;
    int mins(String hm) => (int.tryParse(hm.substring(0, 2)) ?? 0) * 60 + (int.tryParse(hm.substring(3, 5)) ?? 0);
    final o = mins(opensAt), c = mins(closesAt);
    return o <= c ? (t >= o && t <= c) : (t >= o || t <= c);
  }

  bool get openNow => isOpenAt(DateTime.now());

  static String _hm(dynamic v) => v == null ? '' : '$v'.substring(0, 5);

  String get hours => '${_pretty(opensAt)} - ${_pretty(closesAt)}';
  static String _pretty(String hm) {
    if (hm.length < 5) return hm;
    final h = int.tryParse(hm.substring(0, 2)) ?? 0;
    final m = hm.substring(3, 5);
    final suffix = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:$m $suffix';
  }
}

class FoodItem {
  final String id;
  final String sellerId;
  final String? categoryId;
  final String name;
  final String description;
  final num price;
  final String? imagePath;
  final String? videoPath;
  final bool available;
  final int? dailyLimit;
  final SellerProfile? seller;

  const FoodItem({
    required this.id,
    required this.sellerId,
    required this.categoryId,
    required this.name,
    required this.description,
    required this.price,
    required this.imagePath,
    required this.videoPath,
    required this.available,
    this.dailyLimit,
    this.seller,
  });

  factory FoodItem.fromMap(Map<String, dynamic> m) => FoodItem(
        id: m['id'] as String,
        sellerId: m['seller_id'] as String,
        categoryId: m['category_id'] as String?,
        name: (m['name'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        price: toNum(m['price']),
        imagePath: m['image_path'] as String?,
        videoPath: m['video_path'] as String?,
        available: (m['is_available'] as bool?) ?? true,
        dailyLimit: (m['daily_limit'] as num?)?.toInt(),
        seller: m['seller_profiles'] is Map<String, dynamic> ? SellerProfile.fromMap(m['seller_profiles'] as Map<String, dynamic>) : null,
      );
}

class DeliveryZone {
  final String id;
  final String sellerId;
  final String name;
  final String areas;
  final num fee;
  final bool active;
  const DeliveryZone({required this.id, required this.sellerId, required this.name, required this.areas, required this.fee, required this.active});
  factory DeliveryZone.fromMap(Map<String, dynamic> m) => DeliveryZone(
        id: m['id'] as String,
        sellerId: m['seller_id'] as String,
        name: (m['zone_name'] as String?) ?? '',
        areas: (m['areas'] as String?) ?? '',
        fee: toNum(m['fee']),
        active: (m['active'] as bool?) ?? true,
      );
}

class CustomerAddress {
  final String id;
  final String label;
  final String text;
  final String neighbourhood;
  final String landmark;
  final bool isDefault;
  final double? lat;
  final double? lng;
  const CustomerAddress({required this.id, required this.label, required this.text, required this.neighbourhood, required this.landmark, required this.isDefault, this.lat, this.lng});
  bool get hasLocation => lat != null && lng != null;
  factory CustomerAddress.fromMap(Map<String, dynamic> m) => CustomerAddress(
        id: m['id'] as String,
        label: (m['label'] as String?) ?? 'Home',
        text: (m['address_text'] as String?) ?? '',
        neighbourhood: (m['neighbourhood'] as String?) ?? '',
        landmark: (m['landmark'] as String?) ?? '',
        isDefault: (m['is_default'] as bool?) ?? false,
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
      );
  Map<String, dynamic> toSnapshot() => {'label': label, 'address_text': text, 'neighbourhood': neighbourhood, 'landmark': landmark, if (hasLocation) ...{'lat': lat, 'lng': lng}};
}

// ---------------------------------------------------------------- orders

class OrderItem {
  final String? foodItemId;
  final String name;
  final num unitPrice;
  final int quantity;
  final num lineTotal;
  const OrderItem({this.foodItemId, required this.name, required this.unitPrice, required this.quantity, required this.lineTotal});
  factory OrderItem.fromMap(Map<String, dynamic> m) => OrderItem(
        foodItemId: m['food_item_id'] as String?,
        name: (m['item_name_snapshot'] as String?) ?? '',
        unitPrice: toNum(m['unit_price_snapshot']),
        quantity: toNum(m['quantity']).toInt(),
        lineTotal: toNum(m['line_total']),
      );
}

class HistoryEntry {
  final OrderStatus status;
  final DateTime at;
  const HistoryEntry(this.status, this.at);
}

class Order {
  final String id;
  final int number;
  final String customerId;
  final String sellerId;
  final OrderStatus status;
  final bool isDelivery;
  final Map<String, dynamic>? address;
  final String zoneName;
  final String customerName;
  final String customerPhone;
  final String notes;
  final num subtotal;
  final num deliveryFee;
  final num total;
  final String paymentStatus;
  final num commissionRate;
  final num commission;
  final DateTime createdAt;
  final List<OrderItem> items;
  final List<HistoryEntry> history;
  final String sellerName;
  final String? conversationId;
  final DateTime? scheduledFor;
  final num discount;
  final String? promoCode;
  final String? riderId;
  final String riderName;
  final String riderPhone;

  const Order({
    required this.id,
    required this.number,
    required this.customerId,
    required this.sellerId,
    required this.status,
    required this.isDelivery,
    required this.address,
    required this.zoneName,
    required this.customerName,
    required this.customerPhone,
    required this.notes,
    required this.subtotal,
    required this.deliveryFee,
    required this.total,
    required this.paymentStatus,
    required this.commissionRate,
    required this.commission,
    required this.createdAt,
    required this.items,
    required this.history,
    required this.sellerName,
    required this.conversationId,
    this.scheduledFor,
    this.discount = 0,
    this.promoCode,
    this.riderId,
    this.riderName = '',
    this.riderPhone = '',
  });

  factory Order.fromMap(Map<String, dynamic> m) {
    final conv = m['conversations'];
    String? convId;
    if (conv is List && conv.isNotEmpty) convId = (conv.first as Map)['id'] as String?;
    if (conv is Map) convId = conv['id'] as String?;
    final hist = ((m['order_status_history'] as List?) ?? const [])
        .map((h) => HistoryEntry(OrderStatus.from(h['new_status'] as String), toDate(h['created_at'])))
        .toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    return Order(
      id: m['id'] as String,
      number: toNum(m['order_no']).toInt(),
      customerId: m['customer_id'] as String,
      sellerId: m['seller_id'] as String,
      status: OrderStatus.from(m['status'] as String),
      isDelivery: m['fulfilment'] == 'delivery',
      address: m['address_snapshot'] as Map<String, dynamic>?,
      zoneName: (m['zone_name'] as String?) ?? '',
      customerName: (m['customer_name'] as String?) ?? '',
      customerPhone: (m['customer_phone'] as String?) ?? '',
      notes: (m['notes'] as String?) ?? '',
      subtotal: toNum(m['food_subtotal']),
      deliveryFee: toNum(m['delivery_fee']),
      total: toNum(m['total']),
      paymentStatus: (m['payment_status'] as String?) ?? 'unpaid',
      commissionRate: toNum(m['commission_rate_snapshot']),
      commission: toNum(m['commission_amount']),
      createdAt: toDate(m['created_at']),
      items: ((m['order_items'] as List?) ?? const []).map((i) => OrderItem.fromMap(i as Map<String, dynamic>)).toList(),
      history: hist,
      sellerName: ((m['seller_profiles'] as Map?)?['business_name'] as String?) ?? '',
      conversationId: convId,
      scheduledFor: m['scheduled_for'] == null ? null : toDate(m['scheduled_for']),
      discount: toNum(m['discount']),
      promoCode: m['promo_code'] as String?,
      riderId: m['rider_id'] as String?,
      riderName: (m['rider_name'] as String?) ?? '',
      riderPhone: (m['rider_phone'] as String?) ?? '',
    );
  }

  String get itemsSummary => items.map((i) => '${i.quantity} x ${i.name}').join(', ');
  String get addressText {
    final a = address;
    if (a == null) return '';
    final parts = [a['address_text'], a['landmark']].where((e) => e != null && '$e'.isNotEmpty).join(', ');
    return parts;
  }

  DateTime? timeOf(OrderStatus s) {
    for (final h in history) {
      if (h.status == s) return h.at;
    }
    return null;
  }
}

// ---------------------------------------------------------------- misc rows

class AppNotification {
  final String id;
  final String type;
  final String title;
  final String body;
  final String? relatedId;
  final DateTime at;
  final bool unread;
  const AppNotification({required this.id, required this.type, required this.title, required this.body, required this.relatedId, required this.at, required this.unread});
  factory AppNotification.fromMap(Map<String, dynamic> m) => AppNotification(
        id: m['id'] as String,
        type: (m['type'] as String?) ?? '',
        title: (m['title'] as String?) ?? '',
        body: (m['body'] as String?) ?? '',
        relatedId: m['related_id'] as String?,
        at: toDate(m['created_at']),
        unread: !((m['is_read'] as bool?) ?? false),
      );

  IconData get icon {
    if (type == 'message') return Icons.chat_bubble_outline;
    if (type.contains('rejected') || type.contains('cancel')) return Icons.info_outline;
    if (type.contains('delivery')) return Icons.local_shipping_outlined;
    if (type.contains('completed') || type.contains('approved') || type.contains('accepted')) return Icons.check_circle_outline;
    if (type.contains('seller')) return Icons.storefront_outlined;
    if (type.contains('order')) return Icons.receipt_long_outlined;
    return Icons.notifications_none;
  }
}

class ChatMessage {
  final String id;
  final String senderId;
  final String text;
  final DateTime at;
  final DateTime? readAt; // set when the other person opened the chat ("seen")
  final String? replyToId;
  final String? replyPreview;
  final String? replySender;
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.at,
    this.readAt,
    this.replyToId,
    this.replyPreview,
    this.replySender,
  });
  factory ChatMessage.fromMap(Map<String, dynamic> m) => ChatMessage(
        id: m['id'] as String,
        senderId: m['sender_id'] as String,
        text: (m['message_text'] as String?) ?? '',
        at: toDate(m['created_at']),
        readAt: m['read_at'] == null ? null : toDate(m['read_at']),
        replyToId: m['reply_to'] as String?,
        replyPreview: m['reply_preview'] as String?,
        replySender: m['reply_sender'] as String?,
      );

  bool get isSeen => readAt != null;
  bool get isReply => replyToId != null && (replyPreview ?? '').isNotEmpty;
  String get previewText => text.length > 80 ? '${text.substring(0, 80)}…' : text;
}

class Review {
  final String id;
  final String orderId;
  final String sellerId;
  final int rating;
  final String text;
  final String status;
  final DateTime at;
  final String customerName;
  final String sellerName;
  final String? photoPath;
  final String? sellerReply;
  const Review({required this.id, required this.orderId, required this.sellerId, required this.rating, required this.text, required this.status, required this.at, this.customerName = '', this.sellerName = '', this.photoPath, this.sellerReply});
  factory Review.fromMap(Map<String, dynamic> m) => Review(
        id: m['id'] as String,
        orderId: m['order_id'] as String,
        sellerId: m['seller_id'] as String,
        rating: toNum(m['rating']).toInt(),
        text: (m['review_text'] as String?) ?? '',
        status: (m['moderation_status'] as String?) ?? 'visible',
        at: toDate(m['created_at']),
        customerName: ((m['orders'] as Map?)?['customer_name'] as String?) ?? '',
        sellerName: ((m['seller_profiles'] as Map?)?['business_name'] as String?) ?? '',
        photoPath: m['photo_path'] as String?,
        sellerReply: m['seller_reply'] as String?,
      );
}

class CommissionBalance {
  final String sellerId;
  final String name;
  final num accrued;
  final num settled;
  final num outstanding;
  const CommissionBalance({required this.sellerId, required this.name, required this.accrued, required this.settled, required this.outstanding});
  factory CommissionBalance.fromMap(Map<String, dynamic> m) => CommissionBalance(
        sellerId: m['seller_id'] as String,
        name: (m['business_name'] as String?) ?? '',
        accrued: toNum(m['accrued']),
        settled: toNum(m['settled']),
        outstanding: toNum(m['outstanding']),
      );
}

class LedgerEntry {
  final String orderId;
  final num amount;
  final bool settled;
  final DateTime at;
  final int orderNo;
  final num subtotal;
  const LedgerEntry({required this.orderId, required this.amount, required this.settled, required this.at, required this.orderNo, required this.subtotal});
  factory LedgerEntry.fromMap(Map<String, dynamic> m) => LedgerEntry(
        orderId: m['order_id'] as String,
        amount: toNum(m['commission_amount']),
        settled: m['status'] == 'settled',
        at: toDate(m['created_at']),
        orderNo: toNum((m['orders'] as Map?)?['order_no']).toInt(),
        subtotal: toNum((m['orders'] as Map?)?['food_subtotal']),
      );
}

class Settlement {
  final String id;
  final num amount;
  final DateTime date;
  final String note;
  const Settlement({required this.id, required this.amount, required this.date, required this.note});
  factory Settlement.fromMap(Map<String, dynamic> m) => Settlement(
        id: m['id'] as String,
        amount: toNum(m['amount']),
        date: DateTime.parse('${m['received_at']}'),
        note: (m['reference_note'] as String?) ?? '',
      );
}

class ReportRow {
  final String id;
  final String type;
  final String reason;
  final String details;
  final String status;
  final DateTime at;
  const ReportRow({required this.id, required this.type, required this.reason, required this.details, required this.status, required this.at});
  factory ReportRow.fromMap(Map<String, dynamic> m) => ReportRow(
        id: m['id'] as String,
        type: (m['target_type'] as String?) ?? '',
        reason: (m['reason'] as String?) ?? '',
        details: (m['details'] as String?) ?? '',
        status: (m['status'] as String?) ?? 'open',
        at: toDate(m['created_at']),
      );
}

class CustomerRow {
  final String id;
  final String name;
  final String phone;
  final String email;
  final bool suspended;
  const CustomerRow({required this.id, required this.name, required this.phone, required this.email, required this.suspended});
  factory CustomerRow.fromMap(Map<String, dynamic> m) => CustomerRow(
        id: m['id'] as String,
        name: (m['full_name'] as String?) ?? '',
        phone: (m['phone'] as String?) ?? '',
        email: (m['email'] as String?) ?? '',
        suspended: m['account_status'] == 'suspended',
      );
}
