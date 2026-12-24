import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../../ui/wm_chips.dart';
import '../../ui/wm_look.dart';
import '../domain/history.dart';
import '../domain/total_hours.dart';
import '../ui/attendance_failure_notice.dart';
import '../ui/formats.dart';
import 'day_sheet.dart';
import 'history_controller.dart';
import 'month_calendar.dart';

/// A link for one attendance photo, or null (no photo yet / no signal).
typedef PhotoUrl = Future<String?> Function(String? path);

/// History (Design 1, 24 Dec 2026): the worker's own week as a list and month
/// as a calendar, with the gaps showing. A recorded day opens its sheet, where
/// the photos are.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.controller, required this.photoUrl, this.markMissing = true});
  final HistoryController controller;
  final PhotoUrl photoUrl;

  /// 0129: false for an OJT intern, who has no fixed days to miss.
  final bool markMissing;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final c = controller;
          final failure = c.failure;
          void open(HistoryDay d) => showDaySheet(
                context,
                heading: longDay(d.date),
                record: d.record!,
                noTimeOut: endedWithoutTimeOut(d.record!, c.today),
                photoUrl: photoUrl,
              );
          return RefreshIndicator(
            onRefresh: c.refresh,
            child: ListView(
              // Without this a short list cannot be pulled, so refresh would do nothing.
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                const Text('My attendance', style: WmLook.pageTitle),
                const SizedBox(height: 3),
                Text('Tap a day to see its photos', style: WmLook.body.copyWith(color: WmColors.textSoft)),
                const SizedBox(height: 16),
                WmSegmented<HistorySpan>(
                  segments: const [
                    (HistorySpan.week, 'This week', Key('span-week')),
                    (HistorySpan.month, 'This month', Key('span-month')),
                  ],
                  selected: c.span,
                  onChanged: c.setSpan,
                ),
                const SizedBox(height: 16),
                if (failure != null)
                  AttendanceFailureNotice(failure: failure, onRetry: c.refresh)
                else if (c.loading)
                  const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
                else ...[
                  if (!c.fromServer) ...[
                    const WmNote(
                      icon: Icons.cloud_off_outlined,
                      bg: WmColors.brownTint,
                      ink: WmColors.brownDeep,
                      child: Text('No signal. Showing only the days saved on this phone.'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _Totals(summary: c.summary),
                  const SizedBox(height: 12),
                  if (c.span == HistorySpan.month) ...[
                    MonthCalendar(today: c.today, days: c.days, missing: markMissing ? c.missing : const [], onOpen: open),
                    if (markMissing && c.missing.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _MissingNote(key: const Key('missing-note'), days: c.missing),
                    ],
                  ] else
                    for (final day in c.days)
                      // DACs does not schedule Sundays: an empty one is not a gap.
                      if (day.record != null || day.date.weekday != DateTime.sunday)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _DayRow(
                            day: day,
                            isToday: day.date == c.today,
                            noTimeOut: day.record != null && endedWithoutTimeOut(day.record!, c.today),
                            fromServer: c.fromServer,
                            onOpen: day.record == null ? null : () => open(day),
                          ),
                        ),
                ],
              ],
            ),
          );
        },
      );
}

/// Days worked and total hours, side by side.
class _Totals extends StatelessWidget {
  const _Totals({required this.summary});
  final HistorySummary summary;

  static final _number = WmLook.pageTitle.copyWith(height: 1.1, fontFeatures: const [FontFeature.tabularFigures()]);

  @override
  Widget build(BuildContext context) {
    final facts = [
      ('${summary.daysWorked}', summary.daysWorked == 1 ? 'day worked' : 'days worked'),
      (formatMinutes(summary.totalMinutes), 'total hours'),
    ];
    return WmNameColumns(
      names: [for (final f in facts) f.$1],
      style: _number,
      gap: 10,
      inset: 17,
      builder: (i) => WmCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(facts[i].$1, maxLines: 1, style: _number),
          const SizedBox(height: 2),
          Text(facts[i].$2, style: WmLook.small.copyWith(fontSize: 16)),
        ]),
      ),
    );
  }
}

