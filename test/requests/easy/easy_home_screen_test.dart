import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/attendance/ui/formats.dart';
import 'package:workmate/history/ui/find_previous_screen.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_failure.dart';
import 'package:workmate/requests/domain/request_models.dart';
import 'package:workmate/requests/domain/request_status.dart';
import 'package:workmate/requests/easy/easy_controller.dart';
import 'package:workmate/requests/easy/easy_home_screen.dart';
import 'package:workmate/requests/easy/easy_item_list_screen.dart';
import 'package:workmate/requests/easy/easy_widgets.dart';
import 'package:workmate/requests/list/requests_controller.dart';
import 'package:workmate/requests/requests_services.dart';
import 'package:workmate/requests/ui/requests_copy.dart';
import 'package:workmate/ui/theme.dart';

import '../../history/history_fakes.dart';
import '../request_fakes.dart';
import 'easy_basket_track_test.dart' show lineDoc, refused, reqOf, received;
import 'easy_rules_test.dart' show cement;
import 'type_tiles_test.dart' show realCatalog, realTypes;

// Manila 15 Dec 2026, 9:00.
final morning = DateTime.utc(2026, 12, 15, 1);

void main() {
  late FakeRequestsApi api;
  late RequestsController list;
  late EasyRequestsController c;
  late FakeItemPhotos photos;

  setUp(() {
    photos = FakeItemPhotos();
    SharedPreferences.setMockInitialValues({});
    api = FakeRequestsApi()..refs = const RequestReferences(destinations: [site, fence], teams: [masonry], catalog: [pipe, drill, elbow]);
    list = RequestsController(api: api, now: () => morning);
    addTearDown(list.dispose);
  });

  Future<void> begin() async {
    c = EasyRequestsController(list: list, api: api, workerId: 'w1', timeInFolder: () async => null, photos: photos);
    addTearDown(c.dispose);
    await c.start();
  }

  Future<void> show(WidgetTester tester, {List<RequestEntry>? entries, FakeHistoryApi? history, DateTime? now, Size? size}) async {
    final logical = size;
    if (entries != null) api.view = RequestsView(entries: entries);
    await begin();
    await list.refresh();
    tester.view.physicalSize = logical == null ? const Size(1200, 7200) : Size(logical.width * 3, 7200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(
        body: EasyHomeScreen(
          controller: c,
          list: list,
          services: RequestsServices(api: api, history: history),
          now: () => now ?? morning,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  /// Two taps with no frame between them.
  void twice(WidgetTester tester, Finder f) {
    final ink = tester.widget<Widget>(f) is InkWell ? f : find.descendant(of: f, matching: find.byType(InkWell));
    final tap = tester.widget<InkWell>(ink).onTap!;
    tap();
    tap();
  }

  RequestDraft draftTo(String id, Destination d, {DateTime? at}) => RequestDraft(id: id, createdAt: at ?? DateTime.utc(2026, 12, 14), destination: d);

  testWidgets('the top is a plain title and one line, like the other tabs', (tester) async {
    await show(tester);
    expect(find.text('Requests'), findsOneWidget);
    expect(find.text('Materials and tools for your projects.'), findsOneWidget);
    expect(find.textContaining('Good morning'), findsNothing, reason: 'Home greets, not this tab');
  });

  testWidgets('Deliver to shows project, work · team and Change; with none: Choose a project', (tester) async {
    await show(tester);
    expect(find.text('Deliver to'), findsOneWidget);
    expect(find.text('Choose a project'), findsOneWidget);
    expect(find.text('Where should it go?'), findsOneWidget);
    await c.chooseDeliverTo(site, masonry);
    await tester.pumpAndSettle();
    expect(find.text('Santos Townhouse'), findsOneWidget);
    expect(find.text('Main Contract · Masonry A'), findsOneWidget);
    expect(find.text('Change'), findsOneWidget);
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Which project?'), findsOneWidget, reason: 'the Deliver to sheet');
  });

  testWidgets('type tiles come from the catalogue; a tile opens its list', (tester) async {
    await show(tester);
    expect(find.text('What do you need?'), findsOneWidget);
    expect(find.byKey(const Key('easy-tile-plumbing')), findsOneWidget);
    expect(find.byKey(const Key('easy-tile-tools')), findsOneWidget);
    await tapKey(tester, 'easy-tile-plumbing');
    expect(find.byType(EasyItemListScreen), findsOneWidget);
    expect(find.text('PVC elbow'), findsOneWidget);
    expect(find.text('Drill'), findsNothing, reason: 'only that type');
  });

  testWidgets("the office's real types: the pictures of a row line up, and every type can be reached", (tester) async {
    api.refs = RequestReferences(destinations: const [site], teams: const [], catalog: realCatalog());
    await show(tester, size: const Size(393, 851));
    double pictureTop(String tile) => tester.getRect(find.descendant(of: find.byKey(Key('easy-tile-$tile')), matching: find.byType(PictureTile))).top;
    // One-word names beside two-line names.
    expect({for (final t in ['kitchen accessories', 'aluminum profile', 'handles & knobs', 'boards']) pictureTop(t)}, hasLength(1));
    expect({for (final t in ['furniture fittings', 'lights', 'office partition', 'more']) pictureTop(t)}, hasLength(1));
    expect(find.byKey(const Key('easy-tile-screws')), findsNothing);

    await tapKey(tester, 'easy-tile-more');
    for (final (type, _) in realTypes) {
      expect(find.byKey(Key('easy-tile-${type.toLowerCase()}')), findsOneWidget);
    }
    expect(find.text('Fewer types'), findsOneWidget);
    expect(find.text('More types'), findsNothing);
    await tapKey(tester, 'easy-tile-screws');
    expect(find.byType(EasyItemListScreen), findsOneWidget);
    expect(find.text('Screws item'), findsWidgets);
    await tapKey(tester, 'easy-list-back');
    await tapKey(tester, 'easy-tile-more');
    expect(find.byKey(const Key('easy-tile-screws')), findsNothing);
    expect(find.text('More types'), findsOneWidget);
  });

  testWidgets('few types: no More types', (tester) async {
    await show(tester);
    expect(find.byKey(const Key('easy-tile-more')), findsNothing);
  });

  testWidgets('the search bar opens the list with the keyboard up', (tester) async {
    await show(tester);
    expect(find.text('Search boards, hinges, lights…'), findsOneWidget);
    await tapKey(tester, 'easy-home-search');
    expect(find.byType(EasyItemListScreen), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('easy-search'))).autofocus, isTrue);
  });

  testWidgets('a quick double tap opens a list once', (tester) async {
    await show(tester);
    // Both taps arrive before the first route has appeared.
    twice(tester, find.byKey(const Key('easy-tile-plumbing')));
    await tester.pumpAndSettle();
    expect(find.byType(EasyItemListScreen), findsOneWidget);
    await tapKey(tester, 'easy-list-back');
    await tester.pumpAndSettle();
    twice(tester, find.byKey(const Key('easy-home-search')));
    await tester.pumpAndSettle();
    expect(find.byType(EasyItemListScreen), findsOneWidget);
    await tapKey(tester, 'easy-list-back');
    await tester.pumpAndSettle();
    expect(find.byType(EasyItemListScreen), findsNothing, reason: 'one back leaves it');
  });

  testWidgets('the red card counts what needs the worker and opens the first', (tester) async {
    final older = refused(draftTo('d1', site, at: DateTime.utc(2026, 12, 10)), RequestFailure.destinationClosed);
    final newer = refused(draftTo('d2', fence, at: DateTime.utc(2026, 12, 12)), RequestFailure.destinationClosed);
    await show(tester, entries: [older, newer, received()]);
    expect(find.text('2 requests need you'), findsOneWidget);
    expect(find.text('Tap here to see'), findsOneWidget);
    await tester.tap(find.byKey(const Key('easy-red-card')));
    await tester.pumpAndSettle();
    expect(find.text('My request'), findsOneWidget);
    expect(find.textContaining('AW-03 Fence'), findsWidgets, reason: 'the newest refused one, as the list orders them');
  });

  testWidgets('no red card when nothing needs the worker; one says 1 request', (tester) async {
    await show(tester, entries: [received()]);
    expect(find.byKey(const Key('easy-red-card')), findsNothing);
    api.view = RequestsView(entries: [refused(draftTo('d1', site), RequestFailure.destinationClosed)]);
    await list.refresh();
    await tester.pumpAndSettle();
    expect(find.text('1 request needs you'), findsOneWidget);
  });

  testWidgets('Ask again: up to 6 cards with Last time; See all only with history', (tester) async {
    final items = [
      for (var i = 1; i <= 8; i++) CatalogItem(id: 'a$i', kind: ItemKind.material, name: 'Thing $i', spec: '', unit: 'pc', category: 'misc'),
    ];
    api.refs = RequestReferences(destinations: const [site, fence], teams: const [masonry], catalog: items);
    final lines = [for (var i = 1; i <= 8; i++) {...lineDoc('l$i', name: 'Thing $i'), 'catalog_item_id': 'a$i', 'position': i}];
    final entries = [RequestEntry(state: SyncState.received, remote: reqOf(lines: lines))];
    await show(tester, entries: entries);
    expect(find.text('Things you asked for before'), findsOneWidget);
    for (var i = 1; i <= 6; i++) {
      expect(find.byKey(Key('easy-ask-a$i')), findsOneWidget);
    }
    expect(find.byKey(const Key('easy-ask-a7')), findsNothing);
    expect(find.text('Last time: 12 pc'), findsNWidgets(6));
    expect(find.byKey(const Key('easy-ask-see-all')), findsNothing, reason: 'no history on this phone');

    await tester.tap(find.byKey(const Key('easy-ask-a1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Add to basket'), findsWidgets, reason: 'the item sheet, for that item');
    expect(find.text('Thing 1'), findsWidgets);
  });

  testWidgets("an Ask again card shows the item's own photo, or its icon", (tester) async {
    photos.files['o/a1/p.jpg'] = File('assets/icon/workmate-icon-512.png');
    api.refs = const RequestReferences(destinations: [site], teams: [], catalog: [
      CatalogItem(id: 'a1', kind: ItemKind.material, name: 'Thing 1', spec: '', unit: 'pc', category: 'misc', coverPath: 'o/a1/p.jpg'),
      CatalogItem(id: 'a2', kind: ItemKind.material, name: 'Thing 2', spec: '', unit: 'pc', category: 'misc'),
    ]);
    final lines = [for (var i = 1; i <= 2; i++) {...lineDoc('l$i', name: 'Thing $i'), 'catalog_item_id': 'a$i', 'position': i}];
    await show(tester, entries: [RequestEntry(state: SyncState.received, remote: reqOf(lines: lines))]);
    Finder photoIn(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(RawImage));
    await drawPhotos(tester);
    expect(photoIn('easy-ask-a1'), findsOneWidget);
    expect(photoIn('easy-ask-a2'), findsNothing);
  });

  testWidgets('on a 360 dp phone the next Ask again card peeks in; the title has See all', (tester) async {
    final items = [for (var i = 1; i <= 4; i++) CatalogItem(id: 'a$i', kind: ItemKind.material, name: 'Thing $i', spec: '', unit: 'pc', category: 'misc')];
    api.refs = RequestReferences(destinations: const [site, fence], teams: const [masonry], catalog: items);
    final lines = [for (var i = 1; i <= 4; i++) {...lineDoc('l$i', name: 'Thing $i'), 'catalog_item_id': 'a$i', 'position': i}];
    await show(tester, entries: [RequestEntry(state: SyncState.received, remote: reqOf(lines: lines))], history: FakeHistoryApi(), size: const Size(360, 800));
    final viewport = tester.getSize(find.byType(MaterialApp)).width;
    expect(viewport, 360);
    var peeks = 0;
    for (var i = 1; i <= 4; i++) {
      final r = tester.getRect(find.byKey(Key('easy-ask-a$i')));
      if (r.left < 360 && r.right > 360) peeks++;
    }
    expect(peeks, 1, reason: 'one card starts inside the screen and ends past its right edge');
    expect(tester.getSize(find.byKey(const Key('easy-ask-see-all-title'))).height, greaterThanOrEqualTo(48));
    await tester.tap(find.byKey(const Key('easy-ask-see-all-title')));
    await tester.pumpAndSettle();
    expect(find.byType(FindPreviousScreen), findsOneWidget);
  });

  testWidgets('nothing to ask again: no section at all, even with history on the phone', (tester) async {
    // Typed-in items and cancelled ones cannot be asked again.
    final lines = [
      {...lineDoc('l1', name: 'Cement'), 'catalog_item_id': null},
      {...lineDoc('l2', name: 'PVC pipe', cancelled: true), 'catalog_item_id': 'c1'},
    ];
    await show(tester, entries: [received(reqOf(lines: lines))], history: FakeHistoryApi());
    expect(find.text('Things you asked for before'), findsNothing);
    expect(find.text('See all'), findsNothing);
  });

  testWidgets('See all opens Find previous', (tester) async {
    final lines = [{...lineDoc('l1', name: 'PVC pipe'), 'catalog_item_id': 'c1'}];
    await show(tester, entries: [received(reqOf(lines: lines))], history: FakeHistoryApi());
    expect(find.text('See all'), findsNWidgets(2), reason: 'the title button and the card');
    await tester.tap(find.byKey(const Key('easy-ask-see-all')));
    await tester.pumpAndSettle();
    expect(find.byType(FindPreviousScreen), findsOneWidget);
  });

  testWidgets("My requests: each state's pill, bar and line; a team member's says <Name>'s request", (tester) async {
    final draft = RequestEntry(state: SyncState.draft, draft: draftTo('dr', site).copyWith(lines: [DraftLine.fromCatalog('n1', pipe)]));
    final problem = refused(draftTo('pr', fence, at: DateTime.utc(2026, 12, 13)), RequestFailure.destinationClosed);
    final waiting = RequestEntry(state: SyncState.pending, draft: draftTo('wt', site, at: DateTime.utc(2026, 12, 12)));
    final got = received(reqOf(id: 'r-got', lines: [lineDoc('g1', name: 'Pipe')]));
    final team = RequestEntry(state: SyncState.received, remote: reqOf(id: 'r-team', mine: false, lines: [lineDoc('t1', name: 'Pipe')]));
    await show(tester, entries: [draft, problem, waiting, got, team]);
    // Each card: pill and line.
    for (final (key, pill, line) in [
      ('dr', 'Draft', 'Not sent yet · tap to finish'),
      ('pr', 'Problem', 'The office could not take it. Tap to fix.'),
      ('wt', 'Waiting', 'Waiting for signal. It sends by itself.'),
      ('r-got', 'Received', 'The office got it'),
    ]) {
      final card = find.byKey(Key('easy-req-$key'));
      expect(card, findsOneWidget, reason: key);
      expect(find.descendant(of: card, matching: find.text(pill)), findsOneWidget, reason: key);
      expect(find.descendant(of: card, matching: find.text(line)), findsOneWidget, reason: key);
    }
    expect(find.descendant(of: find.byKey(const Key('easy-req-dr')), matching: find.byType(EasyBar4)), findsNothing, reason: 'a draft has no bar');
    expect(find.descendant(of: find.byKey(const Key('easy-req-wt')), matching: find.byType(EasyBar4)), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('easy-req-r-got')), matching: find.byType(EasyBar4)), findsOneWidget);
    expect(find.text('Santos Townhouse'), findsWidgets);
    expect(find.text("Juan's request"), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('easy-req-r-got')), matching: find.textContaining("'s request")), findsNothing);
    // The problem comes first, the received ones last.
    double y(String k) => tester.getTopLeft(find.byKey(Key('easy-req-$k'))).dy;
    expect(y('pr'), lessThan(y('dr')));
    expect(y('dr'), lessThan(y('wt')));
    expect(y('wt'), lessThan(y('r-got')));
    // A tap opens the request.
    await tester.tap(find.byKey(const Key('easy-req-r-got')));
    await tester.pumpAndSettle();
    expect(find.text('My request'), findsOneWidget);
  });

  testWidgets('My requests filter: All, Not sent, Sent, Cancelled, each with its count', (tester) async {
    final entries = [
      for (var i = 1; i <= 2; i++) RequestEntry(state: SyncState.draft, draft: draftTo('d$i', site).copyWith(lines: [DraftLine.fromCatalog('n$i', pipe)])),
      received(reqOf(id: 'r1')),
      for (var i = 1; i <= 3; i++) RequestEntry(state: SyncState.cancelled, remote: reqOf(id: 'x$i', status: 'cancelled')),
    ];
    await show(tester, entries: entries, size: const Size(360, 800));
    void expectCards(Set<String> keys) {
      for (final k in ['d1', 'd2', 'r1', 'x1', 'x2', 'x3']) {
        expect(find.byKey(Key('easy-req-$k')), keys.contains(k) ? findsOneWidget : findsNothing, reason: k);
      }
    }

    for (final (name, label, count) in [('all', 'All', '6'), ('notSent', 'Not sent', '2'), ('sent', 'Sent', '1'), ('cancelled', 'Cancelled', '3')]) {
      final button = find.byKey(Key('easy-filter-$name'));
      expect(find.descendant(of: button, matching: find.text(label)), findsOneWidget);
      expect(find.descendant(of: button, matching: find.text(count)), findsOneWidget, reason: label);
      final r = tester.getRect(button);
      expect(r.height, greaterThanOrEqualTo(48));
      expect(r.left >= 0 && r.right <= 360, isTrue, reason: 'never only a swipe away');
    }
    expectCards({'d1', 'd2', 'r1', 'x1', 'x2', 'x3'});
    await tapKey(tester, 'easy-filter-sent');
    expectCards({'r1'});
    await tapKey(tester, 'easy-filter-cancelled');
    expectCards({'x1', 'x2', 'x3'});
    await tapKey(tester, 'easy-filter-notSent');
    expectCards({'d1', 'd2'});

    // The last one of the group goes: the page says so instead of going blank.
    api.view = RequestsView(entries: [entries[2], entries[3]]);
    await list.refresh();
    await tester.pumpAndSettle();
    expectCards({});
    expect(find.text('No requests here.'), findsOneWidget);
    await tapKey(tester, 'easy-filter-all');
    expectCards({'r1', 'x1'});
    expect(find.text('No requests here.'), findsNothing);
  });

  for (final letters in [1.0, 1.3, 2.0]) {
    testWidgets('a narrow phone with letters x$letters: no type name breaks inside a word, the filter buttons stay one height', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = letters;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      api.refs = RequestReferences(destinations: const [site], teams: const [], catalog: realCatalog());
      final draft = RequestEntry(state: SyncState.draft, draft: draftTo('d1', site).copyWith(lines: [DraftLine.fromCatalog('n1', pipe)]));
      await show(tester, entries: [draft, received(reqOf(id: 'r1'))], size: const Size(360, 800));
      await tester.ensureVisible(find.byKey(const Key('easy-tile-more')));
      await tester.pumpAndSettle();
      await tapKey(tester, 'easy-tile-more');
      for (final (type, _) in realTypes) {
        final name = tester.renderObject<RenderParagraph>(
            find.descendant(of: find.byKey(Key('easy-tile-${type.toLowerCase()}')), matching: find.descendant(of: find.text(type), matching: find.byType(RichText))));
        for (final word in type.split(' ')) {
          final at = type.indexOf(word);
          final lines = {for (final b in name.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + word.length))) b.top.round()};
          expect(lines, hasLength(1), reason: '$word in $type');
        }
        expect(name.didExceedMaxLines, isFalse, reason: type);
      }
      expect({for (final f in ['all', 'notSent', 'sent', 'cancelled']) tester.getSize(find.byKey(Key('easy-filter-$f'))).height}, hasLength(1));
    });
  }

  for (final (letters, under) in [(1.0, false), (1.3, true), (2.0, true)]) {
    testWidgets('letters x$letters: the status label is ${under ? 'under' : 'beside'} the project name', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = letters;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final checking = RequestEntry(state: SyncState.needsResolution, remote: reqOf(id: 'r1', lines: [lineDoc('l1', conflict: true)]));
      await show(tester, entries: [checking], size: const Size(360, 800));
      final card = find.byKey(const Key('easy-req-r1'));
      final name = tester.getRect(find.descendant(of: card, matching: find.text('Santos Townhouse')));
      final label = tester.getRect(find.descendant(of: card, matching: find.byType(EasyPill)));
      expect(label.top >= name.bottom, under);
      expect(label.left >= name.right, !under);
    });
  }

  testWidgets('one kind of request needs no filter', (tester) async {
    await show(tester, entries: [received(reqOf(id: 'r1')), received(reqOf(id: 'r2'))]);
    expect(find.byKey(const Key('easy-filter-all')), findsNothing);
    expect(find.byKey(const Key('easy-req-r2')), findsOneWidget);
  });

  testWidgets('a draft opens as the basket', (tester) async {
    api.savedDrafts['dr'] = draftTo('dr', site).copyWith(lines: [DraftLine.fromCatalog('n1', pipe).copyWith(quantity: '2')]);
    await show(tester);
    await tester.tap(find.byKey(const Key('easy-req-dr')));
    await tester.pumpAndSettle();
    expect(find.text('Your basket'), findsOneWidget);
  });

  testWidgets('offline with a saved list: the no-signal line', (tester) async {
    final saved = DateTime.utc(2026, 12, 14, 2, 5);
    api.view = RequestsView(entries: [received()], fetchedAt: saved, fromCache: true, error: Exception('offline'));
    await show(tester);
    expect(find.text('No signal. Showing what this phone saved on ${dayMonth(saved)}, ${clockTime(saved)}.'), findsOneWidget);
    expect(find.byKey(const Key('easy-req-r1')), findsOneWidget, reason: 'the saved list still shows');
  });

  testWidgets('offline with nothing saved: today failure text in English', (tester) async {
    api.viewError = Exception('offline');
    await show(tester);
    final words = requestFailureCopy(list.failure!).english;
    expect(find.text(words), findsOneWidget);
    expect(find.textContaining('No signal. Showing'), findsNothing);
  });

  testWidgets('references unavailable with nothing saved: the English failure line, no tiles, no crash', (tester) async {
    api.refsError = Exception('offline');
    await show(tester);
    expect(c.refs, isNull);
    final words = requestFailureCopy(c.refsFailure!).english;
    expect(find.text(words), findsOneWidget);
    expect(find.byKey(const Key('easy-home-search')), findsNothing);
    expect(find.byKey(const Key('easy-tile-plumbing')), findsNothing);
    expect(find.text('What do you need?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no requests: Nothing here yet…', (tester) async {
    await show(tester);
    expect(find.text('Nothing here yet. Tap a type or search to ask for materials or tools.'), findsOneWidget);
  });

  testWidgets('the basket bar shows the count and opens the basket', (tester) async {
    await show(tester);
    expect(find.byKey(const Key('easy-basket-bar')), findsNothing);
    await c.chooseDeliverTo(site, null);
    await c.putLine(DraftLine.fromCatalog('n1', pipe).copyWith(quantity: '2'));
    await c.putLine(DraftLine.fromCatalog('n2', drill).copyWith(quantity: '1'));
    await tester.pumpAndSettle();
    expect(find.text('2 items in your basket'), findsOneWidget);
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(find.text('Your basket'), findsOneWidget);
  });

  testWidgets('pull to refresh reads the list and the references again', (tester) async {
    await show(tester);
    final reads = api.viewReads;
    api.refs = const RequestReferences(destinations: [site], teams: [], catalog: [cement]);
    // The phone is drawn at 3x here, so the pull is long.
    await tester.dragFrom(const Offset(200, 50), const Offset(0, 900));

    await tester.pumpAndSettle();
    expect(api.viewReads, greaterThan(reads));
    expect(c.refs!.catalog, [cement]);
  });

  testWidgets('D2: the toast after Ask again floats above the basket bar, so View stays tappable', (tester) async {
    final items = [
      for (var i = 1; i <= 3; i++) CatalogItem(id: 'a$i', kind: ItemKind.material, name: 'Thing $i', spec: '', unit: 'pc', category: 'misc'),
    ];
    api.refs = RequestReferences(destinations: const [site, fence], teams: const [masonry], catalog: items);
    final lines = [for (var i = 1; i <= 3; i++) {...lineDoc('l$i', name: 'Thing $i'), 'catalog_item_id': 'a$i', 'position': i}];
    await show(tester, entries: [RequestEntry(state: SyncState.received, remote: reqOf(lines: lines))]);
    await c.chooseDeliverTo(site, null);
    await c.putLine(DraftLine.fromCatalog('n1', pipe).copyWith(quantity: '2'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('easy-basket-bar')), findsOneWidget);

    await tester.tap(find.byKey(const Key('easy-ask-a1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('easy-add-to-basket')));
    await tester.pumpAndSettle();
    expect(find.text('Thing 1 is in your basket.'), findsOneWidget, reason: 'the toast is showing');

    final toast = tester.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);
    final view = tester.getRect(find.byKey(const Key('easy-basket-view')));
    expect(toast.overlaps(view), isFalse, reason: 'the toast must not cover View $toast $view');
    await tester.tap(find.byKey(const Key('easy-basket-view')));
    await tester.pumpAndSettle();
    expect(find.text('Your basket'), findsOneWidget);
  });

  testWidgets('F3: a basket whose place has closed gets a red card and the reason', (tester) async {
    await show(tester);
    await c.chooseDeliverTo(site, null);
    await c.putLine(DraftLine.fromCatalog('n1', pipe).copyWith(quantity: '2'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('easy-deliver-closed')), findsNothing);
    expect(find.byKey(const Key('easy-deliver-red')), findsNothing);

    // The office closed the project: the basket's next fresh read says so.
    api.refs = const RequestReferences(destinations: [fence], teams: [masonry], catalog: [pipe, drill]);
    await c.basket!.load();
    await tester.pumpAndSettle();
    expect(c.destinationClosed, isTrue);
    expect(find.byKey(const Key('easy-deliver-red')), findsOneWidget);
    expect(find.text(requestFailureCopy(RequestFailure.destinationClosed).english), findsOneWidget);
    expect(find.text('Santos Townhouse'), findsOneWidget, reason: 'the card still names the place');
    await tester.tap(find.byKey(const Key('easy-deliver-closed')), warnIfMissed: false);
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Which project?'), findsOneWidget, reason: 'tapping the card still opens Deliver to');
  });

  testWidgets('F5: a team basket says its team while no team list has loaded', (tester) async {
    await api.saveDraft(RequestDraft(
      id: 'd-team',
      createdAt: DateTime.utc(2026, 12, 14),
      destination: site,
      teamId: 't1',
      teamName: 'Masonry A',
      lines: [DraftLine.fromCatalog('n1', pipe).copyWith(quantity: '2')],
    ));
    api.refsError = const SocketException('down');
    await show(tester);
    expect(c.team, isNull, reason: 'no team list has ever loaded');
    expect(c.basket, isNotNull);
    expect(find.text('Main Contract · Masonry A'), findsOneWidget);
    expect(find.text('Main Contract · Just me'), findsNothing);
  });
}

const elbow = CatalogItem(id: 'c3', kind: ItemKind.material, name: 'PVC elbow', spec: '1/2 in', unit: 'pc', category: 'plumbing');
