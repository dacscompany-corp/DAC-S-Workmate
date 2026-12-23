/// What Easy Requests says about a request: the card on the home page, the
/// status card and tracker on the My request page, and each item's pill
/// (spec §6.1, §6.7; C9, C17, C18, C20). Pure logic: no widgets.
library;

import '../../attendance/ui/formats.dart';
import '../../scopes/domain/held_scopes.dart';
import '../../scopes/domain/line_scope.dart';
import '../data/requests_api.dart';
import '../domain/quantity.dart';
import '../domain/remote_request.dart';
import '../domain/request_failure.dart';
import '../domain/request_op.dart';
import '../domain/request_status.dart';
import '../ui/requests_copy.dart';
import 'easy_copy.dart';

enum EasyTone { green, brown, red, grey }

/// Refused, and a refused operation is the submit: it never reached the office.
bool refusedRequest(RequestEntry e) => e.state == SyncState.failed && e.failedOps.any((o) => o.kind == OpKind.submit);

/// Refused, but the office has the request: a change, photo or scope step.
bool refusedChange(RequestEntry e) => e.state == SyncState.failed && !refusedRequest(e);

class EasyChip {
  const EasyChip(this.text, {required this.held});
  final String text;
  final bool held;
}

class EasyCardLook {
  const EasyCardLook({
    required this.pill,
    required this.tone,
    required this.barParts,
    required this.barTone,
    required this.line,
    this.chip,
  });

  final String pill;
  final EasyTone tone;

  /// 0 = no bar.
  final int barParts;
  final EasyTone barTone;
  final String line;
  final EasyChip? chip;
}

// ---- Progress, from the remote lines ----

List<RemoteLine> _live(RemoteRequest r) => [for (final l in r.lines) if (!l.cancelled) l];

class _Progress {
  _Progress(List<RemoteLine> live)
      : n = live.length,
        a = live.where((l) => lineProgress(l) == LineProgress.arranged).length,
        some = live.any((l) => const {LineProgress.arranged, LineProgress.partlyArranged}.contains(lineProgress(l)));

  final int n;
  final int a;
  final bool some;

  bool get all => n > 0 && a == n;
  bool get someNotAll => some && !all;
}

/// The card's bar for a request the office has: 2, 3 or 4 parts, green; none
/// once it is closed.
(int, EasyTone) _receivedBar(RemoteRequest r) {
  if (requestClosed(r)) return (0, EasyTone.grey);
  final p = _Progress(_live(r));
  return (p.all ? 4 : (p.some ? 3 : 2), EasyTone.green);
}

List<LineScope> _held(RemoteRequest r, Map<String, LineScope> scopes) =>
    heldLines([for (final l in r.lines) (l.id, l.cancelled)], scopes);

String _heldScope(List<LineScope> held) => sharedHeldScope(held) ?? easyDifferingScopes;

/// C18: held lines first, otherwise the next expected delivery.
EasyChip? _chip(RemoteRequest r, Map<String, LineScope> scopes, DateTime now) {
  final held = _held(r, scopes);
  if (held.isNotEmpty) return EasyChip(easyChipHeld(held.length, _heldScope(held)), held: true);
  final next = nextDelivery([r], now);
  return next == null ? null : EasyChip(easyChipDelivery(calendarDay(next)), held: false);
}

EasyCardLook easyCardLook(RequestEntry e, Map<String, LineScope> scopes, DateTime now) {
  final r = e.remote;
  EasyCardLook asReceived(String pill, EasyTone tone, String line, {bool withChip = true}) {
    if (r == null) return EasyCardLook(pill: pill, tone: tone, barParts: 0, barTone: EasyTone.grey, line: line);
    final (parts, barTone) = _receivedBar(r);
    return EasyCardLook(
        pill: pill, tone: tone, barParts: parts, barTone: barTone, line: line, chip: withChip ? _chip(r, scopes, now) : null);
  }

  if (refusedRequest(e)) {
    return const EasyCardLook(
        pill: easyPillProblem, tone: EasyTone.red, barParts: 0, barTone: EasyTone.grey, line: easyLineRefused);
  }
  if (refusedChange(e)) return asReceived(easyPillNotSaved, EasyTone.red, easyLineNotSaved);
  if (e.state == SyncState.needsResolution) {
    return asReceived(easyPillOfficeChecking, EasyTone.red, easyLineSorting, withChip: false);
  }
  if (e.state == SyncState.draft) {
    return const EasyCardLook(
        pill: easyPillDraft, tone: EasyTone.grey, barParts: 0, barTone: EasyTone.grey, line: easyLineDraft);
  }
  // Only an unsent request waits for signal; one the office has keeps its
  // received look even with a change queued.
  if (e.state == SyncState.pending && r == null) {
    return const EasyCardLook(
        pill: easyPillWaiting, tone: EasyTone.brown, barParts: 1, barTone: EasyTone.brown, line: easyLineWaitingSignal);
  }
  if (e.state == SyncState.cancelled || (r != null && requestClosed(r))) {
    return const EasyCardLook(
        pill: easyPillCancelled, tone: EasyTone.grey, barParts: 0, barTone: EasyTone.grey, line: easyLineCancelled);
  }
  // A landed submit not yet in the list: received, nothing arranged.
  final p = _Progress(r == null ? const [] : _live(r));
  final (parts, barTone) = r == null ? (2, EasyTone.green) : _receivedBar(r);
  final (pill, line) = p.all
      ? (easyPillArranged, easyLineAllArranged)
      : p.some
          ? (easyPillArranging, easyLineSomeArranged(p.a, p.n))
          : (easyPillReceived, easyLineGotIt);
  return EasyCardLook(
      pill: pill, tone: EasyTone.green, barParts: parts, barTone: barTone, line: line, chip: r == null ? null : _chip(r, scopes, now));
}

