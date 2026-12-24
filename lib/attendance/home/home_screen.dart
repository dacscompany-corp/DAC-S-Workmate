import 'dart:async';

import 'package:flutter/material.dart';

import '../../auth/worker_profile.dart';
import '../../ui/failure_notice.dart';
import '../../ui/theme.dart';
import '../../ui/wm_build_art.dart';
import '../../ui/wm_look.dart';
import '../domain/attendance_record.dart';
import '../domain/greeting.dart';
import '../domain/total_hours.dart';
import '../domain/week_card.dart';
import '../domain/work_date.dart';
import '../ui/attendance_copy.dart';
import '../ui/attendance_failure_notice.dart';
import '../ui/formats.dart';
import 'home_controller.dart';
import 'week_card.dart';

/// Home: today's record and the one thing to do next. Ported from DACS
/// Attendance's DashboardScreen; drawn as Design 1 (24 Dec 2026).
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.worker,
    required this.controller,
    required this.onStartFlow,
    required this.onSeeHistory,
    required this.openSettings,
    this.exitNotice,
    this.onDismissExit,
    this.inbox,
    this.shortcuts,
    this.headerTrailing,
    this.onRefresh,
    this.showReward = true,
  });

  final WorkerProfile worker;
  final HomeController controller;
  final void Function(TimeDirection direction) onStartFlow;
  final VoidCallback onSeeHistory;
  final void Function(SettingsRoute route) openSettings;

  /// Why the last flow recorded nothing (a declined camera), until dismissed.
  final Bilingual? exitNotice;
  final VoidCallback? onDismissExit;

  /// Home's "Things to do", next delivery and Team scopes (lib/home); null
  /// when the app has none of their modules.
  final Widget? inbox;

  /// The buttons to other screens, last on the page.
  final Widget? shortcuts;

  /// The sync badge, beside the day.
  final Widget? headerTrailing;

  /// Pull-to-refresh; null re-reads today's attendance only.
  final Future<void> Function()? onRefresh;

  /// 0129: false for an OJT intern: nothing about a reward.
  final bool showReward;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // The live "Hours so far". A minute is the smallest unit anyone reads.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (widget.controller.working) widget.controller.tick();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final c = widget.controller;
          final now = c.now();
          final failure = c.failure;
          final exit = widget.exitNotice;
          return RefreshIndicator(
            onRefresh: widget.onRefresh ?? c.refresh,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 20, 20, 26), children: [
              Text('${greetingAt(now).text}, ${widget.worker.firstName}', key: const Key('greeting'), style: WmLook.pageTitle),
              const SizedBox(height: 4),
              // The badge drops under the day when big letters leave no room beside it.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 6,
                children: [
                  Text(longDay(manilaDate(now)), style: WmLook.body.copyWith(color: WmColors.textSoft)),
                  ?widget.headerTrailing,
                ],
              ),
              const SizedBox(height: 20),
              if (exit != null) ...[
                FailureNotice(
                  english: exit.english,
                  tagalog: exit.tagalog,
                  actions: [noticeAction(dismissLabel, widget.onDismissExit ?? () {})],
                ),
                const SizedBox(height: 12),
              ],
              for (final p in c.refused) ...[
                AttendanceFailureNotice(
                  failure: failureFromStored(p.lastError),
                  lead: refusedLead(TimeDirection.parse(p.direction), dayMonth(p.capturedAt)),
                  onDismiss: () => c.dismissRefused(p.eventId),
                ),
                const SizedBox(height: 12),
              ],
              if (failure != null) ...[
                AttendanceFailureNotice(failure: failure, onRetry: c.refresh, onOpenSettings: widget.openSettings),
                const SizedBox(height: 12),
              ],
              ?_today(c),
              // Keyed: the card above comes and goes with each read, which would
              // shift the inbox's index and drop its "Show more" state.
              if (widget.inbox case final i?) KeyedSubtree(key: const ValueKey('home-inbox'), child: i),
              const SizedBox(height: 16),
              WeekCard(
                view: weekCardView(
                  week: c.week,
                  reward: c.rewardCells,
                  summary: c.reward,
                  unavailable: c.rewardUnavailable,
                  amount: c.rewardAmount,
                  showReward: widget.showReward,
                ),
                onSeeAll: widget.onSeeHistory,
              ),
              ?widget.shortcuts,
            ]),
          );
        },
      );

  /// Today's one card. Null when the day could not be read, or when its status
  /// is one this app does not know: no card and no button is the honest answer.
  Widget? _today(HomeController c) {
    if (c.loading) {
      return const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()));
    }
    final record = c.record;
    if (record == null) {
      // Follows nextAction, so it is still offered with no signal.
      return c.nextAction == TimeDirection.timeIn ? _TimeInCard(onTap: () => widget.onStartFlow(TimeDirection.timeIn)) : null;
    }
    return switch (record.status) {
      AttendanceStatus.working =>
        _WorkingCard(controller: c, record: record, onTimeOut: () => widget.onStartFlow(TimeDirection.timeOut)),
      AttendanceStatus.complete => _ClosedCard(
          icon: Icons.check,
          color: WmColors.green,
          title: 'Your day is finished',
          line: 'Thank you. See you tomorrow.',
          pending: record.pending,
          figures: [
            ('Time In', _clock(record.timeInAt), WmColors.green),
            ('Time Out', _clock(record.timeOutAt), WmColors.brownDeep),
            ('Total', c.hoursLabel, WmColors.text),
          ],
        ),
      AttendanceStatus.abandoned => _ClosedCard(
          icon: Icons.lock_outline,
          color: WmColors.brownDeep,
          title: 'This day is closed',
          line: 'There is no Time Out. Ask the office if this is wrong.',
          pending: record.pending,
          figures: [('Time In', _clock(record.timeInAt), WmColors.green)],
        ),
      AttendanceStatus.unknown => null,
    };
  }

  static String _clock(DateTime? at) => at == null ? nothingYet : clockTime(at);
}

