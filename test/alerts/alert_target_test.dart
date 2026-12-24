import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/alerts/alert_target.dart';
import 'package:workmate/app_controller.dart';
import 'package:workmate/attendance/attendance_services.dart';
import 'package:workmate/attendance/flow/time_flow_screen.dart';
import 'package:workmate/attendance/sync/queue_settled.dart';
import 'package:workmate/auth/worker_profile.dart';
import 'package:workmate/profile/account_services.dart';
import 'package:workmate/requests/compose/compose_screen.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/detail/request_sheet.dart';
import 'package:workmate/requests/domain/remote_request.dart';
import 'package:workmate/requests/domain/request_status.dart';
import 'package:workmate/requests/easy/easy_home_screen.dart';
import 'package:workmate/requests/easy/easy_track_screen.dart';
import 'package:workmate/requests/list/requests_screen.dart';
import 'package:workmate/requests/requests_services.dart';
import 'package:workmate/ui/home_shell.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/widget/start_flow.dart';
import 'package:workmate/workplan/data/workplan_api.dart';
import 'package:workmate/workplan/domain/wp_rules.dart';
import 'package:workmate/workplan/domain/wp_task.dart';
import 'package:workmate/workplan/ui/my_work_screen.dart';
import 'package:workmate/workplan/ui/task_sheet.dart';
import 'package:workmate/workplan/workplan_services.dart';

import '../attendance/fakes.dart';
import '../profile/password_prompt_fakes.dart';
import '../requests/domain/request_models_test.dart' show requestDoc;
import '../requests/request_fakes.dart';
import '../workplan/workplan_fakes.dart';

const juan = WorkerProfile(id: 'u1', displayName: 'Juan dela Cruz', position: 'Mason', workerNo: 42, role: 'worker', status: 'active');
const uuid = '7b0c2f4e-1f7e-4a53-9a55-3f2f4d1f0a11';

