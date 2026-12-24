import '../ui/formats.dart';
import 'history.dart';
import 'weekly_reward.dart';

/// What one circle of Home's "This week" says.
enum WeekDot {
  onTime,

  /// Worked, and nothing more is known: a Saturday, or the reward was not read.
  worked,
  late,
  missing,

  /// Worked, but it could not be verified (0078).
  unverified,

  /// A day the office closed.
  closed,
  today,
  ahead,

  /// A past day with nothing on this phone and no word from the server: never
  /// called a missed day.
  none,
}

/// The unverified line (0078): the one outcome a worker can PREVENT next
/// time, so it says how rather than only that it happened.
const rewardUnverifiedNote =
    'A brown day could not be verified and does not count. Time In at the site, and open the app once with signal after restarting your phone.';

/// Home's "This week", in words: the weekly reward and six circles.
class WeekCardView {
  const WeekCardView({this.title, this.line, this.note, this.houseParts, required this.days});

  /// "3 of 5 days on time".
  final String? title;
  final String? line;
  final String? note;

  /// How many of the house's five parts are built; null draws no house.
  final int? houseParts;

  /// Monday to Saturday.
  final List<({String label, WeekDot dot, bool isToday})> days;
}

const _checking = 'The office is still checking this week.';

const _names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

/// [week] is Monday to Saturday, from the phone and the history; [reward] is
/// Monday to Friday, from the server, empty until it answered. The reward
/// never counts a Saturday, so that circle only says worked or not.
///
/// The amount is named only for a week that is won: a peso figure beside a
/// lost or an open week reads as a promise.
WeekCardView weekCardView({
  required List<WeekDayCell> week,
  required List<RewardCell> reward,
  required RewardSummary? summary,
  required bool unavailable,
  required double? amount,
  required bool showReward,
}) {
  final known = showReward && !unavailable && summary != null;
  final byDate = {if (known) for (final r in reward) r.date: r.state};
  final days = [
    for (final (i, c) in week.indexed)
      (label: c.isToday ? 'Today' : _names[i], dot: _dot(c, byDate[c.date]), isToday: c.isToday),
  ];
  WeekCardView only(String? line) => WeekCardView(line: line, days: days);

  if (!showReward) return only(null);
  if (unavailable) return only('Needs signal to check the weekly reward.');
  if (summary == null) return only(null);
  if (summary.requiredDays == 0) return only('No reward days this week.');

  // A Time In already on the phone is not asked for again while the office
  // has yet to receive it.
  final workedToday = week.any((c) => c.isToday && c.worked);
  final left = [for (final r in reward) if (r.state == RewardCellState.pending && !(r.isToday && workedToday)) r];
  // Worked on the phone, but the office has not received it: not yet lost.
  final arriving = {for (final c in week) if (c.worked) c.date};
  final lost = reward.any((r) => switch (r.state) {
        RewardCellState.late || RewardCellState.unverified => true,
        RewardCellState.missing => !arriving.contains(r.date),
        _ => false,
      });
  final closed = reward.where((r) => r.state == RewardCellState.notRequired).length;
  return WeekCardView(
    title: '${summary.onTimeDays} of ${summary.requiredDays} days on time',
    line: switch (summary.status) {
      RewardStatus.qualified => amount == null ? 'You get the weekly reward.' : 'You get the weekly reward: ${pesos(amount)}.',
      RewardStatus.disqualified when lost => 'No weekly reward this week.',
      RewardStatus.disqualified => _checking,
      RewardStatus.inProgress =>
        left.isEmpty ? _checking : 'Be on time ${_when(left)} to get the weekly reward.',
    },
    note: summary.unverifiedDays > 0 ? rewardUnverifiedNote : null,
    houseParts: (summary.onTimeDays + closed).clamp(0, 5),
    days: days,
  );
}

WeekDot _dot(WeekDayCell c, RewardCellState? reward) => switch (reward) {
      RewardCellState.onTime => WeekDot.onTime,
      RewardCellState.late => WeekDot.late,
      // The phone knows it was worked: the record is still on its way.
      RewardCellState.missing when !c.worked => WeekDot.missing,
      RewardCellState.unverified => WeekDot.unverified,
      RewardCellState.notRequired when !c.worked => WeekDot.closed,
      _ when c.worked => WeekDot.worked,
      _ when c.isToday => WeekDot.today,
      _ when c.future => WeekDot.ahead,
      _ => WeekDot.none,
    };

/// "today", "on Friday", "today and Friday", "today, Thursday and Friday".
String _when(List<RewardCell> left) {
  final words = listWords([for (final r in left) r.isToday ? 'today' : weekdayName(r.date)]);
  return left.first.isToday ? words : 'on $words';
}
