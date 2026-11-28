import 'package:flutter_test/flutter_test.dart';
import 'package:home_crave/features/common/models/models.dart';

SellerProfile kitchen({String opens = '09:00', String closes = '22:00', bool open = true}) => SellerProfile.fromMap({
      'id': 's1',
      'user_id': 'u1',
      'business_name': 'Test Kitchen',
      'approval_status': 'approved',
      'open_status': open,
      'opens_at': '$opens:00',
      'closes_at': '$closes:00',
    });

// Pakistan time is UTC+5, so 08:00 UTC is 13:00 in Pir Mahal.
DateTime utc(int h, [int m = 0]) => DateTime.utc(2026, 11, 29, h, m);

void main() {
  group('opening hours (Pakistan time)', () {
    test('open inside the hours, closed outside', () {
      final k = kitchen();
      expect(k.isOpenAt(utc(8)), isTrue); // 13:00
      expect(k.isOpenAt(utc(3)), isFalse); // 08:00
      expect(k.isOpenAt(utc(18)), isFalse); // 23:00
    });

    test('hours that pass midnight (18:00 - 02:00)', () {
      final k = kitchen(opens: '18:00', closes: '02:00');
      expect(k.isOpenAt(utc(19)), isTrue); // 00:00
      expect(k.isOpenAt(utc(8)), isFalse); // 13:00
      expect(k.isOpenAt(utc(14)), isTrue); // 19:00
    });

    test('the storefront switch overrides the hours', () {
      expect(kitchen(open: false).isOpenAt(utc(8)), isFalse);
    });
  });

  test('hours text is shown in 12-hour form', () {
    expect(kitchen().hours, '9:00 AM - 10:00 PM');
  });

  test('a kitchen has a location only when both coordinates exist', () {
    expect(kitchen().hasLocation, isFalse);
    final withPin = SellerProfile.fromMap({'id': 's', 'user_id': 'u', 'business_name': 'K', 'lat': 30.7667, 'lng': 72.4333});
    expect(withPin.hasLocation, isTrue);
  });
}
