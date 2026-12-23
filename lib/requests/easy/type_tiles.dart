/// Easy Requests' "what kind of item?" tiles (spec C14, §6.2): one tile per
/// material category on the office's list, then Tools. Pure logic.
library;

import 'dart:ui' show Color;

import '../domain/catalog_match.dart';
import '../domain/request_models.dart';
import 'easy_copy.dart';

enum TileIcon {
  bag, bars, plank, screw, pipe, bolt, roof, brush, box, wrench, //
  basket, kitchen, hanger, panels, bath, slidingDoor, door, drawer, lock, handle, edge, lamp, floor, bed, desk, sofa, joint, device, more,
}

class TypeTile {
  const TypeTile({required this.label, required this.icon, this.categoryKey, this.tools = false});

  final String label;
  final TileIcon icon;

  /// Trimmed, lower-cased category; null for Tools.
  final String? categoryKey;
  final bool tools;
}

/// Two rows of four on the Easy home.
const _firstPage = 8;

String _key(String category) => category.trim().toLowerCase();

/// The tiles for [catalog]: every material category, the ones with the most
/// items first (ties A–Z), then Tools when the list has any tool.
List<TypeTile> typeTiles(List<CatalogItem> catalog) {
  final labels = <String, String>{}; // key -> label as first spelled
  final counts = <String, int>{};
  for (final c in catalog) {
    if (c.kind != ItemKind.material) continue;
    final key = _key(c.category);
    if (key.isEmpty) continue;
    labels.putIfAbsent(key, () => c.category.trim());
    counts[key] = (counts[key] ?? 0) + 1;
  }
  final keys = labels.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0 ? byCount : labels[a]!.toLowerCase().compareTo(labels[b]!.toLowerCase());
    });
  return [
    for (final key in keys)
      TypeTile(label: labels[key]!, icon: tileIconFor(labels[key]!), categoryKey: key),
    if (catalog.any((c) => c.kind == ItemKind.tool)) const TypeTile(label: easyToolsTile, icon: TileIcon.wrench, tools: true),
  ];
}

/// More types than the first page holds, so it ends in "More types".
bool hasMoreTypes(List<TypeTile> tiles) => tiles.length > _firstPage;

/// The tiles before "More types" is tapped: all of them when they fit, else
/// the biggest types and Tools, with the last place left for that button.
List<TypeTile> firstTiles(List<TypeTile> tiles) {
  if (!hasMoreTypes(tiles)) return tiles;
  final tools = tiles.where((t) => t.tools);
  return [...tiles.where((t) => !t.tools).take(_firstPage - 1 - tools.length), ...tools];
}

/// The first row whose word a category contains gives its picture, so a word
/// that says more ("partition", "door") stands above one that says less
/// ("toilet", "hardware").
const _iconWords = <(TileIcon, List<String>)>[
  (TileIcon.bag, ['cement', 'sand', 'gravel', 'concrete', 'block']),
  (TileIcon.basket, ['basket']),
  (TileIcon.kitchen, ['kitchen']),
  (TileIcon.hanger, ['wardrobe', 'closet']),
  (TileIcon.panels, ['partition']),
  (TileIcon.bath, ['toilet', 'bath', 'shower']),
  (TileIcon.slidingDoor, ['sliding']),
  (TileIcon.drawer, ['drawer', 'tandem']),
  (TileIcon.lock, ['lock']),
  (TileIcon.door, ['door', 'hinge']),
  (TileIcon.handle, ['handle', 'knob']),
  (TileIcon.edge, ['edgeband', 'edge band', 'edging']),
  (TileIcon.plank, ['wood', 'lumber', 'plywood', 'board']),
  (TileIcon.bars, ['steel', 'rebar', 'bar', 'alumin', 'profile']),
  (TileIcon.screw, ['nail', 'screw', 'bolt', 'hardware']),
  (TileIcon.pipe, ['pipe', 'plumb', 'pvc']),
  (TileIcon.bolt, ['electric', 'wire', 'cable']),
  (TileIcon.lamp, ['light', 'lamp']),
  (TileIcon.roof, ['roof', 'gi sheet']),
  (TileIcon.brush, ['paint']),
  (TileIcon.floor, ['floor', 'tile']),
  (TileIcon.sofa, ['furniture']),
  (TileIcon.bed, ['murphy', 'bed']),
  (TileIcon.desk, ['office', 'desk', 'table']),
  (TileIcon.joint, ['connector', 'fastener']),
  (TileIcon.device, ['device', 'mechanism']),
];

