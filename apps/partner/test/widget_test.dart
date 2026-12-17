import 'package:flutter_test/flutter_test.dart';
import 'package:onecare_mobile/onecare_mobile.dart';

void main() {
  test('bundles the ONECARE Partner workspace', () {
    const app = OnecareApp(workspace: Workspace.partner);
    expect(app.workspace.role, 'partner');
  });
}
