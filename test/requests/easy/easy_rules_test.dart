import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/domain/remote_request.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_failure.dart';
import 'package:workmate/requests/domain/request_models.dart';
import 'package:workmate/requests/domain/request_status.dart';
import 'package:workmate/requests/easy/easy_rules.dart';

import '../request_fakes.dart';

Destination dest(String project, {bool main = true, String? work}) => Destination(
      projectId: project,
      projectName: 'P $project',
      workId: work ?? '$project-w',
      workName: main ? 'Main Contract' : 'Extra',
      isMain: main,
    );

const cement = CatalogItem(id: 'c1', kind: ItemKind.material, name: 'Cement', spec: '40 kg', unit: 'bag', category: 'Masonry');
const sand = CatalogItem(id: 'c2', kind: ItemKind.material, name: 'Sand', spec: '', unit: 'm3', category: 'Masonry');

RemoteLine rline(String id, int position, String? item, {double needed = 5, bool cancelled = false}) => RemoteLine(
      id: id,
      position: position,
      kind: ItemKind.material,
      catalogItemId: item,
      description: 'Item $id',
      unit: 'bag',
      version: 1,
      needed: needed,
      cancelled: cancelled,
    );

RequestEntry entry(String id, DateTime at, List<RemoteLine> lines, {bool mine = true, DateTime? drafted}) => RequestEntry(
      state: SyncState.received,
      remote: RemoteRequest(
        id: id,
        receivedAt: at,
        draftedAt: drafted,
        mine: mine,
        requesterName: 'Juan',
        projectId: 'p',
        projectName: 'P',
        workId: 'w',
        workName: 'Main Contract',
        lines: lines,
      ),
    );

DraftLine dl(String id, {String desc = 'Cement', String qty = '2', bool urgent = false, String reason = '', String? item, String? pick, String? member}) =>
    DraftLine(
      id: id,
      description: desc,
      unit: 'bag',
      quantity: qty,
      urgent: urgent,
      urgentReason: reason,
      neededBy: urgent ? '2026-12-16' : null,
      catalogItemId: item,
      scopePick: pick,
      memberId: member,
    );

RequestDraft draftOf(List<DraftLine> lines, {Destination? to}) =>
    RequestDraft(id: 'd1', createdAt: DateTime.utc(2026, 12, 15, 1), destination: to ?? dest('f1', work: 'f1'), lines: lines);

