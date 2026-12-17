import 'package:flutter_test/flutter_test.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

void main() {
  test('bundles the ONECARE workspace', () {
    const app = OnecareApp(workspace: Workspace.customer);
    expect(app.workspace.role, 'customer');
  });
}
