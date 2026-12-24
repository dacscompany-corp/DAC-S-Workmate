import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/workplan/domain/wp_op.dart';
import 'package:workmate/workplan/domain/wp_rules.dart';
import 'package:workmate/workplan/ui/task_card.dart';
import 'package:workmate/workplan/ui/task_sheet.dart';

import '../../attendance/fakes.dart' show useTallPhone;
import '../workplan_fakes.dart';

void main() {
  const today = '2026-10-14';
  late int opened;
  late List<TaskForm> reported;

  setUp(() {
    opened = 0;
    reported = [];
  });

  WpOp op(WpOpKind kind, {String? error}) => WpOp(
        opId: 'op-${kind.name}',
        workerId: 'u1',
        kind: kind,
        createdAt: DateTime.utc(2026, 10, 14),
        taskId: 't1',
        lastError: error,
        failedPermanently: error != null,
      );

  WpEntry entry(Map<String, dynamic> doc, {List<WpOp> pending = const [], List<WpOp> failed = const []}) =>
      WpEntry(task: task0(doc), pendingOps: pending, failedOps: failed);

  Future<void> show(WidgetTester tester, WpEntry e) async {
    useTallPhone(tester);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(
        body: ListView(padding: const EdgeInsets.all(20), children: [
          TaskCard(key: const Key('task-t1'), entry: e, today: today, onOpen: () => opened++, onReport: reported.add),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Finder button(CardAction a) => find.byKey(Key('card-${a.name}-t1'));

  group('the buttons this person may use now', () {
    final cases = <String, (Map<String, dynamic>, List<CardAction>)>{
      'to read': (taskDoc(), [CardAction.read]),
      'changed after reading': (taskDoc(version: 2, ackVersion: 1, status: 'in_progress'), [CardAction.read]),
      "a leader's check": (taskDoc(role: 'leader', status: 'reported_done', canCheck: true), [CardAction.check]),
      'responsible, not started': (taskDoc(ackVersion: 1), [CardAction.start, CardAction.problem]),
      'responsible, started': (taskDoc(ackVersion: 1, status: 'in_progress'), [CardAction.progress, CardAction.problem, CardAction.finished]),
      'helper': (taskDoc(role: 'helper', ackVersion: 1, status: 'in_progress'), [CardAction.problem]),
      'later': (taskDoc(ackVersion: 1, start: '2026-10-20', end: '2026-10-21'), []),
      'blocked and started': (taskDoc(ackVersion: 1, status: 'in_progress', blocked: true), []),
      'finished': (taskDoc(ackVersion: 1, status: 'reported_done'), []),
      'approved': (taskDoc(ackVersion: 1, status: 'completed'), []),
    };
    for (final MapEntry(key: name, value: (doc, want)) in cases.entries) {
      test(name, () => expect(cardActions(entry(doc), today), want));
    }
  });

  testWidgets('to read: one big button and "New"; it opens the task', (tester) async {
    await show(tester, entry(taskDoc()));
    expect(find.text('New'), findsOneWidget);
    expect(find.text('Read the task'), findsOneWidget);
    expect(find.textContaining('Next:'), findsNothing, reason: 'the button already says it');
    expect(tester.getSize(button(CardAction.read)).height, greaterThanOrEqualTo(62));
    await tester.tap(button(CardAction.read));
    expect([opened, reported], [1, <TaskForm>[]]);
  });

  testWidgets('a check, and a start, open the task too', (tester) async {
    await show(tester, entry(taskDoc(role: 'leader', status: 'reported_done', canCheck: true)));
    expect(find.text('To check'), findsOneWidget);
    await tester.tap(find.text('Check the work'));
    await show(tester, entry(taskDoc(ackVersion: 1)));
    await tester.tap(find.text('Start the task'));
    expect([opened, reported], [2, <TaskForm>[]]);
  });

  testWidgets('started: Progress, Problem and Finished each open their form', (tester) async {
    await show(tester, entry(taskDoc(ackVersion: 1, status: 'in_progress')));
    for (final words in ['Progress', 'Problem']) {
      await tester.tap(find.text(words));
    }
    await tester.tap(button(CardAction.finished));
    expect(reported, [TaskForm.progress, TaskForm.problem, TaskForm.done]);
    expect(opened, 0);
  });

  testWidgets('a tap on the card itself opens the task', (tester) async {
    await show(tester, entry(taskDoc(ackVersion: 1, status: 'completed')));
    await tester.tap(find.text('Wall prep'));
    expect(opened, 1);
  });

  testWidgets('the four steps with their names, read as one', (tester) async {
    await show(tester, entry(taskDoc(ackVersion: 1, status: 'in_progress')));
    for (final k in ['bar-0-on', 'bar-1-on', 'bar-2-off', 'bar-3-off']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    for (final step in ['Read', 'Started', 'Approved']) {
      expect(find.text(step), findsOneWidget);
    }
    expect(find.text('Finished'), findsNWidgets(2), reason: 'the step and the button');
    expect(find.bySemanticsLabel('Step 2 of 4: Started'), findsOneWidget);
  });

  testWidgets('a task to read shows no steps yet', (tester) async {
    await show(tester, entry(taskDoc()));
    expect(find.byKey(const Key('bar-0-off')), findsNothing);
  });

  group('the line under the steps', () {
    final cases = <String, (Map<String, dynamic>, String)>{
      'later': (taskDoc(ackVersion: 1, start: '2026-10-20', end: '2026-10-21'), 'Nothing to do yet'),
      'blocked': (taskDoc(ackVersion: 1, status: 'in_progress', blocked: true), 'Waiting. The office is on it.'),
      'finished': (taskDoc(ackVersion: 1, status: 'reported_done'), 'Finished. The office checks it next.'),
      'approved': (taskDoc(ackVersion: 1, status: 'completed'), 'Approved by the office'),
      'helper': (taskDoc(role: 'helper', ackVersion: 1, status: 'in_progress'), 'The responsible person reports this work'),
    };
    for (final MapEntry(key: name, value: (doc, words)) in cases.entries) {
      testWidgets(name, (tester) async {
        await show(tester, entry(doc));
        expect(find.text(words), findsOneWidget);
      });
    }

    testWidgets('no line where the buttons say what to do', (tester) async {
      await show(tester, entry(taskDoc(ackVersion: 1, status: 'in_progress')));
      expect(find.byKey(const Key('next-line')), findsNothing);
    });

    testWidgets('a report still on the phone: the buttons stay, and it says so', (tester) async {
      await show(tester, entry(taskDoc(ackVersion: 1, status: 'in_progress'), pending: [op(WpOpKind.progress)]));
      expect(find.text('Saved on this phone · sends when there is signal'), findsOneWidget);
      expect(button(CardAction.progress), findsOneWidget);
      expect(button(CardAction.finished), findsOneWidget);
    });
  });

  testWidgets('blocked and started: no Finished button', (tester) async {
    await show(tester, entry(taskDoc(ackVersion: 1, status: 'in_progress', blocked: true)));
    expect(button(CardAction.finished), findsNothing);
  });

  testWidgets('late: the date is red and says Late', (tester) async {
    await show(tester, entry(taskDoc(ackVersion: 1, status: 'in_progress', start: '2026-10-10', end: '2026-10-12')));
    final line = tester.widget<Text>(find.text('Sat 10 Oct to Mon 12 Oct · Late'));
    expect(line.style!.color, WmColors.danger);
  });

  testWidgets('a helper is told so after the date; the responsible person is not', (tester) async {
    await show(tester, entry(taskDoc(role: 'helper', ackVersion: 1, status: 'in_progress')));
    expect(find.text('Wed 14 Oct to Fri 16 Oct · Helper'), findsOneWidget);
    await show(tester, entry(taskDoc(ackVersion: 1, status: 'in_progress')));
    expect(find.text('Wed 14 Oct to Fri 16 Oct'), findsOneWidget);
  });

  testWidgets('a pill only for what needs the eye', (tester) async {
    await show(tester, entry(taskDoc(ackVersion: 1, status: 'in_progress', sentBack: true)));
    expect(find.text('Sent back'), findsOneWidget);
    await show(tester, entry(taskDoc(ackVersion: 1), failed: [op(WpOpKind.start, error: 'notAcknowledged')]));
    expect(find.text('Not accepted'), findsOneWidget);
    await show(tester, entry(taskDoc(version: 2, ackVersion: 1)));
    expect(find.text('Changed'), findsOneWidget);
    for (final doc in [taskDoc(ackVersion: 1), taskDoc(ackVersion: 1, status: 'in_progress'), taskDoc(ackVersion: 1, status: 'completed')]) {
      await show(tester, entry(doc));
      expect(find.byKey(const Key('card-pill')), findsNothing);
    }
  });
}
