import 'package:flutter_test/flutter_test.dart';
import 'package:home_crave/features/admin/viewmodels/admin_view_model.dart';
import 'package:home_crave/features/common/models/models.dart';

void main() {
  test('a food item reads its daily portion limit', () {
    final f = FoodItem.fromMap({'id': 'f1', 'seller_id': 's1', 'name': 'Biryani', 'price': 300, 'daily_limit': 10});
    expect(f.dailyLimit, 10);
    final g = FoodItem.fromMap({'id': 'f2', 'seller_id': 's1', 'name': 'Tea', 'price': 50});
    expect(g.dailyLimit, isNull);
  });

  test('an order reads schedule, discount and promo code', () {
    final o = Order.fromMap({
      'id': 'o1', 'order_no': 1001, 'customer_id': 'c', 'seller_id': 's', 'status': 'pending', 'fulfilment': 'pickup',
      'food_subtotal': 500, 'delivery_fee': 0, 'total': 450, 'commission_rate_snapshot': 10, 'commission_amount': 45,
      'created_at': '2026-11-30T08:00:00Z', 'scheduled_for': '2026-12-01T08:00:00Z', 'discount': 50, 'promo_code': 'TEST10',
      'order_items': [{'food_item_id': 'f1', 'item_name_snapshot': 'Noodles', 'unit_price_snapshot': 500, 'quantity': 1, 'line_total': 500}],
    });
    expect(o.scheduledFor, isNotNull);
    expect(o.discount, 50);
    expect(o.promoCode, 'TEST10');
    expect(o.items.first.foodItemId, 'f1');
  });

  test('a review reads its photo and the chef reply', () {
    final r = Review.fromMap({'id': 'r1', 'order_id': 'o1', 'seller_id': 's1', 'rating': 5, 'created_at': '2026-11-30T08:00:00Z', 'photo_path': 'u/review/1.jpg', 'seller_reply': 'Thank you!'});
    expect(r.photoPath, 'u/review/1.jpg');
    expect(r.sellerReply, 'Thank you!');
  });

  test('a seller can be verified', () {
    final s = SellerProfile.fromMap({'id': 's1', 'user_id': 'u1', 'business_name': 'Amna', 'verified': true});
    expect(s.verified, isTrue);
    expect(SellerProfile.fromMap({'id': 's2', 'user_id': 'u2', 'business_name': 'B'}).verified, isFalse);
  });

  test('a promo code describes its discount', () {
    expect(PromoRow.fromMap({'code': 'WELCOME10', 'percent_off': 10, 'min_order': 0, 'active': true}).offText, '10% off');
    expect(PromoRow.fromMap({'code': 'RS100', 'amount_off': 100, 'min_order': 500, 'active': true}).offText, 'Rs. 100 off');
  });
}
