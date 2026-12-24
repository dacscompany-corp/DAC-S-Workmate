import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../../ui/wm_look.dart';
import '../domain/wp_progress.dart';

/// The card's four steps, each with its name (Design 1).
class TaskProgressBar extends StatelessWidget {
  const TaskProgressBar({super.key, required this.progress});

  final WpProgress progress;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    return Semantics(
      container: true,
      label: 'Step ${p.count} of 4${p.count == 0 ? '' : ': ${wpStepLabels[p.count - 1]}'}',
      excludeSemantics: true,
      child: WmNameColumns(
        names: wpStepLabels,
        style: _name.copyWith(fontWeight: FontWeight.w700),
        gap: 6,
        builder: (i) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            key: Key('bar-$i-${p.reached[i] ? 'on' : 'off'}'),
            height: 8,
            decoration: BoxDecoration(
              color: p.reached[i] ? WmColors.green : WmColors.inert,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 6),
          Text(wpStepLabels[i],
              maxLines: 1,
              style: p.reached[i] ? _name.copyWith(fontWeight: FontWeight.w700, color: WmColors.green) : _name),
        ]),
      ),
    );
  }

  static final _name = WmLook.small.copyWith(height: 1.1);
}

/// What happens next with a task, in a soft box under its steps.
class NextLine extends StatelessWidget {
  const NextLine({super.key, required this.progress, required this.onPhone});

  final WpProgress progress;

  /// Something about this task still waits on the phone.
  final bool onPhone;

  @override
  Widget build(BuildContext context) {
    final (bg, ink) = switch (progress.tone) {
      NextTone.danger => (WmColors.dangerTint, WmColors.danger),
      NextTone.brown => (WmColors.brownTint, WmColors.brownDeep),
      NextTone.green => (WmColors.greenTint, WmColors.greenDeep),
      NextTone.normal => (WmColors.field, WmColors.textSoft),
    };
    final icon = switch (progress.tone) {
      _ when onPhone => Icons.smartphone,
      NextTone.danger => Icons.priority_high,
      NextTone.brown => Icons.schedule,
      NextTone.green => progress.current == null ? Icons.check : Icons.calendar_month_outlined,
      NextTone.normal => Icons.info_outline,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(icon, size: 24, color: ink),
        const SizedBox(width: 10),
        Expanded(
          child: Text(progress.next, style: WmLook.small.copyWith(fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
        ),
      ]),
    );
  }
}

/// The sheet's step tracker (Phase 2 spec §7). The current step's ring is red
/// or brown when the Next line is, otherwise green.
class StepTracker extends StatelessWidget {
  const StepTracker({super.key, required this.progress});

  final WpProgress progress;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final ring = switch (p.tone) {
      NextTone.danger => WmColors.danger,
      NextTone.brown => WmColors.brown,
      _ => WmColors.green,
    };
    return Container(
      key: const Key('step-tracker'),
      padding: const EdgeInsets.fromLTRB(6, 14, 6, 12),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: WmColors.border), borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < 4; i++)
          Expanded(
            child: _Step(
              index: i,
              reached: p.reached[i],
              current: p.current == i,
              ring: ring,
              leftOn: i > 0 && p.reached[i],
              rightOn: i < 3 && p.reached[i + 1],
              extra: i == 2 && p.leaderChecked ? 'Checked by the leader' : null,
            ),
          ),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.index,
    required this.reached,
    required this.current,
    required this.ring,
    required this.leftOn,
    required this.rightOn,
    this.extra,
  });

  final int index;
  final bool reached;
  final bool current;
  final Color ring;
  final bool leftOn;
  final bool rightOn;
  final String? extra;

  @override
  Widget build(BuildContext context) {
    Color line(bool on, bool exists) => !exists ? Colors.transparent : (on ? WmColors.green : WmColors.border);
    final state = reached ? 'done' : (current ? 'current' : 'todo');
    final extra = this.extra;
    return Column(key: Key('step-$index-$state'), children: [
      SizedBox(
        height: 28,
        child: Stack(alignment: Alignment.center, children: [
          Row(children: [
            Expanded(child: Container(height: 2, color: line(leftOn, index > 0))),
            Expanded(child: Container(height: 2, color: line(rightOn, index < 3))),
          ]),
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: reached ? WmColors.green : Colors.white,
              border: Border.all(color: reached ? WmColors.green : (current ? ring : WmColors.border), width: 2),
            ),
            alignment: Alignment.center,
            child: reached
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text('${index + 1}',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: current ? ring : WmColors.textDisabled)),
          ),
        ]),
      ),
      const SizedBox(height: 6),
      Text(
        wpStepLabels[index],
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          height: 1.2,
          fontWeight: current ? FontWeight.w800 : FontWeight.w600,
          color: reached || current ? WmColors.text : WmColors.textDisabled,
        ),
      ),
      if (extra != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(extra,
              key: const Key('leader-checked'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, height: 1.2, color: WmColors.green, fontWeight: FontWeight.w700)),
        ),
    ]);
  }
}
