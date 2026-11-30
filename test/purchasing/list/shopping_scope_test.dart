import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/purchasing/data/purchasing_api.dart';
import 'package:workmate/purchasing/domain/pur_models.dart';
import 'package:workmate/purchasing/list/shopping_controller.dart';
import 'package:workmate/purchasing/list/shopping_list_screen.dart';
import 'package:workmate/scopes/domain/line_scope.dart';
import 'package:workmate/ui/theme.dart';

import '../../attendance/fakes.dart' show useTallPhone;
import '../purchasing_api_fake.dart';
import '../purchasing_fakes.dart';

ShoppingLine line(String id, {LineScope? scope}) => ShoppingLine(
      lineId: id,
      requestId: 'r-$id',
      description: 'Item $id',
      unit: 'pc',
      projectId: 'f1',
      projectName: 'Barlin Residence',
      workId: 'f1',
      workName: 'Main Contract',
      requesterName: 'Juan',
      scope: scope,
      portions: [portion('p-$id')],
    );

const started = LineScope(state: 'now', why: 'started', scopeName: 'Slab');
const notStarted = LineScope(state: 'hold', why: 'not_started', scopeName: 'Wall Works');
const noScope = LineScope(state: 'hold', why: 'needs_scope');

Future<ShoppingController> opened(FakePurchasingApi api, List<ShoppingLine> lines) async {
  api.shopping = ShoppingView(batches: [thisWeek, nextWeek], fetchedAt: wednesday, lines: lines);
  final c = ShoppingController(api: api, now: () => wednesday);
  await c.refresh();
  return c;
}

void main() {
  late FakePurchasingApi api;
  setUp(() => api = FakePurchasingApi());

  group('the Can buy now · On hold · All segment', () {
    test('opens on Can buy now and filters, with counts', () async {
      final c = await opened(api, [line('a', scope: started), line('b', scope: notStarted), line('c', scope: noScope), line('d')]);
      expect(c.showScopeSegment, isTrue);
      expect(c.stateFilter, StateFilter.now);
      expect(c.stateCounts, (now: 2, hold: 2, all: 4));
      expect(c.sections.unassigned.map((e) => e.line.lineId), ['a', 'd']);
      c.setStateFilter(StateFilter.hold);
      expect(c.sections.unassigned.map((e) => e.line.lineId), ['b', 'c']);
      c.setStateFilter(StateFilter.all);
      expect(c.sections.unassigned.map((e) => e.line.lineId), ['a', 'b', 'c', 'd']);
    });

    test('a line with no scope key counts as Can buy now', () async {
      final c = await opened(api, [line('a', scope: notStarted), line('d')]);
      expect(c.stateCounts, (now: 1, hold: 1, all: 2));
      expect(c.sections.unassigned.map((e) => e.line.lineId), ['d']);
    });

    test('hidden — and the list as today — when no line has an active scope', () async {
      final c = await opened(api, [line('a'), line('b', scope: const LineScope(state: 'now', why: 'off'))]);
      expect(c.showScopeSegment, isFalse);
      expect(c.sections.unassigned.map((e) => e.line.lineId), ['a', 'b']);
    });

    // wr_line_state answers 'tool' before it reads the project's switch, and
    // 'no_boq' for a project without a BOQ: neither means Work Readiness is on.
    test('hidden for a list of only tool lines, or only no_boq lines, or a mix of tool / off / no_boq', () async {
      const tool = LineScope(state: 'now', why: 'tool');
      const noBoq = LineScope(state: 'now', why: 'no_boq');
      const off = LineScope(state: 'now', why: 'off');
      expect((await opened(api, [line('t1', scope: tool), line('t2', scope: tool)])).showScopeSegment, isFalse, reason: 'tools only');
      expect((await opened(api, [line('n1', scope: noBoq), line('n2', scope: noBoq)])).showScopeSegment, isFalse, reason: 'no_boq only');
      final mixed = await opened(api, [line('t', scope: tool), line('o', scope: off), line('n', scope: noBoq), line('x')]);
      expect(mixed.showScopeSegment, isFalse, reason: 'tool / off / no_boq / none');
      expect(mixed.sections.unassigned.map((e) => e.line.lineId), ['t', 'o', 'n', 'x'], reason: 'the list as today');
      for (final s in [started, notStarted, noScope, const LineScope(state: 'hold', why: 'pick_scope'), const LineScope(state: 'hold', why: 'gone')]) {
        expect((await opened(api, [line('t', scope: tool), line('s', scope: s)])).showScopeSegment, isTrue, reason: s.why);
      }
    });

    testWidgets('tools only: no segment on screen', (tester) async {
      useTallPhone(tester);
      final c = await opened(api, [line('t', scope: const LineScope(state: 'now', why: 'tool'))]);
      await tester.pumpWidget(MaterialApp(theme: workMateTheme(), home: Scaffold(body: ShoppingListScreen(controller: c))));
      expect(find.byKey(const Key('state-now')), findsNothing);
      expect(find.textContaining('Can buy now'), findsNothing);
      expect(find.text('Item t'), findsOneWidget);
    });

    test('a hold of any why is held for the buyer; a tool line is state now already', () async {
      final c = await opened(api, [line('a', scope: const LineScope(state: 'hold', why: 'gone')), line('t', scope: const LineScope(state: 'now', why: 'tool'))]);
      expect(c.stateCounts, (now: 1, hold: 1, all: 2));
    });

    test('a new controller opens on Can buy now again', () async {
      final c = await opened(api, [line('a', scope: started), line('b', scope: notStarted)]);
      c.setStateFilter(StateFilter.hold);
      final again = ShoppingController(api: api, now: () => wednesday);
      expect(again.stateFilter, StateFilter.now);
    });
  });

  group('on screen', () {
    Widget wrap(ShoppingController c) => MaterialApp(theme: workMateTheme(), home: Scaffold(body: ShoppingListScreen(controller: c)));

    testWidgets('the segment shows counts; the chip names the scope; On hold cards say a reason is asked', (tester) async {
      useTallPhone(tester);
      final c = await opened(api, [line('a', scope: started), line('b', scope: notStarted), line('c', scope: noScope)]);
      await tester.pumpWidget(wrap(c));
      expect(find.text('Can buy now · 1'), findsOneWidget);
      expect(find.text('On hold · 2'), findsOneWidget);
      expect(find.text('All · 3'), findsOneWidget);
      expect(find.text('Slab'), findsOneWidget);
      expect(find.text('On hold · Wall Works'), findsNothing, reason: 'Can buy now is the opening view');
      await tester.tap(find.byKey(const Key('state-hold')));
      await tester.pumpAndSettle();
      expect(find.text('On hold · Wall Works'), findsOneWidget);
      expect(find.text('Needs a scope'), findsOneWidget);
      expect(find.text('Buying it now asks for a reason.'), findsNWidgets(2));
      expect(find.text('Slab'), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('state-all')));
      await tester.tap(find.byKey(const Key('state-all')));
      await tester.pumpAndSettle();
      expect(find.text('Slab'), findsOneWidget);
      expect(find.text('Buying it now asks for a reason.'), findsNWidgets(2));
    });

    testWidgets('no scope anywhere: no segment, no chip, nothing changes', (tester) async {
      useTallPhone(tester);
      final c = await opened(api, [line('a')]);
      await tester.pumpWidget(wrap(c));
      expect(find.byKey(const Key('state-now')), findsNothing);
      expect(find.text('Buying it now asks for a reason.'), findsNothing);
      expect(find.text('Item a'), findsOneWidget);
    });
  });
}
