import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/attendance/ui/formats.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/domain/remote_request.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_failure.dart';
import 'package:workmate/requests/domain/request_models.dart';
import 'package:workmate/requests/domain/request_op.dart';
import 'package:workmate/requests/domain/request_status.dart';
import 'package:workmate/requests/easy/easy_controller.dart';
import 'package:workmate/requests/easy/easy_openers.dart';
import 'package:workmate/requests/list/requests_controller.dart';
import 'package:workmate/requests/requests_services.dart';
import 'package:workmate/requests/ui/requests_copy.dart';
import 'package:workmate/ui/theme.dart';

import '../domain/request_models_test.dart' show requestDoc;
import '../request_fakes.dart';

/// A fake whose send waits at a gate, so two quick taps meet an unfinished send.
class GatedApi extends FakeRequestsApi {
  Completer<void>? gate;

  @override
  Future<void> send(RequestDraft draft) async {
    final g = gate;
    if (g != null) await g.future;
    return super.send(draft);
  }
}

DraftLine pipeLine([String id = 'n1', String qty = '4']) => DraftLine.fromCatalog(id, pipe).copyWith(quantity: qty);
DraftLine drillLine([String id = 'n2', String qty = '1']) => DraftLine.fromCatalog(id, drill).copyWith(quantity: qty);

/// A request line of the server's shape, with the parts these tests change.
Map<String, dynamic> lineDoc(String id,
    {String name = 'Item', bool arranged = false, bool cancelled = false, bool urgent = false, bool conflict = false, num needed = 12}) {
  final d = scopeLineDoc(id, arranged: arranged, cancelled: cancelled);
  return {...d, 'description': name, 'urgent': urgent, 'has_conflict': conflict, 'needed': needed};
}

RemoteRequest reqOf({String id = 'r1', String status = 'submitted', bool mine = true, List<Map<String, dynamic>>? lines}) =>
    RemoteRequest.fromJson(requestDoc(id: id, status: status, mine: mine, lines: lines ?? [lineDoc('l1', name: 'PVC pipe'), lineDoc('l2', name: 'Drill')]));

RequestEntry received([RemoteRequest? r, List<RequestOp> pending = const []]) =>
    RequestEntry(state: SyncState.received, remote: r ?? reqOf(), pendingOps: pending);

RequestOp opOf(OpKind kind, {String id = 'op1', String? lineId, double? quantity, String? why}) => RequestOp(
      opId: id,
      workerId: 'w1',
      kind: kind,
      createdAt: DateTime.utc(2026, 10, 5),
      requestId: 'r1',
      lineId: lineId,
      body: {'quantity': ?quantity},
      lastError: why,
    );

/// A request the server refused: its submit failed for good.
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

