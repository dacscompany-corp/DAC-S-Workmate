import 'package:shared_preferences/shared_preferences.dart';

/// Whether the last Team scopes answer a worker had ONLINE showed Home's row,
/// so an offline launch says "Needs signal" only where there was a row to show
/// (and shows nothing on a first launch, or to a leader whose last answer had
/// no scopes, as while Work Readiness is off everywhere). Kept per worker id:
/// site phones are shared. Nothing else is kept: never a scope, never a count.
abstract interface class TeamScopesMemory {
  /// Null when no online answer is remembered for this worker.
  bool? rowShown(String workerId);

  Future<void> remember(String workerId, {required bool rowShown});
}

/// The app's plain prefs (nothing secret in a yes / no).
class PrefsTeamScopesMemory implements TeamScopesMemory {
  PrefsTeamScopesMemory(this._prefs);

  final SharedPreferences _prefs;

  static String _key(String workerId) => 'team_scopes_row.$workerId';

  @override
  bool? rowShown(String workerId) => _prefs.getBool(_key(workerId));

  @override
  Future<void> remember(String workerId, {required bool rowShown}) => _prefs.setBool(_key(workerId), rowShown);
}
