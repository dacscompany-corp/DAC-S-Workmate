/// Easy Requests' item sheet (spec §6.5): amount, urgency, scope, member,
/// photos and note, with the missing-field line above one big button.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../attendance/domain/work_date.dart';
import '../../attendance/domain/event_id.dart';
import '../../ui/theme.dart';
import '../../ui/wm_sheet.dart';
import '../compose/item_editor_screen.dart' show maxPhotosPerItem;
import '../domain/quantity.dart';
import '../domain/request_draft.dart';
import '../domain/request_models.dart';
import '../domain/request_status.dart' show calendarDay;
import '../requests_services.dart';
import 'easy_controller.dart';
import 'easy_copy.dart';
import 'easy_item_list_screen.dart';
import 'easy_item_photo.dart';
import 'easy_rules.dart';
import 'easy_widgets.dart';
import 'easy_write_it_sheet.dart';
import 'type_tiles.dart';

/// [line] in the item sheet. A new line starts at 1. Saving a new line adds it
/// to the basket with a toast (floated [toastLift] above the bottom, to clear a
/// basket bar the page keeps there); "Add it again" opens the same sheet for a copy.
Future<void> openItemSheet(
  BuildContext context,
  EasyRequestsController c,
  RequestsServices s,
  DraftLine line, {
  required bool isNew,
  double toastLift = 0,
}) async {
  var current = line;
  var asNew = isNew;
  while (true) {
    final again = await showWmSheet<DraftLine>(
      context,
      builder: (_) => _ItemSheet(controller: c, services: s, line: current, isNew: asNew, toastLift: toastLift),
    );
    if (again == null || !context.mounted) return;
    current = again;
    asNew = true;
  }
}

