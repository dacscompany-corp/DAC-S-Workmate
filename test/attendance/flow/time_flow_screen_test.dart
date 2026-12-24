import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/location_verification.dart';
import 'package:workmate/attendance/domain/work_date.dart';
import 'package:workmate/attendance/flow/time_flow_controller.dart';
import 'package:workmate/attendance/flow/time_flow_screen.dart';
import 'package:workmate/attendance/ui/attendance_copy.dart';
import 'package:workmate/ui/theme.dart';

import '../fakes.dart';

void main() {
  late FakeAttendance attendance;
  late FakeDevice device;
  late int finished;
  late int cancelled;
  late FlowExit? cancelledWith;
  late List<SettingsRoute> routes;
  CameraStepArgs? lastArgs;

  Widget fakeCamera(BuildContext context, CameraStepArgs a) {
    lastArgs = a;
    return Column(children: [
      Text('camera for ${a.projectName}', style: const TextStyle(color: Colors.white)),
      ElevatedButton(
        onPressed: a.canShoot ? () => a.onTaken('/nope/raw.jpg', DateTime.parse('2026-08-18T23:45:00Z'), false) : null,
        child: const Text('FAKE SHUTTER'),
      ),
      TextButton(onPressed: a.onGiveUp, child: const Text('GIVE UP')),
    ]);
  }

  Future<TimeFlowController> open(WidgetTester tester, {TimeDirection d = TimeDirection.timeIn, String? position = 'Mason'}) async {
    useTallPhone(tester);
    final c = TimeFlowController(direction: d, position: position, attendance: attendance, device: device, trustedNow: () async => null, newId: () => 'e1');
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: TimeFlowScreen(
        controller: c,
        cameraStep: fakeCamera,
        onFinished: () => finished++,
        onCancelled: (r) {
          cancelled++;
          cancelledWith = r;
        },
        openSettings: routes.add,
      ),
    ));
    await c.loadProjects();
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> toDescribe(WidgetTester tester) async {
    await tester.tap(find.text(abc.name));
    await tester.pump();
    await tester.tap(find.text('NEXT · TAKE PHOTO'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FAKE SHUTTER'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('YES, USE THIS PHOTO'));
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
  }

  setUp(() {
    attendance = FakeAttendance();
    device = FakeDevice();
    finished = 0;
    cancelled = 0;
    cancelledWith = null;
    routes = [];
  });

  testWidgets('a whole Time In, tap by tap', (tester) async {
    await open(tester);
    expect(find.text('Which project today?'), findsOneWidget);
    expect(find.text('TIME IN'), findsOneWidget);
    expect(find.text('Step 1 of 4'), findsOneWidget);

    await tester.tap(find.text('NEXT · TAKE PHOTO'));
    await tester.pump();
    expect(find.text('Which project today?'), findsOneWidget, reason: 'no project picked yet');

    await tester.tap(find.text(abc.name));
    await tester.pump();
    await tester.tap(find.text('NEXT · TAKE PHOTO'));
    await tester.pumpAndSettle();
    expect(find.text('Take your photo'), findsOneWidget);
    expect(find.text('camera for ${abc.name}'), findsOneWidget);

    await tester.tap(find.text('FAKE SHUTTER'));
    await tester.pumpAndSettle();
    expect(find.text('Is this photo clear?'), findsOneWidget);

    await tester.tap(find.text('YES, USE THIS PHOTO'));
    await tester.pumpAndSettle();
    expect(find.text('What are you working on?'), findsOneWidget);

    await tester.tap(find.text('Masonry'));
    await tester.pump();
    expect(find.widgetWithText(TextField, 'Masonry'), findsOneWidget);

    await submit(tester);
    expect(find.text('All done!'), findsOneWidget);
    expect(find.text('Your Time In has been recorded'), findsOneWidget);
    expect(find.text('7:45 AM'), findsOneWidget);
    expect(find.text('19 Aug 2026'), findsOneWidget);
    expect(find.text('Saved on your phone'), findsOneWidget);
    expect(find.text('When you head home, time out and pick your project again.'), findsOneWidget);
    expect(attendance.submitted.single.description, 'Masonry');

    await tester.tap(find.text('BACK TO HOME'));
    await tester.pump();
    expect(finished, 1);
  });

  Future<void> toWorkPhotos(WidgetTester tester) async {
    await tester.tap(find.text(abc.name));
    await tester.pump();
    await tester.tap(find.text('NEXT · TAKE PHOTO'));
    await tester.pumpAndSettle();
  }

  Future<void> shoot(WidgetTester tester, int times) async {
    for (var i = 0; i < times; i++) {
      await tester.tap(find.text('FAKE SHUTTER'));
      await tester.pumpAndSettle();
    }
  }

  FilledButton button(WidgetTester tester, String key) => tester.widget<FilledButton>(find.byKey(Key(key)));

  Future<void> toTimeOutNote(WidgetTester tester) async {
    await toWorkPhotos(tester);
    await shoot(tester, 3);
    await tester.tap(find.byKey(const Key('work-photos-next')));
    await tester.pumpAndSettle();
  }

  testWidgets('Time Out says so on every screen', (tester) async {
    attendance.savedMinutes = 585;
    await open(tester, d: TimeDirection.timeOut);
    expect(find.text('TIME OUT'), findsOneWidget);
    expect(find.text('Step 1 of 3'), findsOneWidget);
    await toTimeOutNote(tester);
    expect(find.text('SUBMIT TIME OUT'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('note')), 'Laid hollow blocks, 2F');
    await tester.pump();
    await submit(tester);
    expect(find.text('Day complete!'), findsOneWidget);
    expect(find.text('Your Time Out has been recorded'), findsOneWidget);
    expect(find.text('Total hours'), findsOneWidget);
    expect(find.text('9h 45m'), findsOneWidget);
    expect(find.text('Thank you. See you tomorrow.'), findsOneWidget);
  });

  testWidgets('Time Out asks for work photos, not a face (0119)', (tester) async {
    await open(tester, d: TimeDirection.timeOut);
    await toWorkPhotos(tester);
    expect(find.text('Take photos of your work'), findsOneWidget);
    expect(find.text('At least 3 photos'), findsOneWidget);
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(lastArgs!.workPhotos, isTrue);
    expect(find.text('0 of 3 taken — take 3 more'), findsOneWidget);
    await shoot(tester, 1);
    expect(find.text('1 of 3 taken — take 2 more'), findsOneWidget);
    expect(find.text('Is this photo clear?'), findsNothing);
    expect(button(tester, 'work-photos-next').onPressed, isNull);
    await shoot(tester, 2);
    expect(find.text('3 photos taken'), findsOneWidget);
    expect(button(tester, 'work-photos-next').onPressed, isNotNull);
  });

  testWidgets('at 6 photos the shutter stops (0119)', (tester) async {
    await open(tester, d: TimeDirection.timeOut);
    await toWorkPhotos(tester);
    await shoot(tester, 6);
    expect(find.text('6 photos taken · Maximum 6 photos'), findsOneWidget);
    expect(lastArgs!.canShoot, isFalse);
  });

  testWidgets('tapping a photo opens it large and DELETE PHOTO removes it (0119)', (tester) async {
    await open(tester, d: TimeDirection.timeOut);
    await toWorkPhotos(tester);
    await shoot(tester, 3);
    await tester.tap(find.byKey(const Key('work-photo-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DELETE PHOTO'));
    await tester.pumpAndSettle();
    expect(find.text('DELETE PHOTO'), findsNothing);
    expect(find.text('2 of 3 taken — take 1 more'), findsOneWidget);
    expect(button(tester, 'work-photos-next').onPressed, isNull);
  });

  testWidgets('the Time Out note is required and has no chips (0119)', (tester) async {
    await open(tester, d: TimeDirection.timeOut);
    await toTimeOutNote(tester);
    expect(find.text('What did you do today?'), findsOneWidget);
    expect(find.text('Required — explain the work you did'), findsOneWidget);
    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.text('3 work photos'), findsOneWidget);
    expect(find.text('Masonry'), findsNothing);
    expect(button(tester, 'submit').onPressed, isNull);
    expect(find.text('15 more characters needed'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('note')), 'Laid blocks');
    await tester.pump();
    expect(find.text('4 more characters needed'), findsOneWidget);
    expect(button(tester, 'submit').onPressed, isNull);
    await tester.enterText(find.byKey(const Key('note')), 'Laid hollow blocks, 2F');
    await tester.pump();
    expect(find.textContaining('more characters needed'), findsNothing);
    expect(button(tester, 'submit').onPressed, isNotNull);
  });

  testWidgets('Time Out confirmation lists the photos (0119)', (tester) async {
    attendance.savedMinutes = 585;
    await open(tester, d: TimeDirection.timeOut);
    await toTimeOutNote(tester);
    await tester.enterText(find.byKey(const Key('note')), 'Laid hollow blocks, 2F');
    await tester.pump();
    await submit(tester);
    expect(find.text('Day complete!'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('3 work photos'), findsOneWidget);
    expect(find.text('Total hours'), findsOneWidget);
    final sent = attendance.submitted.single;
    expect(sent.extraPhotos.length, 2);
    expect(sent.description, 'Laid hollow blocks, 2F');
  });

  const types = ['Carpentry', 'Electrical', 'Ceiling', 'Painting', 'Tiling', 'Masonry', 'Plumbing', 'Other'];

  testWidgets('a helper picks the type of work before the note, and it is on the confirmation (0149)', (tester) async {
    await open(tester, d: TimeDirection.timeOut, position: 'Helper');
    await toTimeOutNote(tester);
    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.text('TYPE OF WORK TODAY'), findsOneWidget);
    final question = tester.getTopLeft(find.text('What did you do today?')).dy;
    for (final t in types) {
      expect(tester.getBottomLeft(find.text(t)).dy, lessThan(question), reason: t);
    }
    expect(find.text('Tap one'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('note')), 'Helped put up the ceiling boards');
    await tester.pump();
    expect(button(tester, 'submit').onPressed, isNull, reason: 'no type of work yet');
    await tester.tap(find.text('Ceiling'));
    await tester.pump();
    expect(find.text('Tap one'), findsNothing);
    expect(find.widgetWithText(TextField, 'Helped put up the ceiling boards'), findsOneWidget, reason: 'the note stays their own words');
    await submit(tester);
    expect(find.text('Day complete!'), findsOneWidget);
    expect(find.text('Type of work'), findsOneWidget);
    expect(find.text('Ceiling'), findsOneWidget);
    expect(attendance.submitted.single.workType, 'ceiling');
  });

  testWidgets('a mason, and any Time In, see the same screens as before (0149)', (tester) async {
    await open(tester, d: TimeDirection.timeOut);
    await toTimeOutNote(tester);
    expect(find.text('TYPE OF WORK TODAY'), findsNothing);
    expect(find.text('Ceiling'), findsNothing);
    await tester.enterText(find.byKey(const Key('note')), 'Laid hollow blocks, 2F');
    await tester.pump();
    await submit(tester);
    expect(find.text('Day complete!'), findsOneWidget);
    expect(find.text('Type of work'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await open(tester, position: 'Helper');
    await toDescribe(tester);
    expect(find.text('TYPE OF WORK TODAY'), findsNothing);
    expect(button(tester, 'submit').onPressed, isNotNull);
  });

  testWidgets('Time In keeps its face photo, chips and an optional note', (tester) async {
    await open(tester);
    await toWorkPhotos(tester);
    expect(find.text('Step 2 of 4'), findsOneWidget);
    expect(lastArgs!.workPhotos, isFalse);
    await tester.tap(find.text('FAKE SHUTTER'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('YES, USE THIS PHOTO'));
    await tester.pumpAndSettle();
    expect(find.text('Optional — you can skip this'), findsOneWidget);
    expect(find.text('Masonry'), findsOneWidget);
    expect(button(tester, 'submit').onPressed, isNotNull);
  });

  testWidgets('a refusal is shown in both languages and the photo is kept', (tester) async {
    device.fix = const DeviceFix(latitude: 14.5995, longitude: 120.9842, accuracyMetres: 8, isMock: true);
    await open(tester);
    await toDescribe(tester);
    await submit(tester);
    expect(find.text('This phone is reporting a fake location. Turn off any mock location app, then try again.'), findsOneWidget);
    expect(find.text('Nagre-report ang telepono na ito ng pekeng lokasyon. I-off ang anumang mock location app, tapos subukan ulit.'),
        findsOneWidget);
    expect(find.text(retryLabel), findsNothing);
    expect(find.text('What are you working on?'), findsOneWidget);
    expect(attendance.submitted, isEmpty);
  });

  testWidgets('Location switched off sends the worker to the Location switch, then TRY AGAIN works', (tester) async {
    device.fix = const DeviceFix(locationDisabled: true);
    await open(tester);
    await toDescribe(tester);
    await submit(tester);
    await tester.ensureVisible(find.text(openSettingsLabel));
    await tester.tap(find.text(openSettingsLabel));
    await tester.pump();
    expect(routes, [SettingsRoute.locationSwitch]);

    device.fix = const DeviceFix(latitude: 14.5995, longitude: 120.9842, accuracyMetres: 8);
    await tester.ensureVisible(find.text(retryLabel));
    await tester.tap(find.text(retryLabel));
    await tester.pumpAndSettle();
    expect(find.text('All done!'), findsOneWidget);
  });

  testWidgets('back from the first step leaves the flow with nothing to explain', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('flow-back')));
    await tester.pump();
    expect(cancelled, 1);
    expect(cancelledWith, isNull);
  });

  testWidgets('back from a later step goes one step back', (tester) async {
    await open(tester);
    await toDescribe(tester);
    await tester.tap(find.byKey(const Key('flow-back')));
    await tester.pumpAndSettle();
    expect(find.text('Is this photo clear?'), findsOneWidget);
    expect(cancelled, 0);
  });

  testWidgets('giving up on the camera leaves with the reason', (tester) async {
    await open(tester);
    await tester.tap(find.text(abc.name));
    await tester.pump();
    await tester.tap(find.text('NEXT · TAKE PHOTO'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GIVE UP'));
    await tester.pump();
    expect(cancelledWith, FlowExit.cameraPermission);
  });

  testWidgets('a failed project list says why and can be retried', (tester) async {
    attendance.projectsError = const SocketException('down');
    await open(tester);
    expect(find.text('No signal right now. Try again in a moment.'), findsOneWidget);
    attendance.projectsError = null;
    await tester.tap(find.text(retryLabel));
    await tester.pumpAndSettle();
    expect(find.text(abc.name), findsOneWidget);
  });

  testWidgets('no projects at all tells the worker who to call', (tester) async {
    attendance.projects = [];
    await open(tester);
    expect(find.text('No projects are listed. Call the office.'), findsOneWidget);
  });
}
