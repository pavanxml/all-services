import 'package:flutter_test/flutter_test.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

void main() {
  test('bundles the ONECARE Employee workspace', () {
    const app = OnecareApp(workspace: Workspace.employee);
    expect(app.workspace.role, 'employee');
  });
}
