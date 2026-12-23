/// Easy Requests' Deliver to sheet (spec §6.4, C15): who it is for, and which
/// project it goes to. It warns before a change would clear a member or a pick.
library;

import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../../ui/wm_sheet.dart';
import '../domain/request_models.dart';
import '../ui/requests_copy.dart';
import 'easy_controller.dart';
import 'easy_copy.dart';
import 'easy_status.dart';
import 'easy_widgets.dart';

Future<void> openDeliverTo(BuildContext context, EasyRequestsController c) =>
    showWmSheet<void>(context, builder: (_) => _DeliverTo(controller: c));

class _DeliverTo extends StatefulWidget {
  const _DeliverTo({required this.controller});

  final EasyRequestsController controller;

  @override
  State<_DeliverTo> createState() => _DeliverToState();
}

class _DeliverToState extends State<_DeliverTo> {
  late MyTeam? _team = widget.controller.team;

  EasyRequestsController get _c => widget.controller;

  /// Moves the basket (or the next one) to [d] for [team]. With items that
  /// would lose a member or a pick it asks first; Keep it changes nothing.
  /// True when it moved.
  Future<bool> _apply(Destination d, MyTeam? team) async {
    final cleared = _c.clearedBy(d, team);
    if (cleared.isNotEmpty) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(easyWillClear(cleared.join(', ')), style: const TextStyle(fontSize: 17)),
          actions: [
            TextButton(
              key: const Key('easy-clear-keep'),
              style: TextButton.styleFrom(minimumSize: const Size(88, 48)),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(easyKeepIt, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            TextButton(
              key: const Key('easy-clear-change'),
              style: TextButton.styleFrom(minimumSize: const Size(88, 48), foregroundColor: WmColors.danger),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(easyChangeIt, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      );
      if (yes != true) return false;
    }
    await _c.chooseDeliverTo(d, team);
    return true;
  }

  Future<void> _pickTeam(MyTeam? team) async {
    final d = _c.deliverTo;
    // No project yet: the choice waits for the project.
    if (d == null || await _apply(d, team)) {
      if (mounted) setState(() => _team = team);
    }
  }

  @override
  Widget build(BuildContext context) => WmSheetFrame(
        title: easyDeliverTitle,
        footer: WmSheetButton(key: const Key('easy-deliver-done'), label: easyDone, icon: Icons.check, onPressed: () => Navigator.of(context).pop()),
        children: [
          ListenableBuilder(
            listenable: _c,
            builder: (context, _) {
              final teams = _c.teams;
              final here = _c.deliverTo;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (teams.isNotEmpty) ...[
                  const EasyHeading(easyWhoForTitle),
                  _who(teams),
                ],
                const EasyHeading(easyWhichProject),
                // F4: a list that loaded and is empty says so, instead of a blank sheet.
                if (_c.refs != null && _c.refs!.destinations.isEmpty)
                  Text(noDestinationsCopy.english, key: const Key('easy-no-destinations'), style: const TextStyle(fontSize: 16, color: WmColors.textSecondary, height: 1.3)),
                for (final d in _c.refs?.destinations ?? const <Destination>[])
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: _card(d, chosen: d == here)),
              ]);
            },
          ),
        ],
      );

  Widget _who(List<MyTeam> teams) {
    if (teams.length == 1) {
      return EasySwitch(
        options: [
          const EasyOption(easyJustMe, Key('easy-who-me')),
          EasyOption(teams.single.name, Key('easy-who-${teams.single.id}')),
        ],
        selected: _team == null ? 0 : 1,
        onChanged: (i) => _pickTeam(i == 0 ? null : teams.single),
      );
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [
      EasyChoice(easyJustMe, key: const Key('easy-who-me'), selected: _team == null, onTap: () => _pickTeam(null)),
      for (final t in teams) EasyChoice(t.name, key: Key('easy-who-${t.id}'), selected: _team?.id == t.id, onTap: () => _pickTeam(t)),
    ]);
  }

  Widget _card(Destination d, {required bool chosen}) => EasyCard(
        key: Key('easy-dest-${d.projectId}-${d.workId}'),
        onTap: () => _apply(d, _team),
        Row(children: [
          Icon(chosen ? Icons.check_circle : Icons.radio_button_unchecked, size: 30, color: chosen ? WmColors.green : WmColors.textFaint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.projectName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              Text('${d.workName}${d.isMain ? '' : easyAdditionalWorks}', style: const TextStyle(fontSize: 15, color: WmColors.textMuted)),
              if (_c.timedInAt(d))
                const Padding(padding: EdgeInsets.only(top: 6), child: EasyPill(easyTimedInHere, EasyTone.green)),
            ]),
          ),
        ]),
      );
}
