/// Easy Requests' My request page (spec §6.7): the status card, the tracker,
/// each item with its pill and Change, the note, and Cancel the whole request.
library;

import 'dart:async';

import 'package:flutter/material.dart' hide StepState;

import '../../ui/theme.dart';
import '../../ui/wm_sheet.dart';
import '../data/requests_api.dart';
import '../domain/quantity.dart';
import '../domain/remote_request.dart';
import '../domain/request_draft.dart';
import '../domain/request_models.dart';
import '../domain/request_op.dart';
import '../domain/request_status.dart';
import '../list/requests_controller.dart';
import '../requests_services.dart';
import 'easy_basket_screen.dart';
import 'easy_controller.dart';
import 'easy_copy.dart';
import 'easy_item_photo.dart';
import 'easy_status.dart';
import 'easy_widgets.dart' hide EasyAction;
import 'easy_widgets.dart' as w show EasyAction;
import 'type_tiles.dart';

Route<void> trackRoute(EasyRequestsController c, RequestsController list, RequestsServices s, String key) =>
    MaterialPageRoute<void>(builder: (_) => EasyTrackScreen(controller: c, list: list, services: s, entryKey: key));

class EasyTrackScreen extends StatefulWidget {
  const EasyTrackScreen({super.key, required this.controller, required this.list, required this.services, required this.entryKey});

  final EasyRequestsController controller;
  final RequestsController list;
  final RequestsServices services;

  /// A draft's id, or the server's id. It follows a request that lands under
  /// a new key (C22).
  final String entryKey;

  @override
  State<EasyTrackScreen> createState() => _EasyTrackScreenState();
}

class _EasyTrackScreenState extends State<EasyTrackScreen> {
  bool _busy = false;

  EasyRequestsController get _c => widget.controller;
  RequestsController get _list => widget.list;
  RequestsApi get _api => widget.services.api;

  /// C19, R9b: Fix it puts the items back in the basket. A basket that had
  /// items is set aside, and the worker is told.
  Future<void> _fix(RequestEntry e) async {
    if (_busy) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final draftId = e.failedOps.where((o) => o.kind == OpKind.submit).firstOrNull?.draftId ?? e.draft?.id;
    final basket = _c.basket;
    final setAside = basket != null && _c.basketCount > 0 && basket.draft.id != draftId;
    var fixed = false;
    try {
      fixed = await _c.fixIt(e);
    } catch (_) {
      // The phone could not do it: nothing changed, and the toast says so.
    }
    if (!fixed) {
      messenger.clearSnackBars();
      messenger.showSnackBar(const SnackBar(content: Text(easyFixRefused)));
      if (mounted) setState(() => _busy = false);
      return;
    }
    // The basket shows the toast itself, once Deliver to (if it opens) is closed.
    if (mounted && (route?.isCurrent ?? true)) {
      unawaited(nav.pushReplacement(basketRoute(_c, _list, widget.services, notice: setAside ? easyEarlierKept : null)));
    } else if (setAside) {
      messenger.clearSnackBars();
      messenger.showSnackBar(const SnackBar(content: Text(easyEarlierKept)));
    }
  }

