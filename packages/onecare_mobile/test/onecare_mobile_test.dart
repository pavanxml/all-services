import 'package:flutter_test/flutter_test.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

void main() {
  test('pin distance uses the same 6371 km sphere as PostgreSQL', () {
    expect(distanceKm(17.385, 78.487, 17.385, 78.487), 0);
    expect(distanceKm(0, 0, 0, 1), closeTo(111.1949266, 0.000001));
    expect(distanceKm(17.385, 78.487, 17.6098, 78.487), lessThan(25));
    expect(distanceKm(17.385, 78.487, 17.6099, 78.487), greaterThan(25));
  });

  test('booking request keys are unique UUID v4 values', () {
    final uuid = RegExp(
      r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
    );
    final keys = List.generate(40, (_) => requestKey());
    expect(keys.toSet(), hasLength(keys.length));
    expect(keys.every(uuid.hasMatch), isTrue);
  });
}
