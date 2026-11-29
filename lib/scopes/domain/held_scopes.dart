import 'line_scope.dart';

/// The lines of one request that count as "on hold" on the phone: the office's
/// own rule. A line counts only when it is open (not cancelled, still
/// something to buy) AND its state is hold because its scope has not started.
/// Lines waiting for a scope to be picked (needs_scope / pick_scope / gone)
/// say "Scope: the office picks" and never count.
///
/// [lines] gives each line's id and whether it is still open.
List<LineScope> heldLines(Iterable<(String id, bool open)> lines, Map<String, LineScope> states) {
  final held = <LineScope>[];
  for (final (id, open) in lines) {
    final s = states[id];
    if (open && s != null && s.onHold && s.why == 'not_started') held.add(s);
  }
  return held;
}

/// The one scope every held line waits for, or null when they wait for
/// different scopes (or none is named).
String? sharedHeldScope(List<LineScope> held) {
  final names = {for (final h in held) h.scopeName ?? ''};
  return names.length == 1 && names.single.isNotEmpty ? names.single : null;
}
