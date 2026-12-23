/// Easy Requests' basket (spec §6.6): the Deliver to card, one card per item,
/// Add more items, a note for the office, Save for later, Empty the basket, and
/// Send to the office, which stays tappable while it looks grey.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../../ui/wm_sheet.dart';
import '../domain/request_draft.dart';
import '../domain/request_failure.dart';
import '../domain/request_models.dart';
import '../compose/compose_controller.dart';
import '../domain/request_status.dart' show calendarDay;
import '../list/requests_controller.dart';
import '../requests_services.dart';
import '../ui/requests_copy.dart';
import 'easy_controller.dart';
import 'easy_copy.dart';
import 'easy_item_photo.dart';
import 'easy_deliver_to_sheet.dart';
import 'easy_item_list_screen.dart';
import 'easy_item_sheet.dart';
import 'easy_rules.dart';
import 'easy_sent_screen.dart';
import 'easy_status.dart' show EasyTone;
import 'easy_widgets.dart';
import 'type_tiles.dart';

/// [notice] is a toast the basket shows once nothing covers it: after the
/// Deliver to that Fix it opens by itself closes, or at once when none opens.
Route<void> basketRoute(EasyRequestsController c, RequestsController list, RequestsServices s, {String? notice}) =>
    MaterialPageRoute<void>(builder: (_) => EasyBasketScreen(controller: c, list: list, services: s, notice: notice));

/// The basket Fix it already opened Deliver to for: it opens once per Fix it
/// (each one makes a new basket), not each time the page is shown.
final _autoOpened = Expando<ComposeController>('easy-fix-opened');

class EasyBasketScreen extends StatefulWidget {
  const EasyBasketScreen({super.key, required this.controller, required this.list, required this.services, this.notice});

  final String? notice;

  final EasyRequestsController controller;
  final RequestsController list;
  final RequestsServices services;

  @override
  State<EasyBasketScreen> createState() => _EasyBasketScreenState();
}

class _EasyBasketScreenState extends State<EasyBasketScreen> {
  bool _busy = false;
  bool _tried = false;

