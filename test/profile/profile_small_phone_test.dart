import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/auth/worker_profile.dart';
import 'package:workmate/profile/account_services.dart';
import 'package:workmate/profile/profile_screen.dart';
import 'package:workmate/tools/ui/tools_controller.dart';
import 'package:workmate/ui/theme.dart';

import '../tools/tool_fakes.dart';
import '../ui/small_phone.dart';

/// Profile on the smallest phone, 360 x 640 with letters at 1.3.
void main() {
  setUpAll(loadAppFonts);

  testWidgets('a long name wraps, and everything can be reached', (tester) async {
    useSmallPhone(tester);
    const name = 'Maria Concepcion Villanueva-Santos de los Reyes';
    final tools = ToolsController(remote: FakeToolsRemote(), userId: 'u7', isLeader: false);
    await tools.refresh();
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(
        body: SafeArea(
          child: ProfileScreen(
            worker: const WorkerProfile(
              id: 'u1',
              email: 'maria.concepcion.villanueva.santos.delosreyes@example.com',
              displayName: name,
              position: 'Assistant Project Coordinator and Safety Officer',
              workerNo: 42,
              role: 'worker',
              status: 'active',
            ),
            versionName: '0.26.0',
            onSignOut: () async {},
            tools: tools,
            account: AccountServices(changePassword: (_) async {}, termsAcceptedAt: () async => DateTime.utc(2026, 8, 12)),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.text(name)).height, greaterThan(60), reason: 'more than one line');
    await tester.scrollUntilVisible(find.text('WorkMate version 0.26.0'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.widgetWithText(OutlinedButton, 'Log out')).height, greaterThanOrEqualTo(60));
  });
}
