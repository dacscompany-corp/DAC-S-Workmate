import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/requests/compose/compose_controller.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/domain/remote_request.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_failure.dart';
import 'package:workmate/requests/domain/request_models.dart';
import 'package:workmate/requests/domain/request_op.dart';
import 'package:workmate/requests/domain/request_status.dart';
import 'package:workmate/requests/easy/easy_controller.dart';
import 'package:workmate/requests/easy/easy_rules.dart';
import 'package:workmate/requests/list/requests_controller.dart';
import 'package:workmate/scopes/domain/folder_scopes.dart';

import '../domain/request_models_test.dart' show requestDoc;
import '../request_fakes.dart';

const pointerKey = 'req_easy.basket.w1';
const deliverKey = 'req_easy.deliver.w1';

DraftLine pipeLine([String id = 'x1', String qty = '4']) => DraftLine.fromCatalog(id, pipe).copyWith(quantity: qty);

RequestDraft draftOf(String id, {Destination? to = site, List<DraftLine>? lines, int day = 1}) =>
    RequestDraft(id: id, createdAt: DateTime.utc(2026, 10, day), destination: to, lines: lines ?? [pipeLine()]);

/// A request the server refused: its submit failed for good, as RequestSync files it.
RequestEntry refused(RequestDraft d, RequestFailure why) => RequestEntry(
      state: SyncState.failed,
      draft: d,
      failedOps: [
        RequestOp(
          opId: 'op-${d.id}',
          workerId: 'w1',
          kind: OpKind.submit,
          createdAt: DateTime.utc(2026, 10, 5),
          draftId: d.id,
          lastError: why.name,
          failedPermanently: true,
        ),
      ],
    );

Future<void> settle() => Future<void>.delayed(Duration.zero);

Future<String?> pointer() async => (await SharedPreferences.getInstance()).getString(pointerKey);