void main() {
  late GatedApi api;
  late RequestsController list;
  late EasyRequestsController c;
  late RequestsServices services;
  late FakeItemPhotos photos;

  setUp(() {
    photos = FakeItemPhotos();
    SharedPreferences.setMockInitialValues({});
    api = GatedApi()..refs = const RequestReferences(destinations: [site, fence], teams: [masonry], catalog: [pipe, drill]);
    list = RequestsController(api: api, now: () => DateTime.utc(2026, 10, 6));
    addTearDown(list.dispose);
    services = RequestsServices(api: api, takePhoto: (_) async => '/raw/1.jpg');
  });

  Future<void> begin() async {
    c = EasyRequestsController(list: list, api: api, workerId: 'w1', timeInFolder: () async => null, photos: photos);
    addTearDown(c.dispose);
    await c.start();
  }

  /// A basket of [lines] going to [site] (unless [place] is false).
  Future<void> basketWith(List<DraftLine> lines, {bool place = true}) async {
    await begin();
    if (place) await c.chooseDeliverTo(site, null);
    for (final l in lines) {
      await c.putLine(l);
    }
  }

  Future<void> showEntries(List<RequestEntry> entries) async {
    api.view = RequestsView(entries: entries);
    await list.refresh();
  }

  Future<void> openApp(WidgetTester tester, Future<void> Function(BuildContext) go) async {
    tester.view.physicalSize = const Size(1200, 4800);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(),
      theme: workMateTheme(),
      home: Scaffold(
        body: Builder(
          builder: (ctx) => Center(child: TextButton(key: const Key('go'), onPressed: () => go(ctx), child: const Text('go'))),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('go')));
    await tester.pumpAndSettle();
  }

  Future<void> openTheBasket(WidgetTester tester) => openApp(tester, (ctx) => openBasket(ctx, c, list, services));
  Future<void> openTheTrack(WidgetTester tester, String key) => openApp(tester, (ctx) => openTrack(ctx, c, list, services, key));

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// Lets the Sent screen's wait run out (it gives up after 4 s).
  Future<void> waitOutSent(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  Finder inCard(String cardKey, String key) => find.descendant(of: find.byKey(Key(cardKey)), matching: find.byKey(Key(key)));

  testWidgets('Send twice queues one request', (tester) async {
    await basketWith([pipeLine()]);
    api.gate = Completer<void>();
    await openTheBasket(tester);
    await tester.tap(find.byKey(const Key('easy-send')));
    await tester.tap(find.byKey(const Key('easy-send')));
    await tester.pump();
    expect(api.sent, isEmpty, reason: 'the first send has not finished');
    api.gate!.complete();
    await tester.pumpAndSettle();
    expect(api.sent.length, 1, reason: 'a second tap queues nothing');
    expect(find.text('Sending to the office'), findsOneWidget, reason: 'the Sent screen replaced the basket');
    expect(find.text('Your basket'), findsNothing);
    await waitOutSent(tester);
  });

  testWidgets('Send blocked: each missing thing says its words; no project opens Deliver to', (tester) async {
    await begin();
    await openTheBasket(tester);
    // Nothing in the basket.
    await tapKey(tester, 'easy-send');
    expect(find.text('Add something to the basket first.'), findsOneWidget);
    expect(find.text('Which project?'), findsNothing);
    // An item but no project.
    await c.putLine(DraftLine.fromCatalog('n1', pipe));
    await tester.pumpAndSettle();
    await tapKey(tester, 'easy-send');
    expect(find.text('Choose where it goes.'), findsOneWidget);
    expect(find.text('Which project?'), findsOneWidget, reason: 'Deliver to opens by itself');
    await tapKey(tester, 'wm-sheet-close');
    expect(find.byKey(const Key('easy-deliver-card')), findsOneWidget);
    // A project but no amount.
    await c.chooseDeliverTo(site, null);
    await tester.pumpAndSettle();
    await tapKey(tester, 'easy-send');
    expect(find.text('Enter how many for each item.'), findsOneWidget);
    expect(find.byKey(const Key('easy-line-red-n1')), findsOneWidget, reason: 'the item is marked');
    // Any other problem says its plain words and marks the item.
    await c.putLine(pipeLine('n1', '2').copyWith(urgent: true));
    await tester.pumpAndSettle();
    await tapKey(tester, 'easy-send');
    expect(find.text(draftIssueText(DraftIssueKind.urgentNeedsReason)), findsOneWidget);
    expect(find.byKey(const Key('easy-line-red-n1')), findsOneWidget);
    expect(api.sent, isEmpty);
    // Fixed: the words go.
    await c.putLine(pipeLine('n1', '2'));
    await tester.pumpAndSettle();
    expect(find.text(draftIssueText(DraftIssueKind.urgentNeedsReason)), findsNothing);
    expect(find.byKey(const Key('easy-line-red-n1')), findsNothing);
  });

  testWidgets('basket items: tags, Edit, stepper; − at 1 is a bin', (tester) async {
    final a = pipeLine('a', '2').copyWith(urgent: true, urgentReason: 'Leak', neededBy: '2026-10-14', notes: 'Back gate', photos: ['/kept/p1.jpg', '/kept/p2.jpg']);
    await basketWith([a, drillLine('b')]);
    await openTheBasket(tester);
    expect(find.text('2 items in your basket'), findsOneWidget);
    expect(find.text('URGENT · by ${calendarDay('2026-10-14')}'), findsOneWidget);
    expect(find.text('2 photos'), findsOneWidget);
    expect(find.text('Note'), findsOneWidget);
    expect(find.text('PVC pipe'), findsOneWidget);
    expect(find.text('1/2 in · pc'), findsOneWidget);
    expect(find.text('cordless · pc · Tool'), findsOneWidget);
    // The stepper.
    await tester.tap(inCard('easy-line-a', 'easy-stepper-plus'));
    await tester.pumpAndSettle();
    expect(c.basket!.draft.lines.first.quantity, '3');
    await tester.tap(inCard('easy-line-a', 'easy-stepper-minus'));
    await tester.pumpAndSettle();
    await tester.tap(inCard('easy-line-a', 'easy-stepper-minus'));
    await tester.pumpAndSettle();
    expect(c.basket!.draft.lines.first.quantity, '1');
    expect(inCard('easy-line-a', 'easy-stepper-minus'), findsNothing);
    expect(inCard('easy-line-a', 'easy-stepper-bin'), findsOneWidget, reason: '− is a bin at 1');
    // With photos the bin asks first.
    await tester.tap(inCard('easy-line-a', 'easy-stepper-bin'));
    await tester.pumpAndSettle();
    expect(find.text('Remove this item?'), findsOneWidget);
    await tapKey(tester, 'easy-remove-keep');
    expect(c.basketCount, 2);
    // Without photos it goes at once, with Undo.
    await tester.tap(inCard('easy-line-b', 'easy-stepper-bin'));
    await tester.pumpAndSettle();
    expect(find.text('Remove this item?'), findsNothing);
    expect(c.basketCount, 1);
    expect(find.text('Removed Drill.'), findsOneWidget);
    await tapText(tester, 'Undo');
    expect(c.basketCount, 2);
    // Edit opens the item sheet.
    await tapKey(tester, 'easy-line-edit-a');
    expect(find.byKey(const Key('easy-save-item')), findsOneWidget);
    await tapKey(tester, 'wm-sheet-close');
    expect(find.byKey(const Key('easy-save-item')), findsNothing);
  });

  testWidgets("the basket and the tracking page show the item's own photo; a typed-in item its icon", (tester) async {
    const tee = CatalogItem(id: 'c4', kind: ItemKind.material, name: 'PVC tee', spec: '1/2 in', unit: 'pc', category: 'plumbing', coverPath: 'o/c4/p.jpg');
    api.refs = const RequestReferences(destinations: [site], teams: [], catalog: [pipe, tee]);
    photos.files['o/c4/p.jpg'] = File('assets/icon/workmate-icon-512.png');
    await basketWith([DraftLine.fromCatalog('n1', tee), const DraftLine(id: 'n2', kind: ItemKind.material, description: 'Odd thing', unit: 'pc', quantity: '1')]);
    await openApp(tester, (ctx) => openBasket(ctx, c, list, services));
    Finder photoIn(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(RawImage));
    await drawPhotos(tester);
    expect(photoIn('easy-line-n1'), findsOneWidget);
    expect(photoIn('easy-line-n2'), findsNothing);

    await showEntries([received(reqOf(lines: [{...lineDoc('l1', name: 'PVC tee'), 'catalog_item_id': 'c4'}, {...lineDoc('l2'), 'catalog_item_id': null}]))]);
    await openApp(tester, (ctx) => openTrack(ctx, c, list, services, 'r1'));
    await drawPhotos(tester);
    expect(photoIn('easy-line-l1'), findsOneWidget);
    expect(photoIn('easy-line-l2'), findsNothing);
  });

  testWidgets('Add more items opens the list and its View goes back to the basket; the note is saved', (tester) async {
    await basketWith([pipeLine()]);
    await openTheBasket(tester);
    await tapKey(tester, 'easy-add-more');
    expect(find.text('Everything'), findsOneWidget);
    expect(find.byKey(const Key('easy-basket-bar')), findsOneWidget);
    await tapKey(tester, 'easy-basket-view');
    expect(find.text('Your basket'), findsOneWidget);
    expect(find.text('Everything'), findsNothing);
    await tapKey(tester, 'easy-add-note-office');
    await tester.enterText(find.byKey(const Key('easy-note-sheet-field')), 'Back gate');
    await tapKey(tester, 'easy-note-sheet-save');
    expect(c.basket!.draft.note, 'Back gate');
    expect(find.text('Back gate'), findsOneWidget);
  });

  testWidgets('Sent: reached → Sent to the office!; queued → Saved on this phone; See my request follows it', (tester) async {
    // Reached: the list already shows the request the office has.
    await basketWith([pipeLine()]);
    await showEntries([received(reqOf(id: 'r9'))]);
    await openTheBasket(tester);
    await tapKey(tester, 'easy-send');
    expect(find.text('Sent to the office!'), findsOneWidget);
    expect(find.text('The office got your request. You can follow it in My requests.'), findsOneWidget);
    expect(find.text('Saved on this phone'), findsNothing);
    await tapKey(tester, 'easy-see-request');
    expect(find.text('My request'), findsOneWidget);
    expect(find.text('The office got it'), findsWidgets);
    await tapKey(tester, 'easy-track-back');
    expect(find.byKey(const Key('go')), findsOneWidget, reason: 'D3: Back from the request goes home, not back to Sent');
    expect(find.text('Sent to the office!'), findsNothing);
    expect(find.byKey(const Key('go')), findsOneWidget, reason: 'Back to home');
    expect(api.sent.length, 1);
  });

  testWidgets('Sent: still queued after the wait says Saved on this phone, and follows the queued request', (tester) async {
    await basketWith([pipeLine()]);
    final draft = c.basket!.draft;
    await showEntries([RequestEntry(state: SyncState.pending, draft: draft, pendingOps: [opOf(OpKind.submit)])]);
    await openTheBasket(tester);
    await tapKey(tester, 'easy-send');
    expect(find.text('Sending to the office'), findsOneWidget, reason: 'it waits first');
    await waitOutSent(tester);
    expect(find.text('Saved on this phone'), findsOneWidget);
    expect(find.text('No signal right now. It sends by itself when there is signal.'), findsOneWidget);
    expect(find.text('Sent to the office!'), findsNothing);
    await tapKey(tester, 'easy-see-request');
    expect(find.text('Waiting for signal'), findsOneWidget, reason: 'the queued request');
    expect(find.text('When there is signal'), findsOneWidget);
  });

  testWidgets('Sent: a request that lands while it waits turns into Sent to the office!', (tester) async {
    await basketWith([pipeLine()]);
    final draft = c.basket!.draft;
    await showEntries([RequestEntry(state: SyncState.pending, draft: draft, pendingOps: [opOf(OpKind.submit)])]);
    await openTheBasket(tester);
    await tapKey(tester, 'easy-send');
    expect(find.text('Sending to the office'), findsOneWidget);
    api.view = RequestsView(entries: [received(reqOf(id: 'r9'))]);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Sent to the office!'), findsOneWidget);
    // See my request follows the key the request landed under.
    await tapKey(tester, 'easy-see-request');
    expect(find.text('My request'), findsOneWidget);
    expect(find.text('Santos Townhouse · Main Contract'), findsOneWidget);
  });

  testWidgets('Save for later and Empty the basket', (tester) async {
    await basketWith([pipeLine(), drillLine()]);
    final id = c.basket!.draft.id;
    await openTheBasket(tester);
    await tapKey(tester, 'easy-save-later');
    expect(find.text("Saved for later. You'll find it in My requests."), findsOneWidget);
    expect(c.basket, isNull, reason: 'the basket empties');
    expect(api.savedDrafts.keys, contains(id), reason: 'the draft stays in My requests');
    expect(find.byKey(const Key('go')), findsOneWidget, reason: 'the page closed');
    expect(c.deliverTo, site, reason: 'the Deliver to choice stays');

    // Empty the basket: it asks, with the spec's words.
    await c.putLine(pipeLine('m1'));
    final id2 = c.basket!.draft.id;
    await tapKey(tester, 'go');
    await tapKey(tester, 'easy-empty-basket');
    expect(find.text('Empty the basket?'), findsOneWidget);
    expect(find.text('Everything in it is removed from this phone, photos too.'), findsOneWidget);
    await tapText(tester, 'Keep it');
    expect(c.basketCount, 1);
    expect(find.text('Your basket'), findsOneWidget);
    await tapKey(tester, 'easy-empty-basket');
    await tapText(tester, 'Empty it');
    expect(api.calls, contains('deleteDraft:$id2'));
    expect(c.basket, isNull);
    expect(find.byKey(const Key('go')), findsOneWidget);
  });

  testWidgets('Fix it on a closed project: the basket with the red box and Deliver to open', (tester) async {
    await begin();
    final d = RequestDraft(id: 'f1', createdAt: DateTime.utc(2026, 10, 5), destination: fence, lines: [pipeLine('x1')]);
    await showEntries([refused(d, RequestFailure.destinationClosed)]);
    await openTheTrack(tester, 'f1');
    expect(find.text('There is a problem'), findsOneWidget);
    expect(find.text(requestFailureCopy(RequestFailure.destinationClosed).english), findsOneWidget);
    await tapKey(tester, 'easy-fix-it');
    expect(api.calls, contains('returnToDrafts:f1'));
    expect(find.text('Your basket'), findsOneWidget);
    expect(find.text('My request'), findsNothing);
    expect(find.byKey(const Key('easy-fix-box')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('easy-fix-box')), matching: find.text(requestFailureCopy(RequestFailure.destinationClosed).english)), findsOneWidget);
    expect(find.text('Which project?'), findsOneWidget, reason: 'Deliver to opened by itself');
    expect(c.basket!.draft.id, 'f1');
    await tapKey(tester, 'wm-sheet-close');
    // Back from the basket goes home, not to the page it replaced.
    await tapKey(tester, 'easy-basket-back');
    expect(find.byKey(const Key('go')), findsOneWidget);
  });

  testWidgets('Fix it over a basket with items sets it aside and says so; a gone item shows Change it', (tester) async {
    await basketWith([drillLine('e1')]);
    final earlier = c.basket!.draft.id;
    final d = RequestDraft(id: 'f1', createdAt: DateTime.utc(2026, 10, 5), destination: site, lines: [pipeLine('x1'), DraftLine.fromCatalog('x2', pipe).copyWith(catalogItemId: 'gone', description: 'Old nail', quantity: '2')]);
    await showEntries([refused(d, RequestFailure.badCatalogItem)]);
    await openTheTrack(tester, 'f1');
    await tapKey(tester, 'easy-fix-it');
    expect(c.basket!.draft.id, 'f1');
    expect(find.text('Your earlier basket is kept in My requests.'), findsOneWidget);
    expect(api.savedDrafts.keys, contains(earlier));
    expect(find.byKey(const Key('easy-line-red-x2')), findsOneWidget);
    expect(find.byKey(const Key('easy-line-red-x1')), findsNothing);
    expect(find.text('No longer in the list'), findsOneWidget);
    expect(find.text('Which project?'), findsNothing, reason: 'badCatalogItem opens nothing');
    // Change it picks another item for the line (C13).
    await tapKey(tester, 'easy-gone-change-x2');
    expect(find.text('Pick the new item'), findsOneWidget);
    await tapKey(tester, 'easy-pick-c2');
    final line = c.basket!.draft.lines.firstWhere((l) => l.id == 'x2');
    expect(line.catalogItemId, 'c2');
    expect(line.description, 'Drill');
    expect(line.quantity, '2');
    expect(find.byKey(const Key('easy-line-red-x2')), findsNothing, reason: 'fixed');
  });

  testWidgets('Fix it for a closed project over a basket with items: the earlier-basket toast shows after Deliver to closes', (tester) async {
    await basketWith([drillLine('e1')]);
    final d = RequestDraft(id: 'f1', createdAt: DateTime.utc(2026, 10, 5), destination: fence, lines: [pipeLine('x1')]);
    await showEntries([refused(d, RequestFailure.destinationClosed)]);
    await openTheTrack(tester, 'f1');
    await tapKey(tester, 'easy-fix-it');
    expect(find.text('Which project?'), findsOneWidget);
    expect(find.text('Your earlier basket is kept in My requests.'), findsNothing, reason: 'it would be under the sheet');
    await tapKey(tester, 'wm-sheet-close');
    expect(find.text('Which project?'), findsNothing);
    expect(find.text('Your earlier basket is kept in My requests.'), findsOneWidget);
  });

  testWidgets('a gone item is judged by the basket\'s fresh catalogue, not the controller\'s older one', (tester) async {
    await begin();
    expect(c.refs!.catalog.any((x) => x.id == 'c1'), isTrue);
    api.refs = const RequestReferences(destinations: [site, fence], teams: [masonry], catalog: [drill]);
    final d = RequestDraft(id: 'f1', createdAt: DateTime.utc(2026, 10, 5), destination: site, lines: [pipeLine('x1')]);
    await showEntries([refused(d, RequestFailure.badCatalogItem)]);
    await openTheTrack(tester, 'f1');
    await tapKey(tester, 'easy-fix-it');
    expect(c.refs!.catalog.any((x) => x.id == 'c1'), isTrue, reason: 'the controller still has the old copy');
    expect(find.byKey(const Key('easy-line-red-x1')), findsOneWidget);
    expect(find.text('No longer in the list'), findsOneWidget);
    expect(find.byKey(const Key('easy-gone-change-x1')), findsOneWidget);
  });

  testWidgets('Fix it refused shows the toast and changes nothing', (tester) async {
    await begin();
    final d = RequestDraft(id: 'f1', createdAt: DateTime.utc(2026, 10, 5), destination: site, lines: [pipeLine('x1')]);
    await showEntries([refused(d, RequestFailure.incomplete)]);
    api.returnToDraftsResult = false;
    await openTheTrack(tester, 'f1');
    await tapKey(tester, 'easy-fix-it');
    expect(find.text("This request can't be changed now. Pull down to refresh."), findsOneWidget);
    expect(find.text('My request'), findsOneWidget, reason: 'still on the page');
    expect(find.text('Your basket'), findsNothing);
    expect(c.basket, isNull);
    expect(api.savedDrafts, isEmpty, reason: 'nothing duplicated');
  });

  testWidgets('the status card for each state; OK dismisses a refused change', (tester) async {
    await begin();
    final d = RequestDraft(id: 'f1', createdAt: DateTime.utc(2026, 10, 5), destination: site, lines: [pipeLine('x1')]);
    final q = RequestDraft(id: 'q1', createdAt: DateTime.utc(2026, 10, 5, 2), destination: site, lines: [pipeLine('x2')]);
    await showEntries([
      refused(d, RequestFailure.incomplete),
      RequestEntry(state: SyncState.failed, remote: reqOf(id: 'r2'), failedOps: [opOf(OpKind.quantity, lineId: 'l1', quantity: 5, why: RequestFailure.lineClosed.name)]),
      RequestEntry(state: SyncState.needsResolution, remote: reqOf(id: 'r3', lines: [lineDoc('l1', conflict: true)])),
      RequestEntry(state: SyncState.pending, draft: q, pendingOps: [opOf(OpKind.submit)]),
      RequestEntry(state: SyncState.cancelled, remote: reqOf(id: 'r5', status: 'cancelled', lines: [lineDoc('l1', cancelled: true)])),
      received(reqOf(id: 'r6')),
      received(reqOf(id: 'r7', lines: [lineDoc('l1', arranged: true), lineDoc('l2')])),
      received(reqOf(id: 'r8', lines: [lineDoc('l1', arranged: true), lineDoc('l2', arranged: true)])),
    ]);
    Future<void> show(String key) async {
      await openTheTrack(tester, key);
    }

    await show('f1');
    expect(find.text('There is a problem'), findsOneWidget);
    expect(find.byKey(const Key('easy-fix-it')), findsOneWidget);
    expect(find.byKey(const Key('easy-ok')), findsNothing);
    expect(find.text('Santos Townhouse · Main Contract'), findsOneWidget, reason: 'the work and project');

    await show('r2');
    expect(find.text('Something was not saved'), findsOneWidget);
    expect(find.text(requestFailureCopy(RequestFailure.lineClosed).english), findsOneWidget);
    expect(find.byKey(const Key('easy-fix-it')), findsNothing);
    await tapKey(tester, 'easy-ok');
    expect(api.calls, contains('dismiss:op1'), reason: 'OK dismisses the refused change');

    await show('r3');
    expect(find.text('The office is sorting it out'), findsWidgets);
    expect(find.text("You don't need to do anything."), findsOneWidget);
    expect(find.byKey(const Key('easy-fix-it')), findsNothing);
    expect(find.byKey(const Key('easy-ok')), findsNothing);

    await show('q1');
    expect(find.text('Waiting for signal'), findsOneWidget);
    expect(find.text("It sends by itself when there is signal. You don't need to do anything."), findsOneWidget);

    await show('r5');
    expect(find.text('Cancelled'), findsWidgets);
    expect(find.text('This request was cancelled.'), findsOneWidget);

    await show('r6');
    expect(find.text('The office got it'), findsWidgets);
    expect(find.text('Expected delivery: ${calendarDay('2026-10-14')}'), findsOneWidget);

    await show('r7');
    expect(find.text('Being arranged'), findsWidgets);

    await show('r8');
    expect(find.text('All arranged'), findsOneWidget);
    expect(find.byKey(const Key('easy-fix-it')), findsNothing);
  });

  testWidgets('the tracker steps', (tester) async {
    await begin();
    await showEntries([
      received(reqOf(id: 'r7', lines: [lineDoc('l1', arranged: true), lineDoc('l2')])),
      RequestEntry(
        state: SyncState.pending,
        draft: RequestDraft(id: 'q1', createdAt: DateTime.utc(2026, 10, 5, 2), destination: site, lines: [pipeLine('x2')]),
        pendingOps: [opOf(OpKind.submit)],
      ),
      RequestEntry(state: SyncState.cancelled, remote: reqOf(id: 'r5', status: 'cancelled', lines: [lineDoc('l1', cancelled: true)])),
    ]);
    await openTheTrack(tester, 'r7');
    final tracker = find.byKey(const Key('easy-tracker'));
    final sent = DateTime.utc(2026, 10, 5, 3);
    for (final t in ['Sent', '${dayMonth(sent)}, ${clockTime(sent)}', 'The office got it', 'Being arranged', '1 of 2 items arranged', 'Delivery', 'Expected ${calendarDay('2026-10-14')}']) {
      expect(find.descendant(of: tracker, matching: find.text(t)), findsOneWidget, reason: t);
    }
    await openTheTrack(tester, 'q1');
    for (final t in ['Saved on this phone', 'Sent', 'When there is signal', 'The office got it']) {
      expect(find.descendant(of: find.byKey(const Key('easy-tracker')), matching: find.text(t)), findsOneWidget, reason: t);
    }
    // A cancelled request has no tracker (it would read 0 of 0).
    await openTheTrack(tester, 'r5');
    expect(find.byKey(const Key('easy-tracker')), findsNothing);
    expect(find.text('This request was cancelled.'), findsOneWidget);
  });

  testWidgets("item change: Save calls changeQuantity; I don't need it anymore confirms, then cancelLine", (tester) async {
    await begin();
    await showEntries([
      received(reqOf(), [opOf(OpKind.quantity, id: 'pq', lineId: 'l2', quantity: 20)]),
    ]);
    await openTheTrack(tester, 'r1');
    expect(find.byKey(const Key('easy-change-l1')), findsOneWidget);
    // An item already waiting on a queued change starts from that amount.
    expect(find.text('Changing to 20 · waiting for signal'), findsOneWidget);
    await tapKey(tester, 'easy-change-l1');
    expect(find.text('How many do you still need?'), findsOneWidget);
    expect(find.text('If the office already bought some, they will sort it out.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('easy-stepper-field'))).controller!.text, '12');
    expect(find.byKey(const Key('easy-line-photo-u1/r1/ph1.jpg')), findsOneWidget, reason: "the item's photos show in the sheet");
    await tapKey(tester, 'easy-stepper-plus');
    await tapKey(tester, 'easy-change-save');
    expect(api.calls, contains('quantity:l1:13'));
    expect(find.text('How many do you still need?'), findsNothing, reason: 'the sheet closed');
    // The other item starts at its queued amount.
    await tapKey(tester, 'easy-change-l2');
    expect(tester.widget<TextField>(find.byKey(const Key('easy-stepper-field'))).controller!.text, '20');
    await tapKey(tester, 'wm-sheet-close');
    // Remove: asks first.
    await tapKey(tester, 'easy-change-l1');
    await tapKey(tester, 'easy-change-remove');
    expect(find.text('Remove PVC pipe from the request?'), findsOneWidget);
    await tapText(tester, 'Keep it');
    expect(api.calls.where((x) => x.startsWith('cancelLine')), isEmpty);
    expect(find.text('How many do you still need?'), findsOneWidget, reason: 'the sheet is still there');
    await tapKey(tester, 'easy-change-remove');
    await tapText(tester, 'Yes, remove it');
    expect(api.calls, contains('cancelLine:l1'));
    expect(find.text('How many do you still need?'), findsNothing);
  });

  testWidgets('Change is hidden where a cancel is pending or the line is cancelled', (tester) async {
    await begin();
    await showEntries([
      received(reqOf(lines: [lineDoc('l1', name: 'PVC pipe'), lineDoc('l2', name: 'Drill'), lineDoc('l3', name: 'Nails', cancelled: true)]), [opOf(OpKind.cancelLine, lineId: 'l2')]),
    ]);
    await openTheTrack(tester, 'r1');
    expect(find.byKey(const Key('easy-change-l1')), findsOneWidget);
    expect(find.byKey(const Key('easy-change-l2')), findsNothing, reason: 'its cancel is waiting for signal');
    expect(find.byKey(const Key('easy-change-l3')), findsNothing, reason: 'cancelled');
    expect(find.text('Removed'), findsNWidgets(2));
  });

  testWidgets('Cancel the whole request confirms, then cancelRequest; hidden when it cannot be cancelled', (tester) async {
    await begin();
    await showEntries([
      received(reqOf(id: 'r1')),
      received(reqOf(id: 'r2'), [opOf(OpKind.cancelRequest)]),
      RequestEntry(state: SyncState.cancelled, remote: reqOf(id: 'r3', status: 'cancelled', lines: [lineDoc('l1', cancelled: true)])),
    ]);
    await openTheTrack(tester, 'r1');
    await tester.scrollUntilVisible(find.byKey(const Key('easy-cancel-request')), 300, scrollable: find.byType(Scrollable).first);
    await tapKey(tester, 'easy-cancel-request');
    expect(find.text('Cancel the whole request?'), findsOneWidget);
    expect(find.text('Every item still open is cancelled. The office is told.'), findsOneWidget);
    await tapText(tester, 'Keep it');
    expect(api.calls.where((x) => x.startsWith('cancelRequest')), isEmpty);
    await tapKey(tester, 'easy-cancel-request');
    await tapText(tester, 'Cancel the request');
    expect(api.calls, contains('cancelRequest:r1'));
    await openTheTrack(tester, 'r2');
    expect(find.byKey(const Key('easy-cancel-request')), findsNothing, reason: 'a cancel is already waiting');
    await openTheTrack(tester, 'r3');
    expect(find.byKey(const Key('easy-cancel-request')), findsNothing, reason: 'nothing open');
  });

  testWidgets("a team member's request: name line, no Change, no cancel; the note shows", (tester) async {
    await begin();
    await showEntries([received(reqOf(mine: false))]);
    await openTheTrack(tester, 'r1');
    expect(find.text("Juan dela Cruz's request"), findsOneWidget);
    expect(find.byKey(const Key('easy-change-l1')), findsNothing);
    expect(find.byKey(const Key('easy-cancel-request')), findsNothing);
    expect(find.text('PVC pipe'), findsOneWidget);
    // Their own request shows no name line, and the note.
    await showEntries([received()]);
    await openTheTrack(tester, 'r1');
    expect(find.text("Juan dela Cruz's request"), findsNothing);
    expect(find.text('Your note'), findsOneWidget);
    expect(find.text('Back gate'), findsOneWidget);
  });

  testWidgets('easyOpenEntry: a draft becomes the basket (an earlier basket is kept); anything else opens the page', (tester) async {
    await basketWith([drillLine('e1')]);
    final earlier = c.basket!.draft.id;
    final d = RequestDraft(id: 'dd', createdAt: DateTime.utc(2026, 10, 4), destination: site, lines: [pipeLine('x1')]);
    api.savedDrafts['dd'] = d;
    await list.refresh();
    final draftEntry = list.entry('dd')!;
    await openApp(tester, (ctx) => easyOpenEntry(ctx, c, list, services, draftEntry));
    expect(find.text('Your basket'), findsOneWidget);
    expect(c.basket!.draft.id, 'dd');
    expect(find.text('Your earlier basket is kept in My requests.'), findsOneWidget);
    expect(api.savedDrafts.keys, contains(earlier));
    await showEntries([received()]);
    await openApp(tester, (ctx) => easyOpenEntry(ctx, c, list, services, list.entry('r1')!));
    expect(find.text('My request'), findsOneWidget);
  });

  testWidgets('Sent: Back to home goes home', (tester) async {
    await basketWith([pipeLine()]);
    await showEntries([received(reqOf(id: 'r9'))]);
    await openTheBasket(tester);
    await tapKey(tester, 'easy-send');
    await tapKey(tester, 'easy-back-home');
    expect(find.byKey(const Key('go')), findsOneWidget);
  });

  testWidgets('F2: a refused request on the Sent screen gives the reason in words, not "Tap to fix"', (tester) async {
    await basketWith([pipeLine()]);
    final draft = c.basket!.draft;
    await showEntries([refused(draft, RequestFailure.destinationClosed)]);
    await openTheBasket(tester);
    await tapKey(tester, 'easy-send');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('There is a problem'), findsOneWidget);
    expect(find.text(requestFailureCopy(RequestFailure.destinationClosed).english), findsOneWidget);
    expect(find.text('The office could not take it. Tap to fix.'), findsNothing);
    // See my request opens the page that has Fix it.
    await tapKey(tester, 'easy-see-request');
    expect(find.text('My request'), findsOneWidget);
    expect(find.text('Fix it'), findsWidgets);
  });

  testWidgets('D4: an empty basket has no Save for later and no Empty the basket', (tester) async {
    await begin();
    await c.chooseDeliverTo(site, null);
    await openTheBasket(tester);
    expect(find.text('Add more items'), findsOneWidget);
    expect(find.byKey(const Key('easy-save-later')), findsNothing);
    expect(find.byKey(const Key('easy-empty-basket')), findsNothing);
    await c.putLine(pipeLine());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('easy-save-later')), findsOneWidget);
    expect(find.byKey(const Key('easy-empty-basket')), findsOneWidget);
  });

  testWidgets('F3: the basket says when its project has closed, and the card still opens Deliver to', (tester) async {
    await basketWith([pipeLine()]);
    api.refs = const RequestReferences(destinations: [fence], teams: [masonry], catalog: [pipe, drill]);
    await c.basket!.load();
    await openTheBasket(tester);
    expect(find.byKey(const Key('easy-deliver-red')), findsOneWidget);
    expect(find.text(requestFailureCopy(RequestFailure.destinationClosed).english), findsOneWidget);
    await tapKey(tester, 'easy-deliver-card');
    expect(find.text('Which project?'), findsOneWidget);
  });

  testWidgets('F5: a team basket says its team in the basket too while no team list has loaded', (tester) async {
    await api.saveDraft(RequestDraft(
      id: 'd-team',
      createdAt: DateTime.utc(2026, 10, 1),
      destination: site,
      teamId: 't1',
      teamName: 'Masonry A',
      lines: [pipeLine()],
    ));
    api.refsError = const SocketException('down');
    await begin();
    await openTheBasket(tester);
    expect(c.team, isNull);
    expect(find.text('Main Contract · Masonry A'), findsOneWidget);
  });
}
