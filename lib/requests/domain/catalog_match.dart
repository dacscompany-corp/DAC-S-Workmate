/// Finding items on the office's list (pr_catalog) from what a worker typed:
/// Add item's search, and New request's quick-add row (redesign spec §13).
library;

import 'request_models.dart';

/// Add item's list search: the items of [kind] whose name, size or trade
/// contains [query]. Nothing typed lists every item of that kind.
List<CatalogItem> searchCatalog(List<CatalogItem> catalog, ItemKind kind, String query) {
  final q = query.trim().toLowerCase();
  return [
    for (final c in catalog)
      if (c.kind == kind && (q.isEmpty || '${c.name} ${c.spec} ${c.category}'.toLowerCase().contains(q))) c,
  ];
}

/// Where Add item opens for a name typed in the quick-add row: the first kind
/// (Material, then Tool) whose list search finds it, or null when nothing on
/// the list does — Add item then starts on "Describe it".
ItemKind? listKindFor(List<CatalogItem> catalog, String typed) =>
    ItemKind.values.where((k) => searchCatalog(catalog, k, typed).isNotEmpty).firstOrNull;

/// The one list item a quick-add name names, so + can add it at once: every
/// typed word is a whole word of its name or size, and of no other item.
/// Part of a word ("sand" is not "Sandpaper") or the trade alone never
/// chooses an item; two that fit ("cement": 40kg and 25kg) choose neither.
CatalogItem? quickAddFit(List<CatalogItem> catalog, String typed) {
  final want = _words(typed);
  if (want.isEmpty) return null;
  final fits = catalog.where((c) => _words('${c.name} ${c.spec}').toSet().containsAll(want)).take(2).toList();
  return fits.length == 1 ? fits.single : null;
}

/// Lower-case letters and digits, split at everything else ("1/2 in" →
/// 1, 2, in; "½" is a digit and stays).
List<String> _words(String text) =>
    text.toLowerCase().split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((w) => w.isNotEmpty).toList();
