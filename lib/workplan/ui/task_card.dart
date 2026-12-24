import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../../ui/wm_look.dart';
import '../domain/wp_progress.dart';
import '../domain/wp_rules.dart';
import '../domain/wp_task.dart';
import 'progress_widgets.dart';
import 'task_sheet.dart';
import 'workplan_copy.dart';
import 'workplan_widgets.dart';

/// A button on a My Work card.
enum CardAction { read, check, start, progress, problem, finished }

/// The buttons a card shows: only for a task of today, and only what this
/// person may do now (Design 1). Everything else is one tap away, in the task.
List<CardAction> cardActions(WpEntry e, String today) {
  if (groupOf(e, today) != WpGroup.today) return const [];
  if (e.toRead) return const [CardAction.read];
  if (e.toCheck) return const [CardAction.check];
  final a = actionsFor(e);
  final canStart = a.start && a.startLock == null;
  return [
    if (canStart) CardAction.start,
    if (a.progress && !canStart) CardAction.progress,
    if (a.problem) CardAction.problem,
    if (a.done && a.doneLock == null) CardAction.finished,
  ];
}

/// One My Work card: the task, where and when, its four steps, what happens
/// next, and its buttons. A tap opens the task; Progress, Problem and Finished
/// open that form — nothing is ever sent from here.
class TaskCard extends StatelessWidget {
  const TaskCard({super.key, required this.entry, required this.today, required this.onOpen, required this.onReport});

  final WpEntry entry;

  /// Manila's calendar date ("2026-10-14").
  final String today;
  final VoidCallback onOpen;
  final ValueChanged<TaskForm> onReport;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final t = e.task;
    final late = isLate(e, today);
    final actions = cardActions(e, today);
    final onPhone = e.shownPending.isNotEmpty;
    final told = actions.any((a) => a != CardAction.problem && a != CardAction.finished);
    final pill = _pill(e);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: WmCard(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        onTap: onOpen,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(t.title, style: WmLook.cardTitle)),
            if (pill != null) ...[const SizedBox(width: 10), pill],
          ]),
          const SizedBox(height: 8),
          _Line(icon: Icons.place_outlined, text: t.where),
          const SizedBox(height: 6),
          _Line(
            icon: Icons.calendar_month_outlined,
            text: [plannedLabel(t), if (t.myRole != WpRole.responsible) roleLabel(t.myRole), if (late) 'Late'].join(' · '),
            alarm: late,
          ),
          if (!e.toRead) ...[const SizedBox(height: 14), TaskProgressBar(progress: progressOf(e))],
          if (onPhone || !told) ...[
            const SizedBox(height: 14),
            NextLine(key: const Key('next-line'), progress: progressOf(e, today: today), onPhone: onPhone),
          ],
          if (actions.isNotEmpty) ...[const SizedBox(height: 14), _Buttons(taskId: t.id, actions: actions, onTap: _tap)],
        ]),
      ),
    );
  }

  void _tap(CardAction a) => switch (a) {
        CardAction.read || CardAction.check || CardAction.start => onOpen(),
        CardAction.progress => onReport(TaskForm.progress),
        CardAction.problem => onReport(TaskForm.problem),
        CardAction.finished => onReport(TaskForm.done),
      };

  /// Only for what needs the eye: the steps and the line under them say the rest.
  static Widget? _pill(WpEntry e) {
    final (text, bg, ink) = switch (e) {
      _ when e.failedOps.isNotEmpty => ('Not accepted', WmColors.dangerTint, WmColors.danger),
      _ when e.toRead => (e.task.changedSinceRead ? 'Changed' : 'New', WmColors.dangerTint, WmColors.danger),
      _ when e.toCheck => ('To check', WmColors.dangerTint, WmColors.danger),
      _ when e.task.sentBack && e.effectiveStatus == WpStatus.inProgress => ('Sent back', WmColors.brownTint, WmColors.brownDeep),
      _ => (null, null, null),
    };
    if (text == null) return null;
    return Container(
      key: const Key('card-pill'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: WmLook.small.copyWith(height: 1.2, fontWeight: FontWeight.w700, color: ink)),
    );
  }
}

/// Where, or when: a small picture and one line of text.
class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.alarm = false});
  final IconData icon;
  final String text;
  final bool alarm;

  @override
  Widget build(BuildContext context) {
    final ink = alarm ? WmColors.danger : WmColors.textSoft;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 20, color: ink),
      const SizedBox(width: 8),
      Expanded(
        child: Text(text, style: WmLook.small.copyWith(fontSize: 16, color: ink, fontWeight: alarm ? FontWeight.w700 : FontWeight.w400)),
      ),
    ]);
  }
}

/// The task's one main button full width; the reports as big tiles side by
/// side, or, when Problem is the only one, as a quieter full-width button.
class _Buttons extends StatelessWidget {
  const _Buttons({required this.taskId, required this.actions, required this.onTap});

  final String taskId;
  final List<CardAction> actions;
  final ValueChanged<CardAction> onTap;

  static const _mains = {CardAction.read, CardAction.check, CardAction.start};

  static (String, IconData) _face(CardAction a) => switch (a) {
        CardAction.read => ('Read the task', Icons.menu_book_outlined),
        CardAction.check => ('Check the work', Icons.fact_check_outlined),
        CardAction.start => ('Start the task', Icons.play_arrow),
        CardAction.progress => ('Progress', Icons.photo_camera_outlined),
        CardAction.problem => ('Problem', Icons.warning_amber),
        CardAction.finished => ('Finished', Icons.check),
      };

  static (Color, Color) _colors(CardAction a) => switch (a) {
        CardAction.problem => (WmColors.dangerTint, WmColors.danger),
        CardAction.progress => (WmColors.greenTint, WmColors.green),
        _ => (WmColors.green, Colors.white),
      };

  static final _tileName = WmLook.small.copyWith(fontSize: 16, height: 1.1, fontWeight: FontWeight.w700);

  Key _key(CardAction a) => Key('card-${a.name}-$taskId');

  @override
  Widget build(BuildContext context) {
    final mains = actions.where(_mains.contains).toList();
    final tiles = actions.where((a) => !_mains.contains(a)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final a in mains) _wide(a, 62, 19),
      if (mains.isNotEmpty && tiles.isNotEmpty) const SizedBox(height: 8),
      if (tiles.length == 1)
        _wide(tiles.single, 50, 17)
      else if (tiles.isNotEmpty)
        WmNameColumns(
          names: [for (final a in tiles) _face(a).$1],
          style: _tileName,
          gap: 8,
          inset: 4,
          builder: (i) => _tile(tiles[i]),
        ),
    ]);
  }

  Widget _wide(CardAction a, double height, double letters) {
    final (text, icon) = _face(a);
    final (bg, ink) = _colors(a);
    return FilledButton.icon(
      key: _key(a),
      onPressed: () => onTap(a),
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: ink,
        minimumSize: Size.fromHeight(height),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: TextStyle(fontFamily: 'Barlow', fontSize: letters, fontWeight: FontWeight.w800),
      ),
      icon: Icon(icon, size: 26),
      label: Text(text),
    );
  }

  Widget _tile(CardAction a) {
    final (text, icon) = _face(a);
    final (bg, ink) = _colors(a);
    return Semantics(
      button: true,
      child: Material(
        key: _key(a),
        color: bg,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => onTap(a),
          child: Container(
            height: 78,
            alignment: Alignment.center,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 28, color: ink),
              const SizedBox(height: 5),
              Text(text, maxLines: 1, style: _tileName.copyWith(color: ink)),
            ]),
          ),
        ),
      ),
    );
  }
}
