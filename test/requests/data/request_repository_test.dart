import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workmate/requests/data/request_repository.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/data/requests_db.dart';
import 'package:workmate/requests/domain/remote_request.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_models.dart';
import 'package:workmate/requests/domain/request_op.dart';
import 'package:workmate/requests/domain/request_status.dart';
import 'package:workmate/requests/sync/request_sync.dart';

import 'package:workmate/scopes/data/scopes_remote.dart';
import 'package:workmate/scopes/domain/folder_scopes.dart';
import 'package:workmate/scopes/domain/line_scope.dart';

import '../../attendance/fakes.dart';
import '../domain/request_models_test.dart' show requestDoc;
import '../request_fakes.dart';

void main() {
  late RequestsDb db;
  late FakeRequestRemote remote;
  late Directory dir;
  late RequestRepository repo;
  var worker = 'u1';
  var ids = 0;
  var kicks = 0;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    db = await RequestsDb.open(databaseFactoryFfi, inMemoryDatabasePath, singleInstance: false);
    remote = FakeRequestRemote();
    dir = await Directory.systemTemp.createTemp('req-repo');
    worker = 'u1';
    ids = 0;
    kicks = 0;
    repo = RequestRepository(
      db: db,
      remote: remote,
      device: FakeDevice(),
      scheduler: FakeScheduler(),
      currentWorkerId: () => worker,
      photoDir: () async => dir,
      sendNow: () async => kicks++,
      now: () => DateTime.utc(2026, 10, 5, 2),
      newId: () => 'id${++ids}',
    );
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  RequestDraft ready() => repo.newDraft().copyWith(destination: site, lines: [DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '10')]);

  test('choices are cached, and served from the cache with no signal', () async {
    final fresh = await repo.references();
    expect(fresh.fromCache, isFalse);
    expect(fresh.destinations, [site, fence]);
    remote.readError = const SocketException('down');
    final cached = await repo.references();
    expect(cached.fromCache, isTrue);
    expect(cached.destinations, [site, fence]);
    expect(cached.teams.single.iLead, isTrue);
    expect(cached.catalog.map((c) => c.id), ['c1', 'c2']);
    worker = 'u2';
    await expectLater(repo.references(), throwsA(isA<SocketException>()), reason: 'never another worker\'s cache');
  });

  test('the item photos the list names are kept with it, and the photo store is told only after a fresh read', () async {
    final told = <Set<String>>[];
    final withPhotos = RequestRepository(
      db: db,
      remote: remote,
      device: FakeDevice(),
      scheduler: FakeScheduler(),
      currentWorkerId: () => worker,
      photoDir: () async => dir,
      onItemPhotos: (paths) async => told.add(paths),
    );
    remote.items = [pipe, const CatalogItem(id: 'c4', kind: ItemKind.material, name: 'PVC tee', spec: '', unit: 'pc', category: 'plumbing', coverPath: 'o/c4/p.jpg')];
    await withPhotos.references();
    expect(told, [{'o/c4/p.jpg'}]);
    remote.readError = const SocketException('down');
    final cached = await withPhotos.references();
    expect(cached.fromCache, isTrue);
    expect(cached.catalog.map((c) => c.coverPath), [null, 'o/c4/p.jpg']);
    expect(told, hasLength(1), reason: 'an old list must not delete photos');
  });

  test('a photo store that fails never fails the list', () async {
    final withPhotos = RequestRepository(
      db: db,
      remote: remote,
      device: FakeDevice(),
      scheduler: FakeScheduler(),
      currentWorkerId: () => worker,
      photoDir: () async => dir,
      onItemPhotos: (_) async => throw const FileSystemException('full'),
    );
    expect((await withPhotos.references()).fromCache, isFalse);
  });

  test('a draft is saved, listed, and discarded with its photos', () async {
    final raw = File('${dir.path}/raw.jpg')..writeAsBytesSync([1]);
    final kept = await repo.keepPhoto('d-x', raw.path);
    expect(kept, startsWith(dir.path));
    File(kept).writeAsBytesSync([1]); // FakeDevice returns the target without writing it
    final d = ready().copyWith(lines: [DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '1', photos: [kept])]);
    await repo.saveDraft(d);
    expect((await repo.drafts()).single.id, d.id);
    await repo.deleteDraft(d);
    expect(await repo.drafts(), isEmpty);
    expect(File(kept).existsSync(), isFalse);
  });

  test('an incomplete draft is refused before it is queued', () async {
    final d = repo.newDraft();
    await expectLater(repo.send(d), throwsA(isA<DraftInvalid>()));
    expect(await db.sendable('u1'), isEmpty);
  });

  test('sending queues the submit and one op per photo, then starts sending', () async {
    final d = ready().copyWith(lines: [DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '10', photos: ['/p/a.jpg', '/p/b.jpg'])]);
    await repo.send(d);
    final queue = await db.sendable('u1');
    expect(queue.map((o) => o.kind), [OpKind.submit, OpKind.photo, OpKind.photo]);
    expect(queue.first.body['folder_id'], 'f1');
    expect(queue[1].linePosition, 0);
    expect(queue[1].photoId, isNot(queue[2].photoId));
    expect(await repo.drafts(), isEmpty, reason: 'a queued draft is no longer editable');
    expect(kicks, 1);
  });

  test('the list shows a sent draft as Pending until the server has it', () async {
    await repo.send(ready());
    remote.requestsError = const SocketException('down');
    var view = await repo.myRequests();
    expect(view.entries.single.state, SyncState.pending);
    expect(view.entries.single.draft, isNotNull);
    expect(view.error, isA<SocketException>());

    remote.requestsError = null;
    await RequestSync(db: db, remote: remote).drain('u1');
    remote.requests = [requestDoc(id: 'r1')];
    view = await repo.myRequests();
    expect(view.entries.single.remote!.id, 'r1');
    expect(view.entries.single.state, SyncState.received);
    expect(await db.drafts('u1', queued: true), isEmpty, reason: 'the phone copy is forgotten once the server shows it');
  });

  test('a refused draft shows Failed and can go back to drafts', () async {
    await repo.send(ready());
    remote.writeError = Exception('DESTINATION_CLOSED');
    await RequestSync(db: db, remote: remote).drain('u1');
    final view = await repo.myRequests();
    expect(view.entries.single.state, SyncState.failed);
    expect(view.entries.single.failedOps.single.lastError, 'destinationClosed');
    expect(await repo.returnToDrafts(view.entries.single.draft!.id), isTrue);
    expect((await repo.drafts()).single.lines.single.quantity, '10');
    expect((await repo.myRequests()).entries, isEmpty);
  });

  test('returnToDrafts makes the draft the last changed', () async {
    final a = ready();
    final b = RequestDraft(id: 'newer', createdAt: a.createdAt.add(const Duration(hours: 1)));
    await repo.send(a);
    await db.saveDraft('u1', b, DateTime.utc(2026, 10, 5, 1, 30));
    expect(await repo.lastChangedDraft(), 'newer');
    remote.writeError = Exception('DESTINATION_CLOSED');
    await RequestSync(db: db, remote: remote).drain('u1');
    expect(await repo.returnToDrafts(a.id), isTrue);
    expect(await repo.lastChangedDraft(), a.id);
  });

  test('edits chain their base versions and show as pending on the request', () async {
    remote.requests = [requestDoc(id: 'r1')];
    final r = RemoteRequest.fromJson(requestDoc(id: 'r1'));
    final l = r.lines.single; // version 2
    await repo.changeQuantity(r, l, 8);
    await repo.changeQuantity(r, l, 6);
    final queue = await db.sendable('u1');
    expect(queue.map((o) => o.baseVersion), [2, 3]);
    final entry = (await repo.myRequests()).entries.single;
    expect(entry.state, SyncState.pending);
    expect(entry.pendingQuantity(l.id), 6);
    await repo.cancelLine(r, l);
    await repo.cancelRequest(r);
    final entry2 = (await repo.myRequests()).entries.single;
    expect(entry2.cancelPending(l.id), isTrue);
    expect(kicks, 4);
  });

  test('a refused photo can be dismissed, and its file goes with it', () async {
    final f = File('${dir.path}/p.jpg')..writeAsBytesSync([1]);
    await db.addOps([
      RequestOp(
        opId: 'ph',
        workerId: 'u1',
        kind: OpKind.photo,
        createdAt: DateTime.utc(2026),
        requestId: 'r1',
        body: {'local_path': f.path, 'photo_id': 'p'},
      ),
    ]);
    await repo.dismissFailed((await db.op('ph'))!);
    expect(await db.op('ph'), isNotNull, reason: 'a sendable op is never dismissed');
    await db.markFailed('ph', 'unexpected');
    await repo.dismissFailed((await db.op('ph'))!);
    expect(await db.op('ph'), isNull);
    expect(f.existsSync(), isFalse);
  });

  test('a second Send of the same draft queues nothing', () async {
    final d = ready();
    await repo.send(d);
    await repo.send(d);
    expect((await db.sendable('u1')).where((o) => o.kind == OpKind.submit).length, 1);
    expect(kicks, 1);
  });

  test('deleting a draft that was already sent touches neither it nor its photos', () async {
    final f = File('${dir.path}/owed.jpg')..writeAsBytesSync([1]);
    final d = ready().copyWith(lines: [DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '1', photos: [f.path])]);
    await repo.send(d);
    await repo.deleteDraft(d);
    expect(f.existsSync(), isTrue);
    expect((await db.drafts('u1', queued: true)).single.id, d.id);
  });

  test('a refused submit is not dismissed (it goes back to Drafts instead)', () async {
    await repo.send(ready());
    final submit = (await db.sendable('u1')).first;
    await db.markFailed(submit.opId, 'destinationClosed');
    await repo.dismissFailed((await db.op(submit.opId))!);
    expect(await db.op(submit.opId), isNotNull);
  });

  test('nobody signed in: nothing is read or written', () async {
    worker = '';
    await expectLater(repo.myRequests(), throwsA(isA<StateError>()));
    await expectLater(repo.saveDraft(ready()), throwsA(isA<StateError>()));
  });

  group('scopes (Work Readiness)', () {
    late FakeLineScopesRemote scopes;
    late RequestRepository withScopes;
    const hold = LineScope(state: 'hold', why: 'not_started', scopeName: 'Wall Works', subItemId: 's-wall');
    final folder = FolderScopes.fromJson({
      'work_folder_id': 'f1',
      'scopes': [{'sub_item_id': 's-wall', 'label': 'Wall Works'}],
      'contract': ['s-wall'],
    });

    RequestRepository build() => RequestRepository(
          db: db,
          remote: remote,
          device: FakeDevice(),
          scheduler: FakeScheduler(),
          currentWorkerId: () => worker,
          photoDir: () async => dir,
          scopes: scopes,
          now: () => DateTime.utc(2026, 10, 5, 2),
          newId: () => 'id${++ids}',
        );

    setUp(() {
      scopes = FakeLineScopesRemote()
        ..states = {'l1': hold}
        ..folders = [folder];
      withScopes = build();
      remote.requests = [requestDoc()];
    });

    test('the view carries the line states and the project scopes', () async {
      final v = await withScopes.myRequests();
      expect(v.lineScopes['l1']?.onHold, isTrue);
      expect(v.lineScopes['l1']?.scopeLine(), 'On hold until Wall Works starts');
      expect(v.folderScopes.single.workFolderId, 'f1');
      expect(v.folderScopes.single.fitsFor(null), ['s-wall']);
    });

    test('the cache survives a restart: the database file is closed and reopened', () async {
      final file = '${dir.path}/restart.db';
      var fileDb = await RequestsDb.open(databaseFactoryFfi, file, singleInstance: false);
      RequestRepository over(RequestsDb d) => RequestRepository(
            db: d,
            remote: remote,
            device: FakeDevice(),
            scheduler: FakeScheduler(),
            currentWorkerId: () => worker,
            photoDir: () async => dir,
            scopes: scopes,
            now: () => DateTime.utc(2026, 10, 5, 2),
            newId: () => 'id${++ids}',
          );
      await over(fileDb).myRequests();
      await fileDb.close();
      fileDb = await RequestsDb.open(databaseFactoryFfi, file, singleInstance: false);
      addTearDown(fileDb.close);
      scopes.error = const SocketException('down');
      remote.requestsError = const SocketException('down');
      final v = await over(fileDb).myRequests();
      expect(v.fromCache, isTrue);
      expect(v.lineScopes['l1']?.scopeName, 'Wall Works');
      expect(v.folderScopes.single.scopes.single.label, 'Wall Works');
    });

    test('no signal for the scopes keeps the saved ones', () async {
      await withScopes.myRequests();
      scopes.error = const SocketException('down');
      final v = await withScopes.myRequests();
      expect(v.lineScopes['l1']?.onHold, isTrue);
      expect(v.error, isNull);
    });

    test('a list read that fails returns at once, without waiting for a hanging scope read', () async {
      await withScopes.myRequests();
      scopes.gate = Completer<void>(); // never completes
      remote.requestsError = const SocketException('down');
      final v = await withScopes.myRequests().timeout(const Duration(seconds: 2));
      expect(v.fromCache, isTrue);
      expect(v.lineScopes['l1']?.onHold, isTrue, reason: 'the saved scopes');
      expect(scopes.reads, greaterThanOrEqualTo(4), reason: 'the scope reads started beside the list read');
    });

    test('a hanging scope read that later fails raises nothing unhandled', () async {
      await withScopes.myRequests();
      final gate = scopes.gate = Completer<void>();
      scopes.error = StateError('late');
      remote.requestsError = const SocketException('down');
      await withScopes.myRequests();
      gate.complete();
      await Future<void>.delayed(Duration.zero);
    });

    test('line states fresh while the project scopes fail: the fresh half is kept and cached', () async {
      await withScopes.myRequests();
      scopes
        ..states = {'l1': const LineScope(state: 'now', why: 'started', scopeName: 'Wall Works')}
        ..foldersError = StateError('contract drift');
      final v = await withScopes.myRequests();
      expect(v.lineScopes['l1']?.onHold, isFalse);
      expect(v.folderScopes.single.workFolderId, 'f1', reason: 'the older project scopes');
      expect((await db.lineScopes('u1'))['l1']?['state'], 'now');
    });

    test('a worker change during the reads writes nothing', () async {
      final gate = scopes.gate = Completer<void>();
      final f = withScopes.myRequests();
      await Future<void>.delayed(Duration.zero);
      worker = 'u2';
      gate.complete();
      await f;
      expect(await db.lineScopes('u1'), isEmpty);
      expect(await db.lineScopes('u2'), isEmpty);
    });

    test('a missing server function shows nothing new and no error', () async {
      scopes.error = const ScopesUnavailable();
      final v = await withScopes.myRequests();
      expect(v.lineScopes, isEmpty);
      expect(v.folderScopes, isEmpty);
      expect(v.error, isNull);
    });

    test('a missing server function clears the saved scopes too', () async {
      await withScopes.myRequests();
      scopes.error = const ScopesUnavailable();
      final v = await withScopes.myRequests();
      expect(v.lineScopes, isEmpty);
      expect(await db.lineScopes('u1'), isEmpty);
      expect(await db.folderScopes('u1'), isEmpty);
      scopes.error = const SocketException('down');
      expect((await withScopes.myRequests()).lineScopes, isEmpty, reason: 'nothing left to serve offline');
      expect(v.error, isNull);
    });

    test('a failing scope read never fails the request list', () async {
      scopes.error = StateError('boom');
      final v = await withScopes.myRequests();
      expect(v.entries.single.remote?.id, 'r1');
      expect(v.error, isNull);
      expect(v.lineScopes, isEmpty);
    });

    test("another worker never sees this worker's cached scopes", () async {
      await withScopes.myRequests();
      scopes.error = const SocketException('down');
      worker = 'u2';
      expect((await withScopes.myRequests()).lineScopes, isEmpty);
    });

    test('without a scopes remote the view is as before', () async {
      final v = await repo.myRequests();
      expect(v.lineScopes, isEmpty);
      expect(v.folderScopes, isEmpty);
    });
  });

  group('the scope pick', () {
    RequestDraft twoLines({String? pick}) => repo.newDraft().copyWith(destination: site, lines: [
          DraftLine.fromCatalog('x1', pipe).copyWith(quantity: '10'),
          DraftLine.fromCatalog('x2', pipe).copyWith(quantity: '2', scopePick: pick),
        ]);

    Future<void> cacheScopes([FolderScopes f = siteScopes]) => db.replaceScopes('u1', folders: [f.toJson()]);

    test("a pick queues the pick op right after its submit, carrying the submit's own id and the line position", () async {
      await cacheScopes();
      await repo.send(twoLines(pick: 's-floor'));
      final queue = await db.sendable('u1');
      expect(queue.map((o) => o.kind), [OpKind.submit, OpKind.pickScopes]);
      final pick = queue[1];
      expect(pick.body['client_op'], queue.first.opId, reason: 'the id pr_submit_request files as client_op_id');
      expect(pick.body['picks'], [
        {'position': 1, 'sub_item_id': 's-floor'},
      ]);
      expect(pick.draftId, queue.first.draftId);
      expect(pick.opId, isNot(queue.first.opId), reason: 'its own, stable id for retries');
    });

    test('the pick op comes after the photos, so a failing pick can never hold them back', () async {
      await cacheScopes();
      final d = twoLines(pick: 's-floor');
      await repo.send(d.copyWith(lines: [d.lines[0].copyWith(photos: ['/p/a.jpg']), d.lines[1]]));
      expect((await db.sendable('u1')).map((o) => o.kind), [OpKind.submit, OpKind.photo, OpKind.pickScopes]);
    });

    test('no pick: no op', () async {
      await cacheScopes();
      await repo.send(twoLines());
      expect((await db.sendable('u1')).map((o) => o.kind), [OpKind.submit]);
    });

    test('a pick the saved scopes no longer allow is not sent (and the request still is)', () async {
      await cacheScopes(const FolderScopes(workFolderId: 'f1', scopes: [wallScope, floorScope], position: ['s-wall']));
      await repo.send(twoLines(pick: 's-floor'));
      expect((await db.sendable('u1')).map((o) => o.kind), [OpKind.submit]);
    });

    test('no saved scopes at all: no op, and the submit payload is unchanged', () async {
      final d = twoLines(pick: 's-floor');
      await repo.send(d);
      final queue = await db.sendable('u1');
      expect(queue.map((o) => o.kind), [OpKind.submit]);
      expect(queue.first.body, submitPayload(d));
    });

    test('a refused submit leaves no pick op anywhere: the list shows only the failure of the submit', () async {
      await cacheScopes();
      await repo.send(twoLines(pick: 's-floor'));
      remote.writeError = Exception('DESTINATION_CLOSED');
      await RequestSync(db: db, remote: remote).drain('u1');
      expect((await db.ops('u1')).map((o) => o.kind), [OpKind.submit]);
      final view = await repo.myRequests();
      expect(view.entries.single.failedOps.map((o) => o.kind), [OpKind.submit]);
      expect(view.entries.single.pendingOps, isEmpty);
    });

    test('the draft kept for the list still carries the pick', () async {
      await cacheScopes();
      await repo.send(twoLines(pick: 's-floor'));
      expect((await db.drafts('u1', queued: true)).single.lines[1].scopePick, 's-floor');
    });
  });
}