void main() {
  late FakeRequestsApi api;
  late RequestsController list;
  String? timeIn;

  EasyRequestsController make() {
    final c = EasyRequestsController(list: list, api: api, workerId: 'w1', timeInFolder: () async => timeIn);
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = FakeRequestsApi();
    list = RequestsController(api: api);
    addTearDown(list.dispose);
    timeIn = null;
  });

  test('the first item starts a basket draft with the Deliver to and team, and saves the pointer', () async {
    final c = make();
    expect(c.loading, isTrue);
    await c.start();
    expect(c.loading, isFalse);
    await c.chooseDeliverTo(fence, masonry);
    expect(c.basket, isNull);
    expect(api.savedDrafts, isEmpty, reason: 'nothing is saved before the first item');
    final future = c.pendingDraftId;
    expect(c.pendingDraftId, future, reason: 'P9: the future id is held, not taken again');

    var told = 0;
    c.addListener(() => told++);
    await c.putLine(pipeLine());
    final b = c.basket!;
    expect(told, greaterThan(0));
    expect(b.draft.id, future, reason: 'photos filed under the held id belong to the basket');
    expect(c.pendingDraftId, future);
    final saved = api.savedDrafts[future]!;
    expect(saved.destination, fence);
    expect((saved.teamId, saved.teamName), ('t1', 'Masonry A'));
    expect(saved.lines.single.id, 'x1');
    expect(c.basketCount, 1);
    expect(c.lineFor('c1')!.quantity, '4');
    expect(c.lineFor('c2'), isNull);
    expect(c.deliverTo, fence);
    expect(c.team?.id, 't1');
    expect(await pointer(), future);

    await c.putLine(DraftLine.fromCatalog('x2', drill).copyWith(quantity: '1'));
    expect(identical(c.basket, b), isTrue, reason: 'the second item goes into the same basket');
    expect(api.savedDrafts.keys, [future]);
    expect(c.basketCount, 2);
  });

  test('two first items at once start one basket', () async {
    final c = make();
    await c.start();
    await c.chooseDeliverTo(site, null);
    await Future.wait([c.putLine(pipeLine('x1')), c.putLine(DraftLine.fromCatalog('x2', drill).copyWith(quantity: '1'))]);
    expect(api.savedDrafts, hasLength(1));
    expect(c.basketCount, 2);
  });

  test('the basket is the last-changed draft when no pointer was ever saved', () async {
    await api.saveDraft(draftOf('a', day: 1));
    await api.saveDraft(draftOf('b', day: 3));
    // Started first, changed last (C16, C22).
    await api.saveDraft(api.savedDrafts['a']!.copyWith(note: 'changed last'));
    final c = make();
    await c.start();
    expect(c.basket!.draft.id, 'a');
    expect(c.basket!.draft.note, 'changed last');
    expect(c.basketCount, 1);
    expect(await pointer(), 'a');

    // Emptied before ('' saved): drafts stay drafts, the basket stays empty.
    SharedPreferences.setMockInitialValues({pointerKey: ''});
    final emptied = make();
    await emptied.start();
    expect(emptied.basket, isNull);

    // Never saved and no draft at all: empty, and now saved as empty.
    SharedPreferences.setMockInitialValues({});
    api.savedDrafts.clear();
    final none = make();
    await none.start();
    expect(none.basket, isNull);
    expect(await pointer(), '');
  });

  test('a stale basket pointer gives an empty basket', () async {
    // Sent from the old look while the switch was off.
    final sent = draftOf('s1');
    await api.saveDraft(sent);
    await api.send(sent);
    // A later draft is not taken in its place.
    await api.saveDraft(draftOf('other', day: 2));
    SharedPreferences.setMockInitialValues({pointerKey: 's1'});
    final c = make();
    await c.start();
    expect(c.basket, isNull);
    expect(c.basketCount, 0);
    expect(c.lineFor('c1'), isNull);
    expect(await pointer(), '');

    // Deleted from the old look: the same.
    SharedPreferences.setMockInitialValues({pointerKey: 'deleted'});
    final d = make();
    await d.start();
    expect(d.basket, isNull);
    expect(await pointer(), '');
  });

  test('Deliver to: time-in project, else the last used, else none', () async {
    var c = make();
    await c.start();
    expect(c.deliverTo, isNull);
    expect(c.team, isNull);
    expect(c.teams.single.id, 't1');

    // The last used, with its team.
    SharedPreferences.setMockInitialValues({deliverKey: jsonEncode({...fence.toRow(), 'team_id': 't1'})});
    c = make();
    await c.start();
    expect(c.deliverTo, fence);
    expect(c.team?.id, 't1');
    expect(c.timedInAt(fence), isFalse);

    // Timed in at the project today: its Main Contract, and the team stays.
    timeIn = 'f1';
    c = make();
    await c.start();
    expect(c.deliverTo, site);
    expect(c.team?.id, 't1');
    expect(c.timedInAt(site), isTrue);
    expect(c.timedInAt(fence), isFalse);

    // Timed in somewhere no request can go: the last used.
    timeIn = 'f-office';
    c = make();
    await c.start();
    expect(c.deliverTo, fence);

    // A place that closed and a team the worker left are not offered.
    api.refs = const RequestReferences(destinations: [site], teams: [], catalog: [pipe, drill]);
    c = make();
    await c.start();
    expect(c.deliverTo, isNull);
    expect(c.team, isNull);

    // Sent to the time-in default without choosing: that place is the last used.
    SharedPreferences.setMockInitialValues({});
    timeIn = 'f1';
    c = make();
    await c.start();
    await c.putLine(pipeLine());
    expect(await c.send(), isTrue);
    timeIn = null;
    c = make();
    await c.start();
    expect(c.deliverTo, site);
  });

  test('choosing Deliver to moves the basket and is remembered for the next basket', () async {
    final c = make();
    await c.start();
    await c.chooseDeliverTo(site, masonry);
    await c.putLine(pipeLine().copyWith(memberId: 'u2', memberName: 'Pedro'));
    final id = c.basket!.draft.id;

    // Pedro only stays for a team the worker leads: the sheet warns first.
    expect(c.clearedBy(fence, null), ['PVC pipe']);
    expect(c.clearedBy(fence, masonry), isEmpty);

    await c.chooseDeliverTo(fence, null);
    final moved = api.savedDrafts[id]!;
    expect(moved.destination, fence);
    expect(moved.teamId, isNull);
    expect(moved.lines.single.memberId, isNull);
    expect(c.deliverTo, fence);
    expect(c.team, isNull);
    final stored = jsonDecode((await SharedPreferences.getInstance()).getString(deliverKey)!) as Map;
    expect((stored['project_id'], stored['work_id'], stored['team_id']), ('f1', 'f9', null));

    // The next launch: the basket was set aside, the choice is remembered.
    await c.saveForLater();
    final next = make();
    await next.start();
    expect(next.basket, isNull);
    expect(next.deliverTo, fence);
    expect(next.team, isNull);

    // Chosen with no basket: kept for the next one.
    await next.chooseDeliverTo(site, masonry);
    expect(api.savedDrafts.keys, [id], reason: 'choosing alone saves no draft');
    await next.putLine(pipeLine('y1'));
    expect(next.basket!.draft.id, isNot(id));
    expect(next.basket!.draft.destination, site);
    expect(next.basket!.draft.teamId, 't1');
  });

  test('send queues the basket as the old look would; the basket empties', () async {
    final c = make();
    await c.start();
    await c.chooseDeliverTo(site, masonry);
    await c.putLine(pipeLine().copyWith(memberId: 'u2', memberName: 'Pedro', notes: 'Blue ones'));
    await c.setNote('Back gate');
    final draft = c.basket!.draft;

    // The old look sending the same draft.
    final oldApi = FakeRequestsApi();
    expect(await ComposeController(api: oldApi, draft: draft).send(), isTrue);

    final reads = api.viewReads;
    expect(await c.send(), isTrue);
    expect(api.sent.single.toJson(), oldApi.sent.single.toJson());
    expect(submitPayload(api.sent.single), submitPayload(oldApi.sent.single));
    expect(c.lastSent!.id, draft.id);
    expect(c.basket, isNull);
    expect(c.basketCount, 0);
    expect(await pointer(), '');
    expect(c.deliverTo, site, reason: 'Deliver to stays');
    expect(c.team?.id, 't1');
    await settle();
    expect(api.viewReads, greaterThan(reads), reason: 'the list is read again');
  });

  test('two Sends at once queue one request; a Send refused on the phone keeps the basket', () async {
    final c = make();
    await c.start();
    await c.putLine(pipeLine());
    expect(await c.send(), isFalse);
    expect(c.basket!.issues, contains(const DraftIssue(DraftIssueKind.noDestination)));
    expect(api.sent, isEmpty);

    await c.chooseDeliverTo(site, null);
    final first = c.send();
    final second = c.send();
    expect(await first, isTrue);
    expect(await second, isFalse);
    expect(api.sent, hasLength(1));
  });

  test('save for later keeps the draft and empties the basket', () async {
    final c = make();
    await c.start();
    await c.chooseDeliverTo(site, null);
    await c.putLine(pipeLine());
    final id = c.basket!.draft.id;

    await c.saveForLater();
    expect(c.basket, isNull);
    expect(api.savedDrafts[id]!.lines.single.id, 'x1');
    expect(api.calls, isNot(contains('deleteDraft:$id')));
    expect(await pointer(), '');
    expect(c.deliverTo, site, reason: 'Deliver to stays');
    await settle();
    expect(list.entry(id)!.state, SyncState.draft, reason: 'a Draft card in My requests');

    final next = make();
    await next.start();
    expect(next.basket, isNull, reason: 'set aside stays set aside');
  });

  test('empty the basket deletes its draft; Deliver to stays', () async {
    final c = make();
    await c.start();
    await c.chooseDeliverTo(site, null);
    await c.putLine(pipeLine());
    final id = c.basket!.draft.id;

    await c.emptyBasket();
    expect(api.calls, contains('deleteDraft:$id'));
    expect(api.savedDrafts, isEmpty);
    expect(c.basket, isNull);
    expect(await pointer(), '');
    expect(c.deliverTo, site);
  });

  test('opening a draft over a basket with items returns true; the old basket stays a draft', () async {
    await api.saveDraft(draftOf('old-look', to: fence));
    SharedPreferences.setMockInitialValues({pointerKey: ''});
    final c = make();
    await c.start();
    expect(c.basket, isNull);

    // Over an empty basket nothing is set aside.
    expect(await c.openDraft('old-look'), isFalse);
    expect(c.basket!.draft.id, 'old-look');
    expect(c.deliverTo, fence);
    expect(await pointer(), 'old-look');

    // The basket's own draft: nothing changes.
    final same = c.basket;
    expect(await c.openDraft('old-look'), isFalse);
    expect(identical(c.basket, same), isTrue);

    await c.saveForLater();
    await c.chooseDeliverTo(site, null);
    await c.putLine(pipeLine('y1'));
    final current = c.basket!.draft.id;
    expect(await c.openDraft('old-look'), isTrue);
    expect(c.basket!.draft.id, 'old-look');
    expect(api.savedDrafts[current]!.lines.single.id, 'y1', reason: 'the earlier basket stays a draft');
    expect(await pointer(), 'old-look');

    // A draft that is gone opens nothing.
    expect(await c.openDraft('gone'), isFalse);
    expect(c.basket!.draft.id, 'old-look');
  });

  test('fixIt: closed project opens Deliver to; a gone item is marked; a bad reference drops refs', () async {
    final closed = draftOf('r-closed');
    final gone = draftOf('r-gone', lines: [pipeLine('x1'), pipeLine('x2').copyWith(catalogItemId: 'c-gone', description: 'Old nails')]);
    final linked = draftOf('r-ref', lines: [pipeLine('x1').copyWith(refKind: 'request_line', refId: 'l1'), pipeLine('x2')]);
    api.view = RequestsView(entries: [
      refused(closed, RequestFailure.destinationClosed),
      refused(gone, RequestFailure.badCatalogItem),
      refused(linked, RequestFailure.badReference),
    ]);
    await list.refresh();
    final c = make();
    await c.start();

    expect(await c.fixIt(list.entry('r-closed')!), isTrue);
    expect(api.calls, contains('returnToDrafts:r-closed'));
    expect(c.basket!.draft.id, 'r-closed');
    expect(c.basketRefusal, RequestFailure.destinationClosed);
    expect(c.fixOpen, FixOpen.deliverTo);
    expect(c.markedLines, isEmpty);
    expect(await pointer(), 'r-closed');

    expect(await c.fixIt(list.entry('r-gone')!), isTrue);
    expect(c.basket!.draft.id, 'r-gone');
    expect(c.basketRefusal, RequestFailure.badCatalogItem);
    expect(c.fixOpen, FixOpen.none);
    expect(c.markedLines, {'x2'});
    expect(api.savedDrafts['r-closed'], isNotNull, reason: 'the earlier basket stays a draft');

    expect(await c.fixIt(list.entry('r-ref')!), isTrue);
    expect(c.basketRefusal, RequestFailure.badReference);
    expect(c.markedLines, isEmpty);
    expect([for (final l in c.basket!.draft.lines) l.fromHistory], [false, false]);
    expect(c.basket!.draft.lines.first.catalogItemId, 'c1', reason: 'the item stays');
    expect(api.savedDrafts['r-ref']!.lines.first.refId, isNull);

    // Sending clears the red box.
    expect(await c.send(), isTrue);
    expect(c.basketRefusal, isNull);
    expect(c.markedLines, isEmpty);
    expect(c.fixOpen, FixOpen.none);
  });

  test('fixIt marks a gone item only against a fresh catalogue (R9a)', () async {
    const nails = CatalogItem(id: 'c-gone', kind: ItemKind.material, name: 'Old nails', spec: '', unit: 'kg', category: '');
    api.view = RequestsView(entries: [
      for (final id in ['r-a', 'r-b', 'r-c'])
        refused(
          draftOf(id, lines: [pipeLine('x1'), DraftLine.fromCatalog('x2', nails).copyWith(quantity: '1')]),
          RequestFailure.badCatalogItem,
        ),
    ]);
    await list.refresh();
    // Read at start, while the item was still in the list.
    api.refs = const RequestReferences(destinations: [site, fence], teams: [masonry], catalog: [pipe, drill, nails]);
    final c = make();
    await c.start();

    // No signal at Fix it: the phone's copy cannot say what is gone, so none is marked.
    api.refs = const RequestReferences(destinations: [site, fence], teams: [masonry], catalog: [pipe, drill], fromCache: true);
    expect(await c.fixIt(list.entry('r-a')!), isTrue);
    expect(c.basketRefusal, RequestFailure.badCatalogItem);
    expect(c.markedLines, isEmpty);

    // Nothing to read at all: none marked either.
    api.refsError = const SocketException('down');
    expect(await c.fixIt(list.entry('r-b')!), isTrue);
    expect(c.basketRefusal, RequestFailure.badCatalogItem);
    expect(c.markedLines, isEmpty);

    // The office removed it after start: the fresh read at Fix it marks it.
    api.refsError = null;
    api.refs = const RequestReferences(destinations: [site, fence], teams: [masonry], catalog: [pipe, drill]);
    expect(await c.fixIt(list.entry('r-c')!), isTrue);
    expect(c.markedLines, {'x2'});
  });

  test('fixIt for badMember / notTeamLeader leaves no member the team cannot name (F7)', () async {
    const wasLeader = MyTeam(id: 't1', name: 'Masonry A', iLead: true, members: [TeamMember(id: 'u1', name: 'Juan'), TeamMember(id: 'u2', name: 'Pedro')]);
    final withMember = pipeLine('x1').copyWith(memberId: 'u2', memberName: 'Pedro');
    RequestDraft teamDraft(String id) => RequestDraft(
          id: id,
          createdAt: DateTime.utc(2026, 10, 1),
          destination: site,
          teamId: 't1',
          teamName: 'Masonry A',
          lines: [withMember],
        );
    api.view = RequestsView(entries: [
      refused(teamDraft('r-member'), RequestFailure.badMember),
      refused(teamDraft('r-leader'), RequestFailure.notTeamLeader),
    ]);
    await list.refresh();
    api.refs = const RequestReferences(destinations: [site, fence], teams: [wasLeader], catalog: [pipe, drill]);
    final c = make();
    await c.start();

    // Pedro has left the team.
    api.refs = const RequestReferences(
      destinations: [site, fence],
      teams: [MyTeam(id: 't1', name: 'Masonry A', iLead: true, members: [TeamMember(id: 'u1', name: 'Juan')])],
      catalog: [pipe, drill],
    );
    expect(await c.fixIt(list.entry('r-member')!), isTrue);
    expect(c.fixOpen, FixOpen.deliverTo);
    expect(c.basket!.draft.lines.single.memberId, isNull, reason: 'Pedro cannot be named any more');
    expect(c.basket!.draft.teamId, 't1', reason: 'the team stays');
    expect(api.savedDrafts['r-member']!.lines.single.memberId, isNull);

    // The worker no longer leads the team.
    api.refs = const RequestReferences(
      destinations: [site, fence],
      teams: [MyTeam(id: 't1', name: 'Masonry A', iLead: false, members: [TeamMember(id: 'u1', name: 'Juan'), TeamMember(id: 'u2', name: 'Pedro')])],
      catalog: [pipe, drill],
    );
    expect(await c.fixIt(list.entry('r-leader')!), isTrue);
    expect(c.basket!.draft.lines.single.memberId, isNull, reason: 'only the leader names a member');
    expect(api.savedDrafts['r-leader']!.lines.single.memberId, isNull);
  });

  test('a slow basket load that ends after the send cannot bring the sent request back as a draft (F6)', () async {
    final gated = _CountingApi();
    api = gated;
    list = RequestsController(api: gated);
    addTearDown(list.dispose);
    final c = make();
    await c.start();
    await c.chooseDeliverTo(site, masonry);
    await c.putLine(pipeLine());
    final id = c.basket!.draft.id;

    // The worker left the team: a fresh load drops it, which saves the draft.
    gated.refs = const RequestReferences(destinations: [site, fence], teams: [], catalog: [pipe, drill]);
    gated.refsGate = Completer<void>();
    final starting = c.start();
    for (var i = 0; i < 20; i++) {
      await settle();
    }
    final sending = c.send();
    for (var i = 0; i < 5; i++) {
      await settle();
    }
    gated.refsGate!.complete();
    expect(await sending, isTrue);
    await starting;
    await settle();

    expect(gated.sent.single.id, id);
    expect(gated.savedDrafts.containsKey(id), isFalse, reason: 'the sent request must not return as a draft');
    expect(gated.sent.single.teamId, isNull, reason: 'it waited for the load, so it was sent as the load left it');
  });

  test('start() does not load the basket while it is being sent (F6)', () async {
    final gated = _CountingApi();
    api = gated;
    list = RequestsController(api: gated);
    addTearDown(list.dispose);
    final c = make();
    await c.start();
    await c.chooseDeliverTo(site, null);
    await c.putLine(pipeLine());
    await settle();

    gated.sendGate = Completer<void>();
    final sending = c.send();
    for (var i = 0; i < 5; i++) {
      await settle();
    }
    final before = gated.refsReads;
    await c.start();
    expect(gated.refsReads - before, 1, reason: 'start reads the lists once for itself, and starts no load for the basket');
    gated.sendGate!.complete();
    expect(await sending, isTrue);
    await c.start();
    expect(c.basket, isNull);
    expect(gated.savedDrafts, isEmpty);
  });

  test('fixIt refused leaves the basket alone', () async {
    api.view = RequestsView(entries: [refused(draftOf('r-landed'), RequestFailure.destinationClosed)]);
    await list.refresh();
    final c = make();
    await c.start();
    await c.chooseDeliverTo(site, null);
    await c.putLine(pipeLine('y1'));
    final b = c.basket!;

    api.returnToDraftsResult = false;
    expect(await c.fixIt(list.entry('r-landed')!), isFalse);
    expect(identical(c.basket, b), isTrue);
    expect(b.draft.lines.single.id, 'y1');
    expect(await pointer(), b.draft.id);
    expect(c.basketRefusal, isNull);
    expect(c.markedLines, isEmpty);
    expect(c.fixOpen, FixOpen.none);
    expect(api.savedDrafts.keys, [b.draft.id], reason: 'nothing is duplicated');
    expect(api.sent, isEmpty);
  });

  test('follow finds the request after it lands (drafted_at)', () async {
    final c = make();
    await c.start();
    await c.chooseDeliverTo(site, null);
    await c.putLine(pipeLine());
    expect(await c.send(), isTrue);
    final sent = c.lastSent!;
    expect(sent.createdAt, DateTime.utc(2026, 10, 5, 1), reason: "requestDoc's drafted_at");

    // Still on the phone.
    api.view = RequestsView(entries: [RequestEntry(state: SyncState.pending, draft: sent)]);
    await list.refresh();
    expect(c.follow(sent.id)!.state, SyncState.pending);

    // Landed: the phone's copy is gone and the request has the server's key.
    api.view = RequestsView(entries: [RequestEntry(state: SyncState.received, remote: RemoteRequest.fromJson(requestDoc(id: 'r7')))]);
    await list.refresh();
    expect(list.entry(sent.id), isNull);
    expect(c.follow(sent.id)!.key, 'r7');
    expect(c.follow('r7')!.key, 'r7');
    expect(c.follow('someone-else'), isNull);
  });

  test('start() again keeps the basket and the chosen Deliver to', () async {
    final c = make();
    await c.start();
    expect(c.deliverTo, isNull);

    // Not chosen: a later start finds the project timed in at since (R1).
    timeIn = 'f1';
    await c.start();
    expect(c.deliverTo, site);

    // Chosen: never recomputed.
    await c.chooseDeliverTo(fence, null);
    await c.start();
    expect(c.deliverTo, fence);

    await c.putLine(pipeLine('y1', ''));
    final b = c.basket!;
    expect(await c.send(), isFalse);
    expect(b.issues, isNotEmpty);
    // Another draft changed more recently: the basket does not jump.
    await api.saveDraft(draftOf('newer', day: 9));
    await c.start();
    expect(identical(c.basket, b), isTrue);
    expect(b.issues, isNotEmpty, reason: 'its state on screen is kept');
    expect(c.deliverTo, fence);
    expect(await pointer(), b.draft.id);

    // Its draft gone: P3, an empty basket.
    api.savedDrafts.remove(b.draft.id);
    await c.start();
    expect(c.basket, isNull);
    expect(await pointer(), '');
    expect(c.deliverTo, fence, reason: 'Deliver to stays');
  });

  test('a draft made in the old look opens as the basket with every field and sends the same payload', () async {
    // Masonry A fits two scopes on the site, so a pick survives.
    api.folders = [
      const FolderScopes(workFolderId: 'f1', scopes: [wallScope, floorScope], teams: {'t1': ['s-wall', 's-floor']}),
    ];
    final old = ComposeController(api: api, draft: api.newDraft());
    await old.load();
    await old.setTeam(masonry);
    await old.setDestination(site);
    await old.putLine(pipeLine('x1', '2.5').copyWith(
          memberId: 'u2',
          memberName: 'Pedro',
          urgent: true,
          urgentReason: 'Leak',
          neededBy: '2026-10-07',
          notes: 'Blue ones',
          photos: ['/kept/d1/a.jpg'],
          scopePick: 's-floor',
          refKind: 'request_line',
          refId: 'l1',
        ));
    await old.putLine(const DraftLine(id: 'x2', kind: ItemKind.tool, description: 'Grinder', unit: 'pc', quantity: '1'));
    await old.setNote('Back gate');
    final made = old.draft;
    expect(made.lines.first.scopePick, 's-floor');
    old.dispose();

    final c = make();
    await c.start();
    expect(c.basket!.draft.toJson(), made.toJson(), reason: 'every field, as the old look saved it');
    expect(c.basketCount, 2);
    expect(c.deliverTo, site);
    expect(c.team?.id, 't1');
    expect(c.lineFor('c1')!.scopePick, 's-floor');
    expect(c.scopeFits(c.lineFor('c1')!).map((s) => s.subItemId), ['s-wall', 's-floor']);

    // The old look sending it.
    final oldApi = FakeRequestsApi()..folders = api.folders;
    final again = ComposeController(api: oldApi, draft: made);
    await again.load();
    expect(await again.send(), isTrue);

    expect(await c.send(), isTrue);
    expect(submitPayload(api.sent.single), submitPayload(oldApi.sent.single));
    expect(api.sent.single.toJson(), oldApi.sent.single.toJson(), reason: 'photos and the scope pick too');
  });

  test('a new line that fails to save once is taken out again, and its photos stay (D1)', () async {
    final once = _FailOnceApi();
    api = once;
    list = RequestsController(api: api);
    addTearDown(list.dispose);
    final c = make();
    await c.start();
    await c.putLine(pipeLine('x1'));
    final withPhoto = pipeLine('x2').copyWith(photos: ['/kept/a.jpg', '/kept/b.jpg']);

    once.failNextSave = true;
    await expectLater(c.putLine(withPhoto), throwsA(isA<FileSystemException>()));
    expect(c.basket!.draft.lines.map((l) => l.id), ['x1']);
    expect(once.savedDrafts[c.basket!.draft.id]!.lines.map((l) => l.id), ['x1']);
    expect(once.discarded, isEmpty);

    await c.putLine(withPhoto);
    expect(c.basket!.draft.lines.last.photos, ['/kept/a.jpg', '/kept/b.jpg']);

    // Taking a saved line out still clears its photos.
    await c.removeLine('x2');
    expect(once.discarded, ['/kept/a.jpg', '/kept/b.jpg']);
  });

  test('a new line that keeps failing to save is out of the basket, and its photos stay (D1)', () async {
    final c = make();
    await c.start();
    await c.putLine(pipeLine('x1'));
    api.saveError = const FileSystemException('full');
    await expectLater(c.putLine(pipeLine('x2').copyWith(photos: ['/kept/a.jpg'])), throwsA(isA<FileSystemException>()));
    expect(c.basket!.draft.lines.map((l) => l.id), ['x1']);
    expect(api.discarded, isEmpty);
  });
}

/// Counts the reference reads and can hold the send.
class _CountingApi extends FakeRequestsApi {
  int refsReads = 0;
  Completer<void>? sendGate;

  @override
  Future<RequestReferences> references() {
    refsReads++;
    return super.references();
  }

  @override
  Future<void> send(RequestDraft draft) async {
    final gate = sendGate;
    if (gate != null) await gate.future;
    return super.send(draft);
  }
}

/// The phone's store fails one save, then works again.
class _FailOnceApi extends FakeRequestsApi {
  bool failNextSave = false;

  @override
  Future<void> saveDraft(RequestDraft draft) async {
    if (failNextSave) {
      failNextSave = false;
      throw const FileSystemException('busy');
    }
    return super.saveDraft(draft);
  }
}
