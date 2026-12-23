import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/requests/domain/request_models.dart';
import 'package:workmate/requests/easy/type_tiles.dart';

CatalogItem mat(String id, String category, {String name = 'Item', String spec = ''}) =>
    CatalogItem(id: id, kind: ItemKind.material, name: name, spec: spec, unit: 'pc', category: category);
CatalogItem tool(String id, {String name = 'Drill'}) =>
    CatalogItem(id: id, kind: ItemKind.tool, name: name, spec: '', unit: 'pc', category: 'power');

/// The office's real types and how many items each had on 19 Dec 2026.
const realTypes = <(String, int)>[
  ('Kitchen Accessories', 222), ('Aluminum Profile', 204), ('Handles & Knobs', 185), ('Boards', 171), ('Furniture Fittings', 159),
  ('Lights', 120), ('Office Partition', 71), ('Wardrobe Accessories', 69), ('Edgebands', 61), ('Toilet Partition', 61),
  ('Kitchen Baskets', 55), ('Sliding Door Mechanism', 50), ('Innovative Devices', 45), ('Drawer Slides', 40),
  ('Packaging and Adhesives', 35), ('Screws', 34), ('Furniture Base Fittings', 34), ('Glass Door Hardware', 32), ('Drawer Guide', 25),
  ('Lift Up Door Mechanism', 25), ('Connectors', 24), ('Office Partition Accessories', 22), ('Fittings & Connectors', 22),
  ('Aluminum Sliding Mechanism', 21), ('Locks', 16), ('Door Hardware', 14), ('Office Accessories', 13), ('Door Hinge', 12),
  ('Shower Enclosure Fittings', 11), ('Toilet and Bathroom Fittings', 11), ('Electrical Works', 11), ('Aluminum Skirting Board', 10),
  ('Tandembox', 9), ('Door Fittings', 7), ('Flooring', 4), ('Rotating Murphy Bed Mechanism', 1), ('Sliding Mechanism', 1), ('Plumbing Works', 1),
];

List<CatalogItem> realCatalog() => [
      for (final (type, n) in realTypes)
        for (var i = 0; i < n; i++) mat('$type-$i', type, name: '$type item'),
    ];

