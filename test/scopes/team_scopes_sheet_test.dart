import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/scopes/data/scopes_remote.dart';
import 'package:workmate/scopes/domain/team_scope.dart';
import 'package:workmate/scopes/ui/scopes_copy.dart' show ScopesFailure;
import 'package:workmate/scopes/ui/team_scopes_sheet.dart';
import 'package:workmate/ui/theme.dart';

import '../attendance/fakes.dart' show useTallPhone;
import 'scopes_fakes.dart';

Future<void> open(WidgetTester tester, FakeScopesRemote remote) async {
  useTallPhone(tester);
  await tester.pumpWidget(MaterialApp(
    theme: workMateTheme(),
    home: Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () => showTeamScopesSheet(context, remote), child: const Text('open')))),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

FakeScopesRemote twoScopes() => FakeScopesRemote(oneFolder([
      card('s-wall', 'Wall plastering', hold: 3, pct: 40),
      card('s-slab', 'Slab', started: true, now: 2, pct: 90.1, by: 'Ana'),
    ]));

void main() {
  testWidgets('the sheet shows the design: subtitle, intro, tiles, cards, info line', (tester) async {
    await open(tester, twoScopes());
    expect(find.text('Team scopes'), findsOneWidget);
    expect(find.text('Team Ana · Sample Residence'), findsOneWidget);
    expect(find.text('Start a scope when its work can begin on site. Its requested items can then be bought.'), findsOneWidget);
    expect(find.text('items can be bought now'), findsOneWidget);
    expect(find.text('items on hold'), findsOneWidget);
    expect(find.text('03-CONCRETE'), findsOneWidget);
    expect(find.text('3 items on hold'), findsOneWidget);
    expect(find.text('2 items can be bought now'), findsOneWidget);
    expect(find.text('Not started'), findsOneWidget, reason: 'the pill (the outline button reads Not started yet)');
    expect(find.text('Started'), findsOneWidget);
    expect(find.text('BOQ 40% done'), findsOneWidget);
    expect(find.text('BOQ 90% done · started 3 Nov by Ana'), findsOneWidget, reason: 'whole-number BOQ');
    expect(find.text('Start this scope'), findsOneWidget);
    expect(find.text('Not started yet'), findsOneWidget);
    expect(find.text('Only the scopes of the team you lead show here. Starting one needs signal. The office is told at once and can switch it back.'),
        findsOneWidget);
  });

  testWidgets('Start: the dialog copy is exact, Start confirms, a toast follows and the card turns Started', (tester) async {
    final remote = twoScopes();
    await open(tester, remote);
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Start Wall plastering?'), findsOneWidget);
    expect(find.text('Its 3 items can be bought now. The office is told at once and can switch it back.'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(remote.opIds, hasLength(1));
    expect(find.text('Wall plastering started. The office was told.').hitTestable(), findsOneWidget, reason: 'the toast is on the sheet, not under it');
    expect(find.byKey(const Key('scope-start-s-wall')), findsNothing);
    expect(find.byKey(const Key('scope-back-s-wall')), findsOneWidget);
  });

  testWidgets('a scope with no items has its own Start copy', (tester) async {
    await open(tester, FakeScopesRemote(oneFolder([card('s1', 'Painting')])));
    expect(find.text('No items requested yet'), findsOneWidget);
    await tester.tap(find.byKey(const Key('scope-start-s1')));
    await tester.pumpAndSettle();
    expect(find.text('It has no items yet. The office is told at once and can switch it back.'), findsOneWidget);
  });

  testWidgets('Nothing left to buy when started with no items', (tester) async {
    await open(tester, FakeScopesRemote(oneFolder([card('s1', 'Painting', started: true)])));
    expect(find.text('Nothing left to buy'), findsOneWidget);
  });

  testWidgets('no signal: bilingual message, card unchanged, and the retry reuses the op id', (tester) async {
    final remote = twoScopes()..setError = noSignal();
    await open(tester, remote);
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('No signal. Wall plastering was not started. Try again when you have signal.'), findsOneWidget);
    expect(find.text('Walang signal. Hindi nasimulan ang Wall plastering. Subukan ulit kapag may signal.'), findsOneWidget);
    remote.setError = null;
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(remote.opIds, hasLength(2));
    expect(remote.opIds[0], remote.opIds[1], reason: 'one op id per dialog, reused on retry');
    expect(find.byKey(const Key('scope-back-s-wall')), findsOneWidget);
  });

  testWidgets('no signal then Cancel then a fresh dialog mints a new op id; the card stayed Not started', (tester) async {
    final remote = twoScopes()..setError = noSignal();
    await open(tester, remote);
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scope-start-s-wall')), findsOneWidget);
    remote.setError = null;
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(remote.opIds[0], isNot(remote.opIds[1]));
  });

  testWidgets('switching back: dialog copy, optional note, no-signal copy', (tester) async {
    final remote = twoScopes();
    await open(tester, remote);
    await tester.tap(find.byKey(const Key('scope-back-s-slab')));
    await tester.pumpAndSettle();
    expect(find.text('Switch Slab back to Not started?'), findsOneWidget);
    expect(find.text('Its 2 items not bought yet go on hold again. Items already bought stay bought. The office is told at once.'), findsOneWidget);
    expect(find.text('Note for the office (optional)'), findsOneWidget);
    remote.setError = noSignal();
    await tester.enterText(find.byType(TextField), 'wrong scope');
    await tester.tap(find.text('Switch back'));
    await tester.pumpAndSettle();
    expect(find.text('No signal. Slab was not switched back. Try again when you have signal.'), findsOneWidget);
    expect(find.text('Walang signal. Hindi naibalik ang Slab. Subukan ulit kapag may signal.'), findsOneWidget);
    remote.setError = null;
    await tester.tap(find.text('Switch back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(remote.notes, ['wrong scope', 'wrong scope']);
    expect(find.text('Slab is Not started again. The office was told.').hitTestable(), findsOneWidget);
  });

  testWidgets('NOT_TEAM_SCOPE: bilingual message, no change, and the sheet reloads', (tester) async {
    final remote = twoScopes()..setError = refusal('NOT_TEAM_SCOPE');
    await open(tester, remote);
    final before = remote.reads;
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('You no longer lead the team for this scope. Ask the office.'), findsOneWidget);
    expect(find.text('Hindi ka na ang lider ng team para sa scope na ito. Magtanong sa opisina.'), findsOneWidget);
    expect(remote.reads, before + 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  // A press whose answer was lost (a timeout after the server committed) must
  // not leave a stale card behind: any failure, then any close, reads again.
  testWidgets('a lost answer then Cancel: the sheet reads again and shows what the server has', (tester) async {
    final remote = _LostAnswerRemote(twoScopes().view);
    await open(tester, remote);
    final before = remote.reads;
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('No signal. Wall plastering was not started. Try again when you have signal.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(remote.reads, before + 1, reason: 'Cancel after a failure reloads');
    expect(find.byKey(const Key('scope-back-s-wall')), findsOneWidget, reason: 'the server had started it');
    expect(find.byKey(const Key('scopes-notice')), findsNothing, reason: 'no stale "was not started" on the sheet');
  });

  testWidgets('a failure then Back closes the dialog and reads again too', (tester) async {
    final remote = twoScopes()..setError = noSignal();
    await open(tester, remote);
    final before = remote.reads;
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(remote.reads, before + 1);
  });

  testWidgets('Cancel with no failure reads nothing again', (tester) async {
    final remote = twoScopes();
    await open(tester, remote);
    final before = remote.reads;
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(remote.reads, before);
  });

  testWidgets('BAD_SCOPE (the scope left the BOQ): the copy table\'s message, the dialog closes and the sheet reloads', (tester) async {
    final remote = twoScopes()..setError = refusal('BAD_SCOPE');
    await open(tester, remote);
    final before = remote.reads;
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    remote.view = oneFolder([card('s-slab', 'Slab', started: true, now: 2, pct: 90.1, by: 'Ana')]);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing, reason: 'no retry loop on a scope that is gone');
    expect(remote.reads, before + 1);
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    expect(find.text('May nasira. Subukan ulit.'), findsOneWidget);
    expect(find.text('Wall plastering'), findsNothing, reason: 'the reloaded sheet no longer lists it');
  });

  test('the failures that reload the sheet', () {
    expect(ScopesFailure.of(refusal('BAD_SCOPE')).reloads, isTrue);
    expect(ScopesFailure.of(refusal('WR_OFF')).reloads, isTrue);
    expect(ScopesFailure.of(refusal('NOT_TEAM_SCOPE')).reloads, isTrue);
    expect(ScopesFailure.of(noSignal()).reloads, isFalse, reason: 'the dialog keeps its op id for a retry');
    expect(ScopesFailure.of(refusal('BAD_NOTE')).reloads, isFalse);
  });

  testWidgets('WR_OFF has its own bilingual message', (tester) async {
    final remote = twoScopes()..setError = refusal('WR_OFF');
    await open(tester, remote);
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Work readiness is off for this project. Ask the office.'), findsOneWidget);
    expect(find.text('Naka-off ang Work readiness sa proyektong ito. Magtanong sa opisina.'), findsOneWidget);
  });

  testWidgets('a sheet that cannot read shows needs-signal, with Try again', (tester) async {
    final remote = twoScopes()..readError = noSignal();
    await open(tester, remote);
    expect(find.text('Needs signal'), findsOneWidget);
    remote.readError = null;
    await tester.tap(find.text('Try again · Subukan ulit'));
    await tester.pumpAndSettle();
    expect(find.text('Wall plastering'), findsOneWidget);
  });

  testWidgets('while sending, the dialog cannot be dismissed (Back)', (tester) async {
    final gate = Completer<void>();
    final remote = _SlowRemote(twoScopes().view, gate);
    await open(tester, remote);
    await tester.tap(find.byKey(const Key('scope-start-s-wall')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('switching back with nothing left unbought, and a scope without a BOQ figure', (tester) async {
    await open(tester, FakeScopesRemote(oneFolder([TeamScopeCard(subItemId: 's1', label: 'Paint', started: true)])));
    expect(find.textContaining('BOQ'), findsNothing);
    await tester.tap(find.byKey(const Key('scope-back-s1')));
    await tester.pumpAndSettle();
    expect(find.text('Items already bought stay bought. The office is told at once.'), findsOneWidget);
  });

  testWidgets('an Additional Works folder names its work; no scopes left shows one line', (tester) async {
    final aw = TeamScopesView([
      TeamFolder(
        workFolderId: 'f2',
        projectName: 'Sample Residence',
        workName: 'Gate',
        teamNames: const ['Team Ana'],
        groups: [TeamScopeGroup(costLabel: '05', scopes: [card('s1', 'Posts')])],
      ),
    ]);
    final remote = FakeScopesRemote(aw);
    await open(tester, remote);
    expect(find.text('Team Ana · Sample Residence · Gate'), findsOneWidget);
    await tester.tap(find.byKey(const Key('wm-sheet-close')));
    await tester.pumpAndSettle();
    remote.view = const TeamScopesView.empty();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('No scopes for your team right now.'), findsOneWidget);
  });

  test('ScopesUnavailable is a plain exception', () {
    expect(const ScopesUnavailable().toString(), 'ScopesUnavailable');
  });
}

/// A remote whose setScope commits on the server and then loses the answer.
class _LostAnswerRemote extends FakeScopesRemote {
  _LostAnswerRemote(super.view);

  @override
  Future<TeamScopeCard> setScope(String opId, String folderId, String subItemId, bool started, String note) async {
    final card = await super.setScope(opId, folderId, subItemId, started, note);
    view = TeamScopesView([for (final f in view.folders) f.withCard(card)]);
    throw noSignal();
  }
}

/// A remote whose setScope waits for the test.
class _SlowRemote extends FakeScopesRemote {
  _SlowRemote(super.view, this.gate);
  final Completer<void> gate;

  @override
  Future<TeamScopeCard> setScope(String opId, String folderId, String subItemId, bool started, String note) async {
    await gate.future;
    return super.setScope(opId, folderId, subItemId, started, note);
  }
}
