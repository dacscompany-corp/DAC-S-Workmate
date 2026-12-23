import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/domain/remote_request.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_models.dart';
import 'package:workmate/requests/domain/request_op.dart';
import 'package:workmate/requests/domain/request_status.dart';
import 'package:workmate/requests/easy/easy_status.dart';
import 'package:workmate/scopes/domain/line_scope.dart';

import '../request_fakes.dart' show pipe, site;

// Manila 15 Dec 2026, 9:00.
final now = DateTime.utc(2026, 12, 15, 1);

Portion portion({bool arranged = false, double pending = 0, String delivery = '2026-12-16', double stock = 0}) => Portion(
      quantity: 10,
      pendingReduction: pending,
      arranged: arranged,
      cutoffAt: DateTime.utc(2026, 12, 12),
      purchaseOn: '2026-12-14',
      deliveryOn: delivery,
      fromStock: stock,
    );

RemoteLine line(
  String id, {
  bool arranged = false,
  bool partly = false,
  bool cancelled = false,
  bool conflict = false,
  bool urgent = false,
  double stock = 0,
  double pending = 0,
  String delivery = '2026-12-16',
}) =>
    RemoteLine(
      id: id,
      position: 0,
      kind: ItemKind.material,
      description: 'Cement $id',
      unit: 'bag',
      version: 1,
      needed: 10,
      urgent: urgent,
      cancelled: cancelled,
      hasConflict: conflict,
      fromStock: stock,
      portions: [
        portion(arranged: arranged || partly, delivery: delivery, pending: pending),
        if (partly) portion(delivery: '2026-12-20'),
      ],
    );

RemoteRequest remote(List<RemoteLine> lines, {bool cancelled = false, bool mine = true, String id = 'r1', DateTime? at}) =>
    RemoteRequest(
      id: id,
      receivedAt: at ?? DateTime.utc(2026, 12, 14, 2, 5),
      mine: mine,
      requesterName: 'Juan',
      projectId: 'p',
      projectName: 'Santos Townhouse',
      workId: 'w',
      workName: 'Main Contract',
      cancelled: cancelled,
      lines: lines,
    );

RequestOp op(OpKind kind, {String? error, String? lineId, String? requestId, double? quantity}) => RequestOp(
      opId: 'o-${kind.name}',
      workerId: 'u1',
      kind: kind,
      createdAt: DateTime.utc(2026, 12, 14),
      requestId: requestId,
      lineId: lineId,
      lastError: error,
      body: {'quantity': ?quantity},
      failedPermanently: error != null,
    );

RequestEntry received(List<RemoteLine> lines, {SyncState state = SyncState.received, List<RequestOp> failed = const [], List<RequestOp> pending = const [], bool cancelled = false}) =>
    RequestEntry(state: state, remote: remote(lines, cancelled: cancelled), failedOps: failed, pendingOps: pending);

RequestDraft draftOf(String id, DateTime at) => RequestDraft(id: id, createdAt: at, lines: [DraftLine.fromCatalog('$id-1', pipe)]);

RequestEntry draftEntry(String id, DateTime at, {SyncState state = SyncState.draft, List<RequestOp> failed = const []}) =>
    RequestEntry(state: state, draft: draftOf(id, at), failedOps: failed);

LineScope held(String scope) => LineScope(state: 'hold', why: 'not_started', scopeName: scope);