/// The buttons over My requests. Every card is in one group besides [all].
enum EasyFilter { all, notSent, sent, cancelled }

/// The group of [e], as its pill reads: not sent is everything that never
/// reached the office, sent is everything the office has and did not close.
EasyFilter easyFilterOf(RequestEntry e) {
  final r = e.remote;
  if (e.state == SyncState.draft || (e.state == SyncState.pending && r == null) || refusedRequest(e)) return EasyFilter.notSent;
  if (refusedChange(e) || e.state == SyncState.needsResolution) return EasyFilter.sent;
  return e.state == SyncState.cancelled || (r != null && requestClosed(r)) ? EasyFilter.cancelled : EasyFilter.sent;
}

/// Refused first, then drafts, then waiting for signal, then the rest; newest
/// first inside each. The basket's draft is left out, and so is a draft with
/// nothing in it (the old look saves one as soon as a project is picked).
List<RequestEntry> easyOrder(List<RequestEntry> all, {String? basketId}) {
  int group(RequestEntry e) => switch (e.state) {
        SyncState.failed => 0,
        SyncState.draft => 1,
        SyncState.pending => 2,
        _ => 3,
      };
  bool empty(RequestEntry e) => e.draft != null && e.draft!.lines.isEmpty && e.draft!.note.trim().isEmpty;
  final kept = [for (final e in all) if (!(e.state == SyncState.draft && (e.key == basketId || empty(e)))) e];
  kept.sort((a, b) {
    final g = group(a).compareTo(group(b));
    return g != 0 ? g : b.sortTime.compareTo(a.sortTime);
  });
  return kept;
}

/// The red card's count: refused entries the worker owns. Conflicts (C9) and
/// a leader's view of a member's request are not counted.
int easyAttentionCount(List<RequestEntry> all) =>
    all.where((e) => e.state == SyncState.failed && (e.remote?.mine ?? true)).length;

// ---- Tracking status ----

enum EasyAction { none, fixIt, ok }

enum EasyStatusIcon { truck, ok, hold, clock, block, problem }

class EasyStatus {
  const EasyStatus({
    required this.tone,
    required this.icon,
    required this.title,
    required this.body,
    this.action = EasyAction.none,
  });

  final EasyTone tone;
  final EasyStatusIcon icon;
  final String title;
  final String body;
  final EasyAction action;
}

