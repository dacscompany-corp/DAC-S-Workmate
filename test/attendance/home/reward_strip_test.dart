import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/weekly_reward.dart';
import 'package:workmate/attendance/home/home_controller.dart';
import 'package:workmate/attendance/home/home_screen.dart';
import 'package:workmate/auth/worker_profile.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/ui/wm_build_art.dart';

import '../fakes.dart';

void main() {
  late FakeRewards rewards;
  final now = DateTime.parse('2026-09-11T02:00:00Z'); // 10:00 AM, Friday 11 Sep, Manila
  const worker = WorkerProfile(id: 'u1', displayName: 'Juan dela Cruz', position: 'Mason', workerNo: 42);

  RewardDay day(int d, RewardDayStatus s) => RewardDay(date: DateTime.utc(2026, 9, d), required: true, status: s);

  Future<void> show(WidgetTester tester, {bool showReward = true}) async {
    useTallPhone(tester);
    final c = HomeController(attendance: FakeAttendance(), scheduler: FakeScheduler(), rewards: rewards, now: () => now);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(
        body: HomeScreen(
          worker: worker,
          controller: c,
          onStartFlow: (_) {},
          onSeeHistory: () {},
          openSettings: (_) {},
          showReward: showReward,
        ),
      ),
    ));
    await c.refresh();
    await tester.pumpAndSettle();
  }

  setUp(() => rewards = FakeRewards());

  testWidgets('a won week: the count, the amount and the whole house', (tester) async {
    rewards.days = [for (var d = 7; d <= 11; d++) day(d, RewardDayStatus.onTime)];
    rewards.amount = 500;
    await show(tester);
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('5 of 5 days on time'), findsOneWidget);
    expect(find.text('You get the weekly reward: ₱500.'), findsOneWidget);
    expect(find.byKey(const Key('week-dot-Tue-onTime')), findsOneWidget);
    expect(tester.widget<CustomPaint>(find.byKey(const Key('week-house'))).painter, isA<HousePartsPainter>().having((p) => p.lit, 'lit', 5));
  });

  testWidgets('a lost week never shows a peso figure', (tester) async {
    rewards.days = [day(7, RewardDayStatus.late), for (var d = 8; d <= 11; d++) day(d, RewardDayStatus.onTime)];
    rewards.amount = 500;
    await show(tester);
    expect(find.text('No weekly reward this week.'), findsOneWidget);
    expect(find.textContaining('₱'), findsNothing);
  });

  testWidgets('an unverified day explains itself', (tester) async {
    rewards.days = [day(7, RewardDayStatus.unverified), for (var d = 8; d <= 11; d++) day(d, RewardDayStatus.onTime)];
    await show(tester);
    expect(find.textContaining('A brown day could not be verified'), findsOneWidget);
  });

  testWidgets('no signal says so, with no house and no day marked as missed', (tester) async {
    rewards.error = const SocketException('no route');
    await show(tester);
    expect(find.text('Needs signal to check the weekly reward.'), findsOneWidget);
    expect(find.byKey(const Key('week-house')), findsNothing);
    expect(find.byKey(const Key('week-dot-Mon-missing')), findsNothing);
  });

  testWidgets('an OJT intern sees the days and nothing about a reward', (tester) async {
    rewards.days = [for (var d = 7; d <= 11; d++) day(d, RewardDayStatus.onTime)];
    await show(tester, showReward: false);
    expect(find.text('This week'), findsOneWidget);
    expect(find.textContaining('reward'), findsNothing);
    expect(find.textContaining('on time'), findsNothing);
    expect(find.byKey(const Key('week-house')), findsNothing);
  });

  testWidgets('each circle is spoken: the day and what happened', (tester) async {
    rewards.days = [day(7, RewardDayStatus.onTime), day(8, RewardDayStatus.late), day(9, RewardDayStatus.missing), day(10, RewardDayStatus.onTime), day(11, RewardDayStatus.missing)];
    await show(tester);
    for (final words in ['Monday, on time', 'Tuesday, late', 'Wednesday, no record', 'Friday, today', 'Saturday, not yet']) {
      expect(find.bySemanticsLabel(words), findsOneWidget);
    }
  });

  testWidgets('Home greets by the Manila hour', (tester) async {
    await show(tester);
    expect(find.text('Good morning, Juan'), findsOneWidget);
  });
}
