/// The Easy Requests home, the Requests tab of a worker who has the switch on
/// (spec §6.1): greeting, Deliver to, search, the red card, type tiles, Ask
/// again, My requests and the basket bar.
library;

import 'package:flutter/material.dart';

import '../../attendance/domain/event_id.dart';
import '../../attendance/ui/formats.dart';
import '../../history/data/history_api.dart';
import '../../history/domain/history_models.dart';
import '../../history/ui/find_previous_screen.dart';
import '../../ui/theme.dart';
import '../data/requests_api.dart';
import '../domain/quantity.dart';
import '../domain/request_draft.dart';
import '../domain/request_models.dart';
import '../domain/request_status.dart';
import '../list/requests_controller.dart';
import '../requests_services.dart';
import '../ui/requests_copy.dart';
import 'easy_basket_screen.dart';
import 'easy_controller.dart';
import 'easy_copy.dart';
import 'easy_item_photo.dart';
import 'easy_deliver_to_sheet.dart';
import 'easy_item_list_screen.dart';
import 'easy_item_sheet.dart';
import 'easy_openers.dart';
import 'easy_rules.dart';
import 'easy_status.dart';
import 'easy_widgets.dart';
import 'type_tiles.dart';

class EasyHomeScreen extends StatefulWidget {
  const EasyHomeScreen({
    super.key,
    required this.controller,
    required this.list,
    required this.services,
    this.now = DateTime.now,
  });

  final EasyRequestsController controller;
  final RequestsController list;
  final RequestsServices services;
  final DateTime Function() now;

  @override
  State<EasyHomeScreen> createState() => _EasyHomeScreenState();
}

class _EasyHomeScreenState extends State<EasyHomeScreen> {
  /// What is being opened now. A second tap on the same kind of thing waits
  /// until the route it opened has returned.
  final _busy = <String>{};

  /// "More types" was tapped: every type shows.
  bool _allTypes = false;

  /// Which of My requests show. Back to all each time the tab is opened.
  EasyFilter _filter = EasyFilter.all;

  EasyRequestsController get _c => widget.controller;
  RequestsController get _list => widget.list;
  RequestsServices get _s => widget.services;

  Future<void> _once(String slot, Future<void> Function() open) async {
    if (!_busy.add(slot)) return;
    try {
      await open();
    } finally {
      _busy.remove(slot);
    }
  }

  Future<void> _refresh() => Future.wait([_list.refresh(), _c.start()]);

  /// The basket's View: from the bar here, and from the item list over this page.
  Future<void> _viewBasket() => _once('view', () => openBasket(context, _c, _list, _s));

  Future<void> _openList({TypeTile? tile, bool focusSearch = false}) =>
      _once('nav', () => openItemList(context, _c, _s, tile: tile, focusSearch: focusSearch, onViewBasket: _viewBasket));

  Future<void> _openEntry(RequestEntry e) => _once('nav', () => easyOpenEntry(context, _c, _list, _s, e));

  Future<void> _askAgain(AskAgainItem a) => _once('nav', () {
        final line = _c.lineFor(a.item.id);
        return openItemSheet(context, _c, _s, line ?? askAgainLine(newEventId(), a), isNew: line == null, toastLift: basketBarLift);
      });