void main() {
  group('card', () {
    final refusedSubmit = RequestEntry(
      state: SyncState.failed,
      draft: draftOf('d1', DateTime.utc(2026, 12, 14)),
      failedOps: [op(OpKind.submit, error: 'destinationClosed')],
    );
    final rows = <String, (RequestEntry, String, EasyTone, int, EasyTone, String, String?)>{
      'refused request': (refusedSubmit, 'Problem', EasyTone.red, 0, EasyTone.grey, 'The office could not take it. Tap to fix.', null),
      'refused change': (
        received([line('a')], state: SyncState.failed, failed: [op(OpKind.quantity, error: 'lineClosed', requestId: 'r1', lineId: 'a')]),
        'Not saved',
        EasyTone.red,
        2,
        EasyTone.green,
        'A change was not saved. Tap to see why.',
        'Expected delivery Wed 16 Dec'
      ),
      'line conflict': (
        received([line('a', conflict: true)], state: SyncState.needsResolution),
        'Office checking',
        EasyTone.red,
        2,
        EasyTone.green,
        'The office is sorting it out',
        null
      ),
      'draft': (draftEntry('d2', DateTime.utc(2026, 12, 14)), 'Draft', EasyTone.grey, 0, EasyTone.grey, 'Not sent yet · tap to finish', null),
      'pending': (
        draftEntry('d3', DateTime.utc(2026, 12, 14), state: SyncState.pending),
        'Waiting',
        EasyTone.brown,
        1,
        EasyTone.brown,
        'Waiting for signal. It sends by itself.',
        null
      ),
      'cancelled': (
        received([line('a')], state: SyncState.cancelled, cancelled: true),
        'Cancelled',
        EasyTone.grey,
        0,
        EasyTone.grey,
        'This request was cancelled.',
        null
      ),
      'received, nothing arranged': (received([line('a'), line('b')]), 'Received', EasyTone.green, 2, EasyTone.green, 'The office got it', 'Expected delivery Wed 16 Dec'),
      'received, not in the list yet': (
        RequestEntry(state: SyncState.received, draft: draftOf('d9', DateTime.utc(2026, 12, 14))),
        'Received',
        EasyTone.green,
        2,
        EasyTone.green,
        'The office got it',
        null
      ),
      'received with a change queued': (
        received([line('a', arranged: true), line('b')], state: SyncState.pending, pending: [op(OpKind.quantity, requestId: 'r1', lineId: 'b', quantity: 2)]),
        'Arranging',
        EasyTone.green,
        3,
        EasyTone.green,
        '1 of 2 items arranged',
        'Expected delivery Wed 16 Dec'
      ),
      'received, some arranged': (
        received([line('a', arranged: true), line('b'), line('c', cancelled: true)]),
        'Arranging',
        EasyTone.green,
        3,
        EasyTone.green,
        '1 of 2 items arranged',
        'Expected delivery Wed 16 Dec'
      ),
      'received, all arranged': (
        received([line('a', arranged: true), line('b', arranged: true)]),
        'Arranged',
        EasyTone.green,
        4,
        EasyTone.green,
        'All items arranged',
        'Expected delivery Wed 16 Dec'
      ),
    };
    for (final row in rows.entries) {
      test('every row of the §6.1 table: ${row.key}', () {
        final (e, pill, tone, parts, barTone, text, chip) = row.value;
        final look = easyCardLook(e, const {}, now);
        expect(look.pill, pill);
        expect(look.tone, tone);
        expect(look.barParts, parts);
        expect(look.barTone, barTone);
        expect(look.line, text);
        expect(look.chip?.text, chip);
        expect(look.chip?.held, chip == null ? isNull : isFalse);
      });
    }

    test('a partly arranged line counts as some arranged, not as arranged', () {
      final look = easyCardLook(received([line('a', partly: true)]), const {}, now);
      expect(look.pill, 'Arranging');
      expect(look.line, '0 of 1 items arranged');
    });

    test('a refused change keeps the received bar and chip and reads Not saved', () {
      final e = received(
        [line('a', arranged: true), line('b')],
        state: SyncState.failed,
        failed: [op(OpKind.cancelLine, error: 'lineClosed', requestId: 'r1', lineId: 'a')],
      );
      final look = easyCardLook(e, const {}, now);
      expect(look.pill, 'Not saved');
      expect(look.barParts, 3);
      expect(look.chip?.text, 'Expected delivery Wed 16 Dec');
      expect(refusedChange(e), isTrue);
      expect(refusedRequest(e), isFalse);
    });

    test('a refused change with no remote yet has no bar and no chip', () {
      final e = RequestEntry(state: SyncState.failed, draft: draftOf('d', DateTime.utc(2026, 12, 14)), failedOps: [op(OpKind.photo, error: 'unexpected')]);
      final look = easyCardLook(e, const {}, now);
      expect(look.pill, 'Not saved');
      expect(look.barParts, 0);
      expect(look.chip, isNull);
    });

    test('a line conflict has no chip', () {
      final look = easyCardLook(received([line('a', conflict: true)], state: SyncState.needsResolution), const {}, now);
      expect(look.chip, isNull);
    });

    test('chip: held outranks expected delivery; differing scopes read "their part of the work"', () {
      final e = received([line('a'), line('b'), line('c')]);
      var chip = easyCardLook(e, {'a': held('Roofing')}, now).chip!;
      expect(chip.text, '1 item waits for Roofing to start');
      expect(chip.held, isTrue);
      chip = easyCardLook(e, {'a': held('Roofing'), 'b': held('Roofing')}, now).chip!;
      expect(chip.text, '2 items wait for Roofing to start');
      chip = easyCardLook(e, {'a': held('Roofing'), 'b': held('Tiling')}, now).chip!;
      expect(chip.text, '2 items wait for their part of the work to start');
    });

    test('chip: expected delivery is the earliest open portion from today on', () {
      final e = received([
        line('a', delivery: '2026-12-10'), // past
        line('b', delivery: '2026-12-22'),
        line('c', delivery: '2026-12-18'),
        line('d', delivery: '2026-12-15', cancelled: true), // cancelled
      ]);
      final chip = easyCardLook(e, const {}, now).chip!;
      expect(chip.text, 'Expected delivery Fri 18 Dec');
      expect(chip.held, isFalse);
    });

    test('a request with every line cancelled reads as cancelled', () {
      final look = easyCardLook(received([line('a', cancelled: true), line('b', cancelled: true)]), const {}, now);
      expect(look.pill, 'Cancelled');
      expect(look.barParts, 0);
      expect(look.chip, isNull);
    });
  });

  test('order: refused, drafts, waiting, the rest; newest first in each; the basket left out', () {
    RequestEntry rec(String id, int day) => RequestEntry(
        state: SyncState.received, remote: remote([line('a')], id: id, at: DateTime.utc(2026, 12, day)));
    final failed = RequestEntry(
        state: SyncState.failed,
        draft: draftOf('f1', DateTime.utc(2026, 12, 2)),
        failedOps: [op(OpKind.submit, error: 'incomplete')]);
    final all = [
      rec('r-old', 3),
      draftEntry('basket', DateTime.utc(2026, 12, 14)),
      rec('r-new', 10),
      draftEntry('d-old', DateTime.utc(2026, 12, 4)),
      draftEntry('p-old', DateTime.utc(2026, 12, 5), state: SyncState.pending),
      failed,
      draftEntry('d-new', DateTime.utc(2026, 12, 9)),
      draftEntry('p-new', DateTime.utc(2026, 12, 11), state: SyncState.pending),
    ];
    expect([for (final e in easyOrder(all, basketId: 'basket')) e.key],
        ['f1', 'd-new', 'd-old', 'p-new', 'p-old', 'r-new', 'r-old']);
    expect(easyOrder(all).map((e) => e.key), contains('basket'));
  });

  test('My requests filter: every card is in one group, by what its pill says', () {
    final sub = op(OpKind.submit, error: 'incomplete');
    final change = op(OpKind.quantity, error: 'lineClosed');
    final d = draftOf('x', DateTime.utc(2026, 12, 2));
    for (final (what, e, group) in [
      ('a draft', RequestEntry(state: SyncState.draft, draft: d), EasyFilter.notSent),
      ('waiting for signal', RequestEntry(state: SyncState.pending, draft: d), EasyFilter.notSent),
      ('refused by the office', RequestEntry(state: SyncState.failed, draft: d, failedOps: [sub]), EasyFilter.notSent),
      ('sent, not yet in the list', RequestEntry(state: SyncState.received, draft: d), EasyFilter.sent),
      ('received', received([line('a')]), EasyFilter.sent),
      ('a change waiting for signal', received([line('a')], state: SyncState.pending), EasyFilter.sent),
      ('a refused change', received([line('a')], state: SyncState.failed, failed: [change]), EasyFilter.sent),
      ('office checking', received([line('a', conflict: true)], state: SyncState.needsResolution), EasyFilter.sent),
      ('cancelled', received([line('a')], state: SyncState.cancelled), EasyFilter.cancelled),
    ]) {
      expect(easyFilterOf(e), group, reason: what);
    }
  });

  test('a draft with nothing in it is left out; one with an item or a note stays', () {
    final empty = RequestDraft(id: 'empty', createdAt: DateTime.utc(2026, 12, 2), destination: site);
    final noted = RequestDraft(id: 'noted', createdAt: DateTime.utc(2026, 12, 3), note: 'Back gate');
    final filled = RequestDraft(id: 'filled', createdAt: DateTime.utc(2026, 12, 4), lines: [DraftLine.fromCatalog('l1', pipe)]);
    final order = easyOrder([for (final d in [empty, noted, filled]) RequestEntry(state: SyncState.draft, draft: d)]);
    expect([for (final e in order) e.key], ['filled', 'noted']);
  });

  test('attention count: own refused requests and refused changes; not conflicts', () {
    final own = RequestEntry(state: SyncState.failed, draft: draftOf('f', DateTime.utc(2026, 12, 2)), failedOps: [op(OpKind.submit, error: 'incomplete')]);
    final change = received([line('a')], state: SyncState.failed, failed: [op(OpKind.quantity, error: 'lineClosed')]);
    final conflict = received([line('a', conflict: true)], state: SyncState.needsResolution);
    final others = RequestEntry(state: SyncState.failed, remote: remote([line('a')], mine: false), failedOps: [op(OpKind.quantity, error: 'lineClosed')]);
    expect(easyAttentionCount([own, change, conflict, others, received([line('a')])]), 2);
    expect(easyAttentionCount(const []), 0);
  });

  group('status', () {
    test('refused request: Fix it with the English reason', () {
      final e = RequestEntry(
          state: SyncState.failed,
          draft: draftOf('f', DateTime.utc(2026, 12, 2)),
          failedOps: [op(OpKind.submit, error: 'destinationClosed')]);
      final s = easyStatus(e, const {}, now);
      expect(s.title, 'There is a problem');
      expect(s.body, 'That project or job no longer accepts requests. Choose another, then send again.');
      expect(s.action, EasyAction.fixIt);
      expect(s.tone, EasyTone.red);
      expect(s.icon, EasyStatusIcon.problem);
    });

    test('refused change: OK with the English reason', () {
      final e = received([line('a')],
          state: SyncState.failed, failed: [op(OpKind.cancelLine, error: 'lineClosed', requestId: 'r1', lineId: 'a')]);
      final s = easyStatus(e, const {}, now);
      expect(s.title, 'Something was not saved');
      expect(s.body, 'This item is already cancelled.');
      expect(s.action, EasyAction.ok);
    });

    test('refused change on a closed project reads the received-request words', () {
      final e = received([line('a')],
          state: SyncState.failed, failed: [op(OpKind.quantity, error: 'destinationClosed', requestId: 'r1', lineId: 'a')]);
      expect(easyStatus(e, const {}, now).body, contains('closed for requests'));
    });

    test('line conflict: no button', () {
      final s = easyStatus(received([line('a', conflict: true)], state: SyncState.needsResolution), const {}, now);
      expect(s.title, 'The office is sorting it out');
      expect(s.body, "You don't need to do anything.");
      expect(s.action, EasyAction.none);
      expect(s.tone, EasyTone.red);
    });

    test('first match wins: a refusal outranks a conflict, a conflict outranks hold', () {
      final both = received([line('a', conflict: true)],
          state: SyncState.failed, failed: [op(OpKind.quantity, error: 'lineClosed')]);
      expect(easyStatus(both, const {}, now).title, 'Something was not saved');
      final conflictHeld = received([line('a', conflict: true)], state: SyncState.needsResolution);
      expect(easyStatus(conflictHeld, {'a': held('Roofing')}, now).title, 'The office is sorting it out');
    });

    test('waiting for signal', () {
      final s = easyStatus(draftEntry('d', DateTime.utc(2026, 12, 14), state: SyncState.pending), const {}, now);
      expect(s.title, 'Waiting for signal');
      expect(s.body, "It sends by itself when there is signal. You don't need to do anything.");
      expect(s.tone, EasyTone.brown);
      expect(s.icon, EasyStatusIcon.clock);
    });

    test('cancelled, whole or by every line', () {
      for (final e in [
        received([line('a')], state: SyncState.cancelled, cancelled: true),
        received([line('a', cancelled: true)]),
      ]) {
        final s = easyStatus(e, const {}, now);
        expect(s.title, 'Cancelled');
        expect(s.body, 'This request was cancelled.');
        expect(s.tone, EasyTone.grey);
        expect(s.icon, EasyStatusIcon.block);
      }
    });

    test('on hold outranks the delivery date', () {
      final e = received([line('a'), line('b', arranged: true)]);
      var s = easyStatus(e, {'a': held('Roofing')}, now);
      expect(s.title, 'On hold');
      expect(s.body, "The office buys these when Roofing starts. You don't need to send it again.");
      expect(s.icon, EasyStatusIcon.hold);
      s = easyStatus(e, {'a': held('Roofing'), 'b': held('Tiling')}, now);
      expect(s.body, contains('when their part of the work starts'));
    });

    test('a received entry not in the list yet reads as received, nothing arranged', () {
      final e = RequestEntry(state: SyncState.received, draft: draftOf('d9', DateTime.utc(2026, 12, 14)));
      final s = easyStatus(e, const {}, now);
      expect((s.title, s.body, s.tone), ('The office got it', 'They will arrange your items.', EasyTone.green));
    });

    test('a received request with a change queued still says Waiting for signal', () {
      final e = received([line('a', arranged: true), line('b')],
          state: SyncState.pending, pending: [op(OpKind.quantity, requestId: 'r1', lineId: 'b', quantity: 2)]);
      expect(easyStatus(e, const {}, now).title, 'Waiting for signal');
    });

    test('all arranged with no upcoming date', () {
      final s = easyStatus(received([line('a', arranged: true, delivery: '2026-12-01')]), const {}, now);
      expect((s.title, s.body), ('All arranged', 'Your items are arranged.'));
    });

    test('progress: none, some and all arranged, with and without a date', () {
      var s = easyStatus(received([line('a'), line('b')]), const {}, now);
      expect((s.title, s.body, s.tone), ('The office got it', 'Expected delivery: Wed 16 Dec', EasyTone.green));
      s = easyStatus(received([line('a', arranged: true), line('b')]), const {}, now);
      expect(s.title, 'Being arranged');
      s = easyStatus(received([line('a', arranged: true)]), const {}, now);
      expect(s.title, 'All arranged');
      s = easyStatus(received([line('a', delivery: '2026-12-01')]), const {}, now);
      expect(s.body, 'They will arrange your items.');
    });
  });

  group('tracker', () {
    List<(String, String, StepState)> steps(RequestEntry e) => [for (final s in trackerSteps(e, now)) (s.title, s.sub, s.state)];

    test('none arranged', () {
      expect(steps(received([line('a'), line('b')])), [
        ('Sent', '14 Dec, 10:05 AM', StepState.done),
        ('The office got it', '', StepState.now),
        ('Being arranged', '0 of 2 items arranged', StepState.todo),
        ('Delivery', 'Expected Wed 16 Dec', StepState.todo),
      ]);
    });

    test('some arranged', () {
      expect(steps(received([line('a', arranged: true), line('b')])), [
        ('Sent', '14 Dec, 10:05 AM', StepState.done),
        ('The office got it', '', StepState.done),
        ('Being arranged', '1 of 2 items arranged', StepState.now),
        ('Delivery', 'Expected Wed 16 Dec', StepState.todo),
      ]);
    });

    test('all arranged, cancelled lines not counted, no date', () {
      expect(steps(received([line('a', arranged: true, delivery: '2026-12-01'), line('b', cancelled: true)])), [
        ('Sent', '14 Dec, 10:05 AM', StepState.done),
        ('The office got it', '', StepState.done),
        ('Being arranged', '1 of 1 items arranged', StepState.done),
        ('Delivery', '', StepState.done),
      ]);
    });

    test('received but not in the list yet: the received tracker, nothing arranged', () {
      expect(steps(RequestEntry(state: SyncState.received, draft: draftOf('d9', DateTime.utc(2026, 12, 14)))), [
        ('Sent', '', StepState.done),
        ('The office got it', '', StepState.now),
        ('Being arranged', '', StepState.todo),
        ('Delivery', '', StepState.todo),
      ]);
    });

    test('a received request with a change queued shows its real progress', () {
      final e = received([line('a', arranged: true), line('b')],
          state: SyncState.pending, pending: [op(OpKind.quantity, requestId: 'r1', lineId: 'b', quantity: 2)]);
      expect(steps(e), [
        ('Sent', '14 Dec, 10:05 AM', StepState.done),
        ('The office got it', '', StepState.done),
        ('Being arranged', '1 of 2 items arranged', StepState.now),
        ('Delivery', 'Expected Wed 16 Dec', StepState.todo),
      ]);
    });

    test('waiting for signal', () {
      expect(steps(draftEntry('d', DateTime.utc(2026, 12, 14), state: SyncState.pending)), [
        ('Saved on this phone', '', StepState.done),
        ('Sent', 'When there is signal', StepState.now),
        ('The office got it', '', StepState.todo),
      ]);
    });
  });

  group('item pills', () {
    String text(RequestEntry e, RemoteLine l, [Map<String, LineScope> scopes = const {}]) => itemPill(e, l, scopes).text;
    EasyTone tone(RequestEntry e, RemoteLine l, [Map<String, LineScope> scopes = const {}]) => itemPill(e, l, scopes).tone;

    test('one test per row of the table', () {
      final conflict = line('a', conflict: true);
      expect(text(received([conflict]), conflict), 'The office is sorting it out');
      expect(tone(received([conflict]), conflict), EasyTone.red);

      final inCancelled = line('a');
      final closed = received([inCancelled], cancelled: true);
      expect(text(closed, inCancelled), 'Cancelled');
      expect(tone(closed, inCancelled), EasyTone.grey);

      final gone = line('a', cancelled: true);
      final open = line('b');
      expect(text(received([gone, open]), gone), 'Removed');
      expect(tone(received([gone, open]), gone), EasyTone.grey);

      final cancelPending = RequestEntry(
          state: SyncState.pending, remote: remote([open, gone]), pendingOps: [op(OpKind.cancelLine, requestId: 'r1', lineId: 'b')]);
      expect(text(cancelPending, open), 'Removed');

      final changing = RequestEntry(
          state: SyncState.pending, remote: remote([open]), pendingOps: [op(OpKind.quantity, requestId: 'r1', lineId: 'b', quantity: 2.5)]);
      expect(text(changing, open), 'Changing to 2.5 · waiting for signal');
      expect(tone(changing, open), EasyTone.brown);

      final checking = line('c', arranged: true, pending: 3);
      expect(text(received([checking]), checking), 'The office is checking your change');
      expect(tone(received([checking]), checking), EasyTone.brown);

      final h = held('Roofing');
      expect(text(received([open]), open, {'b': h}), 'On hold until Roofing starts');
      expect(tone(received([open]), open, {'b': h}), EasyTone.brown);

      final arranged = line('d', arranged: true, delivery: '2026-12-18');
      expect(text(received([arranged]), arranged), 'Arranged · expected Fri 18 Dec');
      expect(tone(received([arranged]), arranged), EasyTone.green);

      final partly = line('e', partly: true);
      expect(text(received([partly]), partly), 'Partly arranged');
      expect(tone(received([partly]), partly), EasyTone.green);

      final stock = line('f', stock: 4);
      expect(text(received([stock]), stock), 'From stock');
      expect(tone(received([stock]), stock), EasyTone.green);

      expect(text(received([open]), open), 'Waiting for the office');
      expect(tone(received([open]), open), EasyTone.grey);
    });

    test('on hold with no scope name falls back to their part of the work', () {
      final l = line('a');
      const noName = LineScope(state: 'hold', why: 'not_started');
      expect(text(received([l]), l, {'a': noName}), 'On hold until their part of the work starts');
    });

    test('arranged shows that line\'s own earliest portion', () {
      final l = RemoteLine(
        id: 'a', position: 0, kind: ItemKind.material, description: 'x', unit: 'bag', version: 1, needed: 10,
        portions: [portion(arranged: true, delivery: '2026-12-22'), portion(arranged: true, delivery: '2026-12-17')],
      );
      expect(text(received([l]), l), 'Arranged · expected Thu 17 Dec');
    });

    test('Urgent suffix, except on Removed and Cancelled', () {
      final urgent = line('a', urgent: true);
      expect(text(received([urgent]), urgent), 'Waiting for the office · Urgent');
      final arranged = line('b', arranged: true, urgent: true, delivery: '2026-12-18');
      expect(text(received([arranged]), arranged), 'Arranged · expected Fri 18 Dec · Urgent');
      final removed = line('c', cancelled: true, urgent: true);
      expect(text(received([removed, urgent]), removed), 'Removed');
      expect(text(received([urgent], cancelled: true), urgent), 'Cancelled');
    });
  });
}
