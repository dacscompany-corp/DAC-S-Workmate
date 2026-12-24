import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/attendance_record.dart';
import 'package:workmate/attendance/history/history_controller.dart';
import 'package:workmate/attendance/history/history_screen.dart';
import 'package:workmate/attendance/history/photo_viewer.dart';
import 'package:workmate/attendance/ui/attendance_copy.dart';
import 'package:workmate/ui/theme.dart';

import '../fakes.dart';

void main() {
  late FakeAttendance attendance;
  final now = DateTime.parse('2026-08-26T02:00:00Z'); // Wednesday 26 Aug, Manila

  Future<HistoryController> show(WidgetTester tester, {PhotoUrl? photoUrl, bool markMissing = true}) async {
    useTallPhone(tester);
    final c = HistoryController(attendance: attendance, now: () => now);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(body: HistoryScreen(controller: c, photoUrl: photoUrl ?? (_) async => null, markMissing: markMissing)),
    ));
    await c.refresh();
    await tester.pumpAndSettle();
    return c;
  }

  setUp(() => attendance = FakeAttendance());

  testWidgets('a week with a closed day, a gap and an open day', (tester) async {
    attendance.historyRecords = [
      AttendanceRecord(
        id: 'b',
        workDate: '2026-08-26',
        status: AttendanceStatus.working,
        timeInAt: DateTime.parse('2026-08-25T23:45:00Z'),
        timeInProjectName: abc.name,
      ),
      AttendanceRecord(
        id: 'a',
        workDate: '2026-08-24',
        status: AttendanceStatus.complete,
        timeInAt: DateTime.parse('2026-08-24T00:00:00Z'),
        timeOutAt: DateTime.parse('2026-08-24T09:45:00Z'),
        timeInProjectName: abc.name,
        timeOutProjectName: abc.name,
        totalMinutes: 585,
      ),
    ];
    await show(tester);
    expect(find.text('My attendance'), findsOneWidget);
    expect(find.text('Tap a day to see its photos'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('days worked'), findsOneWidget);
    expect(find.text('total hours'), findsOneWidget);
    expect(find.text('9h 45m'), findsNWidgets(2)); // the total, and the closed day's pill
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('26'), findsOneWidget);
    expect(find.text('Working'), findsOneWidget);
    expect(find.text('7:45 AM'), findsOneWidget);
    expect(find.text('Not yet'), findsOneWidget);
    expect(find.text('Tue'), findsOneWidget);
    expect(find.text('No record'), findsOneWidget);
    expect(find.text('Mon'), findsOneWidget);
    expect(find.text('8:00 AM'), findsOneWidget);
    expect(find.text('5:45 PM'), findsOneWidget);
  });

  testWidgets('a day still on the phone says so', (tester) async {
    attendance.historyRecords = [
      AttendanceRecord(
        id: 'b',
        workDate: '2026-08-26',
        status: AttendanceStatus.working,
        timeInAt: DateTime.parse('2026-08-25T23:45:00Z'),
        pending: true,
      ),
    ];
    await show(tester);
    expect(find.text('Not sent yet'), findsOneWidget);
  });

  testWidgets('Month asks for the whole month', (tester) async {
    await show(tester);
    await tester.tap(find.text('This month'));
    await tester.pumpAndSettle();
    expect(attendance.historyCalls.last, ('2026-08-01', '2026-08-26'));
    expect(find.text('August 2026'), findsOneWidget);
  });

  testWidgets('one day is one day', (tester) async {
    attendance.historyRecords = [const AttendanceRecord(id: 'a', workDate: '2026-08-24', status: AttendanceStatus.complete, totalMinutes: 585)];
    await show(tester);
    expect(find.text('day worked'), findsOneWidget);
  });

  testWidgets('a gap: "No record" with signal, "Not on this phone" without; today says it is not timed in yet', (tester) async {
    attendance.historyRecords = [const AttendanceRecord(id: 'a', workDate: '2026-08-24', status: AttendanceStatus.complete)];
    final c = await show(tester);
    expect(find.text('No record'), findsOneWidget);
    expect(find.text('No Time In yet'), findsOneWidget);
    attendance.historyFromServer = false;
    await c.refresh();
    await tester.pumpAndSettle();
    expect(find.text('No record'), findsNothing);
    expect(find.text('Not on this phone'), findsNWidgets(2));
    expect(find.text('No signal. Showing only the days saved on this phone.'), findsOneWidget);
  });

  testWidgets('an empty Sunday is left out of the week', (tester) async {
    useTallPhone(tester);
    final c = HistoryController(attendance: attendance, now: () => DateTime.parse('2026-08-30T02:00:00Z')); // Sunday 30 Aug
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(body: HistoryScreen(controller: c, photoUrl: (_) async => null)),
    ));
    await c.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Sat'), findsOneWidget);
    expect(find.text('Today'), findsNothing);
    attendance.historyRecords = [const AttendanceRecord(id: 'a', workDate: '2026-08-30', status: AttendanceStatus.working)];
    await c.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget, reason: 'a worked Sunday stays');
  });

  group('the month is a calendar', () {
    AttendanceRecord day(int d) => AttendanceRecord(
          id: '$d',
          workDate: '2026-08-${d.toString().padLeft(2, '0')}',
          status: AttendanceStatus.complete,
          timeInAt: DateTime.utc(2026, 8, d, 0),
          totalMinutes: 540,
        );

    /// Every working day of August up to Tuesday the 25th, except [missed].
    void work({Set<int> missed = const {}}) => attendance.historyRecords = [
          for (var d = 25; d >= 1; d--)
            if (DateTime.utc(2026, 8, d).weekday != DateTime.sunday && !missed.contains(d)) day(d),
        ];

    Finder cell(int d, String state) => find.byKey(Key('cal-$d-$state'));

    Future<void> month(WidgetTester tester, {bool markMissing = true}) async {
      await show(tester, markMissing: markMissing);
      await tester.tap(find.byKey(const Key('span-month')));
      await tester.pumpAndSettle();
    }

    testWidgets('worked, today, ahead and Sundays each look their own', (tester) async {
      work();
      await month(tester);
      expect(cell(24, 'worked'), findsOneWidget);
      expect(cell(23, 'empty'), findsOneWidget, reason: 'a Sunday');
      expect(cell(26, 'today'), findsOneWidget);
      expect(cell(31, 'ahead'), findsOneWidget);
      expect(find.byKey(const Key('missing-note')), findsNothing);
      expect(find.text('No record'), findsNothing, reason: 'nothing to explain');
      expect(find.byKey(const Key('day-2026-08-24')), findsNothing, reason: 'the calendar stands in place of the list');
    });

    testWidgets('one missed day', (tester) async {
      work(missed: {4});
      await month(tester);
      expect(cell(4, 'missing'), findsOneWidget);
      expect(find.text('Tuesday, 4 August has no record.'), findsOneWidget);
      expect(find.text('Did you work that day? Tell the office.'), findsOneWidget);
      expect(find.text('No record'), findsOneWidget, reason: 'the key to the colours');
    });

    testWidgets('three missed days', (tester) async {
      work(missed: {4, 6, 12});
      await month(tester);
      expect(find.text('3 days have no record: 4, 6 and 12 August.'), findsOneWidget);
      expect(find.text('Did you work those days? Tell the office.'), findsOneWidget);
    });

    testWidgets('without signal: no red day, and it says why', (tester) async {
      work(missed: {4});
      attendance.historyFromServer = false;
      await month(tester);
      expect(cell(4, 'empty'), findsOneWidget);
      expect(find.byKey(const Key('missing-note')), findsNothing);
      expect(find.text('No signal. Showing only the days saved on this phone.'), findsOneWidget);
    });

    testWidgets('an OJT intern: no red day and no note', (tester) async {
      work(missed: {4});
      await month(tester, markMissing: false);
      expect(cell(4, 'empty'), findsOneWidget);
      expect(find.byKey(const Key('missing-note')), findsNothing);
    });

    testWidgets('a worked day opens its sheet; a day with no record opens nothing', (tester) async {
      work(missed: {4});
      await month(tester);
      await tester.tap(cell(4, 'missing'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('day-sheet')), findsNothing);
      await tester.tap(cell(24, 'worked'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('day-sheet')), findsOneWidget);
      expect(find.text('Monday, 24 August'), findsOneWidget);
    });

    testWidgets('today opens too once it has a record', (tester) async {
      work();
      attendance.historyRecords = [day(26), ...attendance.historyRecords];
      await month(tester);
      await tester.tap(cell(26, 'today'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('day-sheet')), findsOneWidget);
    });

    testWidgets('each day is spoken', (tester) async {
      work(missed: {4});
      await month(tester);
      for (final words in ['Monday, 24 August, worked', 'Tuesday, 4 August, no record', 'Wednesday, 26 August, today']) {
        expect(find.bySemanticsLabel(words), findsOneWidget);
      }
    });
  });

  testWidgets('offline with nothing saved says so, and can be retried', (tester) async {
    attendance.historyError = const SocketException('down');
    await show(tester);
    expect(find.text('No signal right now. Try again in a moment.'), findsOneWidget);
    await tester.tap(find.text(retryLabel));
    await tester.pumpAndSettle();
    expect(attendance.historyCalls.length, 2);
  });

  testWidgets('pulling down reads the days again', (tester) async {
    await show(tester);
    expect(attendance.historyCalls.length, 1);
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(attendance.historyCalls.length, 2);
  });

  AttendanceRecord closedDay({String? outProject, String? inPhoto, String? outPhoto, bool pending = false}) => AttendanceRecord(
        id: 'a',
        workDate: '2026-08-24',
        status: AttendanceStatus.complete,
        timeInAt: DateTime.parse('2026-08-24T00:00:00Z'),
        timeOutAt: DateTime.parse('2026-08-24T09:45:00Z'),
        timeInProjectName: abc.name,
        timeOutProjectName: outProject ?? abc.name,
        totalMinutes: 585,
        timeInPhotoPath: inPhoto,
        timeOutPhotoPath: outPhoto,
        pending: pending,
      );

  final card = find.byKey(const Key('day-2026-08-24'));
  Finder inCard(Finder f) => find.descendant(of: card, matching: f);

  testWidgets('Week / Month is one switch that says which half is chosen', (tester) async {
    await show(tester);
    final handle = tester.ensureSemantics();
    expect(tester.getSemantics(find.byKey(const Key('span-week'))), containsSemantics(isSelected: true));
    expect(tester.getSemantics(find.byKey(const Key('span-month'))), containsSemantics(isSelected: false));
    expect(tester.getSize(find.byKey(const Key('span-week'))).width, tester.getSize(find.byKey(const Key('span-month'))).width);
    await tester.tap(find.byKey(const Key('span-month')));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.byKey(const Key('span-month'))), containsSemantics(isSelected: true));
    expect(attendance.historyCalls.last, ('2026-08-01', '2026-08-26'));
    handle.dispose();
  });

  testWidgets('a day in the week: In above Out, its hours, and no photo asked for', (tester) async {
    final asked = <String?>[];
    attendance.historyRecords = [closedDay(inPhoto: 'in.jpg', outPhoto: 'out.jpg')];
    await show(tester, photoUrl: (p) async {
      asked.add(p);
      return null;
    });
    expect(tester.getTopLeft(inCard(find.text('Out'))).dy, greaterThan(tester.getTopLeft(inCard(find.text('In'))).dy));
    expect(inCard(find.text('9h 45m')), findsOneWidget);
    expect(inCard(find.byIcon(Icons.chevron_right)), findsOneWidget);
    expect(asked, isEmpty, reason: 'photos are fetched only when the day is opened');
  });

  testWidgets('tapping a day opens its sheet: the hours, both legs, the places; then the photos are asked for', (tester) async {
    final asked = <String?>[];
    attendance.historyRecords = [closedDay(outProject: 'Villa Verde', inPhoto: 'in.jpg', outPhoto: 'out.jpg', pending: true)];
    await show(tester, photoUrl: (p) async {
      asked.add(p);
      return null;
    });
    await tester.tap(card);
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('day-sheet'));
    Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
    expect(sheet, findsOneWidget);
    expect(inSheet(find.text('Monday, 24 August')), findsOneWidget);
    expect(inSheet(find.text('Not sent yet')), findsOneWidget);
    expect(inSheet(find.text('You worked 9h 45m', findRichText: true)), findsOneWidget);
    expect(inSheet(find.text('9h 45m')), findsNothing, reason: 'said once');
    expect(inSheet(find.text('8:00 AM')), findsOneWidget);
    expect(inSheet(find.text('5:45 PM')), findsOneWidget);
    expect(inSheet(find.text('In: ${abc.name} · Out: Villa Verde')), findsOneWidget);
    expect(asked.toSet(), {'in.jpg', 'out.jpg'});
    expect(find.byKey(const Key('day-photo-in')), findsNothing, reason: 'no link, nothing to open');
  });

  testWidgets('an open day in the sheet: Time Out is "Not yet" and names no place', (tester) async {
    attendance.historyRecords = [
      AttendanceRecord(
        id: 'b',
        workDate: '2026-08-26',
        status: AttendanceStatus.working,
        timeInAt: DateTime.parse('2026-08-25T23:45:00Z'),
        timeInProjectName: abc.name,
        timeOutProjectName: 'Should not show',
      ),
    ];
    await show(tester);
    await tester.tap(find.byKey(const Key('day-2026-08-26')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('day-sheet'));
    expect(find.descendant(of: sheet, matching: find.text('Not yet')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Working')), findsOneWidget);
    expect(find.textContaining('Should not show'), findsNothing);
    expect(find.textContaining('You worked', findRichText: true), findsNothing);
  });

  /// Monday the 24th, two days ago, with a Time In and no Time Out.
  AttendanceRecord noOut(AttendanceStatus status) =>
      AttendanceRecord(id: 'x', workDate: '2026-08-24', status: status, timeInAt: DateTime.parse('2026-08-24T00:00:00Z'), totalMinutes: 0);

  for (final status in [AttendanceStatus.abandoned, AttendanceStatus.working]) {
    testWidgets('an earlier day without a Time Out (${status.name}) says so everywhere, and never "Not yet"', (tester) async {
      attendance.historyRecords = [noOut(status)];
      await show(tester);
      expect(inCard(find.text('No Time Out')), findsOneWidget);
      expect(inCard(find.text('None')), findsOneWidget);
      expect(find.text('Not yet'), findsNothing);
      await tester.tap(card);
      await tester.pumpAndSettle();
      final sheet = find.byKey(const Key('day-sheet'));
      expect(find.descendant(of: sheet, matching: find.text('No Time Out')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('None')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('Not yet')), findsNothing);
      expect(find.textContaining('You worked', findRichText: true), findsNothing);
      await tester.tap(find.byKey(const Key('wm-sheet-close')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('span-month')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cal-24-noTimeOut')), findsOneWidget);
      expect(find.text('No Time Out'), findsOneWidget, reason: 'the key to the colours');
      expect(find.bySemanticsLabel('Monday, 24 August, no Time Out'), findsOneWidget);
    });
  }

  testWidgets('a photo that has a link can be opened full screen', (tester) async {
    attendance.historyRecords = [closedDay(inPhoto: 'in.jpg')];
    await show(tester, photoUrl: (p) async => 'https://example.invalid/$p');
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('day-photo-in')), findsOneWidget);
    expect(find.byKey(const Key('day-photo-out')), findsNothing, reason: 'no Time Out photo');
    expect(
      find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Time In photo, open full screen' && w.properties.button == true),
      findsOneWidget,
      reason: 'TalkBack hears what the photo opens',
    );
    await tester.tap(find.byKey(const Key('day-photo-in')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PhotoViewer), findsOneWidget);
    expect(find.text('Time In · 8:00 AM'), findsOneWidget);
  });

  testWidgets("a Time Out's other work photos show under the day, and open full screen (0119)", (tester) async {
    final day = closedDay(inPhoto: 'in.jpg', outPhoto: 'out.jpg');
    attendance.historyRecords = [
      AttendanceRecord(
        id: day.id,
        workDate: day.workDate,
        status: day.status,
        timeInAt: day.timeInAt,
        timeOutAt: day.timeOutAt,
        timeInProjectName: day.timeInProjectName,
        timeOutProjectName: day.timeOutProjectName,
        totalMinutes: day.totalMinutes,
        timeInPhotoPath: day.timeInPhotoPath,
        timeOutPhotoPath: day.timeOutPhotoPath,
        timeOutExtraPhotoPaths: const ['out-2.jpg', 'out-3.jpg'],
      ),
    ];
    await show(tester, photoUrl: (p) async => 'https://example.invalid/$p');
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('Photos of your work'), findsOneWidget);
    expect(find.byKey(const Key('day-photo-out')), findsOneWidget, reason: 'the first one is on the Time Out card');
    expect(find.byKey(const Key('day-work-photo-0')), findsOneWidget);
    expect(find.byKey(const Key('day-work-photo-1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('day-work-photo-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PhotoViewer), findsOneWidget);
    expect(find.text('Time Out · work photo 3'), findsOneWidget);
  });

  testWidgets('a day without extra work photos shows no extra row', (tester) async {
    attendance.historyRecords = [closedDay(inPhoto: 'in.jpg', outPhoto: 'out.jpg')];
    await show(tester, photoUrl: (p) async => 'https://example.invalid/$p');
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('Photos of your work'), findsNothing);
  });

  testWidgets('a day with no record opens nothing', (tester) async {
    await show(tester);
    await tester.tap(find.text('No record').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('day-sheet')), findsNothing);
  });

  testWidgets('the photo viewer says whose proof it is, and closes', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => PhotoViewer(image: MemoryImage(Uint8List(0)), heading: 'Wednesday, 26 Aug', caption: 'Time In · 7:45 AM'),
          )),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('PROOF'), findsOneWidget);
    expect(find.text('Wednesday, 26 Aug'), findsOneWidget);
    expect(find.text('Time In · 7:45 AM'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('PROOF'), findsNothing);
  });
}
