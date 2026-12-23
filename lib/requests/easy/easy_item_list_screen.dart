/// Easy Requests' item list (spec §6.3): everything, one type, or a search, with
/// + Add on each row and Write it at the bottom.
library;

import 'package:flutter/material.dart';

import '../../attendance/domain/event_id.dart';
import '../../ui/theme.dart';
import '../../ui/wm_sheet.dart';
import '../domain/quantity.dart';
import '../domain/request_draft.dart';
import '../domain/request_models.dart';
import '../requests_services.dart';
import '../ui/requests_copy.dart';
import 'easy_controller.dart';
import 'easy_copy.dart';
import 'easy_item_photo.dart';
import 'easy_item_sheet.dart';
import 'easy_widgets.dart';
import 'easy_write_it_sheet.dart';
import 'type_tiles.dart';

/// The list for [tile] (null: Everything), or for [text] when it is not empty.
/// [onViewBasket] shows the basket bar while the basket has items, and its View
/// calls it: the home passes openBasket, the basket passes a pop back to itself.
Future<void> openItemList(
  BuildContext context,
  EasyRequestsController c,
  RequestsServices s, {
  TypeTile? tile,
  String text = '',
  bool focusSearch = false,
  VoidCallback? onViewBasket,
}) =>
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => EasyItemListScreen(controller: c, services: s, tile: tile, text: text, focusSearch: focusSearch, onViewBasket: onViewBasket),
    ));

/// C13 "Change the item": the same list, where a tap picks the new item.
Future<CatalogItem?> pickItem(BuildContext context, EasyRequestsController c) => Navigator.of(context).push<CatalogItem>(MaterialPageRoute(
      builder: (_) => EasyItemListScreen(controller: c, services: null, pick: true),
    ));

class EasyItemListScreen extends StatefulWidget {
  const EasyItemListScreen({
    super.key,
    required this.controller,
    required this.services,
    this.tile,
    this.text = '',
    this.focusSearch = false,
    this.onViewBasket,
    this.pick = false,
  });

  final EasyRequestsController controller;
  final RequestsServices? services;
  final TypeTile? tile;
  final String text;
  final bool focusSearch;
  final VoidCallback? onViewBasket;

  /// A tap returns the item instead of adding it.
  final bool pick;

  @override
  State<EasyItemListScreen> createState() => _EasyItemListScreenState();
}

class _EasyItemListScreenState extends State<EasyItemListScreen> {
  late final _search = TextEditingController(text: widget.text);
  late TypeTile? _tile = widget.tile;

  EasyRequestsController get _c => widget.controller;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _searching => _search.text.trim().isNotEmpty;

  String get _title => _searching
      ? easyResults
      : widget.pick
          ? easyPickTitle
          : _tile?.label ?? easyEverything;

  Future<void> _open(CatalogItem item) async {
    if (widget.pick) return Navigator.of(context).pop(item);
    final line = _c.lineFor(item.id);
    await openItemSheet(
      context,
      _c,
      widget.services!,
      line ?? DraftLine.fromCatalog(newEventId(), item),
      isNew: line == null,
    );
  }