/// Time In or Time Out: the biggest thing on Home.
class _BigButton extends StatelessWidget {
  const _BigButton({required this.direction, required this.onTap});
  final TimeDirection direction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final timeIn = direction == TimeDirection.timeIn;
    return FilledButton.icon(
      key: Key(timeIn ? 'hero-time-in' : 'hero-time-out'),
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: timeIn ? Colors.white : WmColors.brownDeep,
        foregroundColor: timeIn ? WmColors.green : Colors.white,
        minimumSize: const Size.fromHeight(78),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: const TextStyle(fontFamily: 'Barlow', fontSize: 28, fontWeight: FontWeight.w800),
      ),
      icon: Icon(timeIn ? Icons.login : Icons.logout, size: 32),
      label: Text(timeIn ? 'Time In' : 'Time Out'),
    );
  }
}

const _heroTitle = TextStyle(fontSize: 24, height: 1.15, letterSpacing: 0, fontWeight: FontWeight.w800, color: WmColors.text);

/// Not timed in yet: the green card with the house.
class _TimeInCard extends StatelessWidget {
  const _TimeInCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: WmLook.cardRadius,
        child: ColoredBox(
          color: WmColors.green,
          child: Stack(children: [
            const Positioned(
              right: 8,
              top: 6,
              child: CustomPaint(painter: HouseMarkPainter(ink: Color(0xFF3B7A58)), size: Size(128, 128)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 18, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FractionallySizedBox(
                  widthFactor: .58,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Are you at the site?', style: _heroTitle.copyWith(color: Colors.white)),
                    const SizedBox(height: 6),
                    Text('Pick your project, then take a photo.', style: WmLook.body.copyWith(color: WmArtColors.mint)),
                  ]),
                ),
                const SizedBox(height: 22),
                _BigButton(direction: TimeDirection.timeIn, onTap: onTap),
              ]),
            ),
          ]),
        ),
      );
}

/// Timed in: where, how long so far, and Time Out.
class _WorkingCard extends StatelessWidget {
  const _WorkingCard({required this.controller, required this.record, required this.onTimeOut});
  final HomeController controller;
  final AttendanceRecord record;
  final VoidCallback onTimeOut;

  @override
  Widget build(BuildContext context) {
    final minutes = controller.minutes;
    final timeIn = record.timeInAt;
    final place = record.timeInProjectName;
    final quiet = WmLook.small.copyWith(fontSize: 16);
    return WmCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('You are working', style: _heroTitle),
        if (place != null) ...[
          const SizedBox(height: 5),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.place_outlined, size: 20, color: WmColors.textSoft)),
            const SizedBox(width: 6),
            Expanded(child: Text(place, style: WmLook.body.copyWith(color: WmColors.textSoft))),
          ]),
        ],
        if (minutes != null) ...[
          const SizedBox(height: 14),
          Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
            Text(controller.hoursLabel,
                style: const TextStyle(fontSize: 46, height: 1, letterSpacing: 0, fontWeight: FontWeight.w800, color: WmColors.text)),
            Text('so far today', style: WmLook.body.copyWith(color: WmColors.textSoft)),
          ]),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            // An 8-hour day fills the bar.
            child: LinearProgressIndicator(
              value: (minutes / 480).clamp(0, 1).toDouble(),
              minHeight: 12,
              color: WmColors.green,
              backgroundColor: WmColors.border,
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text(timeIn == null ? '' : 'Time In ${clockTime(timeIn)}', style: quiet)),
            Text('8 hours', style: quiet),
          ]),
        ],
        if (record.pending) ...[const SizedBox(height: 14), const _SavedOnPhone()],
        const SizedBox(height: 18),
        _BigButton(direction: TimeDirection.timeOut, onTap: onTimeOut),
        const SizedBox(height: 8),
        Center(child: Text('Tap this when you are going home.', textAlign: TextAlign.center, style: quiet)),
      ]),
    );
  }
}

/// A day that is over: finished by the worker, or closed by the office.
class _ClosedCard extends StatelessWidget {
  const _ClosedCard({required this.icon, required this.color, required this.title, required this.line, required this.figures, required this.pending});
  final IconData icon;
  final Color color;
  final String title;
  final String line;

  /// (label, value, colour), side by side, or in lines when the letters are big.
  final List<(String, String, Color)> figures;
  final bool pending;

  @override
  Widget build(BuildContext context) => WmCard(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Icon(icon, color: Colors.white, size: 32),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: _heroTitle),
                const SizedBox(height: 3),
                Text(line, style: WmLook.body.copyWith(color: WmColors.textSoft)),
              ]),
            ),
          ]),
          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Divider(height: 1, thickness: 1, color: WmColors.border)),
          Wrap(spacing: 24, runSpacing: 12, children: [
            for (final (label, value, color) in figures)
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: WmLook.small),
                const SizedBox(height: 2),
                Text(value, style: WmLook.cardTitle.copyWith(color: color)),
              ]),
          ]),
          if (pending) ...[const SizedBox(height: 16), const _SavedOnPhone()],
        ]),
      );
}

/// Reassurance, not a warning: the record is safe on the phone.
class _SavedOnPhone extends StatelessWidget {
  const _SavedOnPhone();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: WmColors.brownTint, borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.smartphone, size: 22, color: WmColors.brownDeep),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              const TextSpan(children: [
                TextSpan(text: 'Saved on this phone.', style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: ' It sends by itself when there is signal.'),
              ]),
              style: WmLook.small.copyWith(color: WmColors.brownDeep),
            ),
          ),
        ]),
      );
}