  EasyRequestsController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_openFixQuestion()));
  }

  /// C19: the reason Fix it was given asks its question by itself.
  Future<void> _openFixQuestion() async {
    final b = _c.basket;
    if (mounted && b != null && _c.fixOpen == FixOpen.deliverTo && !identical(_autoOpened[_c], b)) {
      _autoOpened[_c] = b;
      await openDeliverTo(context, _c);
    }
    final notice = widget.notice;
    if (!mounted || notice == null) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(notice)));
  }

  List<DraftIssue> get _issues {
    final d = _c.basket?.draft;
    return d == null ? const [DraftIssue(DraftIssueKind.noLines)] : draftIssues(d);
  }

  /// What a tap on Send says is missing: the spec's three, else the first
  /// problem in plain words.
  String? _say(List<DraftIssue> issues) {
    if (!_tried || issues.isEmpty) return null;
    bool has(DraftIssueKind k) => issues.any((i) => i.kind == k);
    if (has(DraftIssueKind.noLines)) return easySayAddFirst;
    if (has(DraftIssueKind.noDestination)) return easySayChoosePlace;
    if (has(DraftIssueKind.badQuantity)) return easySayHowMany;
    return draftIssueText(issues.first.kind);
  }

  bool _gone(DraftLine l) {
    final id = l.catalogItemId;
    // The basket's own read is the fresh one Fix it judged by (R9a).
    final refs = _c.basket?.refs ?? _c.refs;
    return id != null && (refs == null || !refs.catalog.any((x) => x.id == id));
  }

  bool get _goneRefusal => _c.basketRefusal == RequestFailure.badCatalogItem;

  /// Fix it's marks last only while the problem does (the item is changed, the
  /// amount is entered).
  bool _fixMarked(DraftLine l, int i, List<DraftIssue> issues) {
    if (!_c.markedLines.contains(l.id)) return false;
    return _goneRefusal ? _gone(l) : issues.any((x) => x.line == i);
  }

  Future<void> _save(DraftLine l) async {
    try {
      await _c.putLine(l);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(easyNotSaved)));
    }
  }

  Future<void> _send() async {
    if (_busy) return;
    final issues = _issues;
    if (issues.isNotEmpty) {
      setState(() => _tried = true);
      final kinds = issues.map((i) => i.kind);
      if (!kinds.contains(DraftIssueKind.noLines) && kinds.contains(DraftIssueKind.noDestination)) unawaited(openDeliverTo(context, _c));
      return;
    }
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    final sent = await _c.send();
    if (!mounted) return;
    if (sent && (route?.isCurrent ?? true)) {
      unawaited(nav.pushReplacement(sentRoute(_c, widget.list, widget.services)));
      return;
    }
    setState(() => _busy = false);
  }

  Future<void> _later() async {
    if (_busy) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _c.saveForLater();
    } catch (_) {
      // The draft is already on the phone; only the pointer failed.
    }
    if (mounted && (route?.isCurrent ?? true)) nav.pop();
    messenger.clearSnackBars();
    messenger.showSnackBar(const SnackBar(content: Text(easySavedForLater)));
  }

  Future<void> _empty() async {
    if (_busy) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(easyEmptyTitle, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
        content: const Text(easyEmptyBody, style: TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            key: const Key('easy-confirm-no'),
            style: TextButton.styleFrom(minimumSize: const Size(72, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(easyKeepIt, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          TextButton(
            key: const Key('easy-confirm-yes'),
            style: TextButton.styleFrom(minimumSize: const Size(72, 48), foregroundColor: WmColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(easyEmptyIt, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted || _busy) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _c.emptyBasket();
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text(easyNotSaved)));
      if (mounted) setState(() => _busy = false);
      return;
    }
    if (mounted && (route?.isCurrent ?? true)) nav.pop();
  }

  /// The item list on top of the basket; its View comes back here.
  void _addMore() {
    final route = ModalRoute.of(context);
    unawaited(openItemList(context, _c, widget.services, onViewBasket: () => Navigator.of(context).popUntil((r) => r == route)));
  }

  /// C13 for an item the catalogue no longer has: pick another and keep the
  /// amount, urgency, photos, notes, member and scope pick.
  Future<void> _changeGone(DraftLine l) async {
    final item = await pickItem(context, _c);
    if (item == null || !mounted) return;
    await _save(l.copyWith(
      kind: item.kind,
      catalogItemId: item.id,
      description: item.name,
      spec: item.spec,
      unit: item.unit,
      category: item.category,
      refKind: null,
      refId: null,
      refCoverPath: null,
      memberId: item.kind == ItemKind.tool ? null : l.memberId,
      memberName: item.kind == ItemKind.tool ? null : l.memberName,
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: WmColors.canvas,
        bottomNavigationBar: ListenableBuilder(listenable: _c, builder: (context, _) => _footer()),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _c,
            builder: (context, _) {
              final lines = _c.basket?.draft.lines ?? const <DraftLine>[];
              final issues = _issues;
              final refusal = _c.basketRefusal;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
                  child: Row(children: [
                    WmRoundButton(key: const Key('easy-basket-back'), icon: Icons.arrow_back, label: easyBack, onTap: () => Navigator.of(context).maybePop()),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text(easyBasketTitle, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.2)),
                        Text(easyBasketCount(lines.length), style: const TextStyle(fontSize: 15, color: WmColors.textMuted)),
                      ]),
                    ),
                  ]),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    children: [
                      if (refusal != null)
                        Container(
                          key: const Key('easy-fix-box'),
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: WmColors.dangerTint, borderRadius: BorderRadius.circular(20)),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Icon(Icons.error_outline, color: WmColors.danger, size: 26),
                            const SizedBox(width: 10),
                            Expanded(child: Text(requestFailureCopy(refusal).english, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WmColors.danger))),
                          ]),
                        ),
                      EasyDeliverToCard(
                        key: const Key('easy-deliver-card'),
                        destination: _c.deliverTo,
                        teamName: _c.teamName,
                        closed: _c.destinationClosed,
                        onTap: () => openDeliverTo(context, _c),
                      ),
                      const SizedBox(height: 14),
                      if (lines.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text(easyBasketEmpty, style: TextStyle(fontSize: 16, color: WmColors.textSecondary))),
                      for (var i = 0; i < lines.length; i++)
                        Padding(padding: const EdgeInsets.only(bottom: 12), child: _itemCard(lines[i], red: (_tried && issues.any((x) => x.line == i)) || _fixMarked(lines[i], i, issues))),
                      _DashedButton(key: const Key('easy-add-more'), icon: Icons.add, label: easyAddMoreItems, onTap: _addMore),
                      const SizedBox(height: 12),
                      EasyCard(
                        key: const Key('easy-add-note-office'),
                        onTap: () => showWmSheet<void>(context, builder: (_) => _NoteSheet(controller: _c)),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 40),
                          child: Row(children: [
                            const Icon(Icons.edit_note, color: WmColors.green, size: 28),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Text(easyAddNoteForOffice, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                                if ((_c.basket?.draft.note ?? '').trim().isNotEmpty)
                                  Text(_c.basket!.draft.note.trim(), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, color: WmColors.textSecondary)),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 18),
                      // D4: nothing to save or empty while the basket has no items.
                      if (lines.isNotEmpty) ...[
                        EasyAction(key: const Key('easy-save-later'), icon: Icons.bookmark_border, label: easySaveForLater, onTap: _busy ? null : _later),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          key: const Key('easy-empty-basket'),
                          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(52), foregroundColor: WmColors.danger),
                          onPressed: _busy ? null : _empty,
                          icon: const Icon(Icons.delete_outline, size: 24),
                          label: const Text(easyEmptyBasket, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ],
                  ),
                ),
              ]);
            },
          ),
        ),
      );

  Widget _footer() {
    final issues = _issues;
    final say = _c.basket?.sendFailure != null ? requestFailureCopy(_c.basket!.sendFailure!).english : _say(issues);
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, -4))]),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (say != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(say, key: const Key('easy-send-say'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WmColors.danger))),
          FilledButton(
            key: const Key('easy-send'),
            onPressed: _busy ? null : _send,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(60),
              backgroundColor: issues.isEmpty ? WmColors.green : WmColors.textDisabled,
              disabledBackgroundColor: WmColors.green,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            ),
            child: _busy
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.send, size: 22, color: Colors.white),
                    SizedBox(width: 10),
                    Flexible(child: Text(easySendToOffice, textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white))),
                  ]),
          ),
        ]),
      ),
    );
  }

  Widget _itemCard(DraftLine l, {required bool red}) {
    final tool = l.kind == ItemKind.tool;
    final gone = _goneRefusal && red && _gone(l);
    final day = l.neededBy == null ? null : calendarDay(l.neededBy!);
    final card = EasyCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ItemPicture(tool ? TileIcon.wrench : tileIconFor(l.category), photos: _c.photos, path: _c.coverOf(l.catalogItemId), size: 64),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.description, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              EasyItemLines(l.spec, l.unit, tool: tool),
              if (l.urgent || l.photos.isNotEmpty || l.notes.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    if (l.urgent) EasyPill(easyTagUrgent(day), EasyTone.red),
                    if (l.photos.isNotEmpty) EasyPill(easyTagPhotos(l.photos.length), EasyTone.grey),
                    if (l.notes.trim().isNotEmpty) EasyPill(easyTagNote, EasyTone.grey),
                  ]),
                ),
              if (gone) const Padding(padding: EdgeInsets.only(top: 6), child: Text(easyNoLongerInList, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WmColors.danger))),
            ]),
          ),
          const SizedBox(width: 8),
          if (gone)
            FilledButton(
              key: Key('easy-gone-change-${l.id}'),
              style: FilledButton.styleFrom(minimumSize: const Size(72, 48), padding: const EdgeInsets.symmetric(horizontal: 14), backgroundColor: WmColors.danger),
              onPressed: () => _changeGone(l),
              child: const Text(easyChangeIt, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            )
          else
            OutlinedButton(
              key: Key('easy-line-edit-${l.id}'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(72, 48), padding: const EdgeInsets.symmetric(horizontal: 14), foregroundColor: WmColors.green, side: const BorderSide(color: WmColors.greenBorder, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              onPressed: () => openItemSheet(context, _c, widget.services, l, isNew: false),
              child: const Text(easyEditItem, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
        ]),
        const SizedBox(height: 14),
        BigStepper(
          text: l.quantity,
          unit: l.unit,
          onChanged: (t) => unawaited(_save(l.copyWith(quantity: t))),
          onBin: () => unawaited(removeItem(context, _c, l)),
        ),
      ]),
    );
    // The border is drawn over the card, so the card (and the stepper's text
    // field in it) is the same widget whether it is red or not.
    return KeyedSubtree(
      key: Key('easy-line-${l.id}'),
      child: Stack(children: [
        card,
        if (red)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                key: Key('easy-line-red-${l.id}'),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: WmColors.danger, width: 2)),
              ),
            ),
          ),
      ]),
    );
  }
}