/// One day of the week: its date block, In and Out, its hours. A day without
/// a record is a quiet filled row: it reads as a gap in the list.
class _DayRow extends StatelessWidget {
  const _DayRow({required this.day, required this.isToday, required this.noTimeOut, required this.fromServer, required this.onOpen});
  final HistoryDay day;
  final bool isToday;
  final bool noTimeOut;
  final bool fromServer;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final record = day.record;
    if (record == null) {
      return Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: const BoxDecoration(color: WmColors.vacant, borderRadius: WmLook.cardRadius),
        child: Row(children: [
          _DateBlock(date: day.date, isToday: isToday, worked: false),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              !fromServer
                  ? 'Not on this phone'
                  : isToday
                      ? 'No Time In yet'
                      : 'No record',
              style: WmLook.body.copyWith(color: WmColors.textSoft),
            ),
          ),
        ]),
      );
    }
    return Material(
      key: Key('day-${day.workDate}'),
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: WmLook.cardRadius,
        side: isToday ? const BorderSide(color: WmColors.green, width: 2) : const BorderSide(color: WmColors.border),
      ),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Row(children: [
            _DateBlock(date: day.date, isToday: isToday, worked: true),
            const SizedBox(width: 12),
            Expanded(
              // The hours sit at the right; with big letters, under the times.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  // The largest letters shrink the two lines together: a time
                  // without its AM or PM is a wrong time.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _Leg(label: 'In', icon: Icons.login, accent: WmColors.green, time: record.timeInAt),
                      const SizedBox(height: 6),
                      _Leg(label: 'Out', icon: Icons.logout, accent: WmColors.brownDeep, time: record.timeOutAt, none: noTimeOut),
                    ]),
                  ),
                  Wrap(spacing: 6, runSpacing: 6, children: dayPills(record, noTimeOut: noTimeOut)),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 22, color: WmColors.textMuted),
          ]),
        ),
      ),
    );
  }
}

class _DateBlock extends StatelessWidget {
  const _DateBlock({required this.date, required this.isToday, required this.worked});
  final DateTime date;
  final bool isToday;
  final bool worked;

  @override
  Widget build(BuildContext context) {
    final (bg, ink) = !worked
        ? (Colors.white, WmColors.textSoft)
        : isToday
            ? (WmColors.green, Colors.white)
            : (WmColors.greenTint, WmColors.greenDeep);
    return Container(
      width: 58,
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(isToday ? 'Today' : shortWeekday(date), style: WmLook.small.copyWith(height: 1.1, fontWeight: FontWeight.w700, color: ink)),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('${date.day}', maxLines: 1, style: WmLook.sectionTitle.copyWith(fontSize: 26, height: 1.05, color: ink)),
        ),
      ]),
    );
  }
}

/// "In 7:02 AM", "Out Not yet", or "Out None" when none is to come.
class _Leg extends StatelessWidget {
  const _Leg({required this.label, required this.icon, required this.accent, required this.time, this.none = false});

  final String label;
  final IconData icon;
  final Color accent;
  final DateTime? time;
  final bool none;

  @override
  Widget build(BuildContext context) {
    final t = time;
    final soft = WmLook.body.copyWith(height: 1.2, color: WmColors.textSoft);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 20, color: t != null ? accent : WmColors.textMuted),
      const SizedBox(width: 6),
      SizedBox(width: MediaQuery.textScalerOf(context).scale(35), child: Text(label, style: soft)),
      Text(
        t != null ? clockTime(t) : (none ? 'None' : 'Not yet'),
        style: t != null
            ? soft.copyWith(fontWeight: FontWeight.w700, color: WmColors.text, fontFeatures: const [FontFeature.tabularFigures()])
            : soft,
      ),
    ]);
  }
}

/// Past days without a record: it asks, it does not accuse (a holiday the
/// office closed is not known here).
class _MissingNote extends StatelessWidget {
  const _MissingNote({super.key, required this.days});
  final List<DateTime> days;

  @override
  Widget build(BuildContext context) {
    final one = days.length == 1;
    return WmNote(
      icon: Icons.warning_amber,
      bg: WmColors.dangerTint,
      ink: WmColors.danger,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          one
              ? '${longDay(days.single)} has no record.'
              : '${days.length} days have no record: ${listWords([for (final d in days) '${d.day}'])} ${monthName(days.first)}.',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        Text('Did you work ${one ? 'that day' : 'those days'}? Tell the office.', style: const TextStyle(color: WmColors.text)),
      ]),
    );
  }
}
