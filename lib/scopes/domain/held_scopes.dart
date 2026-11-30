import 'line_scope.dart';

/// Whether one line counts as "on hold" on the phone: the office's own rule
/// (its tiles and the leader's counts). Something is still to buy on it
/// ([LineScope.toBuy], the server's Still to buy > 0: purchases, stock and
/// tools), its state is hold, and the reason is that its scope has not
/// started. A cancelled line never counts; nor does a line waiting for a scope
/// to be picked (needs_scope / pick_scope / gone), which says "Scope: the
/// office picks".
bool isHeld(LineScope? s, {bool cancelled = false}) =>
    !cancelled && s != null && s.toBuy && s.onHold && s.why == 'not_started';

/// The held lines of one request. [lines] gives each line's id and whether it
/// is cancelled.
List<LineScope> heldLines(Iterable<(String id, bool cancelled)> lines, Map<String, LineScope> states) => [
      for (final (id, cancelled) in lines)
        if (isHeld(states[id], cancelled: cancelled)) states[id]!,
    ];

/// What a line shows under its progress, and whether it is the brown hold
/// line; null when there is nothing to say.
/// - Still to buy: "On hold until X starts" (held), "Scope: the office picks",
///   or "Scope: X".
/// - Nothing left to buy: "Scope: X" when the scope has a name, else nothing
///   (never a hold line, never "the office picks").
/// - A cancelled line, or no state: nothing.
({String text, bool held})? lineScopeLook(LineScope? s, {bool cancelled = false}) {
  if (cancelled || s == null) return null;
  if (!s.toBuy) {
    final name = s.scopeName;
    return name == null || name.trim().isEmpty ? null : (text: 'Scope: $name', held: false);
  }
  final held = isHeld(s);
  final text = held || s.why != 'not_started' ? s.scopeLine() : 'Scope: ${s.scopeName ?? ''}';
  return text == null ? null : (text: text, held: held);
}

/// The one scope every held line waits for, or null when they wait for
/// different scopes (or none is named).
String? sharedHeldScope(List<LineScope> held) {
  final names = {for (final h in held) h.scopeName ?? ''};
  return names.length == 1 && names.single.isNotEmpty ? names.single : null;
}
