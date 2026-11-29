import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/requests/compose/compose_controller.dart';
import 'package:workmate/requests/compose/compose_screen.dart';
import 'package:workmate/requests/compose/item_editor_screen.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_failure.dart';
import 'package:workmate/requests/domain/request_models.dart';
import 'package:workmate/requests/requests_services.dart';
import 'package:workmate/scopes/domain/folder_scopes.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/ui/wm_chips.dart';
import 'package:workmate/ui/wm_sheet.dart';
import 'package:workmate/requests/ui/requests_copy.dart';

import '../../attendance/fakes.dart' show useTallPhone;
import '../request_fakes.dart';

/// Scrolls the item editor's list until [key] is on screen, then taps it.
Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  final list = find.descendant(of: find.byType(ItemEditorScreen), matching: find.byType(Scrollable)).first;
  await tester.scrollUntilVisible(f, 200, scrollable: list);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  late FakeRequestsApi api;
  setUp(() => api = FakeRequestsApi());

  group('ComposeController', () {
    test('every change is saved on the phone at once', () async {
      final c = ComposeController(api: api, draft: api.newDraft());
      await c.load();
      await c.setDestination(fence);
      await c.putLine(DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '4'));
      expect(api.savedDrafts.values.single.destination, fence);
      expect(api.savedDrafts.values.single.lines.single.quantity, '4');
    });

    test('changing the team clears members of the old team', () async {
      final c = ComposeController(api: api, draft: api.newDraft());
      await c.load();
      await c.setTeam(masonry);
      expect(c.iLead, isTrue);
      await c.putLine(DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '4', memberId: 'u2', memberName: 'Pedro'));
      await c.setTeam(null);
      expect(c.draft.lines.single.memberId, isNull);
      expect(c.iLead, isFalse);
    });

    test('a team the worker does not lead keeps no member', () async {
      final c = ComposeController(api: api, draft: api.newDraft());
      await c.load();
      await c.setTeam(masonry);
      await c.putLine(DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '4', memberId: 'u2', memberName: 'Pedro'));
      await c.setTeam(const MyTeam(id: 't2', name: 'Masonry B', iLead: false, members: [TeamMember(id: 'u2', name: 'Pedro')]));
      expect(c.draft.lines.single.memberId, isNull);
    });

    test('Send checks first and names what to fix', () async {
      final c = ComposeController(api: api, draft: api.newDraft());
      await c.load();
      expect(await c.send(), isFalse);
      expect(c.issues, contains(const DraftIssue(DraftIssueKind.noDestination)));
      expect(api.sent, isEmpty);
      await c.setDestination(site);
      expect(c.issues, isEmpty, reason: 'any change clears the old list');
      await c.putLine(DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '10'));
      expect(await c.send(), isTrue);
      expect(api.sent.single.lines.single.catalogItemId, 'c1');
    });

    test('a removed item takes its photos with it', () async {
      final c = ComposeController(api: api, draft: api.newDraft());
      await c.putLine(DraftLine.fromCatalog('x1', pipe).copyWith(photos: ['/p/a.jpg']));
      await c.removeLine('x1');
      expect(c.draft.lines, isEmpty);
      expect(api.discarded, ['/p/a.jpg']);
    });

    test('a destination the server no longer offers is flagged (fresh lists only)', () async {
      final c = ComposeController(api: api, draft: api.newDraft().copyWith(destination: site));
      api.refs = const RequestReferences(destinations: [fence], teams: [], catalog: []);
      await c.load();
      expect(c.destinationClosed, isTrue);
      api.refs = const RequestReferences(destinations: [fence], teams: [], catalog: [], fromCache: true);
      await c.load();
      expect(c.destinationClosed, isFalse);
    });

    test('a team is cleared only from a fresh list, never from a cached one', () async {
      final d = api.newDraft().copyWith(teamId: 't1', teamName: 'Masonry A');
      api.refs = const RequestReferences(destinations: [site], teams: [], catalog: [], fromCache: true);
      final c = ComposeController(api: api, draft: d);
      await c.load();
      expect(c.draft.teamId, 't1', reason: 'an old copy may simply be old');
      api.refs = const RequestReferences(destinations: [site], teams: [], catalog: []);
      await c.load();
      expect(c.draft.teamId, isNull);
      expect(api.savedDrafts[d.id]!.teamId, isNull);
    });

    test('no lists and no copy: a failure to show, with retry', () async {
      api.refsError = StateError('AUTH_REQUIRED');
      final c = ComposeController(api: api, draft: api.newDraft());
      await c.load();
      expect(c.refsFailure, RequestFailure.sessionExpired);
    });
  });

  group('ComposeController: the scope pick', () {
    DraftLine pipeLine({String? pick}) => DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '4', scopePick: pick);
    ComposeController composeAt({Destination dest = site}) =>
        ComposeController(api: api, draft: api.newDraft().copyWith(destination: dest));

    test('fits come from the project scopes saved on the phone, for the chosen destination and team', () async {
      api.folders = [siteScopes, fenceScopes];
      final c = composeAt();
      await c.load();
      final line = pipeLine();
      expect(c.scopeFits(line).map((s) => s.label), ['Wall Works', 'Floor Works']);
      await c.setTeam(masonry);
      expect(c.scopeFits(line).map((s) => s.label), ['Wall Works'], reason: 'the team narrows it to one');
      await c.setDestination(fence);
      expect(c.scopeFits(line), isEmpty, reason: 'nothing fits on the fence');
    });

    test('no scopes saved (Work Readiness off, never read, or no 0126): nothing fits, and a pick is refused', () async {
      final c = composeAt();
      await c.load();
      await c.putLine(pipeLine());
      expect(c.scopeFits(c.draft.lines.single), isEmpty);
      await c.setScopePick('x1', 's-wall');
      expect(c.draft.lines.single.scopePick, isNull);
    });

    test('a tool never carries a pick', () async {
      api.folders = [siteScopes];
      final c = composeAt();
      await c.load();
      final tool = DraftLine.fromCatalog('x2', drill).copyWith(quantity: '1');
      await c.putLine(tool);
      expect(c.scopeFits(tool), isEmpty);
      await c.setScopePick('x2', 's-wall');
      expect(c.draft.lines.single.scopePick, isNull);
    });

    test('a pick is set, saved on the phone at once, and cleared', () async {
      api.folders = [siteScopes];
      final c = composeAt();
      await c.load();
      await c.putLine(pipeLine());
      await c.setScopePick('x1', 's-floor');
      expect(c.draft.lines.single.scopePick, 's-floor');
      expect(api.savedDrafts.values.single.lines.single.scopePick, 's-floor');
      await c.setScopePick('x1', null);
      expect(c.draft.lines.single.scopePick, isNull);
    });

    test('a pick that is not one of the fits is refused', () async {
      api.folders = [siteScopes];
      final c = composeAt();
      await c.load();
      await c.putLine(pipeLine());
      await c.setScopePick('x1', 's-other');
      expect(c.draft.lines.single.scopePick, isNull);
    });

    test('a pick that no longer fits after a new team or destination is dropped', () async {
      api.folders = [siteScopes, fenceScopes];
      final c = composeAt();
      await c.load();
      await c.putLine(pipeLine());
      await c.setScopePick('x1', 's-floor');
      await c.setTeam(masonry); // the team fits only Wall Works
      expect(c.draft.lines.single.scopePick, isNull, reason: 'Floor Works is no longer a fit');
      await c.setTeam(null);
      await c.setScopePick('x1', 's-wall');
      await c.setDestination(fence);
      expect(c.draft.lines.single.scopePick, isNull, reason: 'another work, no fits');
      expect(api.savedDrafts.values.single.lines.single.scopePick, isNull);
    });

    test('a pick that still fits stays when the team changes', () async {
      api.folders = [
        FolderScopes(workFolderId: 'f1', scopes: const [wallScope, floorScope], teams: const {'t1': ['s-wall', 's-floor']}, position: const ['s-wall', 's-floor', 's-x']),
      ];
      final c = composeAt();
      await c.load();
      await c.putLine(pipeLine());
      await c.setScopePick('x1', 's-floor');
      await c.setTeam(masonry);
      expect(c.draft.lines.single.scopePick, 's-floor');
    });

    test('with only one fit there is nothing to pick: the server tags it, so no pick is kept', () async {
      api.folders = [siteScopes];
      final c = ComposeController(api: api, draft: api.newDraft().copyWith(destination: site, teamId: 't1', teamName: 'Masonry A'));
      await c.load();
      await c.putLine(pipeLine());
      await c.setScopePick('x1', 's-wall');
      expect(c.draft.lines.single.scopePick, isNull);
    });

    test('a reopened draft whose pick no longer fits is cleaned and saved once the scopes load', () async {
      api.folders = [siteScopes];
      final stale = pipeLine(pick: 's-gone');
      final good = DraftLine.fromCatalog('x3', pipe).copyWith(quantity: '1', scopePick: 's-floor');
      final c = ComposeController(api: api, draft: api.newDraft().copyWith(destination: site, lines: [stale, good]));
      await c.load();
      expect(c.draft.lines.map((l) => l.scopePick), [null, 's-floor']);
      expect(api.savedDrafts.values.single.lines.first.scopePick, isNull);
    });

    test('a reopened draft whose picks all still fit is not re-saved on load', () async {
      api.folders = [siteScopes];
      final c = ComposeController(api: api, draft: api.newDraft().copyWith(destination: site, lines: [pipeLine(pick: 's-floor')]));
      await c.load();
      expect(c.draft.lines.single.scopePick, 's-floor');
      expect(api.savedDrafts, isEmpty);
    });

    test('a pick survives a draft save and reload', () {
      final d = api.newDraft().copyWith(destination: site, lines: [pipeLine(pick: 's-floor')]);
      final back = RequestDraft.fromJson(Map<String, dynamic>.from(jsonDecode(jsonEncode(d.toJson())) as Map));
      expect(back.lines.single.scopePick, 's-floor');
      expect(d.toJson()['lines'], [containsPair('scope_pick', 's-floor')]);
      expect(RequestDraft.fromJson({'id': 'd', 'created_at': '2026-10-05T01:00:00Z', 'lines': [{'id': 'x', 'kind': 'material'}]}).lines.single.scopePick,
          isNull, reason: 'a draft saved before this change loads as before');
    });

    test('the pick never changes what pr_submit_request is sent', () {
      final plain = submitPayload(api.newDraft().copyWith(destination: site, lines: [pipeLine()]));
      final picked = submitPayload(api.newDraft().copyWith(destination: site, lines: [pipeLine(pick: 's-floor')]));
      expect(picked['lines'], plain['lines']);
    });
  });

  group('ComposeScreen', () {
    Future<NavigatorState> show(WidgetTester tester, RequestDraft draft, List<Object?> popped, {bool resumed = false}) async {
      useTallPhone(tester);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(
        navigatorKey: nav,
        theme: workMateTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => popped.add(await showWmSheet<bool>(
                context,
                builder: (_) => ComposeScreen(
                  draft: draft,
                  services: RequestsServices(api: api, takePhoto: (_) async => '/raw/shot.jpg'),
                  now: () => DateTime(2026, 10, 5),
                  resumed: resumed,
                ),
              )),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return nav.currentState!;
    }

    testWidgets('New request is a sheet: projects as cards, quick-add row, SEND REQUEST grey until an item', (tester) async {
      await show(tester, api.newDraft(), []);
      expect(find.text('New request'), findsOneWidget);
      expect(find.byKey(const Key('wm-sheet-close')), findsOneWidget);
      for (final d in api.refs.destinations) {
        expect(find.byKey(Key('dest-${d.workId}')), findsOneWidget, reason: d.workName);
      }
      expect(find.byKey(const Key('quick-name')), findsOneWidget);
      expect(find.byKey(const Key('quick-qty')), findsOneWidget);
      expect(find.byKey(const Key('add-item')), findsOneWidget);
      expect(tester.widget<WmSheetButton>(find.byKey(const Key('send-request'))).onPressed, isNull, reason: 'no item yet');
      expect(find.text('Add at least one item.'), findsOneWidget);
      expect(find.byKey(const Key('draft-delete')), findsNothing, reason: 'nothing saved yet');
      final first = api.refs.destinations.first;
      await tester.tap(find.byKey(Key('dest-${first.workId}')));
      await tester.pumpAndSettle();
      expect(api.savedDrafts.values.single.destination, first, reason: 'chosen in place, saved as before');
      expect(find.byKey(const Key('draft-delete')), findsOneWidget);
    });

    Future<void> quickAdd(WidgetTester tester, String name, String qty) async {
      await tester.enterText(find.byKey(const Key('quick-name')), name);
      await tester.enterText(find.byKey(const Key('quick-qty')), qty);
      await tester.tap(find.byKey(const Key('add-item')));
      await tester.pumpAndSettle();
    }

    String fieldText(WidgetTester tester, String key) => tester.widget<TextField>(find.byKey(Key(key))).controller!.text;

    bool hasFocus(WidgetTester tester, String key) =>
        tester.widget<EditableText>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(EditableText))).focusNode.hasFocus;

    testWidgets('+ with a name that fits one list item adds it at once, like the mockup, and clears the boxes', (tester) async {
      await show(tester, api.newDraft(), []);
      await quickAdd(tester, 'pipe', '12');
      expect(find.byType(ItemEditorScreen), findsNothing, reason: 'no Add item page');
      expect(find.text('ITEMS (1)'), findsOneWidget);
      expect(find.text('PVC pipe'), findsOneWidget);
      expect(find.text('12 pc'), findsOneWidget, reason: 'the unit comes from the list');
      final line = api.savedDrafts.values.single.lines.single;
      expect(line.catalogItemId, 'c1');
      expect(line.quantity, '12');
      expect(line.unit, 'pc');
      expect(fieldText(tester, 'quick-name'), '');
      expect(fieldText(tester, 'quick-qty'), '');
      await tester.tap(find.byKey(const Key('line-0')));
      await tester.pumpAndSettle();
      expect(find.text('Edit item'), findsOneWidget, reason: 'the card opens the item as before');
    });

    testWidgets('+ with a fitting name but no usable quantity opens Add item with the item already picked', (tester) async {
      await show(tester, api.newDraft(), []);
      await quickAdd(tester, 'PVC pipe', '');
      expect(find.text('Add item'), findsOneWidget);
      expect(find.byKey(const Key('item-change')), findsOneWidget, reason: 'picked: only the quantity is left');
      expect(find.text('PVC pipe'), findsOneWidget);
      expect(fieldText(tester, 'item-quantity'), '');
      expect(api.savedDrafts, isEmpty, reason: 'nothing added until SAVE ITEM');
    });

    testWidgets('+ with a name several list items fit opens Add item on the list search, quantity filled in', (tester) async {
      api.refs = RequestReferences(destinations: api.refs.destinations, teams: api.refs.teams, catalog: [
        pipe,
        const CatalogItem(id: 'k40', kind: ItemKind.material, name: 'Cement', spec: '40kg', unit: 'bag', category: ''),
        const CatalogItem(id: 'k25', kind: ItemKind.material, name: 'Cement', spec: '25kg', unit: 'bag', category: ''),
      ]);
      await show(tester, api.newDraft(), []);
      await quickAdd(tester, 'cement', '3');
      expect(find.text('Add item'), findsOneWidget);
      expect(fieldText(tester, 'item-search'), 'cement');
      expect(find.byKey(const Key('catalog-k40')), findsOneWidget);
      expect(find.byKey(const Key('catalog-k25')), findsOneWidget);
      expect(fieldText(tester, 'item-quantity'), '3');
    });

    testWidgets('+ with a name nothing on the list matches opens Describe it: name and quantity filled, cursor on Unit', (tester) async {
      await show(tester, api.newDraft(), []);
      await quickAdd(tester, 'Add', '11');
      expect(find.text('Add item'), findsOneWidget);
      expect(find.text('Nothing in the list matches.'), findsNothing, reason: 'straight to Describe it');
      expect(fieldText(tester, 'item-name'), 'Add');
      expect(fieldText(tester, 'item-quantity'), '11');
      expect(hasFocus(tester, 'item-unit'), isTrue, reason: 'the one box left to fill');
      expect(find.byKey(const Key('item-kind-material')), findsOneWidget);
      expect(tester.widget<WmChoiceChip>(find.byKey(const Key('item-kind-material'))).selected, isTrue);
      await tester.enterText(find.byKey(const Key('item-unit')), 'pc');
      await tapKey(tester, 'item-save');
      final line = api.savedDrafts.values.single.lines.single;
      expect(line.catalogItemId, isNull);
      expect(line.description, 'Add');
      expect(line.unit, 'pc');
      expect(line.quantity, '11');
      expect(find.textContaining('Not in the list'), findsOneWidget);
      expect(fieldText(tester, 'quick-name'), '', reason: 'a saved item clears the two boxes');
    });

    testWidgets('+ with a name only a tool matches opens Add item on Tool', (tester) async {
      await show(tester, api.newDraft(), []);
      await quickAdd(tester, 'dri', '1');
      expect(tester.widget<WmChoiceChip>(find.byKey(const Key('item-kind-tool'))).selected, isTrue);
      expect(find.byKey(const Key('catalog-c2')), findsOneWidget);
      expect(fieldText(tester, 'item-search'), 'dri');
    });

    testWidgets('+ with empty boxes opens a blank Add item, as before', (tester) async {
      await show(tester, api.newDraft(), []);
      await quickAdd(tester, '', '');
      expect(find.text('Add item'), findsOneWidget);
      expect(fieldText(tester, 'item-search'), '');
      expect(find.byKey(const Key('catalog-c1')), findsOneWidget, reason: 'the list, not Describe it');
      expect(hasFocus(tester, 'item-search'), isFalse);
    });

    testWidgets('Describe it tapped by hand puts the cursor on Unit once the name is filled from the search', (tester) async {
      await show(tester, api.newDraft(), []);
      await tester.tap(find.byKey(const Key('add-item')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('item-search')), 'elbow 45');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('describe-item')));
      await tester.pumpAndSettle();
      expect(hasFocus(tester, 'item-unit'), isTrue);
    });

    testWidgets('editing a described item puts the cursor nowhere', (tester) async {
      final d = api.newDraft().copyWith(lines: [const DraftLine(id: 'x1', description: 'Elbow', unit: 'pc', quantity: '2')]);
      await api.saveDraft(d);
      await show(tester, d, []);
      await tester.tap(find.byKey(const Key('line-0')));
      await tester.pumpAndSettle();
      expect(find.text('Edit item'), findsOneWidget);
      expect(hasFocus(tester, 'item-unit'), isFalse);
      expect(hasFocus(tester, 'item-name'), isFalse);
    });

    testWidgets('a resumed draft with only a team chosen still offers Delete draft', (tester) async {
      final d = api.newDraft().copyWith(teamId: 't1', teamName: 'Masonry A');
      await api.saveDraft(d);
      await show(tester, d, [], resumed: true);
      expect(find.byKey(const Key('draft-delete')), findsOneWidget);
    });

    testWidgets('the project list collapses to the chosen card with Change, and Change brings every card back', (tester) async {
      await show(tester, api.newDraft(), []);
      await tester.tap(find.byKey(const Key('dest-f1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dest-f9')), findsNothing);
      expect(find.byKey(const Key('dest-f1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('dest-change')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dest-f9')), findsOneWidget);
      expect(find.byKey(const Key('dest-f1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('dest-f9')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dest-f1')), findsNothing);
      expect(find.byKey(const Key('dest-f9')), findsOneWidget);
      expect(find.byKey(const Key('dest-change')), findsOneWidget);
      expect(api.savedDrafts.values.single.destination, fence);
    });

    testWidgets('a resumed draft with a project opens collapsed', (tester) async {
      final d = api.newDraft().copyWith(destination: site);
      await api.saveDraft(d);
      await show(tester, d, [], resumed: true);
      expect(find.byKey(const Key('dest-f9')), findsNothing);
      expect(find.byKey(const Key('dest-change')), findsOneWidget);
    });

    testWidgets('SEND REQUEST with text in the quick-add boxes opens Add item first and sends nothing', (tester) async {
      final d = api.newDraft().copyWith(destination: site, lines: [DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '2')]);
      await api.saveDraft(d);
      await show(tester, d, []);
      await tester.enterText(find.byKey(const Key('quick-name')), 'cement');
      await tester.ensureVisible(find.byKey(const Key('send-request')));
      await tester.tap(find.byKey(const Key('send-request')));
      await tester.pumpAndSettle();
      expect(find.text('Add item'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('item-name'))).controller!.text, 'cement',
          reason: 'not on the list: Describe it, as +');
      expect(api.sent, isEmpty);
    });

    testWidgets('SEND REQUEST with a fitting item in the quick-add boxes adds it and still sends nothing', (tester) async {
      final d = api.newDraft().copyWith(destination: site, lines: [DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '2')]);
      await api.saveDraft(d);
      await show(tester, d, []);
      await tester.enterText(find.byKey(const Key('quick-name')), 'drill');
      await tester.enterText(find.byKey(const Key('quick-qty')), '1');
      await tester.ensureVisible(find.byKey(const Key('send-request')));
      await tester.tap(find.byKey(const Key('send-request')));
      await tester.pumpAndSettle();
      expect(find.byType(ItemEditorScreen), findsNothing);
      expect(find.text('ITEMS (2)'), findsOneWidget, reason: 'the worker sees it before sending');
      expect(api.sent, isEmpty);
    });

    testWidgets('a saved draft reopens as Draft request', (tester) async {
      await show(tester, api.newDraft(), [], resumed: true);
      expect(find.text('Draft request'), findsOneWidget);
    });

    testWidgets('project → team → an item from the list → Send', (tester) async {
      final popped = <Object?>[];
      await show(tester, api.newDraft(), popped);
      await tester.tap(find.byKey(const Key('dest-f9')));
      await tester.pumpAndSettle();
      expect(find.text('AW-03 Fence'), findsOneWidget);

      await tester.tap(find.byKey(const Key('team-t1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add-item')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('item-search')), 'pvc');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('catalog-c1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('item-quantity')), '12');
      await tester.tap(find.byKey(const Key('item-member')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pedro').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-add-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-save')));
      await tester.pumpAndSettle();

      expect(find.text('PVC pipe'), findsOneWidget);
      expect(find.textContaining('For Pedro'), findsOneWidget);
      await tester.tap(find.byKey(const Key('send-request')));
      await tester.pumpAndSettle();

      expect(popped, [true]);
      final sent = api.sent.single;
      expect(sent.destination, fence);
      expect(sent.teamId, 't1');
      expect(sent.lines.single.quantity, '12');
      expect(sent.lines.single.memberId, 'u2');
      expect(sent.lines.single.photos.single, startsWith('/kept/'));
    });

    testWidgets('an unlisted item is described, and urgency needs a reason and a date', (tester) async {
      final popped = <Object?>[];
      await show(tester, api.newDraft().copyWith(destination: site), popped);
      await tester.tap(find.byKey(const Key('add-item')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('item-search')), 'elbow 45');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('describe-item')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const Key('item-name'))).controller!.text, 'elbow 45');
      await tester.enterText(find.byKey(const Key('item-unit')), 'pc');
      await tester.enterText(find.byKey(const Key('item-quantity')), '3');
      await tapKey(tester, 'item-urgent');
      await tapKey(tester, 'item-save');
      expect(find.text('Say why it is urgent.'), findsOneWidget);
      expect(find.text('Pick the date it is needed by.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('item-reason')), 'Leak at the kitchen');
      await tapKey(tester, 'item-needed-by');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'item-save');
      expect(find.textContaining('Not in the list'), findsOneWidget);
      expect(find.textContaining('URGENT'), findsOneWidget);
      final line = api.savedDrafts.values.single.lines.single;
      expect(line.catalogItemId, isNull);
      expect(line.neededBy, '2026-10-05');
      expect(line.kind, ItemKind.material);
    });

    testWidgets('Send with nothing chosen says what is missing (an item first)', (tester) async {
      await show(tester, api.newDraft(), []);
      expect(tester.widget<WmSheetButton>(find.byKey(const Key('send-request'))).onPressed, isNull);
      expect(find.text('Add at least one item.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('add-item')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('item-search')), 'pvc');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('catalog-c1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('item-quantity')), '12');
      await tester.tap(find.byKey(const Key('item-save')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('send-request')));
      await tester.tap(find.byKey(const Key('send-request')));
      await tester.pumpAndSettle();
      expect(find.text(draftIssueText(DraftIssueKind.noDestination)), findsOneWidget);
      expect(api.sent, isEmpty);
    });

    testWidgets('Send on an untouched New request stores no empty draft', (tester) async {
      await show(tester, api.newDraft(), []);
      await tester.tap(find.byKey(const Key('send-request')));
      await tester.pumpAndSettle();
      expect(tester.widget<WmSheetButton>(find.byKey(const Key('send-request'))).onPressed, isNull, reason: 'grey: nothing to send');
      expect(api.savedDrafts, isEmpty);
    });

    testWidgets('a note that cannot be saved raises no error on screen', (tester) async {
      api.saveError = StateError('disk full');
      await show(tester, api.newDraft(), []);
      await tester.enterText(find.byKey(const Key('request-note')), 'Back gate');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Back gate'), findsOneWidget, reason: 'what was typed stays in the field');
    });

    testWidgets('a team no longer in a FRESH list is cleared, members too', (tester) async {
      final d = api.newDraft().copyWith(
        destination: site,
        teamId: 't1',
        teamName: 'Masonry A',
        lines: [DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '2', memberId: 'u2', memberName: 'Pedro')],
      );
      await api.saveDraft(d);
      api.refs = const RequestReferences(destinations: [site, fence], teams: [], catalog: [pipe, drill]);
      await show(tester, d, []);
      final stored = api.savedDrafts[d.id]!;
      expect(stored.teamId, isNull);
      expect(stored.teamName, isNull);
      expect(stored.lines.single.memberId, isNull);
      expect(tester.widget<WmChoiceChip>(find.byKey(const Key('team-none'))).selected, isTrue);
    });

    testWidgets('a member who left the team opens as "The team", without an assert', (tester) async {
      final d = api.newDraft().copyWith(
        destination: site,
        teamId: 't1',
        teamName: 'Masonry A',
        lines: [DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '2', memberId: 'u9', memberName: 'Gone')],
      );
      await api.saveDraft(d);
      await show(tester, d, []);
      await tester.tap(find.byKey(const Key('line-0')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('item-member')), findsOneWidget);
      expect(find.text('The team'), findsOneWidget);
    });

    testWidgets('removing an item asks first: Keep keeps it, Remove removes it', (tester) async {
      final d = api.newDraft().copyWith(destination: site, lines: [DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '2', photos: ['/p/a.jpg'])]);
      await api.saveDraft(d);
      await show(tester, d, []);
      await tester.tap(find.byKey(const Key('line-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-remove')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-remove-keep')));
      await tester.pumpAndSettle();
      expect(find.byType(ItemEditorScreen), findsOneWidget, reason: 'still editing');
      expect(api.discarded, isEmpty);
      await tester.tap(find.byKey(const Key('item-remove')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-remove-confirm')));
      await tester.pumpAndSettle();
      expect(find.byType(ItemEditorScreen), findsNothing);
      expect(api.savedDrafts[d.id]!.lines, isEmpty);
      expect(api.discarded, ['/p/a.jpg']);
    });

    testWidgets('no project open: the worker is told, not shown an empty picker', (tester) async {
      api.refs = const RequestReferences(destinations: [], teams: [], catalog: []);
      await show(tester, api.newDraft(), []);
      expect(find.textContaining('No project is open for requests'), findsOneWidget);
    });

    testWidgets('the note is saved as it is typed, and a deleted draft stays deleted', (tester) async {
      final d = api.newDraft();
      await api.saveDraft(d);
      await show(tester, d, []);
      await tester.enterText(find.byKey(const Key('request-note')), 'Back gate');
      await tester.pump();
      expect(api.savedDrafts[d.id]!.note, 'Back gate');
      await tester.tap(find.byKey(const Key('draft-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(api.savedDrafts, isEmpty);
    });

    testWidgets('a photo that cannot be kept is explained in both languages', (tester) async {
      api.keepError = const FileSystemException('disk full');
      await show(tester, api.newDraft().copyWith(destination: site), []);
      await tester.tap(find.byKey(const Key('add-item')));
      await tester.pumpAndSettle();
      await tapKey(tester, 'item-add-photo');
      expect(find.text('The photo could not be kept. Try again.'), findsOneWidget);
      expect(find.text('Hindi naitabi ang litrato. Subukan ulit.'), findsOneWidget);
    });

    testWidgets('a photo taken for an item that is then abandoned is deleted', (tester) async {
      await show(tester, api.newDraft().copyWith(destination: site), []);
      await tester.tap(find.byKey(const Key('add-item')));
      await tester.pumpAndSettle();
      await tapKey(tester, 'item-add-photo');
      expect(api.discarded, isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(api.discarded.single, startsWith('/kept/'));
    });

    testWidgets('a failed SAVE ITEM scrolls the first field with an error into view', (tester) async {
      await show(tester, api.newDraft().copyWith(destination: site), []);
      tester.view.physicalSize = const Size(1200, 1500);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await tester.tap(find.byKey(const Key('add-item')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('describe-item')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('item-name')), 'Cement');
      await tester.enterText(find.byKey(const Key('item-unit')), 'bag');
      await tester.tap(find.byKey(const Key('item-save')));
      await tester.pumpAndSettle();
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final quantity = tester.getRect(find.byKey(const Key('item-quantity')));
      final footerTop = tester.getTopLeft(find.byKey(const Key('item-save'))).dy;
      expect(quantity.top, greaterThan(60), reason: 'below the header');
      expect(quantity.bottom, lessThan(footerTop), reason: 'above the pinned SAVE ITEM');
      expect(quantity.bottom, lessThan(screen.height));
    });

    testWidgets('the Material / Tool switch: Tool selects, re-tapping keeps it and what was typed, Material comes back', (tester) async {
      await show(tester, api.newDraft().copyWith(destination: site), []);
      await tester.tap(find.byKey(const Key('add-item')));
      await tester.pumpAndSettle();
      bool selected(String k) => tester.widget<WmChoiceChip>(find.byKey(Key(k))).selected;
      expect(selected('item-kind-material'), isTrue);
      await tester.tap(find.byKey(const Key('item-kind-tool')));
      await tester.pumpAndSettle();
      expect(selected('item-kind-tool'), isTrue);
      expect(selected('item-kind-material'), isFalse);
      await tester.enterText(find.byKey(const Key('item-search')), 'drill');
      await tester.tap(find.byKey(const Key('item-kind-tool')));
      await tester.pumpAndSettle();
      expect(selected('item-kind-tool'), isTrue);
      expect(tester.widget<TextField>(find.byKey(const Key('item-search'))).controller!.text, 'drill');
      await tester.tap(find.byKey(const Key('item-kind-material')));
      await tester.pumpAndSettle();
      expect(selected('item-kind-material'), isTrue);
      expect(selected('item-kind-tool'), isFalse);
    });

    group('the scope pick', () {
      final item = DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '4');
      RequestDraft draft({String? teamId, Destination dest = site, DraftLine? line}) =>
          api.newDraft().copyWith(destination: dest, teamId: teamId, teamName: teamId == null ? null : 'Masonry A', lines: [line ?? item]);

      testWidgets('one fit: "Scope: Wall Works · picked for you", no question and no chips', (tester) async {
        api.folders = [siteScopes];
        await show(tester, draft(teamId: 't1'), []);
        expect(find.text('Scope: Wall Works · picked for you'), findsOneWidget);
        expect(find.text('Which scope is this for?'), findsNothing);
        expect(find.byKey(const Key('scope-pick-s-wall')), findsNothing);
      });

      testWidgets('several fits: the question, one chip each, and the "Not sure?" help', (tester) async {
        api.folders = [siteScopes];
        await show(tester, draft(), []);
        expect(find.text('Which scope is this for?'), findsOneWidget);
        expect(find.byKey(const Key('scope-pick-s-wall')), findsOneWidget);
        expect(find.byKey(const Key('scope-pick-s-floor')), findsOneWidget);
        expect(find.text('Wall Works'), findsOneWidget);
        expect(find.text('Floor Works'), findsOneWidget);
        expect(find.text('Not sure? Leave it — the office picks.'), findsOneWidget);
        expect(find.textContaining('picked for you'), findsNothing);
      });

      testWidgets('a chip picks, a second tap on it clears, another chip replaces it', (tester) async {
        api.folders = [siteScopes];
        await show(tester, draft(), []);
        bool selected(String id) => tester.widget<WmChoiceChip>(find.byKey(Key('scope-pick-$id'))).selected;
        String? saved() => api.savedDrafts.values.single.lines.single.scopePick;
        await tester.tap(find.byKey(const Key('scope-pick-s-wall')));
        await tester.pumpAndSettle();
        expect(selected('s-wall'), isTrue);
        expect(saved(), 's-wall');
        await tester.tap(find.byKey(const Key('scope-pick-s-floor')));
        await tester.pumpAndSettle();
        expect(selected('s-wall'), isFalse);
        expect(selected('s-floor'), isTrue);
        expect(saved(), 's-floor');
        await tester.tap(find.byKey(const Key('scope-pick-s-floor')));
        await tester.pumpAndSettle();
        expect(selected('s-floor'), isFalse);
        expect(saved(), isNull);
      });

      testWidgets('a saved pick shows selected when the draft is reopened', (tester) async {
        api.folders = [siteScopes];
        await show(tester, draft(line: item.copyWith(scopePick: 's-floor')), [], resumed: true);
        expect(tester.widget<WmChoiceChip>(find.byKey(const Key('scope-pick-s-floor'))).selected, isTrue);
      });

      testWidgets('no fits: nothing about scope shows', (tester) async {
        api.folders = [siteScopes, fenceScopes];
        await show(tester, draft(dest: fence), []);
        expect(find.textContaining('cope'), findsNothing);
      });

      testWidgets('a tool line shows no scope', (tester) async {
        api.folders = [siteScopes];
        await show(tester, draft(line: DraftLine.fromCatalog('x2', drill).copyWith(quantity: '1')), []);
        expect(find.textContaining('cope'), findsNothing);
      });

      testWidgets('no project scopes (server without 0126, or never read): the item card is as before', (tester) async {
        await show(tester, draft(), []);
        expect(find.textContaining('cope'), findsNothing);
        expect(find.text('PVC pipe'), findsOneWidget);
      });
    });
  });
}
