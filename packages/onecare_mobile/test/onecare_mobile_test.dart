import 'package:flutter_test/flutter_test.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

void main() {
  test('booking request keys are unique UUID v4 values', () {
    final uuid = RegExp(
      r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
    );
    final keys = List.generate(40, (_) => requestKey());
    expect(keys.toSet(), hasLength(keys.length));
    expect(keys.every(uuid.hasMatch), isTrue);
  });
}