  Future<void> _seeAll(HistoryApi history) => _once('nav', () async {
        final refs = _c.refs;
        final pick = await Navigator.of(context).push<HistoryPick>(MaterialPageRoute(
          builder: (_) => FindPreviousScreen(
            history: history,
            projects: historyProjects(refs?.destinations ?? const []),
            categories: historyCategories(refs?.catalog ?? const []),
          ),
        ));
        if (pick == null || !mounted) return;
        final line = _c.lineFor(pick.itemId);
        await openItemSheet(context, _c, _s, line ?? DraftLine.fromHistory(newEventId(), pick), isNew: line == null, toastLift: basketBarLift);
      });

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListenableBuilder(
              listenable: Listenable.merge([_c, _list]),
              builder: (context, _) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
                // The same top as every other tab.
                const Text(easyHomeTitle, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                const Text(easyHomeSub, style: TextStyle(fontSize: 14, color: WmColors.textMuted)),
                const SizedBox(height: 14),
                _body(),
              ]),
            ),
          ),
        ),
        ListenableBuilder(
          listenable: _c,
          builder: (context, _) => _c.basketCount == 0
              ? const SizedBox.shrink()
              : Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: BasketBar(_c.basketCount, _viewBasket)),
        ),
      ]);

  Widget _body() {
    final refs = _c.refs;
    final entries = easyOrder(_list.all, basketId: _c.basket?.draft.id);
    final groups = [for (final e in entries) easyFilterOf(e)];
    // One kind only: nothing to sort out, unless a button is already pressed.
    final filtering = groups.toSet().length > 1 || (_filter != EasyFilter.all && entries.isNotEmpty);
    final shown = [for (final (i, e) in entries.indexed) if (!filtering || _filter == EasyFilter.all || groups[i] == _filter) e];
    final history = _s.history;
    final asked = refs == null ? const <AskAgainItem>[] : askAgainItems(_list.all, refs.catalog);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EasyDeliverToCard(
        destination: _c.deliverTo,
        teamName: _c.teamName,
        closed: _c.destinationClosed,
        onTap: () => _once('nav', () => openDeliverTo(context, _c)),
      ),
      if (refs != null) ...[const SizedBox(height: 14), _searchBar()],
      ..._notices(),
      if (easyAttentionCount(_list.all) > 0) ...[const SizedBox(height: 14), _redCard(entries)],
      if (refs != null) ...[_section(easyWhatDoYouNeed), _tiles(typeTiles(refs.catalog))],
      if (asked.isNotEmpty) ...[_askTitle(history), _askAgainRow(asked, history)],
      _section(easyMyRequestsTitle),
      if (_list.loading && entries.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      if (!_list.loading && entries.isEmpty && _list.failure == null)
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text(easyNothingYet, style: TextStyle(fontSize: 16, color: WmColors.textMuted))),
      if (filtering) ...[
        EasyFilterBar(
          counts: {for (final f in EasyFilter.values) f: f == EasyFilter.all ? entries.length : groups.where((g) => g == f).length},
          selected: _filter,
          onTap: (f) => setState(() => _filter = f),
        ),
        const SizedBox(height: 14),
        if (shown.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text(easyFilterNone, style: TextStyle(fontSize: 16, color: WmColors.textMuted))),
      ],
      for (final e in shown) Padding(padding: const EdgeInsets.only(bottom: 12), child: _requestCard(e)),
    ]);
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.2)),
      );

  /// The Ask again title, with See all at its right so it is never only a swipe away (§7).
  Widget _askTitle(HistoryApi? history) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Row(children: [
          const Expanded(child: Text(easyAskAgainTitle, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.2))),
          if (history != null)
            TextButton(
              key: const Key('easy-ask-see-all-title'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: WmColors.green),
              onPressed: () => _seeAll(history),
              child: const Text(easySeeAll, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
        ]),
      );

  Widget _searchBar() => EasyCard(
        key: const Key('easy-home-search'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        onTap: () => _openList(focusSearch: true),
        const Row(children: [
          Icon(Icons.search, color: WmColors.green, size: 26),
          SizedBox(width: 12),
          Expanded(child: Text(easySearchBarHint, style: TextStyle(fontSize: 17, color: WmColors.textMuted))),
        ]),
      );

  /// The no-signal line, or today's failure in English, under the search bar.
  List<Widget> _notices() {
    final failure = _list.failure;
    final savedAt = _list.view?.fetchedAt;
    final lines = <(String, Color)>[];
    if (failure != null && savedAt != null) {
      lines.add((easyNoSignalSaved(dayMonth(savedAt), clockTime(savedAt)), WmColors.brown));
    } else if (failure != null) {
      lines.add((requestFailureCopy(failure).english, WmColors.danger));
    }
    final refsFailure = _c.refsFailure;
    if (_c.refs == null && refsFailure != null) {
      final text = requestFailureCopy(refsFailure).english;
      if (!lines.any((l) => l.$1 == text)) lines.add((text, WmColors.danger));
    }
    return [
      for (final (text, color) in lines)
        Padding(padding: const EdgeInsets.only(top: 12), child: Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color))),
    ];
  }

  Widget _redCard(List<RequestEntry> entries) {
    final first = entries.firstWhere((e) => e.state == SyncState.failed && (e.remote?.mine ?? true));
    return Material(
      key: const Key('easy-red-card'),
      color: WmColors.dangerTint,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _openEntry(first),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Icon(Icons.error_outline, color: WmColors.danger, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(easyRedCardTitle(easyAttentionCount(_list.all)), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WmColors.danger)),
                  const Text(easyTapToSee, style: TextStyle(fontSize: 15, color: WmColors.textSecondary)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _tiles(List<TypeTile> all) {
    final buttons = [
      for (final t in _allTypes ? all : firstTiles(all)) TypeTileButton(t, () => _openList(tile: t)),
      if (hasMoreTypes(all)) TypeTileButton.more(open: _allTypes, onTap: () => setState(() => _allTypes = !_allTypes)),
    ];
    return Column(children: [
      for (var i = 0; i < buttons.length; i += 4)
        // From the top, so the pictures line up whether a name takes one line or two.
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var j = i; j < i + 4; j++) Expanded(child: j < buttons.length ? buttons[j] : const SizedBox.shrink()),
        ]),
    ]);
  }

  /// Cards are sized from the row's width so the next one always peeks in.
  Widget _askAgainRow(List<AskAgainItem> asked, HistoryApi? history) => LayoutBuilder(
        builder: (context, box) {
          final width = ((box.maxWidth - 12) / 2.3).clamp(130.0, 170.0);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final a in asked) Padding(padding: const EdgeInsets.only(right: 12), child: SizedBox(width: width, child: _askCard(a))),
                if (history != null) Padding(padding: const EdgeInsets.only(right: 12), child: SizedBox(width: 120, child: _seeAllCard(history))),
              ]),
            ),
          );
        },
      );

  Widget _askCard(AskAgainItem a) {
    final item = a.item;
    final icon = item.kind == ItemKind.tool ? TileIcon.wrench : tileIconFor(item.category);
    final amount = formatQuantity(a.lastQuantity);
    return EasyCard(
      key: Key('easy-ask-${item.id}'),
      padding: const EdgeInsets.all(12),
      onTap: () => _askAgain(a),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          ItemPicture(icon, photos: _c.photos, path: item.coverPath, size: 64),
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(color: WmColors.green, shape: BoxShape.circle),
            child: const Icon(Icons.add, color: Colors.white, size: 22),
          ),
        ]),
        const SizedBox(height: 10),
        Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, height: 1.2)),
        const SizedBox(height: 2),
        Text(easyLastTime(amount, item.unit), style: const TextStyle(fontSize: 15, color: WmColors.textMuted)),
      ]),
    );
  }

  Widget _seeAllCard(HistoryApi history) => EasyCard(
        key: const Key('easy-ask-see-all'),
        padding: const EdgeInsets.all(12),
        onTap: () => _seeAll(history),
        const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.history, color: WmColors.green, size: 30),
          SizedBox(height: 8),
          Text(easySeeAll, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WmColors.green)),
        ]),
      );

  Widget _requestCard(RequestEntry e) {
    final r = e.remote;
    final look = easyCardLook(e, _list.lineScopes, widget.now());
    final title = r?.projectName ?? e.draft?.destination?.projectName ?? easyChoosePlace;
    final count = r?.lines.length ?? e.draft?.lines.length ?? 0;
    final theirs = r != null && !r.mine;
    final first = theirs ? r.requesterName.trim().split(' ').first : '';
    final lineColor = switch (look.tone) {
      EasyTone.red => WmColors.danger,
      EasyTone.brown => WmColors.brown,
      _ => WmColors.textSecondary,
    };
    final pill = EasyPill(look.pill, look.tone);
    // With big letters the label goes under the name, or a long one ("Office
    // checking") leaves the project too little room and breaks its words.
    final bigLetters = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    return EasyCard(
      key: Key('easy-req-${e.key}'),
      onTap: () => _openEntry(e),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: WmColors.greenTint, borderRadius: BorderRadius.circular(16)),
            child: const Icon(Icons.apartment_outlined, color: WmColors.green, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.2)),
              Wrap(children: [
                if (first.isNotEmpty) Text(easyTeamRequest(first), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WmColors.textSecondary)),
                Text('${first.isNotEmpty ? ' · ' : ''}${easyItemCount(count)} · ${dayMonth(e.sortTime)}', style: const TextStyle(fontSize: 15, color: WmColors.textMuted)),
              ]),
              if (bigLetters) ...[const SizedBox(height: 8), pill],
            ]),
          ),
          if (!bigLetters) ...[const SizedBox(width: 8), ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: pill)],
        ]),
        if (look.barParts > 0) ...[const SizedBox(height: 12), EasyBar4(look.barParts, look.barTone)],
        const SizedBox(height: 10),
        Text(look.line, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: lineColor)),
        if (look.chip case final chip?) ...[const SizedBox(height: 8), _chip(chip)],
      ]),
    );
  }

  Widget _chip(EasyChip chip) {
    final c = easyToneColors(chip.held ? EasyTone.brown : EasyTone.green);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(chip.held ? Icons.pause_circle_outline : Icons.local_shipping_outlined, size: 18, color: c.fg),
          const SizedBox(width: 6),
          Flexible(child: Text(chip.text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.fg))),
        ]),
      ),
    );
  }
}
