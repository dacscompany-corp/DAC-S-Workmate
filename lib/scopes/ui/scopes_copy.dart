import '../../attendance/ui/attendance_copy.dart' show Bilingual;
import '../../purchasing/domain/pur_failure.dart' show PurFailure;
import '../domain/line_scope.dart';
import '../domain/team_scope.dart';

// Phone screen copy is English; failure copy is English, then Tagalog.

const teamScopesTitle = 'Team scopes';
const teamScopesIntro = 'Start a scope when its work can begin on site. Its requested items can then be bought.';
const tileNowLabel = 'items can be bought now';
const tileHoldLabel = 'items on hold';
const teamScopesInfo =
    'Only the scopes of the team you lead show here. Starting one needs signal. The office is told at once and can switch it back.';
const startButton = 'Start this scope';
const notStartedButton = 'Not started yet';
const pillStarted = 'Started';
const pillNotStarted = 'Not started';
const noteLabel = 'Note for the office (optional)';
const noScopesLine = 'No scopes for your team right now.';
const tryAgainButton = 'Try again · Subukan ulit';

String homeStatus(int hold) => hold > 0 ? '$hold items on hold' : 'Nothing on hold';
const homeStatusNoSignal = 'Needs signal';

String scopeCountLine(TeamScopeCard c) {
  if (c.now > 0) return '${c.now} items can be bought now';
  if (c.hold > 0) return '${c.hold} items on hold';
  return c.started ? 'Nothing left to buy' : 'No items requested yet';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "BOQ 40% done" (+ " · started 3 Nov by Ana"), the date in Manila time.
/// No BOQ figure drops that part; nothing to say at all is null.
String? scopeProgressLine(TeamScopeCard c) {
  final pct = c.pct;
  final parts = <String>[if (pct != null) 'BOQ ${pct.round()}% done'];
  final at = c.changedAt;
  if (c.started && at != null) {
    final d = at.toUtc().add(const Duration(hours: 8));
    final by = c.changedByName;
    parts.add('started ${d.day} ${_months[d.month - 1]}${by == null ? '' : ' by $by'}');
  }
  return parts.isEmpty ? null : parts.join(' · ');
}

String startTitle(String scope) => 'Start $scope?';
String startBody(int items) => items > 0
    ? 'Its $items items can be bought now. The office is told at once and can switch it back.'
    : 'It has no items yet. The office is told at once and can switch it back.';
String backTitle(String scope) => 'Switch $scope back to Not started?';
String backBody(int items) => items > 0
    ? 'Its $items items not bought yet go on hold again. Items already bought stay bought. The office is told at once.'
    : 'Items already bought stay bought. The office is told at once.';
String startedToast(String scope) => '$scope started. The office was told.';
String backToast(String scope) => '$scope is Not started again. The office was told.';

enum ScopesFailure {
  noSignal,
  notTeamScope,
  off,
  unexpected;

  static ScopesFailure of(Object error) {
    final text = error.toString();
    if (text.contains('NOT_TEAM_SCOPE')) return notTeamScope;
    if (text.contains('WR_OFF')) return off;
    if (PurFailure.of(error) == PurFailure.noConnection) return noSignal;
    return unexpected;
  }

  /// Whether the sheet should read again (what it shows is out of date).
  bool get reloads => this == notTeamScope || this == off;
}

/// [starting] picks the start or the switch-back wording of "No signal".
Bilingual scopesFailureCopy(ScopesFailure f, String scope, {required bool starting}) => switch (f) {
      ScopesFailure.noSignal => starting
          ? Bilingual('No signal. $scope was not started. Try again when you have signal.',
              'Walang signal. Hindi nasimulan ang $scope. Subukan ulit kapag may signal.')
          : Bilingual('No signal. $scope was not switched back. Try again when you have signal.',
              'Walang signal. Hindi naibalik ang $scope. Subukan ulit kapag may signal.'),
      ScopesFailure.notTeamScope => const Bilingual('You no longer lead the team for this scope. Ask the office.',
          'Hindi ka na ang lider ng team para sa scope na ito. Magtanong sa opisina.'),
      ScopesFailure.off => const Bilingual('Work readiness is off for this project. Ask the office.',
          'Naka-off ang Work readiness sa proyektong ito. Magtanong sa opisina.'),
      ScopesFailure.unexpected => const Bilingual('Something went wrong. Try again.', 'May nasira. Subukan ulit.'),
    };

const needsSignalSheet = Bilingual('Needs signal', 'Kailangan ng signal.');

// ── the worker's request: scope per item ─────────────────────────────────

/// The lines of a request that are on hold (cancelled lines never are).
List<LineScope> heldLines(Iterable<(String id, bool cancelled)> lines, Map<String, LineScope> states) => [
      for (final (id, cancelled) in lines)
        if (!cancelled && (states[id]?.onHold ?? false)) states[id]!,
    ];

Set<String> _scopeNames(List<LineScope> held) => {
      for (final h in held)
        if (h.why == 'not_started' && (h.scopeName ?? '').isNotEmpty) h.scopeName!,
    };

/// The list card's chip: "{n} on hold · {scope}"; with several scopes (or
/// none named yet) just "{n} on hold". Null when nothing is on hold.
String? onHoldChip(List<LineScope> held) {
  if (held.isEmpty) return null;
  final names = _scopeNames(held);
  return names.length == 1 ? '${held.length} on hold · ${names.single}' : '${held.length} on hold';
}

const whyOnHoldTitle = 'Why on hold?';

/// The box under the head of a request with items on hold.
String whyOnHoldBody(List<LineScope> held) {
  final names = _scopeNames(held);
  final tail = "You don't need to send the request again.";
  return names.length == 1
      ? 'The office buys these once ${names.single} starts. Your team leader or the office starts it. $tail'
      : 'The office buys these once their scopes start. Your team leader or the office starts them. $tail';
}
