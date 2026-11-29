import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/attendance_services.dart';
import 'package:workmate/attendance/sync/queue_settled.dart';
import 'package:workmate/auth/worker_profile.dart';
import 'package:workmate/profile/account_services.dart';
import 'package:workmate/requests/requests_services.dart';
import 'package:workmate/scopes/data/scopes_remote.dart';
import 'package:workmate/scopes/domain/team_scope.dart';
import 'package:workmate/ui/home_shell.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/workplan/workplan_services.dart';

import '../attendance/fakes.dart';
import '../requests/request_fakes.dart';
import '../workplan/workplan_fakes.dart';
import 'scopes_fakes.dart';

const worker = WorkerProfile(id: 'u1', displayName: 'Juan dela Cruz', position: 'Mason', workerNo: 42, role: 'worker');
const leader = WorkerProfile(id: 'u5', displayName: 'Ramon Santos', position: 'Mason', workerNo: 5, role: 'teamLeader');

Widget still(Widget w) => MaterialApp(
      theme: workMateTheme(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      home: w,
    );

Future<void> showShell(WidgetTester tester, WorkerProfile who, ScopesRemote remote) async {
  useTallPhone(tester);
  await tester.pumpWidget(still(HomeShell(
    worker: who,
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
    ),
    account: AccountServices(changePassword: (_) async {}, termsAcceptedAt: () async => null),
    requests: RequestsServices(api: FakeRequestsApi(), takePhoto: (_) async => null),
    workPlan: WorkPlanServices(api: FakeWorkPlanApi(), takePhoto: (_) async => null),
    scopes: remote,
  )));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a leader sees the Team scopes row above the shortcut grid, with the hold count', (tester) async {
    final remote = FakeScopesRemote(oneFolder([card('a', 'Wall', hold: 4)]));
    await showShell(tester, leader, remote);
    final row = tester.getRect(find.byKey(const Key('team-scopes-row')));
    final grid = tester.getRect(find.byKey(const Key('shortcut-notes')));
    expect(row.bottom, lessThanOrEqualTo(grid.top));
    expect(grid.top - row.bottom, moreOrLessEquals(10), reason: '10 under the Team scopes row');
    expect(find.text('4 items on hold'), findsOneWidget);
  });

  testWidgets('a leader with no scopes sees no row', (tester) async {
    await showShell(tester, leader, FakeScopesRemote(const TeamScopesView.empty()));
    expect(find.byKey(const Key('team-scopes-row')), findsNothing);
  });

  testWidgets('a leader on a server without 0126 sees no row and no error', (tester) async {
    await showShell(tester, leader, FakeScopesRemote(const TeamScopesView.empty())..readError = const ScopesUnavailable());
    expect(find.byKey(const Key('team-scopes-row')), findsNothing);
  });

  testWidgets('a worker never asks for team scopes, and keeps the grid', (tester) async {
    final remote = FakeScopesRemote(oneFolder([card('a', 'Wall', hold: 4)]));
    await showShell(tester, worker, remote);
    expect(remote.reads, 0);
    expect(find.byKey(const Key('team-scopes-row')), findsNothing);
    expect(find.byKey(const Key('shortcut-new-request')), findsOneWidget);
  });

  testWidgets('coming back to the app reads Team scopes again', (tester) async {
    final remote = FakeScopesRemote(oneFolder([card('a', 'Wall', hold: 4)]));
    await showShell(tester, leader, remote);
    final before = remote.reads;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(remote.reads, before + 1);
  });
}
