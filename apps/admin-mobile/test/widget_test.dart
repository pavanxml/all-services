import 'package:flutter_test/flutter_test.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

void main() {
  test('bundles the ONECARE Admin workspace', () {
    const app = OnecareApp(workspace: Workspace.admin);
    expect(app.workspace.role, 'admin');
  });
}
