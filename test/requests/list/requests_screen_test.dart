import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/domain/remote_request.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_status.dart';
import 'package:workmate/requests/list/requests_controller.dart';
import 'package:workmate/requests/list/requests_screen.dart';
import 'package:workmate/requests/requests_services.dart';
import 'package:workmate/scopes/domain/line_scope.dart';
import 'package:workmate/ui/theme.dart';

import '../../attendance/fakes.dart' show useTallPhone;
import '../domain/request_models_test.dart' show requestDoc;
import '../request_fakes.dart';

void main() {
  late FakeRequestsApi api;
  late RequestsController controller;

  setUp(() {
    api = FakeRequestsApi();
    controller = RequestsController(api: api, now: () => DateTime.utc(2026, 10, 5, 2));
  });

  RequestEntry remote(String id, SyncState state, {bool mine = true, bool conflict = false}) {
    final doc = requestDoc(id: id, mine: mine);
    if (conflict) (doc['lines'] as List).first['has_conflict'] = true;
    return RequestEntry(state: state, remote: RemoteRequest.fromJson(doc));
  }

  Future<void> show(WidgetTester tester) async {
    useTallPhone(tester);
    // Taller than the shared phone: the Ahem test font makes the header and cards tall, so every card must be built.
    tester.view.physicalSize = const Size(1200, 9000);
    await controller.refresh();
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(body: RequestsScreen(controller: controller, services: RequestsServices(api: api, takePhoto: (_) async => null))),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a spinner while the first read runs; then the empty text', (tester) async {
    useTallPhone(tester);
    api.viewGate = Completer<void>();
    unawaited(controller.refresh());
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(body: RequestsScreen(controller: controller, services: RequestsServices(api: api, takePhoto: (_) async => null))),
    ));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    api.viewGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Nothing here yet. Tap New request to ask for materials or tools.'), findsOneWidget);
  });

  void seed() {
    api.savedDrafts['d7'] = RequestDraft(id: 'd7', createdAt: DateTime.utc(2026, 10, 5), destination: site);
    api.view = RequestsView(entries: [
      remote('r1', SyncState.received),
      remote('r2', SyncState.pending),
      remote('r3', SyncState.needsResolution, conflict: true),
      remote('r4', SyncState.failed),
      remote('r5', SyncState.needsResolution, mine: false, conflict: true),
    ]);
  }

  Finder inCard(String key, Finder f) => find.descendant(of: find.byKey(Key('entry-$key')), matching: f);

  testWidgets('each chip shows its count; the title and New request are at the top', (tester) async {
    seed();
    await show(tester);
    expect(find.text('Requests'), findsOneWidget);
    expect(find.byKey(const Key('new-request')), findsOneWidget);
    for (final (key, n) in [('filter-all', '6'), ('filter-drafts', '1'), ('filter-pending', '1'), ('filter-attention', '3')]) {
      expect(find.descendant(of: find.byKey(Key(key)), matching: find.text(n)), findsOneWidget, reason: key);
    }
  });

  testWidgets('every card shows the 3-part bar and its status line', (tester) async {
    seed();
    await show(tester);
    for (final (key, line) in [
      ('d7', 'Not sent yet · finish and send'),
      ('r1', 'Received by the office'),
      ('r2', 'Saved on this phone · sends when there is signal'),
      ('r3', 'Needs attention · open it to see why'),
      ('r4', 'Needs attention · open it to see why'),
    ]) {
      await tester.ensureVisible(find.byKey(Key('entry-$key')));
      expect(inCard(key, find.text(line)), findsOneWidget, reason: key);
      expect(inCard(key, find.byKey(const Key('stage-seg-2'))), findsOneWidget, reason: key);
    }
  });

  testWidgets('the worker\'s own attention cards have a red border; a team member\'s does not', (tester) async {
    seed();
    await show(tester);
    Color border(String key) =>
        (tester.widget<Material>(inCard(key, find.byType(Material)).first).shape! as RoundedRectangleBorder).side.color;
    expect(border('r3'), WmColors.danger);
    expect(border('r4'), WmColors.danger);
    expect(border('r5'), WmColors.border);
    expect(border('r1'), WmColors.border);
  });

  testWidgets('switching chips filters the list', (tester) async {
    seed();
    await show(tester);
    await tester.ensureVisible(find.byKey(const Key('filter-attention')));
    await tester.tap(find.byKey(const Key('filter-attention')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('entry-r3')), findsOneWidget);
    expect(find.byKey(const Key('entry-r1')), findsNothing);
    expect(find.byKey(const Key('entry-d7')), findsNothing);
  });

  group('on-hold chip (Work Readiness)', () {
    const hold = LineScope(state: 'hold', why: 'not_started', scopeName: 'Wall Works');
    const hold2 = LineScope(state: 'hold', why: 'not_started', scopeName: 'Ceiling Works');

    testWidgets('one scope: "{n} on hold · {scope}", brown', (tester) async {
      api.view = RequestsView(entries: [remote('r1', SyncState.received)], lineScopes: const {'l1': hold});
      await show(tester);
      final chip = find.descendant(of: find.byKey(const Key('entry-r1')), matching: find.text('1 on hold · Wall Works'));
      expect(chip, findsOneWidget);
      expect(tester.widget<Text>(chip).style?.color, WmColors.brown);
    });

    RequestEntry withLines(List<Map<String, dynamic>> lines) =>
        RequestEntry(state: SyncState.received, remote: RemoteRequest.fromJson(requestDoc(lines: lines)));

    testWidgets('the chip is a pill: tint, 999 radius, pause icon', (tester) async {
      api.view = RequestsView(entries: [remote('r1', SyncState.received)], lineScopes: const {'l1': hold});
      await show(tester);
      final pill = tester.widget<Container>(find.byKey(const Key('hold-chip-r1')));
      final deco = pill.decoration! as BoxDecoration;
      expect(deco.color, WmColors.brownTint);
      expect(deco.borderRadius, BorderRadius.circular(999));
      expect(find.descendant(of: find.byKey(const Key('hold-chip-r1')), matching: find.byIcon(Icons.pause_circle)), findsOneWidget);
    });

    testWidgets('cancelled and bought lines are not counted; an arranged line still to buy is', (tester) async {
      api.view = RequestsView(
        entries: [withLines([scopeLineDoc('l1'), scopeLineDoc('l2', cancelled: true), scopeLineDoc('l3', arranged: true), scopeLineDoc('l4')])],
        lineScopes: const {
          'l1': hold,
          'l2': hold,
          'l3': hold,
          'l4': LineScope(state: 'hold', why: 'not_started', scopeName: 'Wall Works', toBuy: false),
        },
      );
      await show(tester);
      expect(find.text('2 on hold · Wall Works'), findsOneWidget);
    });

    testWidgets('only bought lines: no chip', (tester) async {
      api.view = RequestsView(
        entries: [withLines([scopeLineDoc('l1')])],
        lineScopes: const {'l1': LineScope(state: 'hold', why: 'not_started', scopeName: 'Wall Works', toBuy: false)},
      );
      await show(tester);
      expect(find.textContaining('on hold'), findsNothing);
    });

    testWidgets('a line waiting for a scope pick is not counted; none counted means no chip', (tester) async {
      api.view = RequestsView(
        entries: [withLines([scopeLineDoc('l1'), scopeLineDoc('l2')])],
        lineScopes: const {'l1': hold, 'l2': LineScope(state: 'hold', why: 'needs_scope')},
      );
      await show(tester);
      expect(find.text('1 on hold · Wall Works'), findsOneWidget);
      api.view = RequestsView(entries: [withLines([scopeLineDoc('l1')])], lineScopes: const {'l1': LineScope(state: 'hold', why: 'pick_scope')});
      await controller.refresh();
      await tester.pumpAndSettle();
      expect(find.textContaining('on hold'), findsNothing);
    });

    testWidgets('several scopes: "{n} on hold" alone', (tester) async {
      final doc = requestDoc(id: 'r1', lines: [
        for (final (i, id) in ['l1', 'l2'].indexed)
          {...(requestDoc()['lines'] as List).first as Map<String, dynamic>, 'id': id, 'position': i},
      ]);
      api.view = RequestsView(
        entries: [RequestEntry(state: SyncState.received, remote: RemoteRequest.fromJson(doc))],
        lineScopes: const {'l1': hold, 'l2': hold2},
      );
      await show(tester);
      expect(find.descendant(of: find.byKey(const Key('entry-r1')), matching: find.text('2 on hold')), findsOneWidget);
    });

    testWidgets('nothing on hold, or no scope data: no chip', (tester) async {
      api.view = RequestsView(entries: [remote('r1', SyncState.received)]);
      await show(tester);
      expect(find.textContaining('on hold'), findsNothing);
    });
  });
}
