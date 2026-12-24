import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/work_date.dart';
import 'package:workmate/attendance/flow/time_flow_controller.dart';
import 'package:workmate/attendance/flow/time_flow_screen.dart';
import 'package:workmate/ui/theme.dart';

import '../fakes.dart';

/// In a file of its own because it loads the app's real letters: the test font
/// draws every letter as a full square, so it cannot tell what fits a phone.
Future<void> loadAppFonts() async {
  const files = {
    'Barlow': ['barlow_regular', 'barlow_semibold', 'barlow_bold', 'barlow_extrabold'],
    'IBM Plex Mono': ['ibm_plex_mono_regular', 'ibm_plex_mono_bold'],
  };
  for (final MapEntry(key: family, value: names) in files.entries) {
    final loader = FontLoader(family);
    for (final n in names) {
      loader.addFont(rootBundle.load('assets/fonts/$n.ttf'));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadAppFonts();
  });

  testWidgets('Time Out of a helper, a small phone with large letters: everything fits and SUBMIT can be reached (0149)', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final attendance = FakeAttendance();
    final c = TimeFlowController(
      direction: TimeDirection.timeOut, position: 'Helper', attendance: attendance, device: FakeDevice(), trustedNow: () async => null, newId: () => 'e1',
    );
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: TimeFlowScreen(
        controller: c, cameraStep: (_, _) => const SizedBox(), onFinished: () {}, onCancelled: (_) {}, openSettings: (_) {},
      ),
    ));
    await c.loadProjects();
    c.selectProject(abc.key);
    c.confirmProject();
    for (var i = 0; i < 3; i++) {
      await c.photoTaken('/nope/raw.jpg', DateTime.parse('2026-08-19T09:00:00Z'), mirrored: false);
    }
    c.confirmWorkPhotos();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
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
