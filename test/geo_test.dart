import 'package:flutter_test/flutter_test.dart';
import 'package:home_crave/core/utils/geo.dart';

void main() {
  test('distanceKm matches the database haversine (0.01 degree of latitude is about 1.11 km)', () {
    expect(distanceKm(30.7667, 72.4333, 30.7767, 72.4333), closeTo(1.11, 0.02));
    expect(distanceKm(30.7667, 72.4333, 30.7667, 72.4333), 0);
  });

  test('kmText shows metres below one kilometre', () {
    expect(kmText(0.35), '350 m');
    expect(kmText(2.46), '2.5 km');
  });
}
