import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/attendance_services.dart';
import 'package:workmate/attendance/domain/attendance_record.dart';
import 'package:workmate/attendance/domain/work_date.dart';
import 'package:workmate/attendance/sync/queue_settled.dart';
import 'package:workmate/auth/login_failure.dart';
import 'package:workmate/auth/worker_profile.dart';
import 'package:workmate/profile/account_services.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/domain/remote_request.dart';
import 'package:workmate/requests/detail/request_sheet.dart';
import 'package:workmate/requests/domain/request_status.dart';
import 'package:workmate/requests/requests_services.dart';
import 'package:workmate/terms/attendance_terms.dart';
import 'package:workmate/ui/home_shell.dart';
import 'package:workmate/ui/login_screen.dart';
import 'package:workmate/ui/terms_screen.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/widget/start_flow.dart';
import 'package:workmate/workplan/ui/task_sheet.dart';
import 'package:workmate/workplan/workplan_services.dart';

import '../attendance/fakes.dart';
import '../requests/domain/request_models_test.dart' show requestDoc;
import '../requests/request_fakes.dart';
import '../workplan/workplan_fakes.dart';

Widget wrap(Widget w) => MaterialApp(theme: workMateTheme(), home: w);

void main() {
  BorderSide passwordBorder(WidgetTester tester) =>
      tester.widget<TextField>(find.byKey(const Key('password'))).decoration!.enabledBorder!.borderSide;

  Future<void> logInWith(WidgetTester tester, LoginFailure? answer) async {
    await tester.pumpWidget(wrap(LoginScreen(initialNotice: null, onSignIn: (_, _) async => answer)));
    await tester.enterText(find.byKey(const Key('email')), 'a@b.c');
    await tester.enterText(find.byKey(const Key('password')), 'x');
    await tester.ensureVisible(find.byKey(const Key('log-in')));
    await tester.tap(find.byKey(const Key('log-in')));
    await tester.pumpAndSettle();
  }

  testWidgets('log in asks for the email from the office, and has no sign up yet (Design 1)', (tester) async {
    await tester.pumpWidget(wrap(LoginScreen(onSignIn: (_, _) async => null)));
    expect(find.text('Log in'), findsNWidgets(2), reason: 'the title and the button');
    expect(find.text('Email from the office'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('No account? Forgot your password? Call the office.'), findsOneWidget);
    expect(find.textContaining('Sign up'), findsNothing);
    expect(passwordBorder(tester).color, isNot(WmColors.danger));
  });

  testWidgets('a wrong password: both languages, how to check it, and a red password box', (tester) async {
    await logInWith(tester, LoginFailure.wrongCredentials);
    expect(find.text('That email and password do not match.'), findsOneWidget);
    expect(find.text('Hindi tugma ang email at password.'), findsOneWidget);
    expect(find.text('Tap Show to see what you typed.'), findsOneWidget);
    expect(passwordBorder(tester).color, WmColors.danger);
  });

  testWidgets('no signal at log in: the password is not blamed', (tester) async {
    await logInWith(tester, LoginFailure.noConnection);
    expect(find.text('No signal right now. Try again in a moment.'), findsOneWidget);
    expect(find.text('Walang signal ngayon. Subukan ulit mamaya.'), findsOneWidget);
    expect(find.text('Tap Show to see what you typed.'), findsNothing);
    expect(passwordBorder(tester).color, isNot(WmColors.danger));
  });

  testWidgets('Show and Hide the password', (tester) async {
    await tester.pumpWidget(wrap(LoginScreen(onSignIn: (_, _) async => null)));
    bool hidden() => tester.widget<TextField>(find.byKey(const Key('password'))).obscureText;
    expect(hidden(), true);
    await tester.tap(find.text('Show'));
    await tester.pump();
    expect(hidden(), false);
    expect(find.text('Hide'), findsOneWidget);
  });

  testWidgets('terms cannot be accepted until the box is ticked', (tester) async {
    var accepted = 0;
    await tester.pumpWidget(wrap(TermsScreen(onAccept: () async {
      accepted++;
      return null;
    })));
    expect(find.text(AttendanceTerms.clauses.first.english), findsOneWidget);
    await tester.tap(find.text('ACCEPT & CONTINUE'));
    await tester.pump();
    expect(accepted, 0);
    await tester.tap(find.text('I have read and I agree.'));
    await tester.pump();
    await tester.tap(find.text('ACCEPT & CONTINUE'));
    await tester.pump();
    expect(accepted, 1);
  });

  AttendanceServices fakeServices([FakeAttendance? attendance]) => AttendanceServices(
        attendance: attendance ?? FakeAttendance(),
        device: FakeDevice(),
        scheduler: FakeScheduler(),
        trustedNow: () async => null,
        photoUrl: (_) async => null,
        openSettings: (_) async {},
        cameraStep: (context, args) => const Text('camera'),
      );

  Future<void> showShell(WidgetTester tester, {StartFlowInbox? inbox, FakeAttendance? attendance}) async {
    useTallPhone(tester);
    await tester.pumpWidget(wrap(HomeShell(
      startRequests: inbox,
      worker: const WorkerProfile(id: 'u1', displayName: 'Juan dela Cruz', position: 'Mason', workerNo: 42),
      versionName: '0.2.0',
      onSignOut: () async {},
      services: fakeServices(attendance),
      account: AccountServices(changePassword: (_) async {}, termsAcceptedAt: () async => null),
    )));
    await tester.pumpAndSettle();
  }

  testWidgets('home greets the worker and offers Time In, with History and Profile tabs', (tester) async {
    await showShell(tester);
    expect(tester.widget<Text>(find.byKey(const Key('greeting'))).data, endsWith(', Juan'));
    expect(find.text('Mason · W-0042'), findsNothing, reason: 'the name and the ID are on Profile');
    expect(find.byKey(const Key('hero-time-in')), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.textContaining('DACS Attendance'), findsNothing);
  });

  testWidgets('Time In opens the flow full screen, and Back returns home', (tester) async {
    await showShell(tester);
    await tester.tap(find.byKey(const Key('hero-time-in')));
    await tester.pumpAndSettle();
    expect(find.text('Which project today?'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.byKey(const Key('flow-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hero-time-in')), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('a widget Time In tap on a fresh day opens the flow', (tester) async {
    final inbox = StartFlowInbox()..put(TimeDirection.timeIn);
    await showShell(tester, inbox: inbox);
    expect(find.text('Which project today?'), findsOneWidget);
    expect(inbox.pending, isNull);
  });

  testWidgets('a stale widget Time Out stays on Home and is forgotten', (tester) async {
    final inbox = StartFlowInbox()..put(TimeDirection.timeOut);
    await showShell(tester, inbox: inbox);
    expect(find.byKey(const Key('hero-time-in')), findsOneWidget);
    expect(find.text('Which project today?'), findsNothing);
    expect(inbox.pending, isNull);
  });

  testWidgets('a widget tap while on Profile comes back to Home first', (tester) async {
    final inbox = StartFlowInbox();
    await showShell(tester, inbox: inbox);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    inbox.put(TimeDirection.timeIn);
    await tester.pumpAndSettle();
    expect(find.text('Which project today?'), findsOneWidget);
  });

  testWidgets('the History tab shows the worker\'s days', (tester) async {
    await showShell(tester);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('My attendance'), findsOneWidget);
  });

  testWidgets('back in the app on the History tab, the days are read again: yesterday must not stay "Today"', (tester) async {
    final attendance = FakeAttendance();
    await showShell(tester, attendance: attendance);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    final before = attendance.historyCalls.length;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(attendance.historyCalls.length, before + 2, reason: "Home's week, and History itself");
  });

  testWidgets('Profile keeps Log out and the version', (tester) async {
    await showShell(tester);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Log out'), findsOneWidget);
    expect(find.text('WorkMate version 0.2.0'), findsOneWidget);
  });

  testWidgets('Home stops saying "Saved on this phone" as soon as a background send lands', (tester) async {
    useTallPhone(tester);
    final attendance = FakeAttendance()
      ..todayRecord = AttendanceRecord(
          id: 'r', workDate: '2026-10-02', status: AttendanceStatus.working, timeInAt: DateTime.now().toUtc(), pending: true);
    final scheduler = FakeScheduler();
    final settled = QueueSettled();
    await tester.pumpWidget(wrap(HomeShell(
      worker: const WorkerProfile(id: 'u1', displayName: 'Juan dela Cruz', position: 'Mason', workerNo: 42),
      versionName: '0.3.0',
      onSignOut: () async {},
      account: AccountServices(changePassword: (_) async {}, termsAcceptedAt: () async => null),
      services: AttendanceServices(
        attendance: attendance,
        device: FakeDevice(),
        scheduler: scheduler,
        trustedNow: () async => null,
        photoUrl: (_) async => null,
        openSettings: (_) async {},
        cameraStep: (context, args) => const Text('camera'),
        queueSettled: settled,
      ),
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved on this phone.'), findsOneWidget);
    final sendsBefore = scheduler.sendNows;

    attendance.todayRecord = AttendanceRecord(
        id: 'r', workDate: '2026-10-02', status: AttendanceStatus.working, timeInAt: DateTime.now().toUtc());
    settled.fire();
    await tester.pumpAndSettle();
    expect(find.text('You are working'), findsOneWidget);
    expect(find.textContaining('Saved on this phone.'), findsNothing);
    expect(scheduler.sendNows, sendsBefore); // no send loop
  });

  testWidgets('with Requests: a Requests tab with a red number, and the Fix row opens the request', (tester) async {
    useTallPhone(tester);
    final api = FakeRequestsApi()
      ..view = RequestsView(entries: [RequestEntry(state: SyncState.needsResolution, remote: RemoteRequest.fromJson(requestDoc()))]);
    await tester.pumpWidget(wrap(HomeShell(
      worker: const WorkerProfile(id: 'u1', displayName: 'Juan dela Cruz', position: 'Mason', workerNo: 42),
      versionName: '0.4.0',
      onSignOut: () async {},
      services: fakeServices(),
      account: AccountServices(changePassword: (_) async {}, termsAcceptedAt: () async => null),
      requests: RequestsServices(api: api, takePhoto: (_) async => null),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Requests'), findsWidgets);
    expect(find.text('Request · Santos Townhouse · Main Contract'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('requests-badge')), matching: find.text('1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('needs-fixRequest-r1')));
    await tester.pumpAndSettle();
    expect(find.byType(RequestSheet), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Requests').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-request')), findsOneWidget);
    expect(find.text('Needs resolution'), findsOneWidget);
    // History still works from its own tab.
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('My attendance'), findsOneWidget);
  });
  testWidgets('with My Work: a My Work tab with a number, and the Read row opens the task', (tester) async {
    useTallPhone(tester);
    final work = FakeWorkPlanApi()..view = viewWithUnread();
    await tester.pumpWidget(wrap(HomeShell(
      worker: const WorkerProfile(id: 'u1', displayName: 'Juan dela Cruz', position: 'Mason', workerNo: 42),
      versionName: '0.6.0',
      onSignOut: () async {},
      services: fakeServices(),
      account: AccountServices(changePassword: (_) async {}, termsAcceptedAt: () async => null),
      requests: RequestsServices(api: FakeRequestsApi(), takePhoto: (_) async => null),
      workPlan: WorkPlanServices(api: work, takePhoto: (_) async => null),
    )));
    await tester.pumpAndSettle();
    expect(find.text('My Work'), findsWidgets);
    expect(find.text('Wall prep'), findsOneWidget);
    expect(find.text('New task from the office'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('my-work-badge')), matching: find.text('1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('needs-read-t1')));
    await tester.pumpAndSettle();
    expect(find.byType(TaskSheet), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Work').last);
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('chip-today')), matching: find.text('1')), findsOneWidget);
    // Requests still has its own tab.
    await tester.tap(find.text('Requests').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-request')), findsOneWidget);
  });
}
