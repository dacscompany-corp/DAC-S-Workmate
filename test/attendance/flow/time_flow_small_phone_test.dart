import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChrome;
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/work_date.dart';
import 'package:workmate/attendance/flow/time_flow_controller.dart';
import 'package:workmate/attendance/flow/time_flow_screen.dart';
import 'package:workmate/ui/theme.dart';

import '../../ui/small_phone.dart';
import '../fakes.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Time Out of a helper, a small phone with large letters: everything fits and SUBMIT can be reached (0149)', (tester) async {
    useSmallPhone(tester);
    final attendance = FakeAttendance();
    final c = TimeFlowController(
      direction: TimeDirection.timeOut, position: 'Helper', attendance: attendance, device: FakeDevice(), trustedNow: () async => null, newId: () => 'e1',
    );
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      builder: withPhoneStrips,
      home: TimeFlowScreen(
        controller: c, cameraStep: (_, _) => const SizedBox(), onFinished: () {}, onCancelled: (_) {}, openSettings: (_) {},
      ),
    ));
    await c.loadProjects();
    c.selectProject(abc.key);
    c.confirmProject();
    await tester.pumpAndSettle();
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light, reason: "the phone's icons on the dark camera page");
    expect(SystemChrome.latestStyle?.systemNavigationBarColor, WmColors.previewBackdrop);
    for (var i = 0; i < 3; i++) {
      await c.photoTaken('/nope/raw.jpg', DateTime.parse('2026-08-19T09:00:00Z'), mirrored: false);
    }
    c.confirmWorkPhotos();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
    final submit = find.byKey(const Key('submit'));
    expect(tester.getBottomLeft(submit).dy, lessThanOrEqualTo(640));

    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Other'), 60, scrollable: list);
    await tester.tap(find.text('Other'));
    await tester.pump();
    await tester.scrollUntilVisible(find.byKey(const Key('note')), 60, scrollable: list);
    await tester.enterText(find.byKey(const Key('note')), 'Cleaned the second floor');
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(attendance.submitted.single.workType, 'other');
    expect(find.text('Type of work'), findsOneWidget);
  });
}
