import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../../ui/wm_look.dart';
import '../domain/history.dart';
import '../domain/work_date.dart';
import '../ui/formats.dart';

enum _Mark { worked, noTimeOut, missing, today, ahead, empty }

/// The month of [today] as a calendar: worked days solid green, a day without
/// a Time Out brown (it adds no hours), days without a record ([missing]) in a
/// red dashed box, today in a green ring. A day with a
/// record opens; the others only show.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({super.key, required this.today, required this.days, required this.missing, required this.onOpen});

  /// A calendar date (UTC midnight).
  final DateTime today;
  final List<HistoryDay> days;
  final List<DateTime> missing;
  final ValueChanged<HistoryDay> onOpen;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static final _weekday = WmLook.small.copyWith(fontSize: 14, fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    final byDate = {for (final d in days) d.workDate: d};
    final missed = missing.map(isoDate).toSet();
    final first = DateTime.utc(today.year, today.month, 1);
    final length = DateTime.utc(today.year, today.month + 1, 0).day;
    final before = first.weekday - DateTime.monday;
    final weeks = ((before + length) / 7).ceil();

    bool noTimeOut(HistoryDay d) => d.date != today && d.record != null && endedWithoutTimeOut(d.record!, today);

    Widget cell(int slot) {
      final number = slot - before + 1;
      if (number < 1 || number > length) return const SizedBox.shrink();
      final date = DateTime.utc(today.year, today.month, number);
      final day = byDate[isoDate(date)];
      final open = day?.record != null;
      final mark = date == today
          ? _Mark.today
          : open
              ? (noTimeOut(day!) ? _Mark.noTimeOut : _Mark.worked)
              : missed.contains(isoDate(date))
                  ? _Mark.missing
                  : date.isAfter(today)
                      ? _Mark.ahead
                      : _Mark.empty;
      return _Cell(date: date, mark: mark, onTap: open ? () => onOpen(day!) : null);
    }

    return WmCard(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text('${monthName(today)} ${today.year}', style: WmLook.cardTitle),
        ),
        const SizedBox(height: 12),
        ExcludeSemantics(
          child: WmNameColumns(
            names: _weekdays,
            style: _weekday,
            inset: 2,
            builder: (i) => Text(_weekdays[i], maxLines: 1, textAlign: TextAlign.center, style: _weekday),
          ),
        ),
        const SizedBox(height: 4),
        for (var w = 0; w < weeks; w++) Row(children: [for (var i = 0; i < 7; i++) Expanded(child: cell(w * 7 + i))]),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: ExcludeSemantics(
            child: Wrap(spacing: 18, runSpacing: 8, children: [
              const _Key(_Mark.worked, 'Worked'),
              if (days.any(noTimeOut)) const _Key(_Mark.noTimeOut, 'No Time Out'),
              if (missing.isNotEmpty) const _Key(_Mark.missing, 'No record'),
              const _Key(_Mark.today, 'Today'),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.date, required this.mark, required this.onTap});
  final DateTime date;
  final _Mark mark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (words, ink, weight) = switch (mark) {
      _Mark.worked => (', worked', Colors.white, FontWeight.w700),
      _Mark.noTimeOut => (', no Time Out', WmColors.brownDeep, FontWeight.w700),
      _Mark.missing => (', no record', WmColors.danger, FontWeight.w800),
      _Mark.today => (', today', WmColors.green, FontWeight.w800),
      _Mark.ahead => ('', WmColors.textMuted, FontWeight.w400),
      _Mark.empty => ('', WmColors.textSoft, FontWeight.w400),
    };
    // The whole cell takes the tap, its margin too: seven across leaves little.
    return Semantics(
      key: Key('cal-${date.day}-${mark.name}'),
      container: true,
      button: onTap != null,
      label: '${longDay(date)}$words',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(2.5),
          child: SizedBox(
            height: 46,
            child: _Box(
              mark: mark,
              radius: 14,
              // It shrinks rather than break: half of a "30" reads as a 3.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${date.day}',
                    maxLines: 1,
                    style: WmLook.body.copyWith(
                      fontSize: 18,
                      height: 1.1,
                      fontWeight: weight,
                      color: ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    )),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The look of one mark, for a day and for the key under the calendar.
class _Box extends StatelessWidget {
  const _Box({required this.mark, required this.radius, this.child});
  final _Mark mark;
  final double radius;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: mark == _Mark.missing ? _DashedBox(radius) : null,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: switch (mark) {
              _Mark.worked => WmColors.green,
              _Mark.noTimeOut => WmColors.brownTint,
              _ => null,
            },
            border: switch (mark) {
              _Mark.today => Border.all(color: WmColors.green, width: 3),
              _Mark.noTimeOut => Border.all(color: WmColors.brownLight, width: 2),
              _ => null,
            },
            borderRadius: BorderRadius.circular(radius),
          ),
          child: child,
        ),
      );
}

class _Key extends StatelessWidget {
  const _Key(this.mark, this.text);
  final _Mark mark;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 20, height: 20, child: _Box(mark: mark, radius: 7)),
        const SizedBox(width: 8),
        Text(text, style: WmLook.small.copyWith(fontSize: 16)),
      ]);
}

/// A red dashed box with round corners.
class _DashedBox extends CustomPainter {
  const _DashedBox(this.radius);
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = WmColors.danger
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(1), Radius.circular(radius - 1)));
    for (final PathMetric line in path.computeMetrics()) {
      // Whole dashes only, so the last one meets the first evenly.
      final count = (line.length / 9).round();
      final step = line.length / count;
      for (var i = 0; i < count; i++) {
        canvas.drawPath(line.extractPath(i * step, i * step + step * .6), ink);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBox old) => old.radius != radius;
}