EasyStatus easyStatus(RequestEntry e, Map<String, LineScope> scopes, DateTime now) {
  if (refusedRequest(e)) {
    final submit = e.failedOps.firstWhere((o) => o.kind == OpKind.submit);
    return EasyStatus(
      tone: EasyTone.red,
      icon: EasyStatusIcon.problem,
      title: easyStatusProblemTitle,
      body: requestFailureCopy(RequestFailure.fromStored(submit.lastError)).english,
      action: EasyAction.fixIt,
    );
  }
  if (refusedChange(e)) {
    return EasyStatus(
      tone: EasyTone.red,
      icon: EasyStatusIcon.problem,
      title: easyStatusNotSavedTitle,
      body: opFailureCopy(e.failedOps.first).english,
      action: EasyAction.ok,
    );
  }
  if (e.state == SyncState.needsResolution) {
    return const EasyStatus(
        tone: EasyTone.red, icon: EasyStatusIcon.clock, title: easyStatusSortingTitle, body: easyStatusSortingBody);
  }
  if (e.state == SyncState.draft) {
    // A draft opens the basket, not this page; say what the card says.
    return const EasyStatus(
        tone: EasyTone.grey, icon: EasyStatusIcon.clock, title: easyPillDraft, body: easyLineDraft);
  }
  if (e.state == SyncState.pending) {
    return const EasyStatus(
        tone: EasyTone.brown, icon: EasyStatusIcon.clock, title: easyStatusWaitingTitle, body: easyStatusWaitingBody);
  }
  final r = e.remote;
  if (e.state == SyncState.cancelled || (r != null && requestClosed(r))) {
    return const EasyStatus(
        tone: EasyTone.grey, icon: EasyStatusIcon.block, title: easyStatusCancelledTitle, body: easyStatusCancelledBody);
  }
  final held = r == null ? const <LineScope>[] : _held(r, scopes);
  if (held.isNotEmpty) {
    return EasyStatus(
        tone: EasyTone.brown,
        icon: EasyStatusIcon.hold,
        title: easyStatusHoldTitle,
        body: easyStatusHoldBody(_heldScope(held)));
  }
  final p = _Progress(r == null ? const [] : _live(r));
  final next = r == null ? null : nextDelivery([r], now);
  return EasyStatus(
    tone: EasyTone.green,
    icon: p.some ? EasyStatusIcon.truck : EasyStatusIcon.ok,
    title: p.all
        ? easyStatusAllArrangedTitle
        : p.some
            ? easyStatusBeingArrangedTitle
            : easyStatusGotItTitle,
    body: next != null
        ? easyStatusExpected(calendarDay(next))
        : p.all
            ? easyStatusAllArrangedNoDate
            : easyStatusWillArrange,
  );
}

// ---- Tracker ----

enum StepState { done, now, todo }

class EasyStep {
  const EasyStep(this.title, this.sub, this.state);
  final String title;
  final String sub;
  final StepState state;
}

List<EasyStep> trackerSteps(RequestEntry e, DateTime now) {
  final r = e.remote;
  if (r == null && e.state != SyncState.received) {
    return const [
      EasyStep(easyStepSaved, '', StepState.done),
      EasyStep(easyStepSent, easyStepSentWhenSignal, StepState.now),
      EasyStep(easyStepGotIt, '', StepState.todo),
    ];
  }
  final p = _Progress(r == null ? const [] : _live(r));
  final next = r == null ? null : nextDelivery([r], now);
  final (arranging, delivery) = p.all
      ? (StepState.done, StepState.done)
      : p.some
          ? (StepState.now, StepState.todo)
          : (StepState.todo, StepState.todo);
  return [
    EasyStep(easyStepSent, r == null ? '' : '${dayMonth(r.receivedAt)}, ${clockTime(r.receivedAt)}', StepState.done),
    EasyStep(easyStepGotIt, '', p.some ? StepState.done : StepState.now),
    EasyStep(easyStepArranging, r == null ? '' : easyStepArrangedSub(p.a, p.n), arranging),
    EasyStep(easyStepDelivery, next == null ? '' : easyStepExpected(calendarDay(next)), delivery),
  ];
}

// ---- Item pills ----

({String text, EasyTone tone}) itemPill(RequestEntry e, RemoteLine l, Map<String, LineScope> scopes) {
  final r = e.remote;
  final progress = lineProgress(l);
  final scope = scopes[l.id];
  final pending = e.pendingQuantity(l.id);

  ({String text, EasyTone tone}) base() {
    if (progress == LineProgress.needsResolution) return (text: easyItemSorting, tone: EasyTone.red);
    if (r != null && requestClosed(r)) return (text: easyItemCancelled, tone: EasyTone.grey);
    if (l.cancelled || e.cancelPending(l.id)) return (text: easyItemRemoved, tone: EasyTone.grey);
    if (pending != null) return (text: easyItemChanging(formatQuantity(pending)), tone: EasyTone.brown);
    if (progress == LineProgress.officeChecking) return (text: easyItemChecking, tone: EasyTone.brown);
    if (isHeld(scope)) return (text: easyItemHeld(_heldScope([scope!])), tone: EasyTone.brown);
    switch (progress) {
      case LineProgress.arranged:
        final days = [for (final p in l.portions) p.deliveryOn]..sort();
        return (text: easyItemArranged(calendarDay(days.first)), tone: EasyTone.green);
      case LineProgress.partlyArranged:
        return (text: easyItemPartly, tone: EasyTone.green);
      default:
        return l.fromStock > 0
            ? (text: easyItemFromStock, tone: EasyTone.green)
            : (text: easyItemWaiting, tone: EasyTone.grey);
    }
  }

  final pill = base();
  final ended = pill.text == easyItemRemoved || pill.text == easyItemCancelled;
  return l.urgent && !ended ? (text: '${pill.text}$easyItemUrgentSuffix', tone: pill.tone) : pill;
}
