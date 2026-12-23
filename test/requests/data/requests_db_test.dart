import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workmate/requests/data/requests_db.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_op.dart';

final t0 = DateTime.utc(2026, 10, 5, 1);

RequestDraft draft(String id) => RequestDraft(id: id, createdAt: t0, lines: const [DraftLine(id: 'x1', description: 'Sand', unit: 'bag', quantity: '5')]);

RequestOp op(String id, OpKind kind, {String worker = 'u1', String? draftId, int? pos, String? lineId}) => RequestOp(
      opId: id,
      workerId: worker,
      kind: kind,
      createdAt: t0,
      draftId: draftId,
      linePosition: pos,
      lineId: lineId,
      body: kind == OpKind.photo ? {'local_path': '/p/$id.jpg', 'photo_id': 'ph-$id'} : const {},
    );

void main() {
  late RequestsDb db;
  setUpAll(sqfliteFfiInit);
  setUp(() async => db = await RequestsDb.open(databaseFactoryFfi, inMemoryDatabasePath, singleInstance: false));
  tearDown(() => db.close());

  test('drafts are per worker and split by queued', () async {
    await db.saveDraft('u1', draft('d1'), t0);
    await db.saveDraft('u2', draft('d2'), t0);
    expect((await db.drafts('u1', queued: false)).map((d) => d.id), ['d1']);
    expect(await db.drafts('u1', queued: true), isEmpty);
    expect(await db.draft('u2', 'd1'), isNull, reason: 'another worker never sees it');
    await db.deleteDraft('u1', 'd1');
    expect(await db.drafts('u1', queued: false), isEmpty);
  });

  test('queueing a draft writes the draft and its ops together, in order', () async {
    await db.addOps([op('old', OpKind.quantity)]);
    await db.queueDraft('u1', draft('d1'), [op('s', OpKind.submit, draftId: 'd1'), op('p', OpKind.photo, draftId: 'd1', pos: 0)], t0);
    expect((await db.drafts('u1', queued: true)).single.id, 'd1');
    final queue = await db.sendable('u1');
    expect(queue.map((o) => o.opId), ['old', 's', 'p']);
    expect(queue.map((o) => o.seq), [1, 2, 3]);
    expect(await db.sendable('u2'), isEmpty);
    expect(await db.hasAnySendable(), isTrue);
    expect(await db.queueDraft('u1', draft('d1'), [op('s2', OpKind.submit, draftId: 'd1')], t0), isFalse);
    expect((await db.sendable('u1')).map((o) => o.opId), ['old', 's', 'p'], reason: 'a second queue of the same draft writes nothing');
  });

  test('a landed submit links its photos to the request and their lines', () async {
    await db.queueDraft('u1', draft('d1'), [
      op('s', OpKind.submit, draftId: 'd1'),
      op('p0', OpKind.photo, draftId: 'd1', pos: 0),
      op('p1', OpKind.photo, draftId: 'd1', pos: 1),
    ], t0);
    await db.link('u1', 'd1', 'r1', ['l0', 'l1']);
    expect(await db.links('u1'), {'d1': 'r1'});
    final photos = (await db.sendable('u1')).where((o) => o.kind == OpKind.photo).toList();
    expect(photos.map((o) => (o.requestId, o.lineId)), [('r1', 'l0'), ('r1', 'l1')]);
    await db.deleteLink('d1');
    expect(await db.links('u1'), isEmpty);
  });

  test('attempts, refusals, rebases and deletes', () async {
    await db.addOps([op('a', OpKind.quantity, lineId: 'l1'), op('b', OpKind.quantity, lineId: 'l1')]);
    await db.recordAttempt('a', 'noConnection');
    await db.setBase('b', 7);
    expect((await db.op('a'))!.attempts, 1);
    expect((await db.op('b'))!.baseVersion, 7);
    await db.markFailed('a', 'lineClosed');
    expect((await db.sendable('u1')).map((o) => o.opId), ['b']);
    expect((await db.ops('u1')).map((o) => o.opId), ['a', 'b']);
    await db.deleteOp('b');
    expect(await db.sendable('u1'), isEmpty);
    expect(await db.hasAnySendable(), isFalse);
  });

  test('a refused draft goes back to editing only when nothing of it can still be sent', () async {
    await db.queueDraft('u1', draft('d1'), [op('s', OpKind.submit, draftId: 'd1'), op('p', OpKind.photo, draftId: 'd1', pos: 0)], t0);
    expect(await db.unqueueDraft('u1', 'd1'), isFalse);
    await db.markFailed('s', 'destinationClosed');
    await db.failDraftOps('d1', 'destinationClosed');
    expect((await db.op('p'))!.failedPermanently, isTrue);
    expect(await db.unqueueDraft('u1', 'd1'), isTrue);
    expect(await db.ops('u1'), isEmpty);
    expect((await db.drafts('u1', queued: false)).single.id, 'd1');
  });

  test('the cache keeps the last answer per worker', () async {
    await db.putCache('u1', 'requests', [
      {'id': 'r1'},
    ], t0);
    final c = await db.cache('u1', 'requests');
    expect(c!.body, [
      {'id': 'r1'},
    ]);
    expect(c.at, t0);
    expect(await db.cache('u2', 'requests'), isNull);
  });

  test('a draft whose request already landed never goes back to editing', () async {
    await db.queueDraft('u1', draft('d1'), [op('s', OpKind.submit, draftId: 'd1'), op('p', OpKind.photo, draftId: 'd1', pos: 0)], t0);
    await db.link('u1', 'd1', 'r1', ['l0']);
    await db.deleteOp('s');
    await db.markFailed('p', 'PHOTO_MISSING');
    expect(await db.unqueueDraft('u1', 'd1'), isFalse);
    expect((await db.drafts('u1', queued: true)).single.id, 'd1');
  });

  test('saving never turns a queued draft back into an editable one', () async {
    await db.queueDraft('u1', draft('d1'), [op('s', OpKind.submit, draftId: 'd1')], t0);
    await db.saveDraft('u1', draft('d1'), t0);
    expect(await db.drafts('u1', queued: false), isEmpty);
    expect((await db.drafts('u1', queued: true)).single.id, 'd1');
  });
  test('scope caches are per worker, replaced whole, and read back', () async {
    await db.replaceScopes('u1', lines: {'l1': {'state': 'hold', 'why': 'not_started', 'scope_name': 'Wall Works'}});
    await db.replaceScopes('u1', folders: [{'work_folder_id': 'f1', 'scopes': const []}]);
    await db.replaceScopes('u2', lines: {'x': {'state': 'now', 'why': 'started'}});
    expect((await db.lineScopes('u1')).keys, ['l1'], reason: 'a null half is left as it was');
    expect((await db.folderScopes('u1')).single['work_folder_id'], 'f1');
    expect(await db.folderScopes('u2'), isEmpty);
    await db.replaceScopes('u1', lines: {'l2': {'state': 'now', 'why': 'started'}});
    expect((await db.lineScopes('u1')).keys, ['l2'], reason: 'the newest answer replaces the old one');
    expect((await db.folderScopes('u1')).single['work_folder_id'], 'f1');
  });

  test('a version-1 file gains the scope tables when it is opened (and keeps its data)', () async {
    final dir = await Directory.systemTemp.createTemp('req-db-up');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/r.db';
    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(version: 1, onCreate: (d, _) async {
          await d.execute('create table request_cache (worker_id text not null, name text not null, body text not null, fetched_at integer not null, primary key (worker_id, name))');
          await d.execute('create table request_draft (id text primary key, worker_id text not null, body text not null, queued integer not null default 0, created_at integer not null, updated_at integer not null)');
        }));
    await old.insert('request_cache', {'worker_id': 'u1', 'name': 'x', 'body': '[]', 'fetched_at': 1});
    await old.close();
    final up = await RequestsDb.open(databaseFactoryFfi, path, singleInstance: false);
    expect((await up.cache('u1', 'x'))?.body, <dynamic>[]);
    await up.replaceScopes('u1', lines: {'l1': {'state': 'now', 'why': 'started'}});
    expect((await up.lineScopes('u1')).keys, ['l1']);
    await up.close();
  });

  // The app and the background sync can both find a version-1 file: the
  // first to open it adds the tables, and the other must still open it.
  test('a version-1 file whose scope tables another opener already added still opens', () async {
    final dir = await Directory.systemTemp.createTemp('req-db-race');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/r.db';
    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(version: 1, onCreate: (d, _) async {
          await d.execute('create table request_cache (worker_id text not null, name text not null, body text not null, fetched_at integer not null, primary key (worker_id, name))');
          await d.execute('create table line_scopes (worker_id text not null, line_id text not null, json text not null, primary key (worker_id, line_id))');
          await d.execute('create table folder_scopes (worker_id text not null, work_folder_id text not null, json text not null, primary key (worker_id, work_folder_id))');
        }));
    await old.insert('line_scopes', {'worker_id': 'u1', 'line_id': 'l1', 'json': '{"state":"now","why":"started"}'});
    await old.close();
    final up = await RequestsDb.open(databaseFactoryFfi, path, singleInstance: false);
    expect((await up.lineScopes('u1')).keys, ['l1'], reason: "the other opener's rows are kept");
    await up.replaceScopes('u1', folders: [{'work_folder_id': 'f1'}]);
    expect((await up.folderScopes('u1')).single['work_folder_id'], 'f1');
    await up.close();
  });

  test('lastChangedDraftId: the unsent draft saved last; a queued one never', () async {
    expect(await db.lastChangedDraftId('u1'), isNull);
    final a = draft('a');
    final b = RequestDraft(id: 'b', createdAt: t0.add(const Duration(hours: 1)));
    await db.saveDraft('u1', a, t0.add(const Duration(hours: 3)));
    await db.saveDraft('u1', b, t0.add(const Duration(hours: 2)));
    expect(await db.lastChangedDraftId('u1'), 'a', reason: 'saved last, though created first');
    await db.saveDraft('u2', draft('z'), t0.add(const Duration(hours: 9)));
    expect(await db.lastChangedDraftId('u1'), 'a', reason: 'another worker never counts');
    await db.queueDraft('u1', a, [op('s', OpKind.submit, draftId: 'a')], t0.add(const Duration(hours: 4)));
    expect(await db.lastChangedDraftId('u1'), 'b', reason: 'a queued draft never');
    await db.saveDraft('u1', draft('c'), t0.add(const Duration(hours: 2)));
    expect(await db.lastChangedDraftId('u1'), 'b', reason: 'a tie goes to the later created_at');
  });

  test('unqueueDraft with now makes the draft the last changed; without now, updated_at stays', () async {
    final other = RequestDraft(id: 'o', createdAt: t0.add(const Duration(hours: 1)));
    await db.saveDraft('u1', other, t0.add(const Duration(hours: 5)));
    await db.queueDraft('u1', draft('d1'), [op('s', OpKind.submit, draftId: 'd1')], t0.add(const Duration(hours: 1)));
    await db.markFailed('s', 'destinationClosed');
    expect(await db.unqueueDraft('u1', 'd1'), isTrue);
    expect(await db.lastChangedDraftId('u1'), 'o', reason: 'updated_at stayed at the queue time');
    await db.queueDraft('u1', draft('d1'), [op('s2', OpKind.submit, draftId: 'd1')], t0.add(const Duration(hours: 1)));
    await db.markFailed('s2', 'destinationClosed');
    expect(await db.unqueueDraft('u1', 'd1', now: t0.add(const Duration(hours: 6))), isTrue);
    expect(await db.lastChangedDraftId('u1'), 'd1');
  });
}
