import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/requests/domain/catalog_match.dart';
import 'package:workmate/requests/domain/request_models.dart';

import '../request_fakes.dart' show drill, pipe;

const cement40 = CatalogItem(id: 'k40', kind: ItemKind.material, name: 'Cement', spec: '40kg', unit: 'bag', category: 'masonry');
const cement25 = CatalogItem(id: 'k25', kind: ItemKind.material, name: 'Cement', spec: '25kg', unit: 'bag', category: 'masonry');
const sandpaper = CatalogItem(id: 'sp', kind: ItemKind.material, name: 'Sandpaper', spec: '#120', unit: 'pc', category: '');
const half = CatalogItem(id: 'h', kind: ItemKind.material, name: 'Elbow', spec: '½ in', unit: 'pc', category: 'plumbing');

void main() {
  group('quickAddFit: the one list item a typed name names (whole words of its name or size)', () {
    const list = [pipe, drill, cement40, cement25, sandpaper, half];

    test('one item fits: it is the one', () {
      expect(quickAddFit(list, 'pipe'), pipe);
      expect(quickAddFit(list, 'PVC Pipe'), pipe, reason: 'capitals do not matter');
      expect(quickAddFit(list, '  pvc   pipe '), pipe, reason: 'extra spaces do not matter');
      expect(quickAddFit(list, 'pvc 1/2'), pipe, reason: 'the size counts');
      expect(quickAddFit(list, 'cement 40kg'), cement40);
      expect(quickAddFit(list, 'elbow ½'), half);
      expect(quickAddFit(list, 'drill'), drill, reason: 'tools too');
    });

    test('several items fit: none is chosen', () {
      expect(quickAddFit(list, 'cement'), isNull);
    });

    test('part of a word, the trade, or nothing typed: none is chosen', () {
      expect(quickAddFit(list, 'pip'), isNull, reason: 'part of a word is not the item');
      expect(quickAddFit(list, 'sand'), isNull, reason: 'sand is not Sandpaper');
      expect(quickAddFit(list, 'plumbing'), isNull, reason: 'a trade names no single item');
      expect(quickAddFit(list, 'pipe elbow'), isNull, reason: 'every word must fit the same item');
      expect(quickAddFit(list, ''), isNull);
      expect(quickAddFit(list, ' # '), isNull);
      expect(quickAddFit(const [], 'pipe'), isNull);
    });
  });

  group('searchCatalog: Add item\'s list search', () {
    test('name, size or trade, of the kind shown; nothing typed shows every item of that kind', () {
      const list = [pipe, drill, cement40];
      expect(searchCatalog(list, ItemKind.material, 'pvc'), [pipe]);
      expect(searchCatalog(list, ItemKind.material, 'PLUMB'), [pipe]);
      expect(searchCatalog(list, ItemKind.material, '40'), [cement40]);
      expect(searchCatalog(list, ItemKind.material, ' '), [pipe, cement40]);
      expect(searchCatalog(list, ItemKind.tool, 'pvc'), isEmpty);
      expect(searchCatalog(list, ItemKind.tool, 'dri'), [drill]);
    });
  });

  group('listKindFor: where Add item opens for a typed name', () {
    const list = [pipe, drill];
    test('Material when a material matches, Tool when only a tool does, null when nothing does', () {
      expect(listKindFor(list, 'pv'), ItemKind.material);
      expect(listKindFor(list, 'dri'), ItemKind.tool);
      expect(listKindFor(list, 'Add'), isNull);
      expect(listKindFor(const [], 'pipe'), isNull);
    });
  });
}