/// The icon for a category: the first row above whose word it contains.
TileIcon tileIconFor(String category) {
  final c = category.toLowerCase();
  for (final (icon, words) in _iconWords) {
    if (words.any(c.contains)) return icon;
  }
  return TileIcon.box;
}

const _colors = <TileIcon, ({Color bg, Color fg})>{
  TileIcon.bag: (bg: Color(0xFFEFE8DA), fg: Color(0xFF7C5E2A)),
  TileIcon.bars: (bg: Color(0xFFE3E8EE), fg: Color(0xFF44566B)),
  TileIcon.plank: (bg: Color(0xFFF1E6D6), fg: Color(0xFF8A5A2B)),
  TileIcon.screw: (bg: Color(0xFFE8E6F0), fg: Color(0xFF5A4E86)),
  TileIcon.pipe: (bg: Color(0xFFDDEEF0), fg: Color(0xFF2F6C76)),
  TileIcon.bolt: (bg: Color(0xFFFBF0D2), fg: Color(0xFF8F6200)),
  TileIcon.roof: (bg: Color(0xFFF3E1DC), fg: Color(0xFF9A4A36)),
  TileIcon.wrench: (bg: Color(0xFFE2EEE5), fg: Color(0xFF1A5C3A)),
  TileIcon.box: (bg: Color(0xFFECEDE8), fg: Color(0xFF55554F)),
  TileIcon.brush: (bg: Color(0xFFF0E4EE), fg: Color(0xFF8A3F78)),
  TileIcon.kitchen: (bg: Color(0xFFDDEEF0), fg: Color(0xFF2F6C76)),
  TileIcon.basket: (bg: Color(0xFFE4EFD9), fg: Color(0xFF4C6B22)),
  TileIcon.handle: (bg: Color(0xFFE8E6F0), fg: Color(0xFF5A4E86)),
  TileIcon.sofa: (bg: Color(0xFFF3E1DC), fg: Color(0xFF9A4A36)),
  TileIcon.lamp: (bg: Color(0xFFFBF0D2), fg: Color(0xFF8F6200)),
  TileIcon.panels: (bg: Color(0xFFDFE9F5), fg: Color(0xFF2C5C8F)),
  TileIcon.hanger: (bg: Color(0xFFF0E4EE), fg: Color(0xFF8A3F78)),
  TileIcon.edge: (bg: Color(0xFFEFE8DA), fg: Color(0xFF7C5E2A)),
  TileIcon.slidingDoor: (bg: Color(0xFFE2EEE5), fg: Color(0xFF1A5C3A)),
  TileIcon.door: (bg: Color(0xFFF1E6D6), fg: Color(0xFF8A5A2B)),
  TileIcon.drawer: (bg: Color(0xFFE3E8EE), fg: Color(0xFF44566B)),
  TileIcon.lock: (bg: Color(0xFFF5E0E4), fg: Color(0xFF97374C)),
  TileIcon.bath: (bg: Color(0xFFDCEFF5), fg: Color(0xFF1F6580)),
  TileIcon.floor: (bg: Color(0xFFEFE8DA), fg: Color(0xFF7C5E2A)),
  TileIcon.bed: (bg: Color(0xFFE8E6F0), fg: Color(0xFF5A4E86)),
  TileIcon.desk: (bg: Color(0xFFE4EFD9), fg: Color(0xFF4C6B22)),
  TileIcon.joint: (bg: Color(0xFFDFE9F5), fg: Color(0xFF2C5C8F)),
  TileIcon.device: (bg: Color(0xFFF3E1DC), fg: Color(0xFF9A4A36)),
  TileIcon.more: (bg: Color(0xFFE2EEE5), fg: Color(0xFF1A5C3A)),
};

({Color bg, Color fg}) tileColors(TileIcon icon) => _colors[icon]!;

int _byNameThenSpec(CatalogItem a, CatalogItem b) {
  final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return byName != 0 ? byName : a.spec.toLowerCase().compareTo(b.spec.toLowerCase());
}

/// What a tile lists, A–Z by name then size. A null [tile] is Everything.
List<CatalogItem> itemsOfTile(List<CatalogItem> catalog, TypeTile? tile) {
  final items = [
    for (final c in catalog)
      if (tile == null ||
          (tile.tools ? c.kind == ItemKind.tool : c.kind == ItemKind.material && _key(c.category) == tile.categoryKey))
        c,
  ];
  return items..sort(_byNameThenSpec);
}

/// A search across the whole list: materials first, then tools.
List<CatalogItem> searchAll(List<CatalogItem> catalog, String text) =>
    [for (final kind in ItemKind.values) ...searchCatalog(catalog, kind, text)];