  Future<void> _ok(RequestEntry e) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      for (final op in [...e.failedOps]) {
        await _list.dismissFailed(op);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _change(RemoteRequest r, RemoteLine l, double current) => showWmSheet<void>(
        context,
        builder: (_) => _ChangeSheet(request: r, line: l, current: current, api: _api, list: _list),
      );

  Future<bool> _confirm(String title, String? body, String yes, {bool danger = true}) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          content: body == null ? null : Text(body, style: const TextStyle(fontSize: 16)),
          actions: [
            TextButton(
              key: const Key('easy-confirm-no'),
              style: TextButton.styleFrom(minimumSize: const Size(72, 48)),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(easyKeepIt, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            TextButton(
              key: const Key('easy-confirm-yes'),
              style: TextButton.styleFrom(minimumSize: const Size(72, 48), foregroundColor: danger ? WmColors.danger : WmColors.green),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(yes, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _cancel(RemoteRequest r) async {
    if (_busy || !await _confirm(easyCancelWholeTitle, easyCancelWholeBody, easyCancelTheRequest) || !mounted || _busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.cancelRequest(r);
      unawaited(_list.refresh());
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text(easyNotSaved)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: WmColors.canvas,
        body: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([_list, _c]),
            builder: (context, _) {
              final e = _c.follow(widget.entryKey);
              final r = e?.remote;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
                  child: Row(children: [
                    WmRoundButton(key: const Key('easy-track-back'), icon: Icons.arrow_back, label: easyBack, onTap: () => Navigator.of(context).maybePop()),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text(easyMyRequest, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.2)),
                        if (r != null && !r.mine) Text(easyTeamRequest(r.requesterName), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WmColors.textSecondary)),
                      ]),
                    ),
                  ]),
                ),
                Expanded(child: e == null ? const _Gone() : _body(e)),
              ]);
            },
          ),
        ),
      );

  Widget _body(RequestEntry e) {
    final r = e.remote;
    final now = _list.now();
    final status = easyStatus(e, _list.lineScopes, now);
    // A cancelled request would read "0 of 0"; a refused one never reached the office.
    final tracker = e.state == SyncState.cancelled || e.state == SyncState.draft || refusedRequest(e) || (r != null && requestClosed(r)) ? null : trackerSteps(e, now);
    final note = r?.note ?? e.draft?.note ?? '';
    return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 28), children: [
      _statusCard(e, status),
      if (tracker != null) ...[const SizedBox(height: 16), _Tracker(tracker)],
      const EasyHeading(easyItemsHeading),
      if (r != null)
        for (final l in r.lines) Padding(padding: const EdgeInsets.only(bottom: 12), child: _remoteItem(e, r, l))
      else
        for (final l in e.draft?.lines ?? const <DraftLine>[]) Padding(padding: const EdgeInsets.only(bottom: 12), child: _draftItem(l)),
      if (note.trim().isNotEmpty) ...[
        EasyHeading(r != null && !r.mine ? easyNoteLabel : easyYourNote),
        EasyCard(Text(note.trim(), style: const TextStyle(fontSize: 16, height: 1.3))),
      ],
      if (r != null && canCancelRequest(r) && !e.pendingOps.any((o) => o.kind == OpKind.cancelRequest)) ...[
        const SizedBox(height: 14),
        TextButton.icon(
          key: const Key('easy-cancel-request'),
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(56), foregroundColor: WmColors.danger),
          onPressed: _busy ? null : () => _cancel(r),
          icon: const Icon(Icons.cancel_outlined, size: 24),
          label: const Text(easyCancelWhole, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        ),
      ],
    ]);
  }

  Widget _statusCard(RequestEntry e, EasyStatus st) {
    final solid = switch (st.tone) {
      EasyTone.green => WmColors.green,
      EasyTone.brown => WmColors.brown,
      EasyTone.red => WmColors.danger,
      EasyTone.grey => WmColors.textMuted,
    };
    final tint = easyToneColors(st.tone).bg;
    final icon = switch (st.icon) {
      EasyStatusIcon.truck => Icons.local_shipping_outlined,
      EasyStatusIcon.ok => Icons.check_circle_outline,
      EasyStatusIcon.hold => Icons.pause_circle_outline,
      EasyStatusIcon.clock => Icons.schedule,
      EasyStatusIcon.block => Icons.block,
      EasyStatusIcon.problem => Icons.error_outline,
    };
    return Container(
      key: const Key('easy-status-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: solid, borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(e.remote?.title ?? e.draft?.destination?.label ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 56, height: 56, decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(18)), child: Icon(icon, size: 32, color: solid)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(st.title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.2)),
                const SizedBox(height: 4),
                Text(st.body, style: const TextStyle(fontSize: 16, color: WmColors.textSecondary, height: 1.3)),
              ]),
            ),
          ]),
        ),
        if (st.action != EasyAction.none) ...[
          const SizedBox(height: 12),
          FilledButton(
            key: Key(st.action == EasyAction.fixIt ? 'easy-fix-it' : 'easy-ok'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), backgroundColor: Colors.white, foregroundColor: solid, disabledBackgroundColor: Colors.white70, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            onPressed: _busy ? null : () => st.action == EasyAction.fixIt ? _fix(e) : _ok(e),
            child: Text(st.action == EasyAction.fixIt ? easyFixIt : easyOk, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
        ],
      ]),
    );
  }

  Widget _item({required RemoteLine? line, required DraftLine? draft, required Widget? pill, VoidCallback? onChange, VoidCallback? onTap, required String keyId}) {
    final kind = line?.kind ?? draft!.kind;
    final category = line?.category ?? draft!.category;
    final unit = line?.unit ?? draft!.unit;
    final amount = line != null ? formatQuantity(line.needed) : formatQuantity(parseQuantity(draft!.quantity) ?? 0);
    return EasyCard(
      key: Key('easy-line-$keyId'),
      onTap: onTap,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ItemPicture(kind == ItemKind.tool ? TileIcon.wrench : tileIconFor(category), photos: _c.photos, path: _c.coverOf(line?.catalogItemId ?? draft?.catalogItemId), size: 64),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(line?.description ?? draft!.description, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              EasyItemLines(line?.spec ?? draft!.spec, unit, tool: kind == ItemKind.tool),
            ]),
          ),
          const SizedBox(width: 8),
          Text('$amount $unit', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        ]),
        if (pill != null || onChange != null) ...[
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(child: Align(alignment: Alignment.centerLeft, child: pill ?? const SizedBox.shrink())),
            if (onChange != null) ...[
              const SizedBox(width: 8),
              OutlinedButton(
                key: Key('easy-change-$keyId'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(88, 48), padding: const EdgeInsets.symmetric(horizontal: 16), foregroundColor: WmColors.green, side: const BorderSide(color: WmColors.greenBorder, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: onChange,
                child: const Text(easyChange, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ],
          ]),
        ],
      ]),
    );
  }

  Widget _remoteItem(RequestEntry e, RemoteRequest r, RemoteLine l) {
    final pill = itemPill(e, l, _list.lineScopes);
    // Only the requester, only where today's Change would show.
    final canChange = canChangeLine(r, l) && !e.cancelPending(l.id);
    void change() => unawaited(_change(r, l, e.pendingQuantity(l.id) ?? l.needed));
    return _item(line: l, draft: null, pill: EasyPill(pill.text, pill.tone), onChange: canChange ? change : null, onTap: canChange ? change : null, keyId: l.id);
  }

  Widget _draftItem(DraftLine l) => _item(line: null, draft: l, pill: null, keyId: l.id);
}

