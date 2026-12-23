import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/requests/data/requests_api.dart';
import 'package:workmate/requests/domain/request_draft.dart';
import 'package:workmate/requests/domain/request_failure.dart';
import 'package:workmate/requests/domain/request_models.dart';
import 'package:workmate/requests/easy/easy_controller.dart';
import 'package:workmate/requests/easy/easy_item_list_screen.dart';
import 'package:workmate/requests/easy/easy_item_photo.dart';
import 'package:workmate/requests/easy/easy_item_sheet.dart';
import 'package:workmate/requests/easy/easy_deliver_to_sheet.dart';
import 'package:workmate/requests/easy/easy_rules.dart';
import 'package:workmate/requests/easy/easy_widgets.dart';
import 'package:workmate/requests/easy/type_tiles.dart';
import 'package:workmate/requests/easy/easy_write_it_sheet.dart';
import 'package:workmate/requests/list/requests_controller.dart';
import 'package:workmate/requests/requests_services.dart';
import 'package:workmate/requests/ui/requests_copy.dart';
import 'package:workmate/scopes/domain/folder_scopes.dart';
import 'package:workmate/ui/theme.dart';

import '../request_fakes.dart';

const elbow = CatalogItem(id: 'c3', kind: ItemKind.material, name: 'PVC elbow', spec: '1/2 in', unit: 'pc', category: 'plumbing');
const wall = ScopeOption(subItemId: 's-wall', label: 'Wall');
const floor = ScopeOption(subItemId: 's-floor', label: 'Floor');

