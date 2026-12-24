import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/attendance_record.dart';
import 'package:workmate/attendance/home/home_controller.dart';
import 'package:workmate/attendance/home/home_screen.dart';
import 'package:workmate/auth/worker_profile.dart';
import 'package:workmate/home/needs_you.dart';
import 'package:workmate/home/needs_you_card.dart';
import 'package:workmate/home/shortcut_row.dart';
import 'package:workmate/home/sync_badge.dart';
import 'package:workmate/home/sync_summary.dart';
import 'package:workmate/ui/theme.dart';

import '../../ui/small_phone.dart';
import '../fakes.dart';

/// Home on the smallest phone, 360 x 640 with letters at 1.3, in every state.
void main() {
  setUpAll(loadAppFonts);

  final now = DateTime.parse('2026-09-30T02:00:00Z'); // Wednesday 30 September: the longest day name
  const worker = WorkerProfile(id: 'u1', displayName: 'Maximiliano dela Cruz', position: 'Mason', workerNo: 42);

  Future<void> show(WidgetTester tester, AttendanceStatus? status) async {
    useSmallPhone(tester);
    final attendance = FakeAttendance()
      ..todayRecord = status == null
          ? null
          : AttendanceRecord(
              id: 'r',
              workDate: '2026-09-30',
              status: status,
              timeInAt: DateTime.parse('2026-09-29T23:45:00Z'),
              timeOutAt: status == AttendanceStatus.complete ? DateTime.parse('2026-09-30T14:59:00Z') : null,
              totalMinutes: status == AttendanceStatus.complete ? 914 : null,
              timeInProjectName: 'Santos Townhouse Building A, Second Floor',
              pending: true,
            );
    final c = HomeController(attendance: attendance, scheduler: FakeScheduler(), now: () => now);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      home: Scaffold(
        body: SafeArea(
          child: HomeScreen(
            worker: worker,
            controller: c,
            onStartFlow: (_) {},
            onSeeHistory: () {},
            openSettings: (_) {},
            headerTrailing: SyncBadge(summary: syncSummary([12])),
            inbox: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              NeedsYouCard(
                needs: const NeedsYou(allRead: true, rows: [
                  NeedsRow(kind: NeedsKind.read, title: 'Install the kitchen cabinet doors on the second floor', line: 'Changed by the office. Read it again.', action: 'Read', target: 't1'),
                  NeedsRow(kind: NeedsKind.finishDraft, title: 'Your request for Santos Townhouse', line: '3 items, not sent yet', action: 'Finish', target: 'd1'),
                ]),
                onOpen: (_) {},
              ),
              const NextDeliveryLine(iso: '2026-09-30'),
            ]),
            shortcuts: ShortcutRow(tiles: [
              ShortcutTile(id: 'agreements', icon: Icons.description_outlined, label: 'My agreements', onTap: () {}),
              ShortcutTile(id: 'notes', icon: Icons.forum_outlined, label: 'Meeting notes', onTap: () {}),
            ]),
          ),
        ),
      ),
    ));
    await c.refresh();
    await tester.pumpAndSettle();
  }

  for (final (name, status) in [
    ('not timed in', null),
    ('working', AttendanceStatus.working),
    ('finished', AttendanceStatus.complete),
    ('closed by the office', AttendanceStatus.abandoned),
  ]) {
    testWidgets('$name: everything fits, from the top to the shortcuts', (tester) async {
      await show(tester, status);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.byKey(const Key('shortcut-notes')), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('not timed in: the Time In button is on the first screen, above the bottom bar', (tester) async {
    await show(tester, null);
    expect(tester.getBottomLeft(find.byKey(const Key('hero-time-in'))).dy, lessThanOrEqualTo(640 - 72));
  });
}