/// The Deliver to card (spec §6.1, §6.6): the project, the work and who it is
/// for, with Change. White, and red-bordered while no project is chosen.
class EasyDeliverToCard extends StatelessWidget {
  const EasyDeliverToCard({super.key, required this.destination, required this.teamName, required this.onTap, this.closed = false});

  final Destination? destination;
  final String? teamName;
  final VoidCallback onTap;

  /// F3: the place is no longer open for requests: a red border and the reason.
  final bool closed;

  @override
  Widget build(BuildContext context) {
    final d = destination;
    final card = Stack(children: [
      EasyCard(
        onTap: onTap,
        Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: WmColors.greenTint, borderRadius: BorderRadius.circular(16)),
            child: const Icon(Icons.place_outlined, color: WmColors.green, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(easyDeliverTitle, style: TextStyle(fontSize: 15, color: WmColors.textMuted)),
              Text(d?.projectName ?? easyChoosePlace, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text(d == null ? easyWhereShouldItGo : '${d.workName} · ${teamName ?? easyJustMe}', style: const TextStyle(fontSize: 15, color: WmColors.textSecondary)),
            ]),
          ),
          const SizedBox(width: 8),
          const Padding(padding: EdgeInsets.symmetric(vertical: 12, horizontal: 6), child: Text(easyChange, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WmColors.green))),
        ]),
      ),
      if (d == null || closed)
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              key: const Key('easy-deliver-red'),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: WmColors.danger, width: 2)),
            ),
          ),
        ),
    ]);
    if (!closed) return card;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      card,
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
        child: Text(
          requestFailureCopy(RequestFailure.destinationClosed).english,
          key: const Key('easy-deliver-closed'),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WmColors.danger),
        ),
      ),
    ]);
  }
}

