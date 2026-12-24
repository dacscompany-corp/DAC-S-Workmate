import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmate/attendance/domain/attendance_record.dart';
import 'package:workmate/attendance/domain/work_date.dart';
import 'package:workmate/attendance/home/home_controller.dart';
import 'package:workmate/attendance/home/home_screen.dart';
import 'package:workmate/attendance/ui/attendance_copy.dart';
import 'package:workmate/auth/worker_profile.dart';
import 'package:workmate/ui/theme.dart';

import '../fakes.dart';

void main() {
  late FakeAttendance attendance;
  late FakeScheduler scheduler;
  late List<TimeDirection> started;
  late int seeAll;
  late int exitDismissed;
  final now = DateTime.parse('2026-08-19T02:00:00Z'); // 10:00 AM, Wednesday 19 Aug, Manila
  const worker = WorkerProfile(id: 'u1', displayName: 'Juan dela Cruz', position: 'Mason', workerNo: 42);

  Future<void> show(WidgetTester tester, {Bilingual? exit, Widget? inbox, Widget? shortcuts}) async {
    useTallPhone(tester);
    final c = HomeController(attendance: attendance, scheduler: scheduler, now: () => now);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(
        body: HomeScreen(
          worker: worker,
          controller: c,
          onStartFlow: started.add,
          onSeeHistory: () => seeAll++,
          openSettings: (_) {},
          exitNotice: exit,
          onDismissExit: () => exitDismissed++,
          inbox: inbox,
          shortcuts: shortcuts,
        ),
      ),
    ));
    await c.refresh();
    await tester.pumpAndSettle();
  }

  setUp(() {
    attendance = FakeAttendance();
    scheduler = FakeScheduler();
    started = [];
    seeAll = 0;
    exitDismissed = 0;
  });

  final timeIn = DateTime.parse('2026-08-18T23:45:00Z'); // 7:45 AM, Manila
  AttendanceRecord today(AttendanceStatus status, {bool pending = false, DateTime? timeOutAt, int? totalMinutes}) => AttendanceRecord(
        id: 'r',
        workDate: '2026-08-19',
        status: status,
        timeInAt: timeIn,
        timeInProjectName: abc.name,
        timeOutAt: timeOutAt,
        totalMinutes: totalMinutes,
        pending: pending,
      );
  const saved = 'Saved on this phone. It sends by itself when there is signal.';

  testWidgets('the greeting and the day, in words', (tester) async {
    await show(tester);
    expect(find.text('Good morning, Juan'), findsOneWidget);
    expect(find.text('Wednesday, 19 August'), findsOneWidget);
  });

  testWidgets('not timed in: the green card asks if the worker is at the site, with one Time In button', (tester) async {
    await show(tester);
    expect(find.text('Are you at the site?'), findsOneWidget);
    expect(find.text('Pick your project, then take a photo.'), findsOneWidget);
    expect(find.text('Time In'), findsOneWidget);
    expect(find.text(saved), findsNothing);
    expect(tester.getSize(find.byKey(const Key('hero-time-in'))).height, 78);
    await tester.tap(find.byKey(const Key('hero-time-in')));
    expect(started, [TimeDirection.timeIn]);
  });

  testWidgets('working: where, the hours so far, and one Time Out button', (tester) async {
    attendance.todayRecord = today(AttendanceStatus.working);
    await show(tester);
    expect(find.text('You are working'), findsOneWidget);
    expect(find.text(abc.name), findsOneWidget);
    expect(find.text('2h 15m'), findsOneWidget);
    expect(find.text('so far today'), findsOneWidget);
    expect(find.text('Time In 7:45 AM'), findsOneWidget);
    expect(find.text('Tap this when you are going home.'), findsOneWidget);
    expect(find.text('Are you at the site?'), findsNothing);
    expect(find.text(saved), findsNothing);
    expect(tester.getSize(find.byKey(const Key('hero-time-out'))).height, 78);
    await tester.tap(find.byKey(const Key('hero-time-out')));
    expect(started, [TimeDirection.timeOut]);
  });

  testWidgets('a day still on the phone says so, whatever its state', (tester) async {
    for (final status in [AttendanceStatus.working, AttendanceStatus.complete, AttendanceStatus.abandoned]) {
      attendance.todayRecord = today(status, pending: true);
      await show(tester);
      expect(find.text(saved), findsOneWidget, reason: '$status');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets("finished: Time In, Time Out and the server's total, and no button", (tester) async {
    attendance.todayRecord = today(AttendanceStatus.complete, timeOutAt: DateTime.parse('2026-08-19T09:30:00Z'), totalMinutes: 585);
    await show(tester);
    expect(find.text('Your day is finished'), findsOneWidget);
    expect(find.text('Thank you. See you tomorrow.'), findsOneWidget);
    for (final (label, value) in [('Time In', '7:45 AM'), ('Time Out', '5:30 PM'), ('Total', '9h 45m')]) {
      expect(find.text(label), findsOneWidget);
      expect(find.text(value), findsOneWidget);
    }
    expect(find.byKey(const Key('hero-time-in')), findsNothing);
    expect(find.byKey(const Key('hero-time-out')), findsNothing);
  });

  testWidgets('closed by the office: Time In only, never an invented Time Out or total', (tester) async {
    attendance.todayRecord = today(AttendanceStatus.abandoned);
    await show(tester);
    expect(find.text('This day is closed'), findsOneWidget);
    expect(find.text('There is no Time Out. Ask the office if this is wrong.'), findsOneWidget);
    expect(find.text('7:45 AM'), findsOneWidget);
    expect(find.text('Your day is finished'), findsNothing);
    expect(find.text('Total'), findsNothing);
    expect(find.text('Time Out'), findsNothing);
    expect(find.byKey(const Key('hero-time-in')), findsNothing);
  });

  testWidgets('a status this app does not know: no card and no button', (tester) async {
    attendance.todayRecord = today(AttendanceStatus.unknown);
    await show(tester);
    for (final t in ['Are you at the site?', 'You are working', 'Your day is finished', 'This day is closed']) {
      expect(find.text(t), findsNothing);
    }
    expect(find.byKey(const Key('hero-time-in')), findsNothing);
    expect(find.byKey(const Key('hero-time-out')), findsNothing);
  });

  testWidgets('from the top: today, the inbox, this week, the shortcuts', (tester) async {
    await show(tester, inbox: const SizedBox(key: Key('inbox'), height: 40), shortcuts: const SizedBox(key: Key('shortcuts'), height: 40));
    double top(Finder f) => tester.getTopLeft(f).dy;
    final order = [
      top(find.byKey(const Key('greeting'))),
      top(find.byKey(const Key('hero-time-in'))),
      top(find.byKey(const Key('inbox'))),
      top(find.byKey(const Key('week-dot-2026-08-19-empty'))),
      top(find.byKey(const Key('shortcuts'))),
    ];
    expect(order, [...order]..sort());
  });

  testWidgets('no signal and nothing on the phone: Time In is still offered', (tester) async {
    attendance.todayError = const SocketException('down');
    await show(tester);
    expect(find.text('No signal right now. Try again in a moment.'), findsOneWidget);
    expect(find.text('Walang signal ngayon. Subukan ulit mamaya.'), findsOneWidget);
    expect(find.byKey(const Key('hero-time-in')), findsOneWidget);
  });

  testWidgets('a server refusal hides the button', (tester) async {
    attendance.todayError = const PostgrestException(message: 'ACCOUNT_INACTIVE', code: 'P0001');
    await show(tester);
    expect(find.text('This account is turned off. Call the office.'), findsOneWidget);
    expect(find.byKey(const Key('hero-time-in')), findsNothing);
  });

  testWidgets('a refused submission is explained until dismissed', (tester) async {
    attendance.refused = [refusedRow()];
    await show(tester);
    expect(find.text('Your Time In on 19 Aug was not accepted.'), findsOneWidget);
    expect(find.text('You are too far from the project to record attendance. Move closer to the site and try again.'),
        findsOneWidget);
    await tester.tap(find.text(dismissLabel));
    await tester.pumpAndSettle();
    expect(attendance.dismissed, ['e9']);
    expect(find.text('Your Time In on 19 Aug was not accepted.'), findsNothing);
  });

  testWidgets('the exit notice explains a cancelled flow', (tester) async {
    await show(tester, exit: flowCancelledByCamera(TimeDirection.timeIn));
    expect(find.text('Time In was not recorded. The camera permission is off, and the photo is the proof of attendance.'),
        findsOneWidget);
    await tester.tap(find.text(dismissLabel));
    expect(exitDismissed, 1);
  });

  testWidgets('pulling down re-reads today', (tester) async {
    await show(tester);
    await tester.pumpAndSettle();
    expect(scheduler.sendNows, 1);
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(scheduler.sendNows, 2);
  });

  testWidgets('See all opens History', (tester) async {
    await show(tester);
    await tester.tap(find.text('See all'));
    expect(seeAll, 1);
  });

  testWidgets('today is marked worked on the strip as soon as the phone has a record', (tester) async {
    attendance.todayRecord = AttendanceRecord(
      id: 'r',
      workDate: '2026-08-19',
      status: AttendanceStatus.working,
      timeInAt: DateTime.parse('2026-08-18T23:45:00Z'),
      pending: true,
    );
    await show(tester);
    expect(find.byKey(const Key('week-dot-2026-08-19-worked')), findsOneWidget);
  });
}
