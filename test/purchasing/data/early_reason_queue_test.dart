import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workmate/purchasing/data/purchasing_db.dart';
import 'package:workmate/purchasing/data/purchasing_repository.dart';
import 'package:workmate/purchasing/domain/pur_op.dart';
import 'package:workmate/purchasing/domain/purchase_draft.dart';
import 'package:workmate/purchasing/sync/purchasing_sync.dart';

import '../../attendance/fakes.dart';
import '../domain/early_reason_test.dart' show onHold;
import '../domain/purchase_draft_test.dart' show linked;
import '../purchasing_fakes.dart';

/// The early-buy reason rides in the offline queue with the op (0124): a
/// purchase queued with no signal sends its reasons later, under the same op id.
void main() {
  late PurchasingDb db;
  late FakePurchasingRemote remote;
  late Directory dir;
  late PurchasingRepository repo;
  var ids = 0;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    db = await PurchasingDb.open(databaseFactoryFfi, inMemoryDatabasePath, singleInstance: false);
    remote = FakePurchasingRemote();
    dir = await Directory.systemTemp.createTemp('pur-early');
    ids = 0;
    repo = PurchasingRepository(
      db: db,
      remote: remote,
      device: FakeDevice(),
      scheduler: FakeScheduler(),
      currentUserId: () => 'u1',
      companyOf: (_) => 'o1',
      photoDir: () async => dir,
      sendNow: () async {},
      onBuyingOff: () async {},
      now: () => wednesday,
      newId: () => 'id${++ids}',
    );
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<PurchaseDraft> ready(List<DraftPurchaseLine> lines) async {
    final f = File('${dir.path}/r.jpg')..writeAsBytesSync([1, 2, 3]);
    return repo.newDraft(lines: lines).copyWith(receiptTotal: '500', photos: {'supplier_invoice_url': f.path});
  }

  test('a queued op keeps its reasons (and a plain one has none), the body is today\'s body', () async {
    final d = await ready([onHold(reason: ' Price ends Friday ')]);
    await repo.send(d);
    final op = (await db.sendable('u1')).single;
    expect(op.reasons, {'l1': 'Price ends Friday'});
    expect(op.purchase, purchaseBody(d));
    expect(op.purchase.toString(), isNot(contains('Price ends Friday')));
    // Reloaded from its stored JSON.
    expect(PurOp.fromMap(op.toMap()).reasons, {'l1': 'Price ends Friday'});
  });

  test('sending later hands the reasons to the server under the op minted at Send', () async {
    await repo.send(await ready([onHold(reason: 'Price ends Friday')]));
    final op = (await db.sendable('u1')).single;
    await PurchasingSync(db: db, remote: remote, now: () => wednesday).drain('u1');
    expect(remote.recordOps, [op.opId]);
    expect(remote.recordReasons, [
      {'l1': 'Price ends Friday'}
    ]);
  });

  test('a purchase with no reason sends none: the remote then calls plain pur_record', () async {
    await repo.send(await ready([linked(amount: '500')]));
    await PurchasingSync(db: db, remote: remote, now: () => wednesday).drain('u1');
    expect(remote.recordReasons, [<String, String>{}]);
  });

  test('a draft saved without a reason reloads without one, and its reason survives a save', () async {
    final d = await ready([onHold(reason: 'Price ends Friday')]);
    await repo.saveDraft(d);
    expect((await repo.drafts()).single.lines.single.earlyReason, 'Price ends Friday');
    await repo.saveDraft(d.copyWith(lines: [onHold()]));
    expect((await repo.drafts()).single.lines.single.earlyReason, '');
  });
}
