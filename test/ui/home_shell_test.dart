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
import 'package:workmate/profile/profile_screen.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/domain/remote_request.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_status.dart';
import 'package:workmate/requests/compose/compose_screen.dart';
import 'package:workmate/requests/easy/easy_basket_screen.dart';
import 'package:workmate/requests/easy/easy_home_screen.dart';
import 'package:workmate/requests/easy/easy_track_screen.dart';
import 'package:workmate/requests/list/requests_screen.dart';
import 'package:workmate/requests/requests_services.dart';
import 'package:workmate/ui/home_shell.dart';
import 'package:workmate/ui/ready_home.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/ui/wm_look.dart';
import 'package:workmate/workplan/workplan_services.dart';

import '../attendance/fakes.dart';
import '../agreements/agreement_fakes.dart';
import '../requests/domain/request_models_test.dart' show requestDoc;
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

  group('the Easy Requests tab (switch on)', () {
    late FakeRequestsApi api;
    late FakeAttendance attendance;

    HomeShell shell({required bool easy, WorkerProfile who = juan}) => HomeShell(
          key: const Key('the-shell'),
          worker: who,
          versionName: '0.22.0',
          onSignOut: () async {},
          services: AttendanceServices(
            attendance: attendance,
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
          workPlan: WorkPlanServices(api: FakeWorkPlanApi(), takePhoto: (_) async => null),
          requests: RequestsServices(api: api, takePhoto: (_) async => null),
          easyRequests: easy,
        );

    Future<void> mount(WidgetTester tester, {required bool easy, List<RequestEntry> entries = const [], List<RequestDraft> drafts = const []}) async {
      api = FakeRequestsApi()..view = RequestsView(entries: entries);
      for (final d in drafts) {
        api.savedDrafts[d.id] = d;
      }
      attendance = FakeAttendance();
      useTallPhone(tester);
      await tester.pumpWidget(still(shell(easy: easy)));
      await tester.pumpAndSettle();
    }

    Future<void> openRequestsTab(WidgetTester tester) async {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Requests')));
      await tester.pumpAndSettle();
    }

    final fixMe = RequestEntry(state: SyncState.needsResolution, remote: RemoteRequest.fromJson(requestDoc()));
    final aDraft = RequestDraft(id: 'd1', createdAt: DateTime.utc(2026, 11, 11), destination: site, lines: [DraftLine.fromCatalog('l1', pipe)]);

    testWidgets('switch on: the Requests tab is the Easy home', (tester) async {
      await mount(tester, easy: true);
      await openRequestsTab(tester);
      expect(find.byType(EasyHomeScreen), findsOneWidget);
      expect(find.byType(RequestsScreen), findsNothing);
      expect(find.byKey(const Key('requests-badge')), findsOneWidget, reason: 'the badge stays');
    });

    void statusBar(WidgetTester tester, double height) {
      tester.view.padding = FakeViewPadding(top: height * tester.view.devicePixelRatio);
      addTearDown(tester.view.resetPadding);
    }

    testWidgets("the Easy home's title sits exactly where the other tabs have theirs, below the phone's status bar", (tester) async {
      await mount(tester, easy: true);
      statusBar(tester, 40);
      await openRequestsTab(tester);
      expect(tester.getTopLeft(find.byType(EasyHomeScreen)).dy, 40);
      final title = find.descendant(of: find.byType(EasyHomeScreen), matching: find.text('Requests'));
      final at = tester.getTopLeft(title);
      final style = tester.widget<Text>(title).style;
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Profile')));
      await tester.pumpAndSettle();
      final other = find.descendant(of: find.byType(ProfileScreen), matching: find.text('Profile'));
      expect(at, tester.getTopLeft(other));
      expect(style, tester.widget<Text>(other).style);
    });

    testWidgets("switch off: today's Requests screen, unchanged", (tester) async {
      await mount(tester, easy: false);
      await openRequestsTab(tester);
      expect(find.byType(RequestsScreen), findsOneWidget);
      expect(find.byType(EasyHomeScreen), findsNothing);
      expect(tester.widget<Text>(find.descendant(of: find.byType(RequestsScreen), matching: find.text('Requests'))).style, WmLook.pageTitle,
          reason: 'one title for every tab');
      statusBar(tester, 40);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(RequestsScreen)).dy, 40);
    });

    testWidgets('switch on: Home New request opens the Easy tab; Fix opens tracking; Finish opens the basket', (tester) async {
      await mount(tester, easy: true, entries: [fixMe], drafts: [aDraft]);
      await tester.scrollUntilVisible(find.byKey(const Key('shortcut-new-request')), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shortcut-new-request')));
      await tester.pumpAndSettle();
      expect(find.byType(EasyHomeScreen), findsOneWidget);
      expect(find.byType(ComposeScreen), findsNothing);

      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Home')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('needs-fixRequest-r1')));
      await tester.pumpAndSettle();
      expect(find.byType(EasyTrackScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(EasyTrackScreen))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('needs-finishDraft-d1')));
      await tester.pumpAndSettle();
      expect(find.byType(EasyBasketScreen), findsOneWidget);
      expect(find.byType(ComposeScreen), findsNothing);
    });

    testWidgets('switch on: a quick double tap on Finish opens the basket once', (tester) async {
      await mount(tester, easy: true, drafts: [aDraft]);
      final onOpen = tester.widget<InkWell>(find.descendant(of: find.byKey(const Key('needs-finishDraft-d1')), matching: find.byType(InkWell)).first).onTap!;
      onOpen();
      onOpen();
      await tester.pumpAndSettle();
      expect(find.byType(EasyBasketScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(EasyBasketScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(EasyBasketScreen), findsNothing, reason: 'one route, not two');
    });

    testWidgets('the look never changes while the shell is up', (tester) async {
      await mount(tester, easy: false);
      await tester.pumpWidget(still(shell(easy: true)));
      await tester.pumpAndSettle();
      await openRequestsTab(tester);
      expect(find.byType(RequestsScreen), findsOneWidget);
      expect(find.byType(EasyHomeScreen), findsNothing);
    });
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
      expect(tester.widget<TimeFlowScreen>(find.byType(TimeFlowScreen)).controller.position, 'Mason', reason: 'decides who is asked the type of work (0149)');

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