void main() {
  test('task:<uuid>, request:<uuid> and work parse; empty, "task:", "tool:1" and null do not', () {
    expect(alertTargetFrom('task:$uuid'), isA<OpenTask>().having((t) => t.id, 'id', uuid));
    expect(alertTargetFrom('request:$uuid'), isA<OpenRequest>().having((t) => t.id, 'id', uuid));
    expect(alertTargetFrom('work'), isA<OpenWork>());
    for (final raw in ['', 'task:', 'request:', 'tool:1', 'Work', null]) {
      expect(alertTargetFrom(raw), isNull, reason: '$raw');
    }
  });

  group('resolveAlert', () {
    StartFlowDecision decide(AppState s, {bool flow = false, bool prompt = false, bool update = false}) =>
        resolveAlert(s, flowOpen: flow, promptOpen: prompt, updateRequired: update);

    test('Starting waits; SignedOut, NeedsTerms, TermsUnavailable, BuyerReady drop', () {
      expect(decide(Starting()), StartFlowDecision.wait);
      for (final s in [SignedOut(), NeedsTerms(juan), TermsUnavailable(juan), BuyerReady(juan)]) {
        expect(decide(s), StartFlowDecision.drop, reason: '$s');
      }
    });

    test('let in: open, but not over a Time In, the password prompt or a required update', () {
      expect(decide(Ready(juan)), StartFlowDecision.open);
      expect(decide(Ready(juan), flow: true), StartFlowDecision.drop);
      expect(decide(Ready(juan), prompt: true), StartFlowDecision.drop);
      expect(decide(Ready(juan), update: true), StartFlowDecision.drop);
      expect(decide(Starting(), update: true), StartFlowDecision.drop);
    });
  });

  test('the tap is taken from the launch channel; no channel is no tap', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('com.dacs.workmate/launch');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => call.method == 'takeOpen' ? 'work' : null);
    expect(await const ChannelLaunchRequests().takeOpen(), isA<OpenWork>());
    messenger.setMockMethodCallHandler(channel, null);
    expect(await const ChannelLaunchRequests().takeOpen(), isNull);
  });

  group('on the phone', () {
    late AlertInbox inbox;
    late FakeWorkPlanApi work;
    late FakeRequestsApi requests;
    late FakePasswordServer passwords;
    late SharedPreferences prefs;

    setUp(() async {
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.resetStatic();
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      inbox = AlertInbox();
      work = FakeWorkPlanApi()..view = WorkPlanView(entries: [WpEntry(task: WpTask.fromJson(taskDoc())!)], notes: const []);
      requests = FakeRequestsApi()
        ..view = RequestsView(entries: [RequestEntry(state: SyncState.needsResolution, remote: RemoteRequest.fromJson(requestDoc()))]);
      passwords = FakePasswordServer(session: juan.id);
    });

    Future<void> show(WidgetTester tester, {bool easy = false, bool modules = true, bool password = false}) async {
      useTallPhone(tester);
      await tester.pumpWidget(MaterialApp(
        theme: workMateTheme(),
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
        home: HomeShell(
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
            queueSettled: QueueSettled(),
          ),
          account: AccountServices(
            changePassword: (_) async {},
            termsAcceptedAt: () async => null,
            passwordPrompt: password ? passwords.services(prefs) : null,
          ),
          workPlan: modules ? WorkPlanServices(api: work, takePhoto: (_) async => null) : null,
          requests: modules ? RequestsServices(api: requests, takePhoto: (_) async => null) : null,
          easyRequests: easy,
          openRequests: inbox,
        ),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> tapAlert(WidgetTester tester, AlertTarget target) async {
      inbox.put(target);
      await tester.pumpAndSettle();
      expect(inbox.pending, isNull, reason: 'taken once');
    }

    Future<void> back(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    testWidgets('a task target opens that task; an unknown id lands on My Work', (tester) async {
      await show(tester);
      await tapAlert(tester, OpenTask('t1'));
      expect(tester.widget<TaskSheet>(find.byType(TaskSheet)).taskId, 't1');
      await back(tester);
      expect(find.byType(MyWorkScreen), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Home')));
      await tester.pumpAndSettle();
      await tapAlert(tester, OpenTask('gone'));
      expect(find.byType(TaskSheet), findsNothing);
      expect(find.byType(MyWorkScreen), findsOneWidget);
    });

    testWidgets('a task this phone has not read yet is fetched first', (tester) async {
      final fresh = work.view;
      work.view = const WorkPlanView(entries: [], notes: []);
      await show(tester);
      work.view = fresh;
      await tapAlert(tester, OpenTask('t1'));
      expect(find.byType(TaskSheet), findsOneWidget);
    });

    testWidgets('a tap that waited through start-up opens on the first screen', (tester) async {
      inbox.put(OpenTask('t1'));
      await show(tester);
      expect(find.byType(TaskSheet), findsOneWidget);
      expect(inbox.pending, isNull);
    });

    testWidgets('work opens My Work', (tester) async {
      await show(tester);
      await tapAlert(tester, OpenWork());
      expect(find.byType(MyWorkScreen), findsOneWidget);
      expect(find.byType(TaskSheet), findsNothing);
    });

    testWidgets('a request target opens it in the old look', (tester) async {
      await show(tester);
      await tapAlert(tester, OpenRequest('r1'));
      expect(find.byType(RequestSheet), findsOneWidget);
      await back(tester);
      expect(find.byType(RequestsScreen), findsOneWidget);
      await tapAlert(tester, OpenRequest('gone'));
      expect(find.byType(RequestSheet), findsNothing);
      expect(find.byType(RequestsScreen), findsOneWidget);
    });

    testWidgets('a request target opens it in Easy Requests, also over a request page that is already open', (tester) async {
      requests.view = RequestsView(entries: [
        for (final id in ['r1', 'r2'])
          RequestEntry(state: SyncState.needsResolution, remote: RemoteRequest.fromJson(requestDoc(id: id))),
      ]);
      await show(tester, easy: true);
      await tester.tap(find.byKey(const Key('needs-fixRequest-r1')));
      await tester.pumpAndSettle();
      expect(find.byType(EasyTrackScreen), findsOneWidget);
      await tapAlert(tester, OpenRequest('r2'));
      expect(find.byType(EasyTrackScreen, skipOffstage: false), findsNWidgets(2));
      await back(tester);
      await back(tester);
      expect(find.byType(EasyTrackScreen, skipOffstage: false), findsNothing);
      await tapAlert(tester, OpenRequest('r1'));
      expect(find.byType(EasyTrackScreen), findsOneWidget);
      await back(tester);
      expect(find.byType(EasyHomeScreen), findsOneWidget);
    });

    testWidgets('a target during Time In is dropped and the flow is untouched', (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const Key('hero-time-in')));
      await tester.pumpAndSettle();
      final flow = tester.element(find.byType(TimeFlowScreen));
      await tapAlert(tester, OpenTask('t1'));
      expect(tester.element(find.byType(TimeFlowScreen)), same(flow));
      await tester.tap(find.byKey(const Key('flow-back')));
      await tester.pumpAndSettle();
      expect(find.byType(TaskSheet), findsNothing, reason: 'dropped, not kept for later');
    });

    testWidgets('a Time In started while the task is being fetched is not covered', (tester) async {
      work.view = const WorkPlanView(entries: [], notes: []);
      await show(tester);
      final gate = work.loadGate = Completer<void>();
      work.view = WorkPlanView(entries: [WpEntry(task: WpTask.fromJson(taskDoc())!)], notes: const []);
      inbox.put(OpenTask('t1'));
      await tester.pump();
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Home')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('hero-time-in')));
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(TimeFlowScreen), findsOneWidget);
      expect(find.byType(TaskSheet), findsNothing);
    });

    testWidgets('a target over the temporary-password prompt is dropped', (tester) async {
      passwords.reset(juan.id);
      await show(tester, password: true);
      expect(find.text('Set your own password'), findsOneWidget);
      await tapAlert(tester, OpenTask('t1'));
      expect(find.byType(TaskSheet), findsNothing);
      expect(find.text('Set your own password'), findsOneWidget);
    });

    testWidgets('an account without My Work and Requests (OJT) stays on Home', (tester) async {
      await show(tester, modules: false);
      for (final t in [OpenTask('t1'), OpenRequest('r1'), OpenWork()]) {
        await tapAlert(tester, t);
        expect(find.byKey(const Key('hero-time-in')), findsOneWidget);
      }
    });

    // Review Focus 4.
    testWidgets('a target while Compose has typed text opens on top; closing it shows the text again', (tester) async {
      await show(tester);
      await tester.scrollUntilVisible(find.byKey(const Key('shortcut-new-request')), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shortcut-new-request')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('quick-name')), 'cement');
      await tester.pumpAndSettle();
      await tapAlert(tester, OpenTask('t1'));
      expect(find.byType(TaskSheet).hitTestable(), findsOneWidget);
      await back(tester);
      expect(find.byType(TaskSheet), findsNothing);
      expect(find.byType(ComposeScreen), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('quick-name'))).controller!.text, 'cement');
    });
  });
}
