/// Easy Requests' Write it sheet (spec §6.3, C3): an item the office's list does
/// not have: its name, material or tool, and how it is counted.
library;

import 'package:flutter/material.dart';

import '../../attendance/domain/event_id.dart';
import '../../ui/wm_sheet.dart';
import '../domain/request_draft.dart';
import '../domain/request_models.dart';
import 'easy_copy.dart';
import 'easy_widgets.dart';

/// The item the worker wrote, as a line with no amount yet; null when the sheet
/// was closed. With [editing] (C13), its fields come filled in and the line comes
/// back with the same id, amount, photos and notes.
Future<DraftLine?> openWriteIt(BuildContext context, {String name = '', DraftLine? editing}) =>
    showWmSheet<DraftLine>(context, builder: (_) => _WriteIt(name: name, editing: editing));

class _WriteIt extends StatefulWidget {
  const _WriteIt({required this.name, required this.editing});

  final String name;
  final DraftLine? editing;

  @override
  State<_WriteIt> createState() => _WriteItState();
}

class _WriteItState extends State<_WriteIt> {
  late final _name = TextEditingController(text: widget.editing?.description ?? widget.name);
  late final _other = TextEditingController(text: _chipUnit ? '' : widget.editing?.unit ?? '');
  late ItemKind _kind = widget.editing?.kind ?? ItemKind.material;
  late String? _unit = widget.editing == null || widget.editing!.unit.isEmpty
      ? null
      : _chipUnit
          ? widget.editing!.unit
          : easyUnitOther;
  bool _tried = false;

  bool get _chipUnit => easyUnitChips.contains(widget.editing?.unit);

  @override
  void dispose() {
    _name.dispose();
    _other.dispose();
    super.dispose();
  }

  String get _unitText => (_unit == easyUnitOther ? _other.text : _unit ?? '').trim();

  String? get _missing => _name.text.trim().isEmpty
      ? easyMissingName
      : _unitText.isEmpty
          ? easyMissingUnit
          : null;

  void _next() {
    if (_missing != null) return setState(() => _tried = true);
    final name = _name.text.trim();
    final e = widget.editing;
    Navigator.of(context).pop(e == null
        ? DraftLine(id: newEventId(), kind: _kind, description: name, unit: _unitText)
        : e.copyWith(
            kind: _kind,
            description: name,
            unit: _unitText,
            memberId: _kind == ItemKind.tool ? null : e.memberId,
            memberName: _kind == ItemKind.tool ? null : e.memberName,
          ));
  }

  @override
  Widget build(BuildContext context) {
    final missing = _tried ? _missing : null;
    return WmSheetFrame(
      title: easyWriteTitle,
      subtitle: easyWriteSub,
      footer: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (missing != null) EasyMissing(missing, key: const Key('easy-write-missing')),
        WmSheetButton(
          key: const Key('easy-write-next'),
          label: widget.editing == null ? easyWriteNext : easyWriteSave,
          icon: Icons.arrow_forward,
          onPressed: _next,
        ),
      ]),
      children: [
        const EasyHeading(easyWhatIsIt),
        TextField(
          key: const Key('easy-write-name'),
          controller: _name,
          autofocus: widget.name.isEmpty && widget.editing == null,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          onChanged: (_) => setState(() {}),
        ),
        const EasyHeading(easyMaterialOrTool),
        EasySwitch(
          options: const [
            EasyOption(easyMaterial, Key('easy-kind-material')),
            EasyOption(easyTool, Key('easy-kind-tool')),
          ],
          selected: _kind == ItemKind.tool ? 1 : 0,
          onChanged: (i) => setState(() => _kind = i == 1 ? ItemKind.tool : ItemKind.material),
        ),
        const EasyHeading(easyCountedIn),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final u in easyUnitChips) EasyChoice(u, key: Key('easy-unit-$u'), selected: _unit == u, onTap: () => setState(() => _unit = u)),
          EasyChoice(easyUnitOther, key: const Key('easy-unit-other'), selected: _unit == easyUnitOther, onTap: () => setState(() => _unit = easyUnitOther)),
        ]),
        if (_unit == easyUnitOther)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextField(
              key: const Key('easy-unit-other-field'),
              controller: _other,
              autofocus: true,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(hintText: easyUnitOtherHint),
              onChanged: (_) => setState(() {}),
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}
