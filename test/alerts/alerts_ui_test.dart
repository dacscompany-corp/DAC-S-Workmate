import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/alerts/alerts_controller.dart';
import 'package:workmate/alerts/alerts_remote.dart';
import 'package:workmate/app_controller.dart';
import 'package:workmate/attendance/attendance_services.dart';
import 'package:workmate/attendance/flow/time_flow_screen.dart';
import 'package:workmate/attendance/sync/queue_settled.dart';
import 'package:workmate/auth/worker_profile.dart';
import 'package:workmate/profile/account_services.dart';
import 'package:workmate/ui/home_shell.dart';
import 'package:workmate/ui/theme.dart';

import '../attendance/fakes.dart';
import '../profile/password_prompt_fakes.dart';
import 'alerts_fakes.dart';

const juan = WorkerProfile(id: 'u1', displayName: 'Juan dela Cruz', position: 'Mason', workerNo: 42, role: 'worker', status: 'active');
const question = 'Get alerts from WorkMate?';

void main() {
  late SharedPreferences prefs;
  late FakeAlertsRemote remote;
  late FakeAlertsNative native;
  late FakeNotificationPermission permission;
  late FakePasswordServer passwords;
  late QueueSettled settled;
  var shells = 0;

  setUp(() async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    remote = FakeAlertsRemote();
    native = FakeAlertsNative();
    permission = FakeNotificationPermission();
    passwords = FakePasswordServer(session: juan.id);
    settled = QueueSettled();
  });

  Future<AlertsController> letIn() async => (await buildAlerts(remote: remote, native: native, permission: permission))
    ..onAppState(Ready(juan));

  /// Home for Juan, as after a sign-in (a new Home each time).
  Future<AlertsController> show(WidgetTester tester, {AlertsController? alerts, bool ojt = false, bool password = false}) async {
    useTallPhone(tester);
    final a = alerts ?? await letIn();
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: HomeShell(
        key: ValueKey('shell${shells++}'),
        worker: juan,
        versionName: '0.24.0',
        onSignOut: () async {},
        services: AttendanceServices(
          attendance: FakeAttendance(),
          device: FakeDevice(),
          scheduler: FakeScheduler(),
          trustedNow: () async => null,
          photoUrl: (_) async => null,
          openSettings: (_) async {},
          cameraStep: (context, args) => const Text('camera'),
          queueSettled: settled,
        ),
        account: AccountServices(
          changePassword: passwords.changePassword,
          termsAcceptedAt: () async => null,
          passwordPrompt: password ? passwords.services(prefs) : null,
        ),
        showReward: !ojt,
        alerts: a,
      ),
    ));
    await tester.pumpAndSettle();
    return a;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> openProfile(WidgetTester tester) =>
      tap(tester, find.descendant(of: find.byType(NavigationBar), matching: find.text('Profile')));

  Finder inRow(String text) => find.descendant(of: find.byKey(const Key('profile-alerts')), matching: find.text(text));

  group('the question', () {
    testWidgets('comes once over Home; Not now never asks again', (tester) async {
      final a = await show(tester);
      expect(find.text(question), findsOneWidget);
      expect(find.text('We remind you to Time In and Time Out, and tell you about new tasks.'), findsOneWidget);
      await tap(tester, find.text('Not now'));
      expect(find.text(question), findsNothing);
      expect(permission.requests, 0);
      await a.refresh();
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      await show(tester);
      expect(find.text(question), findsNothing, reason: 'the next sign-in does not ask again either');
    });

    testWidgets("Turn on alerts asks Android and puts the phone on the worker's name", (tester) async {
      await show(tester);
      await tap(tester, find.text('Turn on alerts'));
      expect(find.text(question), findsNothing);
      expect(permission.requests, 1);
      expect(remote.saved.last.allowed, isTrue);
    });

    testWidgets('closing it any other way counts as Not now', (tester) async {
      final a = await show(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(a.shouldAsk, isFalse);
      expect(permission.requests, 0);
    });

    testWidgets('an answer that comes while the worker is on another tab does not interrupt it', (tester) async {
      remote.plan = const AlertsPlan(on: false);
      final a = await show(tester);
      await openProfile(tester);
      remote.plan = const AlertsPlan(on: true);
      await a.refresh();
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
    });

    testWidgets('never during a Time In; it comes when the Time In ends', (tester) async {
      remote.plan = const AlertsPlan(on: false);
      final a = await show(tester);
      await tap(tester, find.byKey(const Key('hero-time-in')));
      expect(find.byType(TimeFlowScreen), findsOneWidget);
      remote.plan = const AlertsPlan(on: true);
      await a.refresh();
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      await tap(tester, find.byKey(const Key('flow-back')));
      expect(find.text(question), findsOneWidget);
    });

    testWidgets('never over the temporary-password prompt; it comes after the password is set', (tester) async {
      passwords.reset(juan.id);
      await show(tester, password: true);
      expect(find.text('Set your own password'), findsOneWidget);
      expect(find.text(question), findsNothing);
      await tester.enterText(find.byKey(const Key('own-password')), 'bagongpass1');
      await tester.enterText(find.byKey(const Key('own-password-again')), 'bagongpass1');
      await tap(tester, find.byKey(const Key('own-password-save')));
      expect(find.text('Set your own password'), findsNothing);
      expect(find.text(question), findsOneWidget);
    });

    testWidgets('switch off, or alerts already allowed: no question', (tester) async {
      remote.plan = const AlertsPlan(on: false);
      await show(tester);
      expect(find.text(question), findsNothing);
      remote.plan = const AlertsPlan(on: true);
      permission.isAllowed = true;
      await show(tester);
      expect(find.text(question), findsNothing);
    });

    testWidgets('an OJT intern is not told about tasks', (tester) async {
      await show(tester, ojt: true);
      expect(find.text('We remind you to Time In and Time Out.'), findsOneWidget);
      expect(find.textContaining('tasks'), findsNothing);
    });
  });

  group("Profile's row", () {
    testWidgets('switch off: no row', (tester) async {
      remote.plan = const AlertsPlan(on: false);
      await show(tester);
      await openProfile(tester);
      expect(find.byKey(const Key('profile-alerts')), findsNothing);
    });

    testWidgets('On: its sheet sends a test alert and opens the phone settings', (tester) async {
      permission.isAllowed = true;
      await show(tester);
      await openProfile(tester);
      expect(inRow('Phone alerts'), findsOneWidget);
      expect(inRow('On'), findsOneWidget);
      await tap(tester, find.byKey(const Key('profile-alerts')));
      expect(find.text('Turn on alerts'), findsNothing);
      await tap(tester, find.text('Send a test alert'));
      expect(native.calls.last, 'showTest');
      await tap(tester, find.text('Open phone settings'));
      expect(permission.settingsOpened, 1);
    });

    testWidgets('Off: its sheet turns alerts on, and says so at once', (tester) async {
      await prefs.setBool('alerts_asked.u1', true);
      await show(tester);
      await openProfile(tester);
      expect(inRow('Off'), findsOneWidget);
      expect(inRow('Tap to turn on'), findsOneWidget);
      await tap(tester, find.byKey(const Key('profile-alerts')));
      expect(find.text('Send a test alert'), findsNothing, reason: 'the phone would not show it');
      await tap(tester, find.text('Turn on alerts'));
      expect(permission.requests, 1);
      expect(find.text('Send a test alert'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(inRow('On'), findsOneWidget);
    });
  });

  testWidgets('the sheets fit a small phone with big letters', (tester) async {
    await show(tester);
    tester.view.physicalSize = const Size(1080, 1920); // 360 x 640
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(find.text('Turn on alerts').hitTestable(), findsOneWidget);
    expect(find.text('Not now').hitTestable(), findsOneWidget);
    await tap(tester, find.text('Turn on alerts'));
    await openProfile(tester);
    await tester.scrollUntilVisible(find.byKey(const Key('profile-alerts')), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const Key('profile-alerts')));
    expect(find.text('Send a test alert').hitTestable(), findsOneWidget);
    expect(find.text('Open phone settings').hitTestable(), findsOneWidget);
  });
}