void main() {
  late FakeRequestsApi api;
  late RequestsController list;
  late EasyRequestsController c;
  late RequestsServices services;
  late List<String> taken;
  late FakeItemPhotos photos;
  String? timeIn;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    api = FakeRequestsApi()
      ..refs = const RequestReferences(destinations: [site, fence], teams: [masonry], catalog: [pipe, drill, elbow])
      ..folders = [
        const FolderScopes(workFolderId: 'f1', scopes: [wall, floor], teams: {'t1': ['s-wall', 's-floor']}),
      ];
    list = RequestsController(api: api);
    addTearDown(list.dispose);
    timeIn = null;
    taken = [];
    photos = FakeItemPhotos();
    services = RequestsServices(api: api, takePhoto: (_) async => '/raw/${taken.length + 1}.jpg');
  });

  Future<void> begin() async {
    c = EasyRequestsController(list: list, api: api, workerId: 'w1', timeInFolder: () async => timeIn, photos: photos);
    addTearDown(c.dispose);
    await c.start();
  }

  Future<void> openApp(WidgetTester tester, Future<void> Function(BuildContext) go) async {
    tester.view.physicalSize = const Size(1200, 4800);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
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

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<void> typeKey(WidgetTester tester, String key, String text) async {
    await tester.enterText(find.byKey(Key(key)), text);
    await tester.pumpAndSettle();
  }

  Future<void> openSheet(WidgetTester tester, DraftLine line, {bool isNew = true}) =>
      openApp(tester, (ctx) => openItemSheet(ctx, c, services, line, isNew: isNew));

  DraftLine pipeNew([String id = 'n1']) => DraftLine.fromCatalog(id, pipe);

  bool minusOn(WidgetTester tester) => tester.widget<InkWell>(find.descendant(of: find.byKey(const Key('easy-stepper-minus')), matching: find.byType(InkWell))).onTap != null;

  testWidgets('stepper keeps decimals: 2.5 + → 3.5; − stops at 1 and is off there', (tester) async {
    var text = '2.5';
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => BigStepper(text: text, unit: 'bag', onChanged: (t) => setState(() => text = t)),
        ),
      ),
    ));
    expect(find.text('bag'), findsOneWidget);
    await tapKey(tester, 'easy-stepper-plus');
    expect(text, '3.5');
    await tapKey(tester, 'easy-stepper-minus');
    expect(text, '2.5');
    await tapKey(tester, 'easy-stepper-minus');
    expect(text, '1.5');
    expect(minusOn(tester), isTrue);
    await tapKey(tester, 'easy-stepper-minus');
    expect(text, '1', reason: 'from between 1 and 2, − stops at exactly 1');
    expect(minusOn(tester), isFalse, reason: 'off at 1');
    await tapKey(tester, 'easy-stepper-minus');
    expect(text, '1');
    await typeKey(tester, 'easy-stepper-field', '0.5');
    expect(text, '0.5', reason: 'a typed 0.5 is still accepted');
    expect(minusOn(tester), isFalse, reason: 'off at 0.5');
    await typeKey(tester, 'easy-stepper-field', '1');
    expect(text, '1');
    expect(minusOn(tester), isFalse, reason: 'off at 1');
    await tapKey(tester, 'easy-stepper-plus');
    expect(text, '2');
    await typeKey(tester, 'easy-stepper-field', 'abc');
    expect(minusOn(tester), isFalse, reason: 'off when it is not a number');
    await tapKey(tester, 'easy-stepper-plus');
    expect(text, 'abc', reason: '+ leaves what it cannot read');
    // A thousand is typed without a comma, so the server can read it.
    await typeKey(tester, 'easy-stepper-field', '999.5');
    await tapKey(tester, 'easy-stepper-plus');
    expect(text, '1000.5');
  });

  testWidgets('an empty list without a search does not show the search sentence', (tester) async {
    await begin();
    const empty = TypeTile(label: 'Nothing here', icon: TileIcon.box, categoryKey: 'no-such-category');
    await openApp(tester, (ctx) => openItemList(ctx, c, services, tile: empty));
    expect(find.text('Nothing in the list has that name.'), findsNothing, reason: 'empty, but no search');
    await typeKey(tester, 'easy-search', 'zzz');
    expect(find.text('Nothing in the list has that name.'), findsOneWidget);
    await typeKey(tester, 'easy-search', '   ');
    expect(find.text('Nothing in the list has that name.'), findsNothing, reason: 'a blank search is no search');
    expect(find.text("Can't find it? · Write it"), findsOneWidget);
  });

  testWidgets('an empty list because the catalogue failed shows the failure words', (tester) async {
    api.refsError = const SocketException('down');
    await begin();
    await openApp(tester, (ctx) => openItemList(ctx, c, services));
    expect(find.text('Nothing in the list has that name.'), findsNothing);
    expect(find.text(requestFailureCopy(RequestFailure.noConnection).english), findsOneWidget);
    expect(find.text("Can't find it? · Write it"), findsOneWidget);
  });

  testWidgets('the Back button says Back', (tester) async {
    await begin();
    await openApp(tester, (ctx) => openItemList(ctx, c, services));
    expect(find.bySemanticsLabel('Back'), findsWidgets);
  });

  testWidgets('an editing sheet: the main button is above Change, Add again and Remove', (tester) async {
    await begin();
    await c.putLine(pipeNew('x1').copyWith(quantity: '5'));
    await openSheet(tester, c.basket!.draft.lines.single, isNew: false);
    double top(String k) => tester.getTopLeft(find.byKey(Key(k))).dy;
    final save = top('easy-save-item');
    for (final k in ['easy-change-item', 'easy-add-again', 'easy-remove-item']) {
      expect(top(k), greaterThan(save), reason: '$k is below Save');
      expect(tester.getSize(find.byKey(Key(k))).height, greaterThanOrEqualTo(44));
    }
    expect(top('easy-add-again'), greaterThan(top('easy-change-item')));
    expect(top('easy-remove-item'), greaterThan(top('easy-add-again')));
  });

  testWidgets('an item row is a white card with a soft shadow', (tester) async {
    await begin();
    await openApp(tester, (ctx) => openItemList(ctx, c, services));
    final box = tester.widget<DecoratedBox>(find.descendant(of: find.byKey(const Key('easy-row-c1')), matching: find.byType(DecoratedBox)).first);
    final d = box.decoration as BoxDecoration;
    expect(d.color, Colors.white);
    expect(d.boxShadow, isNotEmpty);
  });

  testWidgets('list → + Add → sheet → Add to basket: one line, amount 1, the toast', (tester) async {
    await begin();
    var viewed = 0;
    await openApp(tester, (ctx) => openItemList(ctx, c, services, onViewBasket: () => viewed++));
    expect(find.text('Everything'), findsOneWidget);
    expect(find.byKey(const Key('easy-basket-bar')), findsNothing, reason: 'an empty basket shows no bar');
    expect(find.text('PVC pipe'), findsOneWidget);
    expect(find.text('1/2 in · pc'), findsNWidgets(2), reason: 'PVC pipe and PVC elbow');
    expect(find.text('Drill'), findsOneWidget);
    expect(find.text('cordless · pc · Tool'), findsOneWidget);
    await tapKey(tester, 'easy-add-c1');
    expect(find.text('Add to basket · 1 pc'), findsOneWidget);
    await tapKey(tester, 'easy-add-to-basket');
    expect(c.basketCount, 1);
    expect(c.lineFor('c1')!.quantity, '1');
    expect(c.lineFor('c1')!.description, 'PVC pipe');
    expect(find.text('PVC pipe is in your basket.'), findsOneWidget);
    expect(find.byKey(const Key('easy-add-c1')), findsNothing);
    expect(find.text('In your basket: 1 pc'), findsOneWidget);
    expect(find.text('1 item in your basket'), findsOneWidget);
    await tapKey(tester, 'easy-basket-view');
    expect(viewed, 1);
  });

  testWidgets('search finds materials and tools; nothing found; Write it carries the text', (tester) async {
    await begin();
    DraftLine? written;
    await openApp(tester, (ctx) => openItemList(ctx, c, services, focusSearch: true));
    await typeKey(tester, 'easy-search', 'pipe');
    expect(find.text('Results'), findsOneWidget);
    expect(find.text('PVC pipe'), findsOneWidget);
    expect(find.text('Drill'), findsNothing);
    await typeKey(tester, 'easy-search', 'drill');
    expect(find.text('Drill'), findsOneWidget);
    await typeKey(tester, 'easy-search', 'zzz');
    expect(find.text('Nothing in the list has that name.'), findsOneWidget);
    expect(find.text("Can't find it? · Write it"), findsOneWidget);
    await tapKey(tester, 'easy-write-it');
    expect(tester.widget<TextField>(find.byKey(const Key('easy-write-name'))).controller!.text, 'zzz');
    await typeKey(tester, 'easy-write-name', 'Zinc pail');
    await tapKey(tester, 'easy-unit-pc');
    await tapKey(tester, 'easy-write-next');
    // Next: how many opens the item sheet with the written item, starting at 1.
    expect(find.text('Zinc pail'), findsWidgets);
    expect(find.text('Add to basket · 1 pc'), findsOneWidget);
    await tapKey(tester, 'easy-add-to-basket');
    written = c.basket!.draft.lines.single;
    expect(written.description, 'Zinc pail');
    expect(written.catalogItemId, isNull);
    expect(written.kind, ItemKind.material);
  });

  testWidgets('a tile lists its own items; All types clears it', (tester) async {
    await begin();
    final tile = typeTiles(api.refs.catalog).first;
    await openApp(tester, (ctx) => openItemList(ctx, c, services, tile: tile));
    expect(find.text('plumbing'), findsOneWidget);
    expect(find.byKey(const Key('easy-all-types')), findsOneWidget);
    expect(find.text('Drill'), findsNothing);
    await tapKey(tester, 'easy-all-types');
    expect(find.text('Everything'), findsOneWidget);
    expect(find.text('Drill'), findsOneWidget);
    expect(find.byKey(const Key('easy-all-types')), findsNothing);
  });

  testWidgets("a supplier's code stands on its own small line, after the size and unit", (tester) async {
    const basket = CatalogItem(id: 'k1', kind: ItemKind.material, name: 'Pull Out Basket', spec: '400mm, Iron Gray, Code MIR.GSB-2.CDL-400', unit: 'set', category: 'Kitchen Baskets');
    const onlyCode = CatalogItem(id: 'k2', kind: ItemKind.material, name: 'Table Leg', spec: 'Code FER.BL029-C', unit: 'pair', category: 'Office');
    const note = CatalogItem(id: 'k3', kind: ItemKind.material, name: 'Edgeband', spec: 'Sand, for board PVC.FB81, Code EB.FB81.1X22 (Glossy)', unit: 'meter', category: 'Edgebands');
    api.refs = const RequestReferences(destinations: [site], teams: [], catalog: [basket, onlyCode, note]);
    await begin();
    await openApp(tester, (ctx) => openItemList(ctx, c, services));
    expect(find.text('400mm, Iron Gray · set'), findsOneWidget);
    expect(find.text('Code MIR.GSB-2.CDL-400'), findsOneWidget);
    expect(find.text('pair'), findsOneWidget);
    expect(find.text('Code FER.BL029-C'), findsOneWidget);
    expect(find.text('Sand, for board PVC.FB81 · meter'), findsOneWidget);
    expect(find.text('Code EB.FB81.1X22 (Glossy)'), findsOneWidget);
    final size = tester.widget<Text>(find.text('400mm, Iron Gray · set')).style!;
    final code = tester.widget<Text>(find.text('Code MIR.GSB-2.CDL-400')).style!;
    expect(size.fontSize!, greaterThan(code.fontSize!));
    // The sheet says the same, the code on its own line.
    await tapKey(tester, 'easy-add-k1');
    expect(find.text('400mm, Iron Gray\nCode MIR.GSB-2.CDL-400'), findsOneWidget);
  });

  testWidgets("one type's list shows no picture on every row; a mixed list does", (tester) async {
    await begin();
    final tile = typeTiles(api.refs.catalog).first;
    await openApp(tester, (ctx) => openItemList(ctx, c, services, tile: tile));
    expect(find.descendant(of: find.byKey(const Key('easy-row-c1')), matching: find.byType(PictureTile)), findsNothing);
    await typeKey(tester, 'easy-search', 'pvc');
    expect(find.descendant(of: find.byKey(const Key('easy-row-c1')), matching: find.byType(PictureTile)), findsOneWidget);
  });

  group('the office\'s photos', () {
    const tee = CatalogItem(id: 'c4', kind: ItemKind.material, name: 'PVC tee', spec: '1/2 in', unit: 'pc', category: 'plumbing', coverPath: 'o/c4/p.jpg');
    final file = File('assets/icon/workmate-icon-512.png');
    Finder photoIn(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(RawImage));
    Finder iconIn(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(PictureTile));

    setUp(() => api.refs = const RequestReferences(destinations: [site], teams: [], catalog: [pipe, drill, tee]));

    testWidgets('a row shows the item\'s photo; an item without one keeps its drawn icon', (tester) async {
      photos.files['o/c4/p.jpg'] = file;
      await begin();
      await openApp(tester, (ctx) => openItemList(ctx, c, services));
      expect(iconIn('easy-row-c4'), findsOneWidget, reason: 'the icon, not an empty box, until the photo is drawn');
      await drawPhotos(tester);
      expect(photoIn('easy-row-c4'), findsOneWidget);
      expect(iconIn('easy-row-c4'), findsNothing);
      expect(photoIn('easy-row-c1'), findsNothing);
      expect(iconIn('easy-row-c1'), findsOneWidget);
      expect(photos.asked, ['o/c4/p.jpg'], reason: 'nothing is asked for an item without a photo');
    });

    testWidgets("one type's list shows pictures as soon as one of its items has a photo, all in one line", (tester) async {
      photos.files['o/c4/p.jpg'] = file;
      await begin();
      await openApp(tester, (ctx) => openItemList(ctx, c, services, tile: typeTiles(api.refs.catalog).first));
      await drawPhotos(tester);
      expect(photoIn('easy-row-c4'), findsOneWidget);
      expect(iconIn('easy-row-c1'), findsOneWidget);
      expect(tester.getTopLeft(find.text('PVC pipe')).dx, tester.getTopLeft(find.text('PVC tee')).dx);
    });

    testWidgets('the icon stands in while the photo loads, and stays with no signal', (tester) async {
      photos.gate = Completer();
      await begin();
      await openApp(tester, (ctx) => openItemList(ctx, c, services));
      expect(iconIn('easy-row-c4'), findsOneWidget);
      photos.gate!.complete();
      await tester.pumpAndSettle();
      expect(iconIn('easy-row-c4'), findsOneWidget, reason: 'the download brought nothing');
      expect(tester.takeException(), isNull);
    });

    testWidgets('picking a new item shows photos too', (tester) async {
      photos.files['o/c4/p.jpg'] = file;
      await begin();
      await openApp(tester, (ctx) => pickItem(ctx, c));
      await drawPhotos(tester);
      expect(photoIn('easy-row-c4'), findsOneWidget);
    });

    testWidgets('the item sheet shows the photo big; without one it is as before', (tester) async {
      photos.files['o/c4/p.jpg'] = file;
      await begin();
      await openSheet(tester, DraftLine.fromCatalog('n1', tee));
      await drawPhotos(tester);
      expect(tester.getSize(find.descendant(of: find.byType(ItemPhotoLarge), matching: find.byType(RawImage))).height, greaterThan(150));
      await tapKey(tester, 'wm-sheet-close');
      await openSheet(tester, pipeNew('n2'));
      await drawPhotos(tester);
      // A widget with no height counts as off stage to a finder.
      expect(tester.getSize(find.byType(ItemPhotoLarge, skipOffstage: false)).height, 0);
    });

    testWidgets('a file the phone cannot read keeps the drawn icon, with no error', (tester) async {
      photos.files['o/c4/p.jpg'] = File('pubspec.yaml');
      await begin();
      await openApp(tester, (ctx) => openItemList(ctx, c, services));
      await drawPhotos(tester);
      expect(iconIn('easy-row-c4'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a search after scrolling a long list starts at its first result', (tester) async {
    api.refs = RequestReferences(destinations: const [site], teams: const [], catalog: [
      for (var i = 100; i < 300; i++) CatalogItem(id: 'h$i', kind: ItemKind.material, name: 'Handle $i', spec: '', unit: 'pc', category: 'Handles'),
    ]);
    await begin();
    await openApp(tester, (ctx) => openItemList(ctx, c, services, tile: typeTiles(api.refs.catalog).single));
    await tester.drag(find.byKey(const Key('easy-row-h101')), const Offset(0, -6000));
    await tester.pumpAndSettle();
    expect(find.text('Handle 100'), findsNothing);
    await typeKey(tester, 'easy-search', 'handle');
    expect(find.text('Results'), findsOneWidget);
    expect(find.text('Handle 100'), findsOneWidget);
  });

  testWidgets('an item in the basket shows In your basket and Edit', (tester) async {
    await begin();
    await c.putLine(pipeNew('x1').copyWith(quantity: '3'));
    await openApp(tester, (ctx) => openItemList(ctx, c, services));
    expect(find.text('In your basket: 3 pc'), findsOneWidget);
    expect(find.byKey(const Key('easy-edit-c1')), findsOneWidget);
    expect(find.byKey(const Key('easy-add-c1')), findsNothing);
    expect(find.byKey(const Key('easy-add-c2')), findsOneWidget);
    await tapKey(tester, 'easy-edit-c1');
    expect(find.byKey(const Key('easy-save-item')), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('easy-stepper-field'))).controller!.text, '3');
  });

  testWidgets('urgent blocks Add until a reason and a day; Other day opens the date picker', (tester) async {
    await begin();
    await openSheet(tester, pipeNew());
    expect(find.byKey(const Key('easy-urgent-reason')), findsNothing);
    await tapKey(tester, 'easy-urgent');
    expect(find.text('Say why it is urgent, or choose Normal.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('easy-add-to-basket')));
    await tester.pumpAndSettle();
    expect(c.basketCount, 0, reason: 'blocked');
    await typeKey(tester, 'easy-urgent-reason', 'Leak');
    expect(find.text('Pick the day you need it.'), findsOneWidget);
    final days = urgentDays(DateTime.now());
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Tomorrow'), findsOneWidget);
    for (final d in days) {
      expect(find.byKey(Key('easy-day-${d.iso}')), findsOneWidget);
    }
    await tapKey(tester, 'easy-day-${days[2].iso}');
    expect(find.byKey(const Key('easy-missing')), findsNothing);
    await tapKey(tester, 'easy-other-day');
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsNothing);
    await tapKey(tester, 'easy-add-to-basket');
    final line = c.lineFor('c1')!;
    expect(line.urgent, isTrue);
    expect(line.urgentReason, 'Leak');
    expect(line.neededBy, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    expect(line.neededBy, isNot(days[2].iso), reason: 'Other day replaced the button choice');
  });

  testWidgets('a typed amount the server would refuse blocks Add with Enter how many.', (tester) async {
    await begin();
    await openSheet(tester, pipeNew());
    for (final bad in ['abc', '0', '1.2345', '', '1000001']) {
      await typeKey(tester, 'easy-stepper-field', bad);
      expect(find.text('Enter how many.'), findsOneWidget, reason: bad);
      expect(find.text('Add to basket'), findsOneWidget, reason: 'no amount to show on the button');
      await tester.tap(find.byKey(const Key('easy-add-to-basket')));
      await tester.pumpAndSettle();
      expect(c.basketCount, 0, reason: bad);
    }
    await typeKey(tester, 'easy-stepper-field', '2.5');
    expect(find.text('Enter how many.'), findsNothing);
    expect(find.text('Add to basket · 2.5 pc'), findsOneWidget);
    await tapKey(tester, 'easy-add-to-basket');
    expect(c.lineFor('c1')!.quantity, '2.5');
  });

  testWidgets("scope shows only with several fits; member only for a leader's material", (tester) async {
    await begin();
    await c.chooseDeliverTo(site, masonry);
    await openSheet(tester, pipeNew());
    expect(find.text('Which part of the work?'), findsOneWidget);
    expect(find.text('Not sure? Leave it. The office picks.'), findsOneWidget);
    expect(find.text('Who in the team is it for?'), findsOneWidget);
    await tapKey(tester, 'easy-scope-s-floor');
    await tapKey(tester, 'easy-member-u2');
    await tapKey(tester, 'easy-add-to-basket');
    final line = c.lineFor('c1')!;
    expect(line.scopePick, 's-floor');
    expect(line.memberId, 'u2');
    expect(line.memberName, 'Pedro');
  });

  testWidgets('scope and member stay away: a tool, no team, one fit', (tester) async {
    await begin();
    await c.chooseDeliverTo(site, masonry);
    await openSheet(tester, DraftLine.fromCatalog('n2', drill));
    expect(find.text('Which part of the work?'), findsNothing, reason: 'a tool has no scope');
    expect(find.text('Who in the team is it for?'), findsNothing, reason: 'a tool is issued, not bought');
  });

  testWidgets('no team: no scope when nothing fits, no member', (tester) async {
    await begin();
    await c.chooseDeliverTo(site, null);
    await openSheet(tester, pipeNew());
    expect(find.text('Which part of the work?'), findsNothing);
    expect(find.text('Who in the team is it for?'), findsNothing);
  });

  testWidgets('photos: up to 3; X on a new item discards them', (tester) async {
    await begin();
    await openSheet(tester, pipeNew());
    final held = c.pendingDraftId;
    for (var i = 0; i < 3; i++) {
      expect(find.byKey(const Key('easy-add-photo')), findsOneWidget, reason: 'photo ${i + 1}');
      await tapKey(tester, 'easy-add-photo');
      taken.add('x');
    }
    expect(find.byKey(const Key('easy-add-photo')), findsNothing, reason: 'three is the most');
    expect(find.byKey(const Key('easy-photo-remove-2')), findsOneWidget);
    // Removing one gives the button back and deletes that file.
    await tapKey(tester, 'easy-photo-remove-0');
    expect(api.discarded, hasLength(1));
    expect(find.byKey(const Key('easy-add-photo')), findsOneWidget);
    await tapKey(tester, 'wm-sheet-close');
    expect(api.discarded, hasLength(3), reason: 'closing a new item deletes the photos it took');
    expect(api.discarded.every((p) => p.startsWith('/kept/$held/')), isTrue, reason: 'filed under the basket\'s future id');
    expect(c.basketCount, 0);
  });

  testWidgets('photos taken then Added are kept', (tester) async {
    await begin();
    await openSheet(tester, pipeNew());
    await tapKey(tester, 'easy-add-photo');
    await tapKey(tester, 'easy-add-to-basket');
    expect(c.lineFor('c1')!.photos, hasLength(1));
    expect(api.discarded, isEmpty);
  });

  testWidgets('Change the item keeps amount, urgent, photos and note', (tester) async {
    await begin();
    await c.chooseDeliverTo(site, masonry);
    await c.putLine(pipeNew('x1').copyWith(
      quantity: '5',
      urgent: true,
      urgentReason: 'Leak',
      neededBy: '2026-10-07',
      photos: ['/kept/d1/a.jpg'],
      notes: 'blue ones',
      memberId: 'u1',
      memberName: 'Juan',
      refKind: 'request_line',
      refId: 'l1',
      refCoverPath: 'cover.jpg',
    ));
    await openSheet(tester, c.basket!.draft.lines.single, isNew: false);
    await tapKey(tester, 'easy-change-item');
    expect(find.byKey(const Key('easy-pick-c3')), findsOneWidget);
    await tapKey(tester, 'easy-pick-c3');
    expect(find.text('PVC elbow'), findsWidgets);
    await tapKey(tester, 'easy-save-item');
    expect(c.lineFor('c1'), isNull);
    final line = c.lineFor('c3')!;
    expect(line.id, 'x1');
    expect(line.description, 'PVC elbow');
    expect(line.quantity, '5');
    expect(line.urgent, isTrue);
    expect(line.urgentReason, 'Leak');
    expect(line.neededBy, '2026-10-07');
    expect(line.photos, ['/kept/d1/a.jpg']);
    expect(line.notes, 'blue ones');
    expect(line.memberId, 'u1');
    expect((line.refKind, line.refId, line.refCoverPath), (null, null, null));
    expect(c.basketCount, 1);
  });

  testWidgets('Change the item on a typed-in item opens Write it, filled in', (tester) async {
    await begin();
    await c.putLine(const DraftLine(id: 'w1', kind: ItemKind.tool, description: 'Hammer', unit: 'set', quantity: '2'));
    await openSheet(tester, c.basket!.draft.lines.single, isNew: false);
    await tapKey(tester, 'easy-change-item');
    expect(tester.widget<TextField>(find.byKey(const Key('easy-write-name'))).controller!.text, 'Hammer');
    await typeKey(tester, 'easy-write-name', 'Sledge hammer');
    await tapKey(tester, 'easy-write-next');
    await tapKey(tester, 'easy-save-item');
    final line = c.basket!.draft.lines.single;
    expect((line.id, line.description, line.unit, line.kind, line.quantity), ('w1', 'Sledge hammer', 'set', ItemKind.tool, '2'));
  });

  testWidgets('Add it again makes a second line of the same item', (tester) async {
    await begin();
    await c.putLine(pipeNew('x1').copyWith(quantity: '5', photos: ['/kept/d1/a.jpg'], notes: 'blue'));
    await openSheet(tester, c.basket!.draft.lines.single, isNew: false);
    await tapKey(tester, 'easy-add-again');
    expect(find.byKey(const Key('easy-add-to-basket')), findsOneWidget, reason: 'opened as new');
    expect(find.text('Add to basket · 1 pc'), findsOneWidget);
    await tapKey(tester, 'easy-add-to-basket');
    final lines = c.basket!.draft.lines;
    expect(lines, hasLength(2));
    expect(lines.map((l) => l.catalogItemId), ['c1', 'c1']);
    expect(lines.map((l) => l.quantity), ['5', '1']);
    expect(lines[0].id, isNot(lines[1].id));
    expect(lines[1].photos, isEmpty);
    expect(lines[1].notes, isEmpty);
    expect(find.text('PVC pipe is in your basket.'), findsOneWidget);
  });

  testWidgets('remove with photos asks first; without photos it goes with Undo', (tester) async {
    await begin();
    await c.putLine(pipeNew('x1').copyWith(quantity: '5', photos: ['/kept/d1/a.jpg']));
    await c.putLine(DraftLine.fromCatalog('x2', elbow).copyWith(quantity: '2'));
    await openSheet(tester, c.basket!.draft.lines.first, isNew: false);
    await tapKey(tester, 'easy-remove-item');
    expect(find.text('Remove this item?'), findsOneWidget);
    expect(find.text('Its photos are deleted from this phone.'), findsOneWidget);
    await tapKey(tester, 'easy-remove-keep');
    expect(c.basketCount, 2);
    expect(find.byKey(const Key('easy-save-item')), findsOneWidget, reason: 'Keep leaves the sheet open');
    await tapKey(tester, 'easy-remove-item');
    await tapKey(tester, 'easy-remove-confirm');
    expect(c.basketCount, 1);
    expect(api.discarded, ['/kept/d1/a.jpg']);
    expect(find.byKey(const Key('easy-save-item')), findsNothing, reason: 'the sheet closes');

    // No photos: gone at once, with Undo.
    await openSheet(tester, c.basket!.draft.lines.single, isNew: false);
    await tapKey(tester, 'easy-remove-item');
    expect(find.text('Remove this item?'), findsNothing);
    expect(c.basketCount, 0);
    expect(find.text('Removed PVC elbow.'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(c.basketCount, 1);
    expect(c.lineFor('c3')!.quantity, '2');
  });

  testWidgets('Write it needs a name and a unit; Other takes a typed unit; Tool is kept', (tester) async {
    DraftLine? got;
    await openApp(tester, (ctx) async => got = await openWriteIt(ctx));
    expect(find.text('Write the item'), findsOneWidget);
    expect(find.text('The office will find it for you.'), findsOneWidget);
    for (final u in ['pc', 'bag', 'box', 'kg', 'm', 'set', 'can', 'L']) {
      expect(find.byKey(Key('easy-unit-$u')), findsOneWidget, reason: u);
    }
    await tapKey(tester, 'easy-write-next');
    expect(find.text('Write what the item is.'), findsOneWidget);
    await typeKey(tester, 'easy-write-name', 'Hammer');
    await tapKey(tester, 'easy-write-next');
    expect(find.text('Write what the item is.'), findsNothing);
    expect(find.text('Pick how it is counted.'), findsOneWidget);
    await tapKey(tester, 'easy-unit-other');
    await tapKey(tester, 'easy-write-next');
    expect(find.text('Pick how it is counted.'), findsOneWidget, reason: 'Other with nothing typed');
    await typeKey(tester, 'easy-unit-other-field', 'roll');
    await tapKey(tester, 'easy-kind-tool');
    await tapKey(tester, 'easy-write-next');
    expect(got, isNotNull);
    expect((got!.description, got!.unit, got!.kind, got!.catalogItemId), ('Hammer', 'roll', ItemKind.tool, null));
    expect(got!.id, isNotEmpty);
  });

  testWidgets('Write it: X closes it with nothing', (tester) async {
    DraftLine? got = const DraftLine(id: 'unset');
    await openApp(tester, (ctx) async => got = await openWriteIt(ctx, name: 'Nails'));
    expect(tester.widget<TextField>(find.byKey(const Key('easy-write-name'))).controller!.text, 'Nails');
    await tapKey(tester, 'wm-sheet-close');
    expect(got, isNull);
  });

  testWidgets('Deliver to: team first, then projects with Additional works and the time-in tag; Done', (tester) async {
    timeIn = 'f1';
    await begin();
    await openApp(tester, (ctx) => openDeliverTo(ctx, c));
    expect(find.text('Deliver to'), findsOneWidget);
    expect(find.text('Who is it for?'), findsOneWidget);
    expect(find.byKey(const Key('easy-who-me')), findsOneWidget);
    expect(find.text('Masonry A'), findsOneWidget);
    expect(find.text('Which project?'), findsOneWidget);
    expect(find.text('Main Contract'), findsOneWidget);
    expect(find.text('AW-03 Fence · Additional works'), findsOneWidget);
    expect(find.text('You timed in here today'), findsOneWidget, reason: 'only the matched card carries it');
    expect(find.descendant(of: find.byKey(const Key('easy-dest-f1-f1')), matching: find.text('You timed in here today')), findsOneWidget);
    expect(c.deliverTo, site, reason: 'C15 picked the time-in place');
    await tapKey(tester, 'easy-dest-f1-f9');
    expect(c.deliverTo, fence);
    await tapKey(tester, 'easy-who-t1');
    expect((c.deliverTo, c.team?.id), (fence, 't1'));
    await tapKey(tester, 'easy-deliver-done');
    expect(find.text('Deliver to'), findsNothing);
  });

  testWidgets('F4: Deliver to with no project open says so instead of staying blank', (tester) async {
    api.refs = const RequestReferences(destinations: [], teams: [masonry], catalog: [pipe]);
    await begin();
    await openApp(tester, (ctx) => openDeliverTo(ctx, c));
    expect(find.text(noDestinationsCopy.english), findsOneWidget);
    expect(find.byKey(const Key('easy-no-destinations')), findsOneWidget);
  });

  testWidgets('F4: the sentence waits for the list to load and is not shown beside projects', (tester) async {
    await begin();
    await openApp(tester, (ctx) => openDeliverTo(ctx, c));
    expect(find.text(noDestinationsCopy.english), findsNothing);
    expect(find.text('Main Contract'), findsOneWidget);
  });

  testWidgets('Deliver to: no teams, no Who is it for?', (tester) async {
    api.refs = const RequestReferences(destinations: [site, fence], teams: [], catalog: [pipe]);
    await begin();
    await openApp(tester, (ctx) => openDeliverTo(ctx, c));
    expect(find.text('Who is it for?'), findsNothing);
    expect(find.text('Which project?'), findsOneWidget);
    await tapKey(tester, 'easy-dest-f1-f1');
    expect(c.deliverTo, site);
  });

  testWidgets('Deliver to warns before clearing a member or a pick; Keep it changes nothing', (tester) async {
    await begin();
    await c.chooseDeliverTo(site, masonry);
    await c.putLine(pipeNew('x1').copyWith(quantity: '2', memberId: 'u1', memberName: 'Juan', scopePick: 's-wall'));
    await openApp(tester, (ctx) => openDeliverTo(ctx, c));
    await tapKey(tester, 'easy-who-me');
    expect(find.text('Some choices on your items will be cleared: PVC pipe.'), findsOneWidget);
    await tapKey(tester, 'easy-clear-keep');
    expect(find.text('Some choices on your items will be cleared: PVC pipe.'), findsNothing);
    expect(c.team?.id, 't1');
    expect(c.lineFor('c1')!.memberId, 'u1');
    expect(c.lineFor('c1')!.scopePick, 's-wall');
    // Change it goes ahead.
    await tapKey(tester, 'easy-who-me');
    await tapKey(tester, 'easy-clear-change');
    expect(c.team, isNull);
    expect(c.lineFor('c1')!.memberId, isNull);
    // A move that clears nothing asks nothing.
    await tapKey(tester, 'easy-dest-f1-f9');
    expect(find.text('Some choices on your items will be cleared: PVC pipe.'), findsNothing);
    expect(c.deliverTo, fence);
  });

  /// An api whose saves wait for [saveGate] while it is set.
  Future<_SlowApi> slowApi() async {
    final slow = _SlowApi()
      ..refs = const RequestReferences(destinations: [site, fence], teams: [masonry], catalog: [pipe, drill, elbow]);
    api = slow;
    list = RequestsController(api: slow);
    addTearDown(list.dispose);
    services = RequestsServices(api: slow, takePhoto: (_) async => '/raw/${taken.length + 1}.jpg');
    await begin();
    return slow;
  }

  /// A page ("UNDER") with a button that opens the item sheet over it.
  Future<void> openOverPage(WidgetTester tester, DraftLine line) async {
    tester.view.physicalSize = const Size(1200, 4800);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(
        body: Builder(
          builder: (ctx) => TextButton(key: const Key('go'), onPressed: () => Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: Builder(
                builder: (inner) => Column(children: [
                  const Text('UNDER'),
                  TextButton(key: const Key('open-sheet'), onPressed: () => openItemSheet(inner, c, services, line, isNew: false), child: const Text('sheet')),
                ]),
              )))), child: const Text('go')),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('go')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();
  }

  testWidgets('F1: a double tap on Add it again opens one copy and leaves the page underneath', (tester) async {
    final slow = await slowApi();
    await c.putLine(pipeNew('x1').copyWith(quantity: '5'));
    await openOverPage(tester, c.basket!.draft.lines.single);

    slow.saveGate = Completer<void>();
    await tester.tap(find.byKey(const Key('easy-add-again')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('easy-add-again')), warnIfMissed: false);
    await tester.pump();
    slow.saveGate!.complete();
    await tester.pumpAndSettle();

    expect(find.text('UNDER'), findsOneWidget, reason: 'the second tap must not close the page under the sheet');
    expect(find.byKey(const Key('easy-add-to-basket')), findsOneWidget, reason: 'the copy opened once');
  });

  testWidgets('F1: X does nothing while the sheet is saving', (tester) async {
    final slow = await slowApi();
    await openOverPage(tester, pipeNew().copyWith(quantity: '2'));
    // openOverPage opens an edit sheet of a line not in the basket: Save puts it in.
    slow.saveGate = Completer<void>();
    await tester.tap(find.byKey(const Key('easy-save-item')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('wm-sheet-close')));
    await tester.pump();
    expect(find.byKey(const Key('easy-save-item')), findsOneWidget, reason: 'X did nothing while the line was being written');
    slow.saveGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('easy-save-item')), findsNothing);
    expect(find.text('UNDER'), findsOneWidget);
    expect(c.basketCount, 1);
  });

  testWidgets('D1: a photo that could not be kept says so inside the sheet, not under it', (tester) async {
    await begin();
    await openSheet(tester, pipeNew());
    api.keepError = const FileSystemException('full');
    await tapKey(tester, 'easy-add-photo');
    expect(find.byKey(const Key('easy-sheet-problem')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('easy-sheet-problem'))).data, 'The photo was not saved. Try again.');
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byKey(const Key('easy-photo-remove-0')), findsNothing, reason: 'no photo looks added');
    // The next change clears the line.
    await tapKey(tester, 'easy-stepper-plus');
    expect(find.byKey(const Key('easy-sheet-problem')), findsNothing);
  });

  testWidgets('D1: a line the phone could not save says so inside the sheet and does not look added', (tester) async {
    await begin();
    await openSheet(tester, pipeNew());
    await tapKey(tester, 'easy-add-photo');
    taken.add('x');
    api.saveError = const FileSystemException('full');
    await tapKey(tester, 'easy-add-to-basket');
    expect(find.byKey(const Key('easy-sheet-problem')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('easy-sheet-problem'))).data, 'This phone could not save it. Try again.');
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byKey(const Key('easy-add-to-basket')), findsOneWidget, reason: 'the sheet stays open');
    expect(c.basketCount, 0, reason: 'the line does not look added');
    expect(c.lineFor('c1'), isNull);

    // X now deletes the photo it took: no line of the basket keeps it.
    await tapKey(tester, 'wm-sheet-close');
    expect(api.discarded, hasLength(1));
  });

  testWidgets('D1: a save that fails once keeps the photo: trying again adds the line with it', (tester) async {
    final once = _FailOnceApi()..refs = api.refs;
    api = once;
    services = RequestsServices(api: once, takePhoto: (_) async => '/raw/1.jpg');
    await begin();
    await c.putLine(DraftLine.fromCatalog('x1', elbow).copyWith(quantity: '5'));
    await openSheet(tester, pipeNew());
    await tapKey(tester, 'easy-add-photo');

    once.failNextSave = true;
    await tapKey(tester, 'easy-add-to-basket');
    expect(find.byKey(const Key('easy-sheet-problem')), findsOneWidget);
    expect(c.lineFor('c1'), isNull, reason: 'the line does not look added');
    expect(c.basketCount, 1);
    expect(once.savedDrafts.values.single.lines.map((l) => l.id), ['x1'], reason: 'nor is it on the phone');
    expect(once.discarded, isEmpty, reason: 'the open sheet still holds the photo');
    expect(find.byKey(const Key('easy-photo-remove-0')), findsOneWidget);

    await tapKey(tester, 'easy-add-to-basket');
    expect(c.lineFor('c1')!.photos, hasLength(1));
    expect(once.discarded, isEmpty);
  });

  testWidgets('D1: an edit that could not be saved leaves the line as it was', (tester) async {
    await begin();
    await c.putLine(pipeNew('x1').copyWith(quantity: '5'));
    await openSheet(tester, c.basket!.draft.lines.single, isNew: false);
    await tapKey(tester, 'easy-stepper-plus');
    api.saveError = const FileSystemException('full');
    await tapKey(tester, 'easy-save-item');
    expect(find.byKey(const Key('easy-sheet-problem')), findsOneWidget);
    expect(c.lineFor('c1')!.quantity, '5', reason: 'the basket still holds what was saved');
  });
}

class _SlowApi extends FakeRequestsApi {
  Completer<void>? saveGate;

  @override
  Future<void> saveDraft(RequestDraft draft) async {
    final gate = saveGate;
    if (gate != null) await gate.future;
    return super.saveDraft(draft);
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
