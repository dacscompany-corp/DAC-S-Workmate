/// One request line's Work Readiness state, as the server's `wr_line_state`
/// answers it: `{state: now|hold, why, sub_item_id, scope_name}`. Names only;
/// never an amount. Shared by Requests and Purchasing.
class LineScope {
  const LineScope({required this.state, required this.why, this.scopeName, this.subItemId});

  factory LineScope.fromJson(Map<dynamic, dynamic> j) => LineScope(
        state: (j['state'] as String?) == 'hold' ? 'hold' : 'now',
        why: (j['why'] as String?) ?? '',
        scopeName: j['scope_name'] as String?,
        subItemId: j['sub_item_id'] as String?,
      );

  /// 'now' or 'hold'.
  final String state;

  /// off, no_boq, tool, started, not_started, needs_scope, pick_scope, gone.
  final String why;
  final String? scopeName;
  final String? subItemId;

  bool get onHold => state == 'hold';

  /// The server's own shape, for the phone's offline copy.
  Map<String, dynamic> toJson() => {'state': state, 'why': why, 'scope_name': scopeName, 'sub_item_id': subItemId};

  /// The line under an item ("Scope: X"); null when there is nothing to say.
  String? scopeLine() => switch (why) {
        'started' => 'Scope: ${scopeName ?? ''}',
        'not_started' => 'On hold until ${scopeName ?? ''} starts',
        'needs_scope' || 'pick_scope' || 'gone' => 'Scope: the office picks',
        _ => null,
      };
}
