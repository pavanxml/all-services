import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onecare_admin/main.dart' as admin;
import 'package:onecare_customer/main.dart' as customer;
import 'package:onecare_employee/main.dart' as employee;
import 'package:onecare_mobile/onecare_mobile.dart';
import 'package:onecare_partner/main.dart' as partner;

void main() {
  final secret = Platform.environment['DEMO_PASSWORD'];
  test(
    'the four app entry points share booking and dispatch state',
    () async {
      final clients = {
        for (final role in [
          customer.appWorkspace,
          partner.appWorkspace,
          employee.appWorkspace,
          admin.appWorkspace,
        ])
          role: OnecareApi(
            baseUrl: Platform.environment['ONECARE_TEST_API_URL'] ?? apiAddress,
          ),
      };
      addTearDown(() {
        for (final client in clients.values) {
          client.close();
        }
      });

      final users = <Workspace, Data>{};
      for (final entry in clients.entries) {
        users[entry.key] = await entry.value.login(
          '${entry.key.role}@onecare.test',
          secret!,
          entry.key,
        );
        expect(users[entry.key]!['role'], entry.key.role);
      }
      final buyer = clients[customer.appWorkspace]!;
      final dispatch = clients[admin.appWorkspace]!;
      var sequence = 0;
      final firstSlot = DateTime.now().toUtc().add(
        Duration(days: 4, seconds: DateTime.now().second * 29),
      );
      for (final workerRole in [partner.appWorkspace, employee.appWorkspace]) {
        final worker = clients[workerRole]!;
        final item =
            await buyer.request(
                  '/bookings',
                  method: 'POST',
                  body: {
                    'cityId': 'hyderabad',
                    'serviceId': 'ac-service',
                    'pin': '500032',
                    'address': 'ONECARE integration test location',
                    'scheduledAt': firstSlot
                        .add(Duration(hours: sequence++ * 3))
                        .toIso8601String(),
                    'idempotencyKey': requestKey(),
                  },
                )
                as Data;
        final path = '/bookings/${item['id']}';
        expect((await dispatch.get(path))['status'], 'requested');
        final assigned = await dispatch.transition(
          item,
          'assigned',
          assigneeId: users[workerRole]!['id'] as String,
        );
        expect((await worker.get(path))['id'], assigned['id']);
        final accepted = await worker.transition(assigned, 'accepted');
        final started = await worker.transition(accepted, 'in_progress');
        await worker.transition(started, 'completed');
        expect((await buyer.get(path))['status'], 'completed');
        expect(
          (await buyer.list(
            '/notifications',
          )).any((update) => update['booking_id'] == item['id']),
          isTrue,
        );
      }
    },
    skip: secret == null
        ? 'Run against the local demo API with DEMO_PASSWORD set'
        : null,
  );
}