class _Gone extends StatelessWidget {
  const _Gone();

  @override
  Widget build(BuildContext context) => const Padding(
        key: Key('easy-track-gone'),
        padding: EdgeInsets.all(28),
        child: Text(easyTrackGone, style: TextStyle(fontSize: 17, color: WmColors.textSecondary)),
      );
}

/// Where the request is: a column of steps joined by a line.
class _Tracker extends StatelessWidget {
  const _Tracker(this.steps);

  final List<EasyStep> steps;

  @override
  Widget build(BuildContext context) => EasyCard(
        key: const Key('easy-tracker'),
        Column(children: [
          for (var i = 0; i < steps.length; i++)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: 30,
                  child: Column(children: [
                    _dot(steps[i].state),
                    if (i < steps.length - 1)
                      Expanded(child: Container(width: 3, margin: const EdgeInsets.symmetric(vertical: 2), color: steps[i].state == StepState.done ? WmColors.green : WmColors.inert)),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i < steps.length - 1 ? 16 : 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(steps[i].title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: steps[i].state == StepState.todo ? WmColors.textMuted : WmColors.text)),
                      if (steps[i].sub.isNotEmpty) Text(steps[i].sub, style: const TextStyle(fontSize: 15, color: WmColors.textMuted)),
                    ]),
                  ),
                ),
              ]),
            ),
        ]),
      );

  Widget _dot(StepState s) => switch (s) {
        StepState.done => Container(width: 28, height: 28, decoration: const BoxDecoration(shape: BoxShape.circle, color: WmColors.green), child: const Icon(Icons.check, size: 18, color: Colors.white)),
        StepState.now => Container(width: 28, height: 28, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: WmColors.green, width: 3)), child: Center(child: Container(width: 10, height: 10, decoration: const BoxDecoration(shape: BoxShape.circle, color: WmColors.green)))),
        StepState.todo => Container(width: 28, height: 28, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: WmColors.textFaint, width: 3))),
      };
}

