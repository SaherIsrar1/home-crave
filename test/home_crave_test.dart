import 'package:flutter_test/flutter_test.dart';
import 'package:home_crave/core/utils/formatters.dart';
import 'package:home_crave/features/common/models/models.dart';
import 'package:home_crave/features/customer/viewmodels/customer_view_models.dart';

FoodItem food(String id, String sellerId, num price, {String seller = 'Ayesha'}) => FoodItem(
      id: id,
      sellerId: sellerId,
      categoryId: null,
      name: 'Food $id',
      description: '',
      price: price,
      imagePath: null,
      videoPath: null,
      available: true,
      seller: SellerProfile.fromMap({'id': sellerId, 'user_id': 'u$sellerId', 'business_name': seller, 'approval_status': 'approved'}),
    );

void main() {
  group('money and dates', () {
    test('rs() formats rupees with thousands separators', () {
      expect(rs(1130), 'Rs. 1,130');
      expect(rs(450), 'Rs. 450');
      expect(rs(99.5), 'Rs. 99.5');
    });

    test('initialOf handles empty names', () {
      expect(initialOf('  '), '?');
      expect(initialOf('ayesha'), 'A');
    });
  });

  group('cart: one cart = one seller', () {
    test('adds, increases and totals', () {
      final cart = CartViewModel();
      expect(cart.add(food('a', 's1', 450), qty: 2), isTrue);
      expect(cart.add(food('b', 's1', 60)), isTrue);
      expect(cart.count, 3);
      expect(cart.subtotal, 960);
      cart.increase('b');
      expect(cart.quantityOf('b'), 2);
      expect(cart.subtotal, 1020);
    });

    test('refuses food from a second seller until the cart is cleared', () {
      final cart = CartViewModel();
      cart.add(food('a', 's1', 450));
      expect(cart.add(food('x', 's2', 100, seller: 'Sana')), isFalse);
      expect(cart.count, 1);
      cart.clearAndAdd(food('x', 's2', 100, seller: 'Sana'));
      expect(cart.sellerId, 's2');
      expect(cart.count, 1);
    });

    test('removing the last item frees the cart for any seller', () {
      final cart = CartViewModel();
      cart.add(food('a', 's1', 450));
      cart.decrease('a');
      expect(cart.isEmpty, isTrue);
      expect(cart.sellerId, isNull);
      expect(cart.add(food('x', 's2', 100)), isTrue);
    });
  });

  group('order model', () {
    final map = {
      'id': 'o1',
      'order_no': 1042,
      'customer_id': 'c1',
      'seller_id': 's1',
      'status': 'out_for_delivery',
      'fulfilment': 'delivery',
      'address_snapshot': {'address_text': 'House 12', 'landmark': 'near mosque'},
      'zone_name': 'Nearby',
      'customer_name': 'Zain',
      'customer_phone': '0300',
      'notes': '',
      'food_subtotal': 1080,
      'delivery_fee': 50,
      'total': 1130,
      'payment_status': 'unpaid',
      'commission_rate_snapshot': 10,
      'commission_amount': 108,
      'created_at': '2026-11-28T10:00:00Z',
      'order_items': [
        {'item_name_snapshot': 'Biryani', 'unit_price_snapshot': 450, 'quantity': 2, 'line_total': 900},
        {'item_name_snapshot': 'Raita', 'unit_price_snapshot': 60, 'quantity': 1, 'line_total': 60},
      ],
      'order_status_history': [
        {'new_status': 'accepted', 'created_at': '2026-11-28T10:05:00Z'},
        {'new_status': 'pending', 'created_at': '2026-11-28T10:00:00Z'},
      ],
      'conversations': [
        {'id': 'conv1'}
      ],
      'seller_profiles': {'business_name': 'Ayesha'},
    };

    test('parses an order with items, history and chat', () {
      final o = Order.fromMap(map);
      expect(o.number, 1042);
      expect(o.status, OrderStatus.outForDelivery);
      expect(o.isDelivery, isTrue);
      expect(o.items.length, 2);
      expect(o.itemsSummary, '2 x Biryani, 1 x Raita');
      expect(o.history.first.status, OrderStatus.pending); // sorted oldest first
      expect(o.conversationId, 'conv1');
      expect(o.addressText, 'House 12, near mosque');
      expect(o.sellerName, 'Ayesha');
    });

    test('commission is food only: subtotal minus commission is the seller proceeds', () {
      final o = Order.fromMap(map);
      expect(o.subtotal - o.commission, 972);
      expect(o.total, o.subtotal + o.deliveryFee);
    });

    test('status helpers', () {
      expect(OrderStatus.pending.isActive, isTrue);
      expect(OrderStatus.completed.isActive, isFalse);
      expect(OrderStatus.from('ready_for_pickup'), OrderStatus.readyForPickup);
      expect(ApprovalStatus.from('under_review'), ApprovalStatus.underReview);
    });
  });
}