  Future<void> _writeIt() async {
    final line = await openWriteIt(context, name: _search.text.trim());
    if (line == null || !mounted) return;
    await openItemSheet(context, _c, widget.services!, line, isNew: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: WmColors.canvas,
        // In the bar slot, so a toast floats above it instead of over View.
        bottomNavigationBar: widget.onViewBasket == null || widget.pick
            ? null
            : ListenableBuilder(
                listenable: _c,
                builder: (context, _) => _c.basketCount == 0
                    ? const SizedBox.shrink()
                    : SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: BasketBar(_c.basketCount, widget.onViewBasket!))),
              ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _c,
            builder: (context, _) {
              final catalog = _c.refs?.catalog ?? const <CatalogItem>[];
              final items = _searching ? searchAll(catalog, _search.text) : itemsOfTile(catalog, _tile);
              // In one type's list every drawn icon would be the same, so it has
              // pictures only when the office has a photo of something in it.
              final pictures = _searching || _tile == null || items.any((i) => i.coverPath != null);
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
                  child: Row(children: [
                    WmRoundButton(key: const Key('easy-list-back'), icon: Icons.arrow_back, label: easyBack, onTap: () => Navigator.of(context).maybePop()),
                    const SizedBox(width: 4),
                    Expanded(
                      child: TextField(
                        key: const Key('easy-search'),
                        controller: _search,
                        autofocus: widget.focusSearch,
                        textInputAction: TextInputAction.search,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: easySearchHint,
                          prefixIcon: const Icon(Icons.search, color: WmColors.green),
                          contentPadding: const EdgeInsets.symmetric(vertical: 16),
                          fillColor: Colors.white,
                          border: _border(),
                          enabledBorder: _border(),
                          focusedBorder: _border(),
                        ),
                      ),
                    ),
                  ]),
                ),
                Expanded(
                  // Built as it scrolls: the office's list is close to 2,000 items.
                  // A new type or search is a new list, so it starts at its top.
                  child: ListView.builder(
                    key: ValueKey((_tile, _search.text.trim())),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    itemCount: items.length + 2,
                    itemBuilder: (context, i) {
                      if (i == 0) return _top(empty: items.isEmpty);
                      if (i <= items.length) return Padding(padding: const EdgeInsets.only(bottom: 10), child: _row(items[i - 1], picture: pictures));
                      if (widget.pick) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: EasyAction(key: const Key('easy-write-it'), icon: Icons.edit_note, label: easyCantFindWriteIt, onTap: _writeIt),
                      );
                    },
                  ),
                ),
              ]);
            },
          ),
        ),
      );

  /// The type's name with All types, then why there is nothing under it.
  Widget _top({required bool empty}) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(_title, key: const Key('easy-list-title'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.2)),
          ),
          if (_tile != null && !_searching && !widget.pick)
            TextButton(
              key: const Key('easy-all-types'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: WmColors.green),
              onPressed: () => setState(() => _tile = null),
              child: const Text(easyAllTypes, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
        ]),
        const SizedBox(height: 10),
        if (empty && _emptyWords() != null)
          Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text(_emptyWords()!, style: const TextStyle(fontSize: 16, color: WmColors.textSecondary))),
      ]);

  /// Why the list is empty, in words: a search that found nothing, or the
  /// catalogue that did not load. Null when there is nothing to say.
  String? _emptyWords() {
    if (_searching) return easyNothingFound;
    final failure = _c.refsFailure;
    return failure == null ? null : requestFailureCopy(failure).english;
  }

  OutlineInputBorder _border() => OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: WmColors.green, width: 2));

  Widget _row(CatalogItem item, {required bool picture}) {
    final inBasket = widget.pick ? null : _c.lineFor(item.id);
    final icon = item.kind == ItemKind.tool ? TileIcon.wrench : tileIconFor(item.category);
    return EasyCard(
      key: Key('easy-row-${item.id}'),
      onTap: () => _open(item),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        if (picture) ...[ItemPicture(icon, photos: _c.photos, path: item.coverPath, size: 64), const SizedBox(width: 12)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            EasyItemLines(item.spec, item.unit, tool: item.kind == ItemKind.tool),
            if (inBasket != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  easyInBasket(parseQuantity(inBasket.quantity) == null ? inBasket.quantity : formatQuantity(parseQuantity(inBasket.quantity)!), inBasket.unit),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WmColors.green),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 8),
        inBasket != null
            ? _rowButton(Key('easy-edit-${item.id}'), easyEditItem, filled: false, onTap: () => _open(item))
            : _rowButton(Key(widget.pick ? 'easy-pick-${item.id}' : 'easy-add-${item.id}'), widget.pick ? easyPickItem : easyAddItem, filled: true, onTap: () => _open(item)),
      ]),
    );
  }

  Widget _rowButton(Key key, String label, {required bool filled, required VoidCallback onTap}) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    const minSize = Size(72, 48);
    const text = TextStyle(fontSize: 16, fontWeight: FontWeight.w800);
    return filled
        ? FilledButton(key: key, onPressed: onTap, style: FilledButton.styleFrom(minimumSize: minSize, padding: const EdgeInsets.symmetric(horizontal: 14), shape: shape), child: Text(label, style: text))
        : OutlinedButton(
            key: key,
            onPressed: onTap,
            style: OutlinedButton.styleFrom(minimumSize: minSize, padding: const EdgeInsets.symmetric(horizontal: 14), foregroundColor: WmColors.green, side: const BorderSide(color: WmColors.greenBorder, width: 1.5), shape: shape),
            child: Text(label, style: text),
          );
  }
}