/// "Add more items": a dashed box with its icon and word.
class _DashedButton extends StatelessWidget {
  const _DashedButton({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: _DashedBorder(),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, color: WmColors.green, size: 26),
                const SizedBox(width: 8),
                Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WmColors.green)),
              ]),
            ),
          ),
        ),
      );
}

class _DashedBorder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = WmColors.green.withValues(alpha: .5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(20)));
    for (final m in path.computeMetrics()) {
      for (var at = 0.0; at < m.length; at += 14) {
        canvas.drawPath(m.extractPath(at, at + 8), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => false;
}

/// "Add a note for the office": a text box and Save.
class _NoteSheet extends StatefulWidget {
  const _NoteSheet({required this.controller});

  final EasyRequestsController controller;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  late final _text = TextEditingController(text: widget.controller.basket?.draft.note ?? '');
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    try {
      await widget.controller.setNote(_text.text);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
      return;
    }
    if (mounted && (route?.isCurrent ?? true)) nav.pop();
  }

  @override
  Widget build(BuildContext context) => WmSheetFrame(
        title: easyAddNoteForOffice,
        footer: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_failed) const EasyMissing(easyNotSaved),
          WmSheetButton(key: const Key('easy-note-sheet-save'), label: easySave, icon: Icons.check, busy: _busy, onPressed: _save),
        ]),
        children: [
          TextField(
            key: const Key('easy-note-sheet-field'),
            controller: _text,
            minLines: 3,
            maxLines: 6,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 16),
            decoration: const InputDecoration(labelText: easyNoteLabel),
          ),
        ],
      );
}
