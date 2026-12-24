import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/attendance_record.dart';
import 'package:workmate/attendance/history/history_controller.dart';
import 'package:workmate/attendance/history/history_screen.dart';
import 'package:workmate/ui/theme.dart';

import '../../ui/small_phone.dart';
import '../fakes.dart';

/// History on the smallest phone, 360 x 640 with letters at 1.3.
void main() {
  setUpAll(loadAppFonts);

  Future<void> show(WidgetTester tester) async {
    useSmallPhone(tester);
    final attendance = FakeAttendance()
      ..historyRecords = [
        AttendanceRecord(id: '23', workDate: '2026-09-23', status: AttendanceStatus.working, timeInAt: DateTime.parse('2026-09-23T02:45:00Z'), pending: true),
        for (var d = 22; d >= 1; d--)
          if (DateTime.utc(2026, 9, d).weekday != DateTime.sunday && d != 8 && d != 9 && d != 10)
            AttendanceRecord(
              id: '$d',
              workDate: '2026-09-${d.toString().padLeft(2, '0')}',
              status: AttendanceStatus.complete,
              timeInAt: DateTime.utc(2026, 9, d, 2, 45),
              timeOutAt: DateTime.utc(2026, 9, d, 14, 59),
              timeInProjectName: 'Santos Townhouse Building A, Second Floor',
              timeOutProjectName: 'Villa Verde Phase 2',
              totalMinutes: 734,
              timeOutPhotoPath: 'a.jpg',
              timeOutExtraPhotoPaths: const ['b.jpg', 'c.jpg', 'd.jpg', 'e.jpg'],
            ),
      ];
    final c = HistoryController(attendance: attendance, now: () => DateTime.parse('2026-09-23T04:00:00Z')); // Wednesday
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(body: SafeArea(child: HistoryScreen(controller: c, photoUrl: (_) async => null))),
    ));
    await c.refresh();
    await tester.pumpAndSettle();
  }

  Future<void> toTheEnd(WidgetTester tester, Finder last) async {
    await tester.scrollUntilVisible(last, 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('the week fits', (tester) async {
    await show(tester);
    expect(tester.takeException(), isNull);
    await toTheEnd(tester, find.byKey(const Key('day-2026-09-21')));
    expect(tester.getSize(find.byKey(const Key('day-2026-09-21'))).height, greaterThanOrEqualTo(44));
  });

  testWidgets('the month fits: seven days side by side, each easy to tap', (tester) async {
    await show(tester);
    await tester.tap(find.byKey(const Key('span-month')));
    await tester.pumpAndSettle();
    await toTheEnd(tester, find.byKey(const Key('missing-note')));
    final cell = tester.getSize(find.byKey(const Key('cal-21-worked')));
    expect(cell.width, greaterThanOrEqualTo(43), reason: 'seven in 320 leaves no more');
    expect(cell.height, greaterThanOrEqualTo(48));
  });

  testWidgets('the day sheet fits', (tester) async {
    await show(tester);
    await toTheEnd(tester, find.byKey(const Key('day-2026-09-22')));
    await tester.tap(find.byKey(const Key('day-2026-09-22')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final sheet = find.descendant(of: find.byKey(const Key('day-sheet')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('Photos of your work'), 200, scrollable: sheet);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