/// C12: removes [line] from the basket. With photos it asks first (they are
/// deleted for good); without, it goes at once and Undo puts it back. False
/// when the worker kept it.
Future<bool> removeItem(BuildContext context, EasyRequestsController c, DraftLine line) async {
  final saved = c.basket?.draft.lines.where((l) => l.id == line.id).firstOrNull;
  if (saved == null) return false;
  final messenger = ScaffoldMessenger.of(context);
  if (saved.photos.isNotEmpty) {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(easyRemoveTitle, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
        content: const Text(easyRemoveBody, style: TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            key: const Key('easy-remove-keep'),
            style: TextButton.styleFrom(minimumSize: const Size(72, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(easyKeep, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          TextButton(
            key: const Key('easy-remove-confirm'),
            style: TextButton.styleFrom(minimumSize: const Size(72, 48), foregroundColor: WmColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(easyRemove, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (yes != true) return false;
    await c.removeLine(saved.id);
    return true;
  }
  await c.removeLine(saved.id);
  messenger.clearSnackBars();
  messenger.showSnackBar(SnackBar(
    content: Text(easyRemoved(saved.description)),
    action: SnackBarAction(label: easyUndo, onPressed: () => unawaited(c.putLine(saved))),
  ));
  return true;
}

class _ItemSheet extends StatefulWidget {
  const _ItemSheet({required this.controller, required this.services, required this.line, required this.isNew, this.toastLift = 0});

  final EasyRequestsController controller;
  final RequestsServices services;
  final DraftLine line;
  final bool isNew;
  final double toastLift;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late DraftLine _line = _start(widget.line);
  late final _reason = TextEditingController(text: widget.line.urgentReason);
  late final _notes = TextEditingController(text: widget.line.notes);
  late bool _noteOpen = widget.line.notes.isNotEmpty;
  bool _busy = false;
  bool _addingPhoto = false;
  bool _saved = false;

  /// D1: why the last photo or save failed, shown inside the open sheet (a
  /// SnackBar would be drawn under it).
  String? _problem;

  /// Photos taken in this sheet: deleted unless the line is saved.
  final _added = <String>[];

  /// Photos of the saved line taken off here: deleted once it is saved.
  final _removed = <String>[];

  EasyRequestsController get _c => widget.controller;
  RequestsServices get _s => widget.services;

  /// A new line starts at 1. A member who has left the team is not offered.
  DraftLine _start(DraftLine l) {
    var line = widget.isNew && l.quantity.trim().isEmpty ? l.copyWith(quantity: '1') : l;
    final team = _c.team;
    if (line.memberId != null && (team == null || !team.iLead || !team.members.any((m) => m.id == line.memberId))) {
      line = line.copyWith(memberId: null, memberName: null);
    }
    return line;
  }

  @override
  void dispose() {
    if (!_saved) {
      for (final p in _added) {
        unawaited(_s.api.discardPhoto(p));
      }
    }
    _reason.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _set(DraftLine l) => setState(() {
        _line = l;
        _problem = null;
      });

  String? get _missing {
    if (parseQuantity(_line.quantity) == null) return easyMissingAmount;
    if (_line.urgent && _line.urgentReason.trim().isEmpty) return easyMissingReason;
    if (_line.urgent && _line.neededBy == null) return easyMissingDay;
    return null;
  }

  Future<void> _pickDay() async {
    final today = manilaDate(DateTime.now());
    final first = DateTime(today.year, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: DateTime(first.year + 1, first.month, first.day),
      initialDate: first,
    );
    if (picked == null || !mounted) return;
    _set(_line.copyWith(neededBy: isoDate(DateTime.utc(picked.year, picked.month, picked.day))));
  }

  Future<void> _addPhoto() async {
    setState(() => _addingPhoto = true);
    try {
      final raw = await _s.takePhoto(context);
      if (raw == null) return;
      final kept = await _s.api.keepPhoto(_c.pendingDraftId, raw);
      if (!mounted) {
        await _s.api.discardPhoto(kept);
        return;
      }
      _added.add(kept);
      _set(_line.copyWith(photos: [..._line.photos, kept]));
    } catch (_) {
      if (mounted) setState(() => _problem = easyPhotoNotKept);
    } finally {
      if (mounted) setState(() => _addingPhoto = false);
    }
  }

  void _removePhoto(String path) {
    if (_added.remove(path)) {
      unawaited(_s.api.discardPhoto(path));
    } else {
      _removed.add(path);
    }
    _set(_line.copyWith(photos: _line.photos.where((p) => p != path).toList()));
  }

  /// Puts the line in the basket (an edit replaces it). False when the phone
  /// could not save it.
  Future<bool> _put() async {
    try {
      await _c.putLine(_line);
    } catch (_) {
      if (mounted) setState(() => _problem = easyNotSaved);
      return false;
    }
    _saved = true;
    for (final p in _removed) {
      unawaited(_s.api.discardPhoto(p));
    }
    return true;
  }

  Future<void> _submit() async {
    if (_busy || _missing != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    if (!await _put()) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    nav.pop();
    if (widget.isNew) {
      messenger.clearSnackBars();
      final lift = widget.toastLift;
      messenger.showSnackBar(SnackBar(
        content: Text(easyIsInBasket(_line.description)),
        behavior: lift > 0 ? SnackBarBehavior.floating : null,
        margin: lift > 0 ? EdgeInsets.fromLTRB(16, 0, 16, lift) : null,
      ));
    }
  }

  /// C13: the new pick (or the rewritten typed-in item) replaces the item and
  /// keeps the amount, urgency, photos, notes, member and scope pick.
  Future<void> _change() async {
    if (_line.fromCatalog) {
      final item = await pickItem(context, _c);
      if (item == null || !mounted) return;
      final tool = item.kind == ItemKind.tool;
      _set(_line.copyWith(
        kind: item.kind,
        catalogItemId: item.id,
        description: item.name,
        spec: item.spec,
        unit: item.unit,
        category: item.category,
        refKind: null,
        refId: null,
        refCoverPath: null,
        // A tool's responsible person is named at issue, not here.
        memberId: tool ? null : _line.memberId,
        memberName: tool ? null : _line.memberName,
      ));
    } else {
      final written = await openWriteIt(context, editing: _line);
      if (written == null || !mounted) return;
      _set(written);
    }
  }

  /// C11: a copy of the same item, amount 1, no photos, opened as new. The edits
  /// made here are kept first when they are complete.
  Future<void> _again() async {
    // F1: a second tap while the first writes would pop twice, and the second
    // pop would close the screen under this sheet.
    if (_busy) return;
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    setState(() => _busy = true);
    if (_missing == null && !await _put()) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    if (!mounted || route?.isCurrent != true) return;
    nav.pop(DraftLine(
      id: newEventId(),
      kind: _line.kind,
      catalogItemId: _line.catalogItemId,
      description: _line.description,
      spec: _line.spec,
      unit: _line.unit,
      category: _line.category,
      quantity: '1',
    ));
  }

  Future<void> _remove() async {
    final nav = Navigator.of(context);
    if (await removeItem(context, _c, _line)) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final line = _line;
    final missing = _missing;
    final amount = parseQuantity(line.quantity);
    final tool = line.kind == ItemKind.tool;
    final icon = tool ? TileIcon.wrench : tileIconFor(line.category);
    final fits = _c.scopeFits(line);
    final team = _c.team;
    final days = urgentDays(DateTime.now());
    final otherDay = line.neededBy != null && !days.any((d) => d.iso == line.neededBy);
    final label = widget.isNew
        ? (amount == null ? easyAddToBasket : easyAddToBasketWith(formatQuantity(amount), line.unit))
        : easySave;
    // F1: while the line is being written the sheet cannot be closed (X, Back,
    // a tap outside or a drag down do nothing).
    return PopScope(
      canPop: !_busy,
      child: WmSheetFrame(
      title: line.description,
      subtitle: easySheetSub(line.spec, [if (tool) easyTool, if (!line.fromCatalog) easyNotInList]),
      action: Padding(padding: const EdgeInsets.only(top: 6), child: PictureTile(icon, size: 44)),
      footer: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(_problem!, key: const Key('easy-sheet-problem'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WmColors.danger)),
          ),
        if (missing != null) EasyMissing(missing, key: const Key('easy-missing')),
        WmSheetButton(
          key: Key(widget.isNew ? 'easy-add-to-basket' : 'easy-save-item'),
          label: label,
          icon: widget.isNew ? Icons.add_shopping_cart : Icons.check,
          busy: _busy,
          onPressed: missing == null ? _submit : null,
        ),
        if (!widget.isNew) ...[
          const SizedBox(height: 10),
          EasyAction(key: const Key('easy-change-item'), icon: Icons.swap_horiz, label: easyChangeItem, onTap: _change),
          const SizedBox(height: 10),
          EasyAction(key: const Key('easy-add-again'), icon: Icons.copy_outlined, label: easyAddAgain, onTap: _again),
          const SizedBox(height: 10),
          EasyAction(key: const Key('easy-remove-item'), icon: Icons.delete_outline, label: easyRemove, color: WmColors.danger, onTap: _remove),
        ],
      ]),
      children: [
        ItemPhotoLarge(photos: _c.photos, path: _c.coverOf(line.catalogItemId)),
        const EasyHeading(easyHowMany),
        BigStepper(text: line.quantity, unit: line.unit, onChanged: (t) => _set(line.copyWith(quantity: t))),
        const EasyHeading(easyWhenNeeded),
        EasySwitch(
          options: const [
            EasyOption(easyNormal, Key('easy-normal')),
            EasyOption(easyUrgent, Key('easy-urgent'), color: WmColors.danger),
          ],
          selected: line.urgent ? 1 : 0,
          onChanged: (i) => _set(line.copyWith(urgent: i == 1)),
        ),
        if (line.urgent) ...[
          const EasyHeading(easyWhyUrgent),
          TextField(
            key: const Key('easy-urgent-reason'),
            controller: _reason,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 16),
            onChanged: (t) => _set(line.copyWith(urgentReason: t)),
          ),
          const EasyHeading(easyNeededBy),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in days)
              EasyChoice(d.label, key: Key('easy-day-${d.iso}'), selected: line.neededBy == d.iso, color: WmColors.danger, onTap: () => _set(line.copyWith(neededBy: d.iso))),
            EasyChoice(otherDay ? calendarDay(line.neededBy!) : easyOtherDay, key: const Key('easy-other-day'), selected: otherDay, color: WmColors.danger, onTap: _pickDay),
          ]),
        ],
        if (fits.length > 1) ...[
          const EasyHeading(easyWhichPart),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final o in fits)
              EasyChoice(
                o.label,
                key: Key('easy-scope-${o.subItemId}'),
                selected: line.scopePick == o.subItemId,
                onTap: () => _set(line.copyWith(scopePick: line.scopePick == o.subItemId ? null : o.subItemId)),
              ),
          ]),
          const Padding(padding: EdgeInsets.only(top: 8), child: Text(easyNotSure, style: TextStyle(fontSize: 15, color: WmColors.textMuted))),
        ],
        if (!tool && team != null && team.iLead) ...[
          const EasyHeading(easyWhoIsItFor),
          Wrap(spacing: 8, runSpacing: 8, children: [
            EasyChoice(easyTheTeam, key: const Key('easy-member-team'), selected: line.memberId == null, onTap: () => _set(line.copyWith(memberId: null, memberName: null))),
            for (final m in team.members)
              EasyChoice(m.name, key: Key('easy-member-${m.id}'), selected: line.memberId == m.id, onTap: () => _set(line.copyWith(memberId: m.id, memberName: m.name))),
          ]),
        ],
        const SizedBox(height: 18),
        if (line.photos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(spacing: 10, runSpacing: 10, children: [
              for (var i = 0; i < line.photos.length; i++) _thumb(i, line.photos[i]),
            ]),
          ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (line.photos.length < maxPhotosPerItem)
            Expanded(child: EasyAction(key: const Key('easy-add-photo'), icon: Icons.photo_camera_outlined, label: easyAddPhoto, onTap: _addingPhoto ? null : _addPhoto)),
          if (line.photos.length < maxPhotosPerItem && !_noteOpen) const SizedBox(width: 10),
          if (!_noteOpen) Expanded(child: EasyAction(key: const Key('easy-add-note'), icon: Icons.edit_note, label: easyAddNote, onTap: () => setState(() => _noteOpen = true))),
        ]),
        if (_noteOpen)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextField(
              key: const Key('easy-note'),
              controller: _notes,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 16),
              decoration: const InputDecoration(labelText: easyNoteLabel),
              onChanged: (t) => _set(line.copyWith(notes: t)),
            ),
          ),
      ],
    ),
    );
  }

  Widget _thumb(int i, String path) => SizedBox(
        width: 96,
        child: Column(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.file(
              File(path),
              width: 96,
              height: 80,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(width: 96, height: 80, color: WmColors.inert, child: const Icon(Icons.image_outlined, color: WmColors.textMuted)),
            ),
          ),
          TextButton(
            key: Key('easy-photo-remove-$i'),
            style: TextButton.styleFrom(minimumSize: const Size(96, 44), foregroundColor: WmColors.danger, padding: EdgeInsets.zero),
            onPressed: () => _removePhoto(path),
            child: const Text(easyRemovePhoto, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}
