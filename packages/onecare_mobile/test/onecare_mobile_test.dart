import 'dart:convert';
import 'dart:io';
import 'package:latlong2/latlong.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

void main() {
  test('Rider points along the road from the first to the last coordinate', () {
    final path = RoadPath.parse({
      'geometry': {
        'coordinates': [
          [78, 17],
          [78.01, 17],
          [78.01, 16.99],
        ],
      },
      'distance': 2200,
      'duration': 240,
    });
    expect(path.heading(0), closeTo(1.5708, .001));
    expect(path.heading(1).abs(), closeTo(3.1416, .001));
    expect(path.heading(.5).isFinite, isTrue);
  });
  test(
    'Road preview uses the distance-optimized car profile and follows real segments',
    () {
      final request = roadRequest(
        const LatLng(17.46, 78.35),
        const LatLng(17.44, 78.37),
      );
      expect(request['costing_options']['auto']['shortest'], true);
      expect(request['locations'][0]['lat'], 17.46);
      final path = RoadPath.parse(
        jsonDecode(File('assets/route-preview.json').readAsStringSync())
            as Data,
      );
      expect(path.points.length, greaterThan(100));
      expect(path.metres, inInclusiveRange(4700, 4900));
      final sample = path.remaining(0.62);
      expect(path.progress(sample.$1), closeTo(0.62, 0.0001));
      expect(sample.$2.length, lessThan(path.points.length));
      expect(path.progress(const LatLng(23.00, 78.44)), isNull);
      expect(
        path.remaining(1).$1.latitude,
        closeTo(path.points.last.latitude, 0.000001),
      );
    },
  );
  test('Reject invalid geometry', () {
    expect(
      () => RoadPath.parse({
        'geometry': {'coordinates': []},
      }),
      throwsFormatException,
    );
  });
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
