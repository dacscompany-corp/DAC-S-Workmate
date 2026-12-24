import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/history.dart';
import 'package:workmate/attendance/domain/week_card.dart';
import 'package:workmate/attendance/domain/weekly_reward.dart';

void main() {
  const ok = RewardDayStatus.onTime, missed = RewardDayStatus.missing;
  final monday = DateTime.utc(2026, 10, 12); // Mon 12 to Sat 17 October 2026

  /// [server]: Monday to Friday as the server reports them; null = a day the
  /// office closed. [today] and [worked] are days of the month.
  WeekCardView view(
    List<RewardDayStatus?> server, {
    required int today,
    List<int> worked = const [],
    bool unavailable = false,
    bool showReward = true,
    bool read = true,
    double? amount,
  }) {
    final now = DateTime.utc(2026, 10, today);
    final days = [
      for (final (i, s) in server.indexed)
        RewardDay(date: monday.add(Duration(days: i)), required: s != null, status: s ?? RewardDayStatus.notRequired),
    ];
    final known = read && !unavailable;
    return weekCardView(
      week: [
        for (var i = 0; i < 6; i++)
          WeekDayCell(
            date: monday.add(Duration(days: i)),
            label: '',
            worked: worked.contains(12 + i),
            isToday: today == 12 + i,
            future: 12 + i > today,
          ),
      ],
      reward: known ? rewardCells(monday, days, now) : const [],
      summary: known ? rewardSummary(days, now) : null,
      unavailable: unavailable,
      amount: amount,
      showReward: showReward,
    );
  }

  List<WeekDot> dots(WeekCardView v) => [for (final d in v.days) d.dot];

  test('an OJT intern, or a reward not read yet: circles only', () {
    for (final v in [
      view([ok, ok, ok, missed, missed], today: 15, worked: [12, 13, 14], showReward: false),
      view([ok, ok, ok, missed, missed], today: 15, worked: [12, 13, 14], read: false),
    ]) {
      expect([v.title, v.line, v.note, v.houseParts], [null, null, null, null]);
      expect(dots(v), [WeekDot.worked, WeekDot.worked, WeekDot.worked, WeekDot.today, WeekDot.ahead, WeekDot.ahead]);
    }
  });

  test('without the reward a past day with no record is not blamed', () {
    final v = view(const [], today: 15, worked: [12, 14], showReward: false);
    expect(v.days[1].dot, WeekDot.none);
  });

  test('no signal: it says so, and draws no house', () {
    final v = view([ok, ok, ok, missed, missed], today: 15, worked: [12, 13], unavailable: true);
    expect([v.title, v.line, v.houseParts], [null, 'Needs signal to check the weekly reward.', null]);
    expect(dots(v).take(3), [WeekDot.worked, WeekDot.worked, WeekDot.none]);
  });

  test('every day closed: no reward days', () {
    final v = view([null, null, null, null, null], today: 15);
    expect([v.title, v.line, v.houseParts], [null, 'No reward days this week.', null]);
    expect(dots(v).take(3), everyElement(WeekDot.closed));
  });

  test('won, with and without the amount', () {
    final v = view([ok, ok, ok, ok, ok], today: 16);
    expect([v.title, v.line, v.houseParts], ['5 of 5 days on time', 'You get the weekly reward.', 5]);
    expect(view([ok, ok, ok, ok, ok], today: 16, amount: 500).line, 'You get the weekly reward: ₱500.');
  });

  test('lost: it says so, and never shows an amount', () {
    final v = view([ok, RewardDayStatus.late, ok, ok, missed], today: 15, amount: 500);
    expect([v.title, v.line, v.houseParts], ['3 of 5 days on time', 'No weekly reward this week.', 3]);
    expect([v.title, v.line, v.note].join(), isNot(contains('₱')));
    expect(dots(v).take(5), [WeekDot.onTime, WeekDot.late, WeekDot.onTime, WeekDot.onTime, WeekDot.ahead]);
  });

  test('a missed day is red, and the week is lost', () {
    final v = view([ok, missed, ok, missed, missed], today: 15);
    expect(v.days[1].dot, WeekDot.missing);
    expect(v.line, 'No weekly reward this week.');
  });

  test('still open: it names the days left', () {
    String? line(List<RewardDayStatus?> s, int today) => view(s, today: today).line;
    const rest = ' to get the weekly reward.';
    expect(line([ok, ok, ok, ok, missed], 16), 'Be on time today$rest');
    expect(line([ok, ok, ok, ok, missed], 15), 'Be on time on Friday$rest');
    expect(line([ok, ok, ok, missed, missed], 15), 'Be on time today and Friday$rest');
    expect(line([ok, ok, missed, missed, missed], 14), 'Be on time today, Thursday and Friday$rest');
    expect(line([ok, ok, ok, missed, missed], 14), 'Be on time on Thursday and Friday$rest');
    expect(view([ok, ok, ok, missed, missed], today: 15).title, '3 of 5 days on time');
  });

  test('today timed in on the phone, not at the office yet: today is not asked for again', () {
    final v = view([ok, ok, ok, missed, missed], today: 15, worked: [12, 13, 14, 15]);
    expect(v.line, 'Be on time on Friday to get the weekly reward.');
    expect(v.days[3].dot, WeekDot.worked);
    expect(view([ok, ok, ok, ok, missed], today: 16, worked: [16]).line, 'The office is still checking this week.');
  });

  test('open with no day left (a status this app does not know): the office is checking', () {
    final v = view([ok, ok, RewardDayStatus.unknown, ok, ok], today: 16);
    expect([v.title, v.line], ['4 of 5 days on time', 'The office is still checking this week.']);
  });

  test('a closed day: four days needed, and its house part is built too', () {
    final v = view([ok, null, ok, ok, ok], today: 16);
    expect([v.title, v.houseParts], ['4 of 4 days on time', 5]);
    expect(v.days[1].dot, WeekDot.closed);
    expect(view([ok, null, ok, ok, ok], today: 16, worked: [13]).days[1].dot, WeekDot.worked, reason: 'worked on a closed day');
  });

  test('a day that could not be verified: brown, and it says how to prevent it', () {
    final v = view([ok, RewardDayStatus.unverified, ok, missed, missed], today: 15, amount: 500);
    expect(v.days[1].dot, WeekDot.unverified);
    expect(v.note, rewardUnverifiedNote);
    expect(v.line, 'No weekly reward this week.');
  });

  test('Saturday only ever says worked or not', () {
    WeekDot saturday(int today, {bool worked = false}) => view([ok, ok, ok, ok, ok], today: today, worked: [if (worked) 17]).days[5].dot;
    expect(saturday(15), WeekDot.ahead);
    expect(saturday(17), WeekDot.today);
    expect(saturday(17, worked: true), WeekDot.worked);
    expect(saturday(18), WeekDot.none, reason: 'on Sunday');
  });

  test('the names of the days, and Today', () {
    expect([for (final d in view([ok, ok, ok, missed, missed], today: 15).days) d.label], ['Mon', 'Tue', 'Wed', 'Today', 'Fri', 'Sat']);
    expect([for (final d in view([ok, ok, ok, missed, missed], today: 15).days) d.isToday], [false, false, false, true, false, false]);
  });

  test("a day worked on the phone that the office has not received is not a missed day, and does not lose the week", () {
    final v = view([ok, missed, missed, missed, missed], today: 14, worked: [12, 13]);
    expect(v.days[1].dot, WeekDot.worked);
    expect(v.line, 'The office is still checking this week.');
    expect(view([ok, missed, missed, missed, missed], today: 14, worked: [12]).line, 'No weekly reward this week.');
    expect(view([RewardDayStatus.late, missed, missed, missed, missed], today: 14, worked: [12, 13]).line, 'No weekly reward this week.',
        reason: 'the late day loses it whatever the office receives');
  });
}
