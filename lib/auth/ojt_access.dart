import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class OjtAccessBackend {
  /// `ojt_me()` (0129): the signed-in account's own OJT switch. Throws when it
  /// cannot be asked (no signal, no session): never a guessed "not OJT".
  Future<bool> isOjt();
}

class SupabaseOjtAccessBackend implements OjtAccessBackend {
  SupabaseOjtAccessBackend(this._client);

  final SupabaseClient _client;

  @override
  Future<bool> isOjt() async {
    if (_client.auth.currentSession == null) throw StateError('No session to check OJT with');
    return await _client.rpc('ojt_me').timeout(const Duration(seconds: 15)) == true;
  }
}

/// Whether the signed-in account is an OJT intern, as the server last said.
/// An intern's phone is attendance only (Home, History, Profile). Kept per
/// account so an offline launch keeps the same phone.
class OjtAccess {
  OjtAccess({required this.backend, required this.prefs});

  final OjtAccessBackend backend;
  final SharedPreferences prefs;

  static String _key(String workerId) => 'ojt.$workerId';

  /// The server's answer when reachable (and saved); otherwise what this phone
  /// last saved; otherwise false.
  Future<bool> decide(String workerId) async {
    try {
      final ojt = await backend.isOjt();
      try {
        await prefs.setBool(_key(workerId), ojt);
      } catch (_) {
        // Saving is a convenience for an offline launch: the answer stands.
      }
      return ojt;
    } catch (_) {
      return prefs.getBool(_key(workerId)) ?? false;
    }
  }

  /// Sign-out: nothing about OJT outlives it (site phones are shared).
  Future<void> forget(String workerId) => prefs.remove(_key(workerId));
}