void main() {
  test('one tile per material category, most items first, A–Z on ties', () {
    final catalog = [
      for (var i = 0; i < 3; i++) mat('p$i', 'Paint'),
      for (var i = 0; i < 2; i++) mat('b$i', 'Bolts'),
      for (var i = 0; i < 2; i++) mat('a$i', 'Adhesive'),
      for (final c in ['C1', 'C2', 'C3', 'C4', 'C5', 'C6']) mat(c, c),
    ];
    final tiles = typeTiles(catalog);
    expect(tiles.map((t) => t.label), ['Paint', 'Adhesive', 'Bolts', 'C1', 'C2', 'C3', 'C4', 'C5', 'C6']);
    expect(tiles.first.categoryKey, 'paint');
    expect(tiles.any((t) => t.tools), isFalse);
  });

  test('the first page holds 8 tiles: up to 8 types show, more than that show 7 and More types', () {
    List<TypeTile> types(int n, {bool tools = false}) => typeTiles([for (var i = 0; i < n; i++) mat('$i', 'T$i'), if (tools) tool('t')]);
    expect(firstTiles(types(8)), hasLength(8));
    expect(hasMoreTypes(types(8)), isFalse);
    expect(firstTiles(types(7, tools: true)), hasLength(8));
    expect(hasMoreTypes(types(7, tools: true)), isFalse);
    expect(firstTiles(types(9)).map((t) => t.label), ['T0', 'T1', 'T2', 'T3', 'T4', 'T5', 'T6']);
    expect(hasMoreTypes(types(9)), isTrue);
    // Tools keeps its place on the first page.
    final withTools = firstTiles(types(20, tools: true));
    expect(withTools, hasLength(7));
    expect(withTools.last.tools, isTrue);
  });

  test("the office's real types: every one has its own picture, and the first page has no two alike", () {
    final tiles = typeTiles(realCatalog());
    expect(tiles, hasLength(realTypes.length));
    expect(firstTiles(tiles).map((t) => t.label),
        ['Kitchen Accessories', 'Aluminum Profile', 'Handles & Knobs', 'Boards', 'Furniture Fittings', 'Lights', 'Office Partition']);
    final first = firstTiles(tiles).map((t) => t.icon).toList();
    expect(first.toSet(), hasLength(first.length), reason: '$first');
    // The box is what an unknown type gets; only packaging is really a box.
    expect([for (final t in tiles) if (t.icon == TileIcon.box) t.label], ['Packaging and Adhesives']);
  });

  test('every picture has its own colours', () {
    for (final i in TileIcon.values) {
      expect(() => tileColors(i), returnsNormally, reason: '$i');
    }
  });

  test('categories that differ only by case or spaces are one tile', () {
    final tiles = typeTiles([mat('1', 'Plumbing'), mat('2', ' plumbing '), mat('3', 'PLUMBING')]);
    expect(tiles, hasLength(1));
    expect(tiles.single.label, 'Plumbing');
    expect(tiles.single.categoryKey, 'plumbing');
    expect(itemsOfTile([mat('1', 'Plumbing'), mat('2', ' plumbing ')], tiles.single), hasLength(2));
  });

  test('Tools is last when any tool exists; no Tools tile without tools', () {
    final withTool = typeTiles([mat('1', 'Paint'), tool('t')]);
    expect(withTool.last.tools, isTrue);
    expect(withTool.last.label, 'Tools');
    expect(withTool.last.icon, TileIcon.wrench);
    expect(withTool.last.categoryKey, isNull);
    expect(typeTiles([mat('1', 'Paint')]).any((t) => t.tools), isFalse);
    expect(itemsOfTile([mat('1', 'Paint'), tool('t')], withTool.last).map((c) => c.id), ['t']);
  });

  test('blank categories make no tile, but their items are in Everything and in search', () {
    final catalog = [mat('1', '', name: 'Sandpaper'), mat('2', '   ', name: 'Tape'), mat('3', 'Paint', name: 'Gloss')];
    expect(typeTiles(catalog).map((t) => t.label), ['Paint']);
    expect(itemsOfTile(catalog, null).map((c) => c.id), ['3', '1', '2']);
    expect(searchAll(catalog, 'sandpaper').map((c) => c.id), ['1']);
  });

  test('icons: Cement & sand → bag, Steel & wire → bars, Plumbing → pipe, Paint → brush, Misc → box', () {
    expect(tileIconFor('Cement & sand'), TileIcon.bag);
    expect(tileIconFor('Steel & wire'), TileIcon.bars);
    expect(tileIconFor('Plumbing'), TileIcon.pipe);
    expect(tileIconFor('Paint'), TileIcon.brush);
    expect(tileIconFor('Misc'), TileIcon.box);
    expect(tileIconFor('Plywood'), TileIcon.plank);
    expect(tileIconFor('Nails'), TileIcon.screw);
    expect(tileIconFor('Electrical'), TileIcon.bolt);
    expect(tileIconFor('GI sheet'), TileIcon.roof);
    expect(tileIconFor('Hollow blocks'), TileIcon.bag, reason: 'not a lock');
    expect(tileIconFor('Locks'), TileIcon.lock);
    expect(tileIconFor('Aluminum Skirting Board'), TileIcon.plank, reason: 'a board before aluminum');
    expect(tileIconFor('Toilet Partition'), TileIcon.panels);
    expect(tileIconFor('Glass Door Hardware'), TileIcon.door);
  });

  test('colours match the board', () {
    expect(tileColors(TileIcon.bag), (bg: const Color(0xFFEFE8DA), fg: const Color(0xFF7C5E2A)));
    expect(tileColors(TileIcon.brush), (bg: const Color(0xFFF0E4EE), fg: const Color(0xFF8A3F78)));
    expect(tileColors(TileIcon.wrench), (bg: const Color(0xFFE2EEE5), fg: const Color(0xFF1A5C3A)));
    expect(tileColors(TileIcon.box).fg, const Color(0xFF55554F));
  });

  test('itemsOfTile sorts A–Z by name then spec', () {
    final catalog = [
      mat('1', 'Paint', name: 'Zinc', spec: 'a'),
      mat('2', 'Paint', name: 'Brush', spec: '2in'),
      mat('3', 'Paint', name: 'Brush', spec: '1in'),
    ];
    final tile = typeTiles(catalog).single;
    expect(itemsOfTile(catalog, tile).map((c) => c.id), ['3', '2', '1']);
  });

  test('searchAll finds materials and tools, materials first', () {
    final catalog = [tool('t', name: 'Paint scraper'), mat('m', 'Paint', name: 'Paint')];
    expect(searchAll(catalog, 'paint').map((c) => c.id), ['m', 't']);
  });
}
