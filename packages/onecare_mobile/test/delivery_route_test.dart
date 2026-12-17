import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

class _Order extends OnecareApi {
  bool collected = false;
  bool completed = false;
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Data? body,
  }) async {
    if (path == '/bookings/one/tracking') {
      return <String, dynamic>{
        'location': <String, dynamic>{
          'latitude': collected ? 17.456 : 17.466,
          'longitude': 78.36,
          'updated_at': DateTime.now().toIso8601String(),
          'age_seconds': 0,
        },
      };
    }
    if (path != '/bookings/one') throw StateError(path);
    return <String, dynamic>{
      'id': 'one',
      'status': completed
          ? 'completed'
          : collected
          ? 'in_progress'
          : 'accepted',
      'version': collected ? 4 : 3,
      'reference': 'OC-QA',
      'city_name': 'Hyderabad',
      'address': 'Delivery apartment',
      'pin': '500032',
      'latitude': 17.4476,
      'longitude': 78.3762,
      'customer_id': 'buyer',
      'assigned_to': 'rider',
      'assigned_name': 'Courier',
      'category_id': 'food',
      'service_id': 'food-delivery',
      'service_name': 'Food delivery',
      'total_paise': 11900,
      'scheduled_at': '2030-03-03T09:30:00Z',
      'pickup_name': 'Test kitchen',
      'pickup_latitude': 17.456,
      'pickup_longitude': 78.36,
      'picked_up_at': collected ? '2030-03-03T09:35:00Z' : null,
      'order_lines': [
        <String, dynamic>{
          'name': 'Dosa',
          'price': 11900,
          'quantity': 1,
          'variant': '1 piece',
        },
      ],
    };
  }
}

void main() {
  testWidgets(
    'Open customer map retargets from the outlet to delivery after collection',
    (t) async {
      BuiltInMapCachingProvider.getOrCreateInstance(
        cacheDirectory: '.dart_tool/route-test-cache',
        maxCacheSize: null,
        readOnly: true,
      );
      final api = _Order();
      final events = ValueNotifier(0);
      final stops = <double>[];
      addTearDown(api.close);
      addTearDown(events.dispose);
      t.view.physicalSize = const Size(360, 810);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> settle() async {
        for (int i = 0; i < 8; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      await http.runWithClient(
        () async {
          await t.pumpWidget(
            MaterialApp(
              home: BookingDetail(
                api: api,
                workspace: Workspace.customer,
                actor: {'id': 'buyer'},
                bookingId: 'one',
                changes: events,
              ),
            ),
          );
          await settle();
          expect(stops, [17.456]);
          expect(find.text('1 · Pickup'), findsOneWidget);
          await t.tap(find.byTooltip('Expand route map'));
          await settle();
          expect(find.text('1 · Test kitchen'), findsOneWidget);
          // The router has a real, process-wide two second interval between requests.
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 2100)),
          );
          api.collected = true;
          events.value++;
          await settle();
          expect(stops, [17.456, 17.4476]);
          expect(find.text('2 · Route to delivery address'), findsOneWidget);
          expect(find.text('Your order is on the way'), findsOneWidget);
          expect(find.text('1 · Test kitchen'), findsNothing);
          api.completed = true;
          events.value++;
          await settle();
          expect(find.text('LIVE GPS'), findsNothing);
          expect(find.text('Booking details'), findsOneWidget);
          expect(find.text('Delivered'), findsOneWidget);
          await t.pumpWidget(const SizedBox.shrink());
          await settle();
        },
        () => MockClient((req) async {
          if (req.url.path != '/route') return http.Response('', 404);
          final pts = jsonDecode(req.body)['locations'] as List;
          stops.add(pts.last['lat'] as double);
          return http.Response(
            jsonEncode({
              'code': 'Ok',
              'routes': [
                {
                  'distance': 1600,
                  'duration': 600,
                  'geometry': {
                    'coordinates': [
                      for (final p in pts) [p['lon'], p['lat']],
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }),
      );
    },
  );
}
