import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/workplan/data/workplan_api.dart';
import 'package:workmate/workplan/domain/wp_op.dart';
import 'package:workmate/workplan/domain/wp_rules.dart';
import 'package:workmate/workplan/domain/wp_task.dart';
import 'package:workmate/workplan/ui/my_work_controller.dart';
import 'package:workmate/workplan/ui/my_work_screen.dart';
import 'package:workmate/workplan/workplan_services.dart';

import '../../ui/small_phone.dart';
import '../workplan_fakes.dart';

/// My Work on the smallest phone, 360 x 640 with letters at 1.3.
void main() {
  setUpAll(loadAppFonts);

  const long = 'Install the kitchen cabinet doors and the drawers in Townhouse A';

  Future<void> show(WidgetTester tester) async {
    useSmallPhone(tester);
    final api = FakeWorkPlanApi()
      ..view = WorkPlanView(entries: [
        WpEntry(task: task0(taskDoc(id: 't1', title: long))),
        WpEntry(
          task: task0(taskDoc(id: 't2', title: long, ackVersion: 1, status: 'in_progress', start: '2026-10-10', end: '2026-10-12')),
          pendingOps: [WpOp(opId: 'p', workerId: 'u1', kind: WpOpKind.progress, createdAt: DateTime.utc(2026, 10, 14), taskId: 't2')],
        ),
        WpEntry(task: task0(taskDoc(id: 't3', title: long, ackVersion: 1))),
        WpEntry(task: task0(taskDoc(id: 't4', title: long, role: 'helper', ackVersion: 1, status: 'in_progress'))),
        WpEntry(task: task0(taskDoc(id: 't5', title: long, ackVersion: 1, start: '2026-10-20', end: '2026-10-21'))),
        WpEntry(task: task0(taskDoc(id: 't6', title: long, ackVersion: 1, status: 'reported_done'))),
        WpEntry(task: task0(taskDoc(id: 't7', title: long, ackVersion: 1, status: 'completed'))),
      ], notes: [WpNote.fromJson(noteDoc())]);
    final controller = MyWorkController(api: api, now: () => DateTime.utc(2026, 10, 14, 2));
    await controller.refresh();
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(
        body: SafeArea(
          child: MyWorkScreen(controller: controller, services: WorkPlanServices(api: api, takePhoto: (_) async => null), isLeader: true),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// Not cut: the whole name sits inside [within].
  void whole(WidgetTester tester, Finder text, Finder within) {
    final t = tester.getRect(text), w = tester.getRect(within);
    expect(w.contains(t.topLeft) && w.contains(t.bottomRight - const Offset(.01, .01)), isTrue, reason: '$t in $w');
  }

  testWidgets('the four tiles show their whole names, without a sideways scroll', (tester) async {
    await show(tester);
    for (final (chip, name) in [('today', 'Today'), ('upcoming', 'Later'), ('waiting', 'Waiting'), ('done', 'Done')]) {
      final tile = find.byKey(Key('chip-$chip'));
      whole(tester, find.descendant(of: tile, matching: find.text(name)), tile);
      expect(tester.getRect(tile).right, lessThanOrEqualTo(340));
      expect(tester.getSize(tile).height, greaterThanOrEqualTo(44));
      expect(tester.getRect(find.text(name)).height, closeTo(tester.getRect(find.text('Today')).height, .01), reason: 'the names grow together');
    }
  });

  for (final tab in ['today', 'upcoming', 'waiting', 'done']) {
    testWidgets('$tab: every card fits, to the end of the page', (tester) async {
      await show(tester);
      await tester.tap(find.byKey(Key('chip-$tab')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('open-proposals')), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byKey(const Key('open-notes'))).height, greaterThanOrEqualTo(44));
    });
  }

  testWidgets('the step names and the three buttons fit side by side', (tester) async {
    await show(tester);
    final card = find.byKey(const Key('task-t2'));
    await tester.scrollUntilVisible(find.byKey(const Key('card-finished-t2')), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    for (final step in ['Read', 'Started', 'Approved']) {
      whole(tester, find.descendant(of: card, matching: find.text(step)), card);
    }
    double tall(Finder f) => tester.getRect(f).height;
    final read = tall(find.descendant(of: card, matching: find.text('Read')));
    expect(tall(find.descendant(of: card, matching: find.text('Approved'))), closeTo(read, .01), reason: 'the names grow together');
    for (final (a, name) in [('progress', 'Progress'), ('problem', 'Problem'), ('finished', 'Finished')]) {
      final b = find.byKey(Key('card-$a-t2'));
      whole(tester, find.descendant(of: b, matching: find.text(name)), b);
      expect(tester.getSize(b).height, 78);
    }
  });
}
