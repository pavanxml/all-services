import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

class _TestGps extends GeolocatorPlatform {
  int reads = 0;
  int checks = 0;
  bool allowed = true;
  @override
  Future<LocationPermission> checkPermission() async {
    checks++;
    return allowed
        ? LocationPermission.whileInUse
        : LocationPermission.deniedForever;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    reads++;
    return Position(
      latitude: 17.4662,
      longitude: 78.3546,
      timestamp: DateTime.utc(2026),
      accuracy: 4,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}

class _VisitApi extends OnecareApi {
  String status = 'assigned';
  int posts = 0, deletes = 0;
  Data? point;
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Data? body,
  }) async {
    if (path == '/bookings/job/status') {
      expect(method, 'PATCH');
      status = body!['status'] as String;
    } else if (path == '/bookings/job/tracking') {
      if (method == 'DELETE') {
        deletes++;
        point = null;
      }
      if (method == 'POST') {
        expect(status, 'accepted');
        posts++;
        point = {
          ...body!,
          'updated_at': DateTime.now().toIso8601String(),
          'age_seconds': 0,
        };
      }
      return <String, dynamic>{'location': point};
    } else if (path != '/bookings/job') {
      throw StateError(path);
    }
    return <String, dynamic>{
      'id': 'job',
      'status': status,
      'reference': 'OC-TEST',
      'version': 2,
      'city_name': 'Hyderabad',
      'pin': '500032',
      'address': 'Test Lane',
      'latitude': 17.4476,
      'longitude': 78.3762,
      'customer_id': 'customer',
      'assigned_to': 'staff',
      'assigned_name': 'Field worker',
      'customer_name': 'Customer',
      'category_id': 'repairs',
      'service_id': 'ac-service',
      'service_name': 'AC service',
      'scheduled_at': '2030-03-03T09:30:00Z',
      'total_paise': 70682,
    };
  }
}

void main() {
  late _TestGps gps;
  late _VisitApi api;
  setUp(() {
    final original = GeolocatorPlatform.instance;
    gps = _TestGps();
    GeolocatorPlatform.instance = gps;
    api = _VisitApi();
    addTearDown(() {
      GeolocatorPlatform.instance = original;
      api.close();
    });
  });
  Future<void> open(WidgetTester t, Workspace role) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 820);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: BookingDetail(
          api: api,
          workspace: role,
          actor: {'id': role == Workspace.customer ? 'customer' : 'staff'},
          bookingId: 'job',
          changes: ValueNotifier(0),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> choose(WidgetTester t, String label) async {
    final button = find.text(label);
    await t.ensureVisible(button);
    await t.pump();
    await t.tap(button);
    for (int i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 2));
  }

  testWidgets(
    'Worker backgrounding clears the location and resume does not opt back in',
    (t) async {
      await open(t, Workspace.partner);
      await choose(t, 'Accept & share route');
      expect(api.posts, 1);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      expect(api.point, isNull);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(seconds: 31));
      expect(api.posts, 1);
      expect(find.text('Share live location'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'Stale worker coordinates never open a route or expose distance',
    (t) async {
      api.status = 'accepted';
      api.point = {
        'latitude': 17.4662,
        'longitude': 78.3546,
        'updated_at': DateTime.utc(2026).toIso8601String(),
        'age_seconds': 61,
      };
      await open(t, Workspace.customer);
      expect(
        find.textContaining('Your professional will appear'),
        findsOneWidget,
      );
      expect(find.textContaining('away'), findsNothing);
      expect(find.byTooltip('Expand route map'), findsNothing);
      expect(gps.checks, 0);
      await close(t);
    },
  );

  testWidgets(
    'Router failure leaves the shared point visible without inventing an ETA',
    (t) async {
      api.status = 'accepted';
      api.point = {
        'latitude': 17.4662,
        'longitude': 78.3546,
        'updated_at': DateTime.now().toIso8601String(),
        'age_seconds': 57,
      };
      await open(t, Workspace.customer);
      await t.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('Straight-line distance'), findsOneWidget);
      expect(find.textContaining('Route unavailable'), findsOneWidget);
      expect(find.byTooltip('Expand route map'), findsNothing);
      await t.pump(const Duration(seconds: 3));
      expect(
        find.textContaining('Your professional will appear'),
        findsOneWidget,
      );
      await close(t);
    },
  );

  testWidgets(
    'Employee accepts and shares once, stops, then stays stopped on refresh',
    (t) async {
      await open(t, Workspace.employee);
      expect(gps.checks, 0);
      await choose(t, 'Accept & share route');
      expect(api.status, 'accepted');
      expect(gps.reads, 1);
      expect(api.posts, 1);
      expect(api.point?['latitude'], 17.4662);
      expect(find.text('Keep pins only'), findsNothing);
      await choose(t, 'Stop sharing');
      expect(api.deletes, 1);
      expect(api.point, isNull);
      await t.tap(find.byTooltip('Refresh booking'));
      await t.pump();
      await t.pump(const Duration(seconds: 17));
      expect(api.posts, 1);
      expect(find.text('Share live location'), findsOneWidget);
      await close(t);
    },
  );
  testWidgets('Partner accepts without sharing and makes no location request', (
    t,
  ) async {
    await open(t, Workspace.partner);
    await choose(t, 'Accept without sharing');
    expect(api.status, 'accepted');
    expect(api.posts, 0);
    expect(gps.checks, 0);
    await close(t);
  });
  testWidgets(
    'Denied permission preserves the accepted job and offers a retry',
    (t) async {
      gps.allowed = false;
      await open(t, Workspace.employee);
      await choose(t, 'Accept & share route');
      expect(api.status, 'accepted');
      expect(api.posts, 0);
      expect(gps.checks, 1);
      expect(find.textContaining('Allow location access'), findsOneWidget);
      expect(find.text('Share live location'), findsOneWidget);
      await close(t);
    },
  );
  testWidgets(
    'Customer waits for a shared position without requesting device GPS',
    (t) async {
      api.status = 'accepted';
      await open(t, Workspace.customer);
      expect(
        find.textContaining('Your professional will appear'),
        findsOneWidget,
      );
      expect(gps.checks, 0);
      expect(api.posts, 0);
      await close(t);
    },
  );
}
