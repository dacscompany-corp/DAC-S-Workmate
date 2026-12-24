import 'package:flutter/material.dart';

import '../../attendance/ui/attendance_copy.dart';
import '../../attendance/ui/formats.dart';
import '../../ui/failure_notice.dart';
import '../../ui/theme.dart';
import '../../ui/wm_look.dart';
import '../domain/wp_rules.dart';
import '../workplan_services.dart';
import 'my_work_controller.dart';
import 'notes_sheet.dart';
import 'proposals_screen.dart';
import 'task_card.dart';
import 'task_openers.dart';
import 'task_sheet.dart';
import 'workplan_copy.dart';

/// The My Work tab (spec §12; Design 1, 24 Dec 2026): four tiles with counts,
/// a card per task with its steps and its buttons, then shared meeting notes
/// and — for a team leader — their own proposals.
class MyWorkScreen extends StatefulWidget {
  const MyWorkScreen({
    super.key,
    required this.controller,
    required this.services,
    required this.isLeader,
    this.onMakeRequest,
  });

  final MyWorkController controller;
  final WorkPlanServices services;

  /// The profile role is teamLeader: show My proposals. (Which teams they
  /// currently lead, the server decides.)
  final bool isLeader;

  /// Opens Requests (a materials problem's shortcut); null hides it.
  final VoidCallback? onMakeRequest;

  @override
  State<MyWorkScreen> createState() => _MyWorkScreenState();
}

const _tileLabels = {WpGroup.today: 'Today', WpGroup.upcoming: 'Later', WpGroup.waiting: 'Waiting', WpGroup.done: 'Done'};

class _MyWorkScreenState extends State<MyWorkScreen> {
  WpGroup _shown = WpGroup.today;

  Future<void> _open(String taskId, {TaskForm? form}) =>
      openTask(context, widget.controller, widget.services, taskId, onMakeRequest: widget.onMakeRequest, form: form);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final c = widget.controller;
          final view = c.view;
          final failure = c.failure;
          final updates = c.updates;
          final rows = c.group(_shown);
          return RefreshIndicator(
            onRefresh: c.refresh,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 16, 20, 28), children: [
              const Text('My Work', style: WmLook.pageTitle),
              const SizedBox(height: 3),
              Text('Your tasks from the office', style: WmLook.body.copyWith(color: WmColors.textSoft)),
              const SizedBox(height: 18),
              if (failure != null) ...[
                if (view.fetchedAt != null)
                  Text(
                    'No signal: showing what this phone saved on ${dayMonth(view.fetchedAt!)}, ${clockTime(view.fetchedAt!)}. Pull down to try again.',
                    style: WmLook.small.copyWith(color: WmColors.brownDeep),
                  )
                else
                  FailureNotice(
                    english: wpFailureCopy(failure).english,
                    tagalog: wpFailureCopy(failure).tagalog,
                    actions: [noticeAction(retryLabel, c.refresh)],
                  ),
                const SizedBox(height: 12),
              ],
              for (final op in visibleFailures(view.otherFailed))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FailureNotice(
                    leadEnglish: '${opLabel(op)}: ${notAcceptedLead.english}',
                    leadTagalog: notAcceptedLead.tagalog,
                    english: opFailureCopy(op).english,
                    tagalog: opFailureCopy(op).tagalog,
                    actions: [noticeAction(dismissLabel, () => c.dismissFailed(op))],
                  ),
                ),
              if (updates.pending > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    '${updates.pending} action${updates.pending == 1 ? '' : 's'} saved on this phone, waiting for signal.',
                    style: WmLook.small.copyWith(color: WmColors.brownDeep, fontWeight: FontWeight.w700),
                  ),
                ),
              if (c.loading && view.entries.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator())),
              if (!c.loading && view.entries.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Text('No tasks for you right now.', textAlign: TextAlign.center, style: WmLook.body.copyWith(color: WmColors.textSoft)),
                ),
              if (view.entries.isNotEmpty) ...[
                WmNameColumns(
                  names: [for (final g in WpGroup.values) _tileLabels[g]!],
                  style: _CountTile.name,
                  gap: 8,
                  inset: 6,
                  builder: (i) {
                    final g = WpGroup.values[i];
                    return _CountTile(
                      key: Key('chip-${g.name}'),
                      label: _tileLabels[g]!,
                      count: c.group(g).length,
                      selected: g == _shown,
                      onTap: () => setState(() => _shown = g),
                    );
                  },
                ),
                const SizedBox(height: 18),
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 14, bottom: 32),
                    child: Text('No tasks here right now.', textAlign: TextAlign.center, style: WmLook.body.copyWith(color: WmColors.textSoft)),
                  ),
                for (final e in rows)
                  TaskCard(
                    key: Key('task-${e.task.id}'),
                    entry: e,
                    today: c.today,
                    onOpen: () => _open(e.task.id),
                    onReport: (f) => _open(e.task.id, form: f),
                  ),
              ],
              WmCard(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  WmRow(
                    key: const Key('open-notes'),
                    icon: Icons.forum_outlined,
                    title: 'Meeting notes',
                    trailing: _NotesCount(view.notes.length),
                    onTap: () => showNotesSheet(context, c),
                  ),
                  if (widget.isLeader) ...[
                    const Divider(height: 1, thickness: 1, color: WmColors.hairline),
                    WmRow(
                      key: const Key('open-proposals'),
                      icon: Icons.lightbulb_outline,
                      title: 'My proposals',
                      onTap: () => showProposalsSheet(context, c),
                    ),
                  ],
                ]),
              ),
            ]),
          );
        },
      );
}

/// One of the four groups: how many tasks, and its name. The chosen one is green.
class _CountTile extends StatelessWidget {
  const _CountTile({super.key, required this.label, required this.count, required this.selected, required this.onTap});

  static final name = WmLook.small.copyWith(fontSize: 16, height: 1.1, fontWeight: FontWeight.w700);

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? Colors.white : WmColors.text;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? WmColors.green : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: selected ? WmColors.green : WmColors.border, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 70),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('$count', style: WmLook.sectionTitle.copyWith(fontSize: 23, height: 1, color: ink)),
                const SizedBox(height: 3),
                Text(label, maxLines: 1, style: name.copyWith(color: ink)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotesCount extends StatelessWidget {
  const _NotesCount(this.count);
  final int count;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text(switch (count) { 0 => 'None yet', 1 => '1 note', _ => '$count notes' }, style: WmLook.small),
        const SizedBox(width: 4),
        const Icon(Icons.chevron_right, size: 24, color: WmColors.textMuted),
      ]);
}