/// "How many do you still need?": the item's photos, a big stepper, Save, and
/// "I don't need it anymore".
class _ChangeSheet extends StatefulWidget {
  const _ChangeSheet({required this.request, required this.line, required this.current, required this.api, required this.list});

  final RemoteRequest request;
  final RemoteLine line;
  final double current;
  final RequestsApi api;
  final RequestsController list;

  @override
  State<_ChangeSheet> createState() => _ChangeSheetState();
}

class _ChangeSheetState extends State<_ChangeSheet> {
  late String _text = formatQuantity(widget.current).replaceAll(',', '');
  bool _busy = false;
  bool _failed = false;

  RemoteLine get _l => widget.line;

  /// Closes the sheet, but only if it is still the screen on top.
  void _close(NavigatorState nav, ModalRoute<dynamic>? route) {
    if (mounted && (route?.isCurrent ?? true)) nav.pop();
  }

  /// Runs [op], then closes. A failure stays inside the sheet, where it is seen.
  Future<void> _do(Future<void> Function() op) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    try {
      await op();
      unawaited(widget.list.refresh());
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
      return;
    }
    _close(nav, route);
  }

  Future<void> _save() async {
    final q = parseQuantity(_text);
    if (_busy || q == null) return;
    if (q == widget.current) return Navigator.of(context).pop();
    await _do(() => widget.api.changeQuantity(widget.request, _l, q));
  }

  Future<void> _remove() async {
    if (_busy) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(easyRemoveFromRequest(_l.description), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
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
            child: const Text(easyYesRemove, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted || _busy) return;
    await _do(() => widget.api.cancelLine(widget.request, _l));
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.request.photos.where((p) => p.lineId == _l.id).toList();
    final amount = parseQuantity(_text);
    return WmSheetFrame(
      title: _l.description,
      subtitle: easySheetSub(_l.spec, [_l.unit, if (_l.kind == ItemKind.tool) easyTool]),
      footer: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (amount == null) const EasyMissing(easyMissingAmount),
        if (_failed) const EasyMissing(easyNotSaved),
        WmSheetButton(key: const Key('easy-change-save'), label: easySave, icon: Icons.check, busy: _busy, onPressed: amount == null ? null : _save),
        const SizedBox(height: 10),
        w.EasyAction(key: const Key('easy-change-remove'), icon: Icons.delete_outline, label: easyDontNeed, color: WmColors.danger, onTap: _busy ? null : _remove),
      ]),
      children: [
        if (photos.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 10, runSpacing: 10, children: [for (final p in photos) _LinePhoto(key: ValueKey(p.path), api: widget.api, path: p.path)])),
        const EasyHeading(easyStillNeed),
        BigStepper(text: _text, unit: _l.unit, onChanged: (t) => setState(() => _text = t)),
        const Padding(padding: EdgeInsets.only(top: 12), child: Text(easyOfficeSorts, style: TextStyle(fontSize: 15, color: WmColors.textSecondary, height: 1.3))),
      ],
    );
  }
}

/// A private photo through a short-lived link, asked for once; a grey box when
/// it cannot load.
class _LinePhoto extends StatefulWidget {
  const _LinePhoto({super.key, required this.api, required this.path});

  final RequestsApi api;
  final String path;

  @override
  State<_LinePhoto> createState() => _LinePhotoState();
}

class _LinePhotoState extends State<_LinePhoto> {
  late final Future<String?> _url = widget.api.photoUrl(widget.path);

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: _url,
        builder: (context, snap) {
          final url = snap.data;
          final box = Container(width: 88, height: 88, decoration: BoxDecoration(color: WmColors.inert, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.image_outlined, color: WmColors.textMuted));
          return SizedBox(
            key: Key('easy-line-photo-${widget.path}'),
            width: 88,
            height: 88,
            child: url == null ? box : ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(url, width: 88, height: 88, fit: BoxFit.cover, errorBuilder: (_, _, _) => box)),
          );
        },
      );
}
