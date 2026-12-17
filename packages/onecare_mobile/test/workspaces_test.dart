import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

class Fixture extends OnecareApi {
  final stream = StreamController<Data>.broadcast();
  String status = 'requested';
  Data? sent;
  String? decision;
  String? lastList;
  Data? ordered;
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
    if (path.startsWith('/market/')) {
      final food = path.endsWith('/food');
      return <Data>[
        {
          'id': food ? 'dosa' : 'kurta',
          'channel': food ? 'food' : 'shop',
          'name': food ? 'Masala dosa' : 'Floral kurta',
          'description': 'Sample item',
          'department': food ? 'Meals' : 'Women',
          'photo': 0,
          'vegetarian': food,
          'options': <Data>[
            {
              'variant': food ? '1 piece' : 'M',
              'price': food ? 11900 : 89900,
              'available': 2,
            },
          ],
        },
      ];
    }
    if (path == '/auth/register') {
      sent = body;
      return {
        'token': requestKey(),
        'user': {
          'id': 'actor',
          'name': body!['name'],
          'role': 'customer',
          'email': body['email'],
        },
      };
    }
    if (path == '/auth/apply') {
      sent = body;
      return {'status': 'pending'};
    }
    if (path == '/admin/signups') {
      return <Data>[
        if (decision == null)
          {
            'id': 'applicant',
            'role': 'partner',
            'name': 'New Applicant',
            'city_name': 'Hyderabad',
            'phone': '+919123456789',
            'email': 'applicant@onecare.test',
            'created_at': '2026-01-01T10:00:00Z',
          },
      ];
    }
    if (path == '/admin/signups/applicant') {
      decision = body!['decision'] as String;
      return {'status': decision};
    }
    if (path == '/orders') {
      ordered = body;
      return <String, dynamic>{'reference': 'OC-TEST'};
    }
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
          'center_lat': 17.4476,
          'center_lng': 78.3762,
          'radius_km': 25,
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

Future<void> addPin(WidgetTester t) async {
  await tap(t, find.text('Set delivery pin'));
  await t.tap(find.byType(FlutterMap));
  await t.pump(const Duration(milliseconds: 500));
  await t.pumpAndSettle();
  await tap(t, find.text('Use this pin'));
}

void main() {
  testWidgets(
    'Shop and Food switch independently, retain variants and sign in for checkout',
    (t) async {
      final api = await start(t, Workspace.customer, width: 360);
      await tap(t, byKey('tab-shop'));
      await tap(t, byKey('product-kurta'));
      await tap(t, byKey('market-add'));
      expect(find.text('View basket (1)'), findsOneWidget);
      await tap(t, byKey('tab-food'));
      expect(byKey('view-basket'), findsNothing);
      await tap(t, byKey('product-dosa'));
      await tap(t, byKey('market-add'));
      await tap(t, byKey('tab-shop'));
      await tap(t, byKey('view-basket'));
      await login(t);
      expect(find.text('Shopping bag'), findsOneWidget);
      expect(find.text('Floral kurta'), findsOneWidget);
      expect(find.text('Masala dosa'), findsNothing);
      await tap(t, byKey('place-order'));
      expect(api.ordered, isNull);
      await t.enterText(byKey('order-address'), 'Test Street, Hyderabad');
      await tap(t, byKey('place-order'));
      expect(api.ordered, isNull);
      expect(find.textContaining('Pin your delivery address'), findsOneWidget);
      await addPin(t);
      await tap(t, byKey('place-order'));
      expect(api.ordered?['location'], isNotNull);
      expect(api.ordered?['channel'], 'shop');
      expect(api.ordered?['expectedTotal'], 89900);
      expect(api.ordered?['lines'], [
        {'product': 'kurta', 'variant': 'M', 'quantity': 1},
      ]);
      expect(find.text('Your bookings'), findsOneWidget);
      await tap(t, byKey('orders-shop'));
      expect(api.lastList, contains('channel=shop'));
      await tap(t, byKey('orders-services'));
      expect(api.lastList, contains('channel=services'));
      await tap(t, find.text('Discover'));
      await tap(t, byKey('tab-food'));
      await tap(t, byKey('view-basket'));
      expect(find.text('Food basket'), findsOneWidget);
      await tap(t, find.byTooltip('Add one'));
      await addPin(t);
      await t.enterText(byKey('order-address'), 'Test Street, Hyderabad');
      await tap(t, byKey('place-order'));
      expect(api.ordered?['channel'], 'food');
      expect(api.ordered?['expectedTotal'], 23800);
    },
  );
  test(
    'Market basket enforces stock and preserves retry key only for unchanged payloads',
    () {
      final basket = MarketBasket();
      final item = <String, dynamic>{'id': 'dress'};
      final option = <String, dynamic>{
        'variant': 'M',
        'price': 44900,
        'available': 1,
      };
      expect(basket.adjust(item, option, 1), true);
      expect(basket.adjust(item, option, 1), false);
      final key = basket.orderKey({'lines': basket.orderLines});
      expect(basket.orderKey({'lines': basket.orderLines}), key);
      expect(basket.adjust(item, option, -1), true);
      expect(basket.orderKey({'lines': basket.orderLines}), isNot(key));
      expect(basket.total, 0);
    },
  );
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
  for (final role in [
    Workspace.customer,
    Workspace.partner,
    Workspace.employee,
  ]) {
    testWidgets(
      '${role.label} signup has the right access and clears secrets',
      (t) async {
        final api = await start(t, role, width: 320);
        if (role == Workspace.customer) await tap(t, find.text('Sign in'));
        await tap(t, byKey('toggle-auth'));
        await t.enterText(byKey('full-name'), 'New Applicant');
        await t.enterText(byKey('phone'), '9123456789');
        await t.enterText(byKey('email'), 'apply@onecare.test');
        await t.enterText(byKey('password'), requestKey());
        if (role != Workspace.customer) {
          await tap(t, byKey('submit-auth'));
          expect(find.text('Select your work city'), findsOneWidget);
          expect(api.sent, isNull);
          await tap(t, byKey('work-city'));
          await tap(t, find.text('Hyderabad').last);
        }
        await tap(t, byKey('submit-auth'));
        expect(api.sent?['email'], 'apply@onecare.test');
        if (role == Workspace.customer) {
          expect(api.sent!.containsKey('role'), isFalse);
          expect(api.token, isNotNull);
          expect(byKey('submit-auth'), findsNothing);
        } else {
          expect(api.token, isNull);
          expect(api.sent?['role'], role.role);
          expect(api.sent?['cityId'], 'hyderabad');
          expect(find.text('Application submitted'), findsOneWidget);
          expect(
            t.widget<TextFormField>(byKey('password')).controller!.text,
            isEmpty,
          );
          expect(
            t.widget<TextFormField>(byKey('email')).controller!.text,
            'apply@onecare.test',
          );
        }
      },
    );
  }
  testWidgets('Admin has no signup and must confirm each review', (t) async {
    final api = await start(t, Workspace.admin, width: 320);
    expect(byKey('toggle-auth'), findsNothing);
    expect(find.text('Sign up'), findsNothing);
    await login(t);
    await tap(t, find.text('Pending signups'));
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Customer'), findsNothing);
    await tap(t, find.text('Decline'));
    await tap(t, find.text('Cancel'));
    expect(api.decision, isNull);
    await tap(t, find.text('Approve'));
    await tap(t, byKey('confirm-signup'));
    expect(api.decision, 'approved');
    expect(find.textContaining('All caught up'), findsOneWidget);
  });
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
