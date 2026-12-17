import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

class Fixture extends OnecareApi {
  final stream = StreamController<Data>.broadcast();
  String status = 'requested';
  Data? sent;
  String? lastList;
  final service = <String, dynamic>{
    'category_id': 'repairs',
    'category_name': 'Appliance repair',
    'name': 'AC service',
    'id': 'ac-service',
    'price_paise': 59900,
    'gst_bps': 1800,
    'duration_minutes': 60,
    'description': 'AC cleaning and inspection',
  };
  Data get booking => {
    'id': 'booking',
    'reference': 'OC-123',
    'status': status,
    'category_id': 'repairs',
    'service_id': 'ac-service',
    'service_name': 'AC service',
    'total_paise': 70682,
    'customer_name': 'Test Customer',
    'customer_id': 'actor',
    'scheduled_at': '2030-03-03T09:30:00Z',
    'city_name': 'Hyderabad',
    'address': 'Lake Road 20',
    'pin': '500032',
  };
  @override
  Stream<Data> events() => stream.stream;
  @override
  Future<Data> login(
    String email,
    String password,
    Workspace workspace,
  ) async => {
    'name': 'Test User',
    'email': email,
    'id': 'actor',
    'role': workspace.role,
  };
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Data? body,
  }) async {
    if (path.startsWith('/bookings?')) {
      lastList = path;
      return <String, dynamic>{
        'items': [booking],
        'hasMore': false,
      };
    }
    return switch (path) {
      '/cities' => [
        <String, dynamic>{
          'name': 'Hyderabad',
          'id': 'hyderabad',
          'pins': ['500032'],
        },
      ],
      '/catalog/hyderabad' => [service],
      '/bookings/booking' => booking,
      '/bookings' => create(body!),
      '/admin/summary' => <String, dynamic>{
        'activity': [
          <String, dynamic>{'count': 1, 'status': status},
        ],
        'openTickets': 0,
        'approvedPartners': 1,
      },
      '/partner/profile' => <String, dynamic>{
        'status': 'approved',
        'business_name': 'Service group',
      },
      '/subscription' => <String, dynamic>{'status': 'none'},
      '/plans' ||
      '/organizations' ||
      '/notifications' ||
      '/support' ||
      '/admin/partners' => <Data>[],
      _ => throw StateError('Unexpected request $path'),
    };
  }

  Data create(Data body) {
    sent = body;
    return booking;
  }

  @override
  void close() {
    stream.close();
    super.close();
  }
}

Future<Fixture> start(
  WidgetTester t,
  Workspace role, {
  double width = 360,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 780);
  addTearDown(t.view.reset);
  final api = Fixture();
  addTearDown(api.close);
  await t.pumpWidget(OnecareApp(workspace: role, api: api));
  await t.pumpAndSettle();
  return api;
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pumpAndSettle();
  await t.tap(f.first);
  await t.pumpAndSettle();
}

Finder byKey(String key) => find.byKey(Key(key));
Future<void> login(WidgetTester t) async {
  await t.enterText(byKey('email'), 'tester@onecare.test');
  await t.enterText(byKey('password'), requestKey());
  await tap(t, byKey('submit-auth'));
}

void main() {
  testWidgets(
    'Guest login preserves the Bookings destination and updates an open booking',
    (t) async {
      final api = await start(t, Workspace.customer, width: 320);
      await tap(t, find.text('Bookings'));
      await tap(t, byKey('submit-auth'));
      expect(find.text('Enter a valid email address'), findsOneWidget);
      await login(t);
      expect(find.text('Your bookings'), findsOneWidget);
      await tap(t, byKey('view-OC-123'));
      expect(find.text('Awaiting assignment'), findsOneWidget);
      api.status = 'completed';
      api.stream.add({'booking_id': 'booking'});
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      await t.drag(find.byType(ListView).first, const Offset(0, -430));
      await t.pumpAndSettle();
      expect(find.text('Sandbox checkout'), findsOneWidget);
      expect(find.text('Cancel booking'), findsNothing);
    },
  );
  testWidgets(
    'Choose category, sign in, complete address and appointment, confirm the visit',
    (t) async {
      final api = await start(t, Workspace.customer);
      await tap(t, byKey('category-repairs'));
      await tap(t, byKey('book-ac-service'));
      await login(t);
      expect(find.text('₹706.82'), findsWidgets);
      await t.enterText(byKey('booking-address'), 'Lake Road 20');
      await t.drag(find.byType(ListView).first, const Offset(0, -420));
      await t.pumpAndSettle();
      await tap(t, byKey('day-1'));
      await tap(t, find.text('Choose time (IST)'));
      await tap(t, find.text('OK'));
      await tap(t, byKey('confirm-booking'));
      expect(api.sent?['pin'], '500032');
      expect(api.sent?['serviceId'], 'ac-service');
      expect(
        DateTime.parse(api.sent!['scheduledAt'] as String).toUtc().hour,
        4,
      );
      expect(find.text('Your bookings'), findsOneWidget);
    },
  );
  testWidgets(
    'Customer account form validates mobile and password, and switches back',
    (t) async {
      await start(t, Workspace.customer, width: 320);
      await tap(t, find.text('Sign in'));
      await tap(t, byKey('toggle-auth'));
      await tap(t, byKey('submit-auth'));
      expect(find.text('Enter a valid Indian mobile number'), findsOneWidget);
      await tap(t, byKey('toggle-auth'));
      expect(find.text('Welcome back'), findsOneWidget);
    },
  );
  for (final role in [Workspace.partner, Workspace.employee, Workspace.admin]) {
    testWidgets(
      '${role.label} signs in and can reach role-specific screens at 320px',
      (t) async {
        final api = await start(t, role, width: 320);
        api.status = role == Workspace.admin ? 'requested' : 'assigned';
        await login(t);
        if (role == Workspace.admin) {
          await tap(t, find.text('Approved providers'));
          expect(find.text('Review partner profiles by city.'), findsOneWidget);
          await tap(t, find.text('Support'));
          expect(
            find.text('Review open requests and close resolved cases.'),
            findsOneWidget,
          );
          await tap(t, find.text('Dispatch'));
        } else {
          if (role == Workspace.partner) {
            await tap(t, find.text('Verification'));
            expect(find.text('Service group'), findsOneWidget);
          }
          await tap(t, find.text('Account'));
          expect(find.text('Sign out'), findsOneWidget);
          await tap(t, find.text('Updates'));
          await tap(
            t,
            find.text(role == Workspace.employee ? 'Field jobs' : 'Jobs'),
          );
        }
        await tap(t, byKey('filter-assigned'));
        expect(api.lastList, contains('status=assigned'));
        await tap(t, byKey('filter-'));
        await tap(t, byKey('view-OC-123'));
        expect(
          find.text(role == Workspace.admin ? 'Assign booking' : 'Accept job'),
          findsOneWidget,
        );
      },
    );
  }
}