void main() {
  test('Deliver to: the time-in folder, Main Contract preferred', () {
    final extra = dest('p1', main: false, work: 'p1-x');
    final main = dest('p1');
    final other = dest('p2');
    expect(defaultDeliverTo(open: [other, extra, main], timeInFolderId: 'p1'), main);
    expect(defaultDeliverTo(open: [other, extra], timeInFolderId: 'p1'), extra);
    // A time-in folder wins over the last one.
    expect(defaultDeliverTo(open: [other, main], timeInFolderId: 'p1', last: other), main);
  });

  test('Deliver to: no time-in match (PM or Office) → the last one if still open → none', () {
    final a = dest('p1');
    final b = dest('p2');
    expect(defaultDeliverTo(open: [a, b], last: b), b);
    expect(defaultDeliverTo(open: [a], timeInFolderId: 'zzz', last: b), isNull);
    expect(defaultDeliverTo(open: [a, b]), isNull);
    expect(defaultDeliverTo(open: const []), isNull);
  });

  test("Ask again: newest first, one per item, own only, cancelled, typed-in and gone items skipped, max 6", () {
    final entries = [
      entry('old', DateTime.utc(2026, 12, 1), [rline('l-old', 0, 'c1', needed: 1), rline('l-sand', 1, 'c2', needed: 3)]),
      entry('new', DateTime.utc(2026, 12, 10), [
        rline('l-new', 0, 'c1', needed: 8),
        rline('l-cancel', 1, 'c2', cancelled: true),
        rline('l-typed', 2, null),
        rline('l-gone', 3, 'c9'),
      ]),
      entry('theirs', DateTime.utc(2026, 12, 12), [rline('l-their', 0, 'c2', needed: 99)], mine: false),
      const RequestEntry(state: SyncState.draft),
    ];
    final got = askAgainItems(entries, const [cement, sand]);
    expect([for (final a in got) a.item.id], ['c1', 'c2']);
    expect(got[0].lineId, 'l-new');
    expect(got[0].lastQuantity, 8);
    expect(got[1].lineId, 'l-sand');
    expect(got[1].lastQuantity, 3);

    final many = [
      for (var i = 0; i < 8; i++) CatalogItem(id: 'i$i', kind: ItemKind.material, name: 'N$i', spec: '', unit: 'pc', category: ''),
    ];
    final big = [entry('r', DateTime.utc(2026, 12, 5), [for (var i = 0; i < 8; i++) rline('l$i', i, 'i$i')])];
    expect(askAgainItems(big, many), hasLength(6));
    expect(askAgainItems(big, many, max: 2), hasLength(2));
  });

  test("Ask again line: the catalogue item's fields with ref ('request_line', line id)", () {
    final line = askAgainLine('n1', const AskAgainItem(item: cement, lineId: 'l9', lastQuantity: 4));
    expect(line.id, 'n1');
    expect(line.catalogItemId, 'c1');
    expect(line.description, 'Cement');
    expect(line.spec, '40 kg');
    expect(line.unit, 'bag');
    expect(line.refKind, 'request_line');
    expect(line.refId, 'l9');
    expect(line.quantity, '');
  });

  test("landed request: matched by drafted_at to the draft's createdAt, mine only", () {
    final sent = draftOf([dl('a')]);
    final other = entry('x', DateTime.utc(2026, 12, 15, 2), [], drafted: DateTime.utc(2026, 12, 14));
    final theirs = entry('t', DateTime.utc(2026, 12, 15, 2), [], mine: false, drafted: sent.createdAt);
    final mine = entry('m', DateTime.utc(2026, 12, 15, 2), [], drafted: sent.createdAt.add(const Duration(hours: 8)).subtract(const Duration(hours: 8)));
    expect(landedRequestFor(sent, [other, theirs]), isNull);
    expect(landedRequestFor(sent, [other, theirs, mine])?.id, 'm');
    expect(landedRequestFor(sent, const [RequestEntry(state: SyncState.draft)]), isNull);
  });

  test('urgent days: a Tuesday 23:30 Manila → Today, Tomorrow, Thu, Fri', () {
    // 23:30 Manila on Tue 15 Dec 2026 is 15:30 UTC.
    final days = urgentDays(DateTime.utc(2026, 12, 15, 15, 30));
    expect([for (final d in days) d.iso], ['2026-12-15', '2026-12-16', '2026-12-17', '2026-12-18']);
    expect([for (final d in days) d.label], ['Today', 'Tomorrow', 'Thu', 'Fri']);
    // 17:00 UTC is already Wednesday in Manila.
    expect(urgentDays(DateTime.utc(2026, 12, 15, 17)).first.iso, '2026-12-16');
  });

  test('fix plan: every reason row', () {
    final draft = draftOf([
      dl('a', item: 'c1'),
      dl('b', item: 'gone', qty: 'abc'),
      dl('c', desc: '', item: 'c1', urgent: true),
    ]);
    const catalog = [cement];
    for (final r in [RequestFailure.destinationClosed, RequestFailure.notInTeam, RequestFailure.notTeamLeader, RequestFailure.badMember]) {
      final p = fixPlanFor(r, draft, catalog);
      expect(p.open, FixOpen.deliverTo, reason: '$r');
      expect(p.markLines, isEmpty);
      expect(p.dropRefs, isFalse);
    }
    final cat = fixPlanFor(RequestFailure.badCatalogItem, draft, catalog);
    expect(cat.open, FixOpen.none);
    expect(cat.markLines, {'b'});
    expect(cat.dropRefs, isFalse);
    final ref = fixPlanFor(RequestFailure.badReference, draft, catalog);
    expect(ref.open, FixOpen.none);
    expect(ref.markLines, isEmpty);
    expect(ref.dropRefs, isTrue);
    for (final r in [RequestFailure.incomplete, RequestFailure.badQuantity, RequestFailure.urgentNeedsReason]) {
      final p = fixPlanFor(r, draft, catalog);
      expect(p.open, FixOpen.none);
      expect(p.markLines, {'b', 'c'}, reason: '$r');
      expect(p.dropRefs, isFalse);
    }
    final good = fixPlanFor(RequestFailure.badQuantity, draftOf([dl('a')]), catalog);
    expect(good.markLines, isEmpty);
    for (final r in [RequestFailure.lineClosed, RequestFailure.noConnection, RequestFailure.unexpected]) {
      final p = fixPlanFor(r, draft, catalog);
      expect(p.open, FixOpen.none);
      expect(p.markLines, isEmpty);
      expect(p.dropRefs, isFalse);
    }
  });

  test("choices cleared: a leader's member under another team; a pick that no longer fits", () {
    final draft = draftOf([
      dl('a', desc: 'Cement', member: 'm1'),
      dl('b', desc: 'Sand', pick: 's-wall'),
      dl('c', desc: 'Cement', member: 'm1', pick: 's-wall'),
      dl('d', desc: 'Nails'),
    ]);
    const leads = MyTeam(id: 't1', name: 'Masonry A', iLead: true, members: [TeamMember(id: 'm1', name: 'Ben')]);
    const follows = MyTeam(id: 't1', name: 'Masonry A', iLead: false, members: [TeamMember(id: 'm1', name: 'Ben')]);
    const otherTeam = MyTeam(id: 't2', name: 'Masonry B', iLead: true, members: [TeamMember(id: 'm2', name: 'Cy')]);
    final to = dest('f1', work: 'f1');

    // Alone: members go; two scopes fit, so both picks stay.
    expect(choicesCleared(draft: draft, to: to, team: null, scopes: const [siteScopes]), ['Cement']);
    // Leader of a team that has the member: the member stays, one scope fits so the pick goes.
    expect(choicesCleared(draft: draft, to: to, team: leads, scopes: const [siteScopes]), ['Sand', 'Cement']);
    // Not the leader: the member goes too, in line order.
    expect(choicesCleared(draft: draft, to: to, team: follows, scopes: const [siteScopes]), ['Cement', 'Sand']);
    // Another team without that member.
    expect(choicesCleared(draft: draft, to: to, team: otherTeam, scopes: const [fenceScopes]), ['Cement', 'Sand']);
    expect(choicesCleared(draft: draftOf([dl('d')]), to: to, team: null, scopes: const []), isEmpty);
  });
}
