import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/attendance/attendance_services.dart';
import 'package:workmate/agreements/agreements_services.dart';
import 'package:workmate/attendance/flow/time_flow_screen.dart';
import 'package:workmate/attendance/sync/queue_settled.dart';
import 'package:workmate/tools/data/tools_saved_copy.dart';
import 'package:workmate/tools/tools_services.dart';
import 'package:workmate/auth/worker_profile.dart';
import 'package:workmate/profile/account_services.dart';
import 'package:workmate/requests/requests_services.dart';
import 'package:workmate/ui/home_shell.dart';
import 'package:workmate/ui/ready_home.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/workplan/workplan_services.dart';

import '../attendance/fakes.dart';
import '../agreements/agreement_fakes.dart';
import '../requests/request_fakes.dart';
import '../tools/tool_fakes.dart';
import '../workplan/workplan_fakes.dart';

const juan = WorkerProfile(id: 'u1', displayName: 'Juan dela Cruz', position: 'Mason', workerNo: 42, role: 'worker');

Widget still(Widget w) => MaterialApp(
      theme: workMateTheme(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      home: w,
    );

void main() {
  late FakeRewards rewards;

  setUp(() {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
    rewards = FakeRewards();
  });

  Future<void> show(WidgetTester tester, {required bool ojt}) async {
    useTallPhone(tester);
    // As app.dart builds it: an OJT account gets none of the crew modules.
    await tester.pumpWidget(still(HomeShell(
      worker: juan,
      versionName: '0.20.0',
      onSignOut: () async {},
      services: AttendanceServices(
        attendance: FakeAttendance(),
        device: FakeDevice(),
        scheduler: FakeScheduler(),
        trustedNow: () async => null,
        photoUrl: (_) async => null,
        openSettings: (_) async {},
        cameraStep: (context, args) => const Text('camera'),
        queueSettled: QueueSettled(),
        rewards: rewards,
      ),
      account: AccountServices(changePassword: (_) async {}, termsAcceptedAt: () async => null),
      workPlan: ojt ? null : WorkPlanServices(api: FakeWorkPlanApi(), takePhoto: (_) async => null),
      requests: ojt ? null : RequestsServices(api: FakeRequestsApi(), takePhoto: (_) async => null),
      showReward: !ojt,
    )));
    await tester.pumpAndSettle();
  }

  testWidgets('OJT home: only Home, History, Profile tabs; no shortcuts row; no reward strip', (tester) async {
    await show(tester, ojt: true);
    final bar = find.byType(NavigationBar);
    for (final label in ['Home', 'History', 'Profile']) {
      expect(find.descendant(of: bar, matching: find.text(label)), findsOneWidget, reason: label);
    }
    for (final label in ['My Work', 'Requests']) {
      expect(find.descendant(of: bar, matching: find.text(label)), findsNothing, reason: label);
    }
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(find.byKey(const ValueKey('home-inbox')), findsNothing);
    expect(find.byKey(const Key('shortcut-new-request')), findsNothing);
    expect(rewards.weekStarts, isEmpty, reason: 'the reward is never requested');
    expect(find.text('Time In'), findsWidgets);
  });

  testWidgets('crew home unchanged: Home, My Work, Requests, History, Profile, and the reward is asked for', (tester) async {
    await show(tester, ojt: false);
    final bar = find.byType(NavigationBar);
    for (final label in ['Home', 'My Work', 'Requests', 'History', 'Profile']) {
      expect(find.descendant(of: bar, matching: find.text(label)), findsOneWidget, reason: label);
    }
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(rewards.weekStarts, isNotEmpty);
  });

  group('HomeModules (what an account is given)', () {
    late HomeModules crew;
    setUp(() async {
      final prefs = await SharedPreferences.getInstance();
      crew = HomeModules(
        requests: RequestsServices(api: FakeRequestsApi(), takePhoto: (_) async => null),
        workPlan: WorkPlanServices(api: FakeWorkPlanApi(), takePhoto: (_) async => null),
        tools: ToolsServices(remote: FakeToolsRemote(), store: MemoryToolPendingStore(), saved: ToolsSavedCopy(prefs)),
        agreements: AgreementsServices(remote: FakeAgreementsRemote()),
        scopes: FakeLineScopesRemote(),
        requestsFailedToStart: true,
        workPlanFailedToStart: true,
      );
    });

    test('OJT: no crew module, no failed-to-start word, no reward', () {
      final m = crew.forAccount(ojt: true);
      expect(m.requests, isNull);
      expect(m.workPlan, isNull);
      expect(m.tools, isNull);
      expect(m.agreements, isNull);
      expect(m.scopes, isNull);
      expect(m.requestsFailedToStart, isFalse);
      expect(m.workPlanFailedToStart, isFalse);
      expect(m.showReward, isFalse);
    });

    test('crew: every module passes through unchanged, reward on', () {
      final m = crew.forAccount(ojt: false);
      expect(m.requests, same(crew.requests));
      expect(m.workPlan, same(crew.workPlan));
      expect(m.tools, same(crew.tools));
      expect(m.agreements, same(crew.agreements));
      expect(m.scopes, same(crew.scopes));
      expect(m.requestsFailedToStart, isTrue);
      expect(m.workPlanFailedToStart, isTrue);
      expect(m.showReward, isTrue);
    });
  });

  group('ReadyHome: a changed OJT answer never destroys an open Time In / Time Out', () {
    final ojtNow = ValueNotifier<bool>(false);

    Future<void> mount(WidgetTester tester) async {
      useTallPhone(tester);
      ojtNow.value = false;
      final services = AttendanceServices(
        attendance: FakeAttendance(),
        device: FakeDevice(),
        scheduler: FakeScheduler(),
        trustedNow: () async => null,
        photoUrl: (_) async => null,
        openSettings: (_) async {},
        cameraStep: (context, args) => const Text('camera'),
        queueSettled: QueueSettled(),
        rewards: rewards,
      );
      final crew = HomeModules(
        workPlan: WorkPlanServices(api: FakeWorkPlanApi(), takePhoto: (_) async => null),
        requests: RequestsServices(api: FakeRequestsApi(), takePhoto: (_) async => null),
      );
      await tester.pumpWidget(still(ValueListenableBuilder<bool>(
        valueListenable: ojtNow,
        builder: (context, ojt, _) => ReadyHome(
          workerId: juan.id,
          ojt: ojt,
          modules: crew,
          builder: (key, m, onFlowChanged) => HomeShell(
            key: key,
            worker: juan,
            versionName: '0.20.0',
            onSignOut: () async {},
            services: services,
            account: AccountServices(changePassword: (_) async {}, termsAcceptedAt: () async => null),
            workPlan: m.workPlan,
            requests: m.requests,
            showReward: m.showReward,
            onFlowChanged: onFlowChanged,
          ),
        ),
      )));
      await tester.pumpAndSettle();
    }

    testWidgets('idle Home: a changed answer applies at once', (tester) async {
      await mount(tester);
      expect(find.byType(NavigationDestination), findsNWidgets(5));
      ojtNow.value = true;
      await tester.pumpAndSettle();
      expect(find.byType(NavigationDestination), findsNWidgets(3));
    });

    testWidgets('a flow is open: the flow survives the change, which applies when the flow ends', (tester) async {
      await mount(tester);
      await tester.tap(find.text('Time In').first);
      await tester.pumpAndSettle();
      expect(find.byType(TimeFlowScreen), findsOneWidget);
      final screen = tester.element(find.byType(TimeFlowScreen));

      ojtNow.value = true;
      await tester.pumpAndSettle();
      expect(find.byType(TimeFlowScreen), findsOneWidget, reason: 'the open Time In is not rebuilt away');
      expect(tester.element(find.byType(TimeFlowScreen)), same(screen));

      await tester.tap(find.byKey(const Key('flow-back')));
      await tester.pumpAndSettle();
      expect(find.byType(TimeFlowScreen), findsNothing);
      expect(find.byType(NavigationDestination), findsNWidgets(3), reason: 'the change applied once the flow ended');
    });

    testWidgets('a flow is open and the answer flips back: nothing changes when it ends', (tester) async {
      await mount(tester);
      await tester.tap(find.text('Time In').first);
      await tester.pumpAndSettle();
      ojtNow.value = true;
      await tester.pumpAndSettle();
      ojtNow.value = false;
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('flow-back')));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationDestination), findsNWidgets(5));
    });
  });
}
