import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../../ui/wm_build_art.dart';
import '../../ui/wm_look.dart';
import '../domain/week_card.dart';

/// Home's "This week": the weekly reward as a house, one part for each day on
/// time, and a circle for each day from Monday to Saturday.
class WeekCard extends StatelessWidget {
  const WeekCard({super.key, required this.view, required this.onSeeAll});

  final WeekCardView view;
  final VoidCallback onSeeAll;

  static const _fullNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

  @override
  Widget build(BuildContext context) {
    final v = view;
    final line = v.line;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      WmSectionTitle(
        'This week',
        trailing: TextButton(
          onPressed: onSeeAll,
          style: TextButton.styleFrom(
            foregroundColor: WmColors.green,
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.only(left: 12),
            textStyle: WmLook.body.copyWith(fontFamily: 'Barlow', fontWeight: FontWeight.w700),
          ),
          child: const Text('See all days'),
        ),
      ),
      const SizedBox(height: 4),
      WmCard(
        padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (v.title != null || line != null) ...[
            Row(children: [
              if (v.houseParts case final lit?) ...[
                CustomPaint(key: const Key('week-house'), painter: HousePartsPainter(lit: lit), size: const Size(76, 76)),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (v.title case final title?) ...[Text(title, style: WmLook.cardTitle), const SizedBox(height: 4)],
                  if (line != null) Text(line, style: WmLook.small.copyWith(fontSize: 16)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
          ],
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, d) in v.days.indexed) Expanded(child: _Day(name: _fullNames[i], label: d.label, dot: d.dot, isToday: d.isToday)),
          ]),
          if (v.note case final note?) ...[
            const SizedBox(height: 14),
            Text(note, style: WmLook.small.copyWith(color: WmColors.brownDeep)),
          ],
        ]),
      ),
    ]);
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.name, required this.label, required this.dot, required this.isToday});
  final String name;
  final String label;
  final WeekDot dot;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final (words, fill, ring, icon, ink) = switch (dot) {
      WeekDot.onTime => ('on time', WmColors.green, WmColors.green, Icons.check, Colors.white),
      WeekDot.worked => ('worked', WmColors.green, WmColors.green, Icons.check, Colors.white),
      WeekDot.late => ('late', WmColors.dangerTint, WmColors.danger, Icons.schedule, WmColors.danger),
      WeekDot.missing => ('no record', WmColors.dangerTint, WmColors.danger, Icons.close, WmColors.danger),
      WeekDot.unverified => ('not verified', WmColors.brownTint, WmColors.brown, Icons.question_mark, WmColors.brownDeep),
      WeekDot.closed => ('closed by the office', WmColors.inert, WmColors.inert, Icons.lock_outline, WmColors.textMuted),
      WeekDot.today => ('today', Colors.white, WmColors.green, null, WmColors.green),
      WeekDot.ahead => ('not yet', WmColors.inert, WmColors.inert, null, WmColors.textMuted),
      WeekDot.none => ('nothing on this phone', Colors.white, WmColors.border, Icons.remove, WmColors.textMuted),
    };
    return Semantics(
      container: true, // each day is read on its own, not six in one breath
      label: '$name, $words',
      excludeSemantics: true,
      child: Column(children: [
        Container(
          key: Key('week-dot-$label-${dot.name}'),
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: fill, shape: BoxShape.circle, border: Border.all(color: ring, width: 3)),
          child: icon == null ? null : Icon(icon, size: 20, color: ink),
        ),
        const SizedBox(height: 6),
        // Six names share the row: a big one shrinks before it touches the next.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label,
                maxLines: 1,
                style: WmLook.small.copyWith(
                  height: 1.1,
                  fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                  color: isToday ? WmColors.green : WmColors.textSoft,
                )),
          ),
        ),
      ]),
    );
  }
}
