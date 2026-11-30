import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/home/needs_you.dart';
import 'package:workmate/home/needs_you_card.dart';
import 'package:workmate/home/shortcut_row.dart';
import 'package:workmate/home/sync_badge.dart';
import 'package:workmate/home/sync_summary.dart';
import 'package:workmate/home/team_scopes_row.dart';
import 'package:workmate/scopes/data/scopes_remote.dart';
import 'package:workmate/scopes/data/team_scopes_memory.dart';
import 'package:workmate/scopes/domain/team_scope.dart';
import 'package:workmate/scopes/ui/team_scopes_controller.dart';
import 'package:workmate/ui/theme.dart';

import '../attendance/fakes.dart' show useTallPhone;
import '../scopes/scopes_fakes.dart';

Widget wrap(Widget w) => MaterialApp(theme: workMateTheme(), home: Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: [w])));

/// Animations off, as the phone's "remove animations" setting does: a
/// waiting badge's blinking dot then never holds pumpAndSettle open.
Widget still(Widget w) => MaterialApp(
      theme: workMateTheme(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      home: Scaffold(body: Center(child: w)),
    );

NeedsRow task(int i) => NeedsRow(kind: NeedsKind.read, title: 'Task $i', line: 'New task · read it first', action: 'Read', target: 't$i');

void main() {
  testWidgets('each row has its own button, and a tap opens that row', (tester) async {
    useTallPhone(tester);
    final opened = <String>[];
    await tester.pumpWidget(wrap(NeedsYouCard(
      needs: NeedsYou(allRead: true, rows: [
        task(1),
        const NeedsRow(kind: NeedsKind.finishDraft, title: 'Draft · Site', line: '2 items · not sent yet', action: 'Finish', target: 'd1'),
      ]),
      onOpen: (r) => opened.add(r.id),
    )));
    expect(find.text('NEEDS YOU'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('needs-count')), matching: find.text('2')), findsOneWidget);
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);
    await tester.tap(find.byKey(const Key('needs-finishDraft-d1')));
    expect(opened, ['finishDraft-d1']);
  });

  testWidgets('six rows: five, then "Show 1 more", then "Show fewer"; the count is always six', (tester) async {
    useTallPhone(tester);
    await tester.pumpWidget(wrap(NeedsYouCard(needs: NeedsYou(allRead: true, rows: [for (var i = 1; i <= 6; i++) task(i)]), onOpen: (_) {})));
    expect(find.text('Task 5'), findsOneWidget);
    expect(find.text('Task 6'), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('needs-count')), matching: find.text('6')), findsOneWidget);
    await tester.tap(find.text('Show 1 more'));
    await tester.pump();
    expect(find.text('Task 6'), findsOneWidget);
    await tester.tap(find.text('Show fewer'));
    await tester.pump();
    expect(find.text('Task 6'), findsNothing);
  });

  testWidgets('opening a row folds the list back to five', (tester) async {
    useTallPhone(tester);
    await tester.pumpWidget(wrap(NeedsYouCard(needs: NeedsYou(allRead: true, rows: [for (var i = 1; i <= 6; i++) task(i)]), onOpen: (_) {})));
    await tester.tap(find.text('Show 1 more'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('needs-read-t6')));
    await tester.pump();
    expect(find.text('Task 6'), findsNothing);
  });

  testWidgets('nothing to do and every source read: all caught up, and no count', (tester) async {
    await tester.pumpWidget(wrap(NeedsYouCard(needs: const NeedsYou(allRead: true, rows: []), onOpen: (_) {})));
    expect(find.text('You are all caught up'), findsOneWidget);
    expect(find.text('Nothing needs you right now.'), findsOneWidget);
    expect(find.byKey(const Key('needs-count')), findsNothing);
  });

  testWidgets('nothing known yet: the whole block is off Home', (tester) async {
    await tester.pumpWidget(wrap(NeedsYouCard(needs: const NeedsYou(allRead: false, rows: []), onOpen: (_) {})));
    expect(find.text('NEEDS YOU'), findsNothing);
    expect(find.text('You are all caught up'), findsNothing);
  });

  testWidgets('the next delivery line (moved from the old Requests card)', (tester) async {
    await tester.pumpWidget(wrap(const NextDeliveryLine(iso: '2026-10-14')));
    expect(find.text('Next delivery Wed 14 Oct'), findsOneWidget);
  });

  testWidgets('shortcuts: four tiles sit in a 2x2 grid of 52 px buttons, one-line labels, a tap opens, no tile shows nothing', (tester) async {
    useTallPhone(tester);
    var taps = 0;
    await tester.pumpWidget(wrap(ShortcutRow(tiles: [
      ShortcutTile(id: 'tools', icon: Icons.handyman_outlined, label: 'My tools', onTap: () {}),
      null, // no agreements: no empty spot is kept for it
      ShortcutTile(id: 'notes', icon: Icons.forum_outlined, label: 'Meeting notes', onTap: () => taps++),
      ShortcutTile(id: 'new-request', icon: Icons.add, label: 'New request', onTap: () {}),
      ShortcutTile(id: 'agreements', icon: Icons.description_outlined, label: 'My agreements with a very long name that cannot wrap', onTap: () {}),
      ShortcutTile(id: 'fifth', icon: Icons.add, label: 'Fifth', onTap: () {}),
    ])));
    expect(tester.getRect(find.byKey(const Key('shortcut-fifth'))).top, moreOrLessEquals(tester.getRect(find.byKey(const Key('shortcut-new-request'))).bottom + 10),
        reason: 'a fifth tile starts the third row, one gap below the second');
    final tools = tester.getRect(find.byKey(const Key('shortcut-tools')));
    final notes = tester.getRect(find.byKey(const Key('shortcut-notes')));
    final request = tester.getRect(find.byKey(const Key('shortcut-new-request')));
    final agreements = tester.getRect(find.byKey(const Key('shortcut-agreements')));
    expect(notes.top, moreOrLessEquals(tools.top), reason: 'two tiles to a row');
    expect(notes.left - tools.right, moreOrLessEquals(10));
    expect(request.top - tools.bottom, moreOrLessEquals(10));
    expect(request.left, moreOrLessEquals(tools.left));
    expect(agreements.top, moreOrLessEquals(request.top), reason: 'the fourth tile fills the second row');
    expect([tools.height, notes.height, request.height], everyElement(moreOrLessEquals(52)));
    expect(tools.width, moreOrLessEquals(notes.width));
    for (final t in tester.widgetList<Text>(find.descendant(of: find.byType(ShortcutRow), matching: find.byType(Text)))) {
      expect(t.maxLines, 1);
      expect(t.overflow, TextOverflow.ellipsis);
    }
    expect(agreements.height, moreOrLessEquals(52), reason: 'a long label never wraps');
    await tester.tap(find.byKey(const Key('shortcut-notes')));
    expect(taps, 1);
    await tester.pumpWidget(wrap(const ShortcutRow(tiles: [null, null, null, null])));
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('Team scopes row: the title, a coloured status line and a tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(wrap(TeamScopesRow(status: '3 items on hold', statusColor: WmColors.brown, onTap: () => taps++)));
    expect(find.text('Team scopes'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('team-scopes-status'))).style!.color, WmColors.brown);
    await tester.tap(find.byKey(const Key('team-scopes-row')));
    expect(taps, 1);
  });

  group('TeamScopesController (what Home shows)', () {
    test('a missing function hides the row quietly', () async {
      final remote = FakeScopesRemote(const TeamScopesView.empty())..readError = const ScopesUnavailable();
      final c = TeamScopesController(remote);
      await c.refresh();
      expect(c.visible, isFalse);
    });

    test('no folder: hidden; one folder: shown with the hold count', () async {
      final remote = FakeScopesRemote(const TeamScopesView.empty());
      final c = TeamScopesController(remote);
      expect(c.visible, isFalse, reason: 'nothing read yet');
      await c.refresh();
      expect(c.visible, isFalse);
      remote.view = oneFolder([card('a', 'Wall', hold: 3), card('b', 'Slab', started: true, now: 1)]);
      await c.refresh();
      expect(c.visible, isTrue);
      expect(c.status, '3 items on hold');
      remote.view = oneFolder([card('a', 'Wall', started: true, now: 3)]);
      await c.refresh();
      expect(c.status, 'Nothing on hold');
    });

    test('no signal, the last online answer showed the row: Needs signal; a good read is kept through a later failure', () async {
      final remote = FakeScopesRemote(oneFolder([card('a', 'Wall', hold: 2)]))..readError = noSignal();
      final c = TeamScopesController(remote, memory: FakeTeamScopesMemory({'u5': true}), workerId: 'u5');
      await c.refresh();
      expect(c.visible, isTrue);
      expect(c.status, 'Needs signal');
      remote.readError = null;
      await c.refresh();
      expect(c.status, '2 items on hold');
      remote.readError = noSignal();
      await c.refresh();
      expect(c.status, '2 items on hold');
    });

    test('no signal on a first launch (nothing remembered): no row', () async {
      final remote = FakeScopesRemote(oneFolder([card('a', 'Wall', hold: 2)]))..readError = noSignal();
      final c = TeamScopesController(remote, memory: FakeTeamScopesMemory(), workerId: 'u5');
      await c.refresh();
      expect(c.visible, isFalse);
      final bare = TeamScopesController(remote);
      await bare.refresh();
      expect(bare.visible, isFalse, reason: 'no memory at all reads as nothing remembered');
    });

    test('no signal, the last online answer had no row (Work Readiness off everywhere): no dead row', () async {
      final remote = FakeScopesRemote(const TeamScopesView.empty())..readError = noSignal();
      final c = TeamScopesController(remote, memory: FakeTeamScopesMemory({'u5': false}), workerId: 'u5');
      await c.refresh();
      expect(c.visible, isFalse);
    });

    test('each online answer is remembered for that worker only; a failed read changes nothing', () async {
      final memory = FakeTeamScopesMemory({'u6': true});
      final remote = FakeScopesRemote(oneFolder([card('a', 'Wall', hold: 2)]));
      final c = TeamScopesController(remote, memory: memory, workerId: 'u5');
      await c.refresh();
      expect(memory.shown, {'u5': true, 'u6': true});
      remote.view = const TeamScopesView.empty();
      await c.refresh();
      expect(memory.shown['u5'], isFalse);
      remote.readError = noSignal();
      await c.refresh();
      expect(memory.shown['u5'], isFalse, reason: 'no signal is not an answer');
      remote.readError = const ScopesUnavailable();
      memory.shown['u5'] = true;
      await c.refresh();
      expect(memory.shown['u5'], isFalse, reason: 'a server without 0126 answers "no row"');
      expect(memory.shown['u6'], isTrue);
    });
  });

  test('the prefs memory keeps a yes / no per worker', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final m = PrefsTeamScopesMemory(prefs);
    expect(m.rowShown('u5'), isNull);
    await m.remember('u5', rowShown: true);
    await m.remember('u6', rowShown: false);
    final again = PrefsTeamScopesMemory(await SharedPreferences.getInstance());
    expect(again.rowShown('u5'), isTrue);
    expect(again.rowShown('u6'), isFalse);
    expect(again.rowShown('u7'), isNull);
  });

  testWidgets('the sync badge: All sent, N not sent yet, or nothing at all', (tester) async {
    await tester.pumpWidget(still(SyncBadge(summary: syncSummary([0, 0, 0, 0]))));
    expect(find.text('All sent'), findsOneWidget);
    await tester.pumpWidget(still(SyncBadge(summary: syncSummary([1, 0, 0, 0]))));
    await tester.pumpAndSettle();
    expect(find.text('1 not sent yet'), findsOneWidget);
    await tester.pumpWidget(still(SyncBadge(summary: syncSummary([0, null, 0, 0]))));
    expect(find.text('All sent'), findsNothing);
    expect(find.textContaining('not sent yet'), findsNothing);
  });

  testWidgets('the waiting dot blinks when animations are allowed', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: SyncBadge(summary: syncSummary([2, 0, 0, 0]))))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    final fade = tester.widget<FadeTransition>(
        find.descendant(of: find.byKey(const Key('sync-not-sent')), matching: find.byType(FadeTransition)));
    expect(fade.opacity.value, lessThan(1));
  });
}
