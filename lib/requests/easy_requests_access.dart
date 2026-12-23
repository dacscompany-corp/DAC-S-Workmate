import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class EasyRequestsBackend {
  /// `req_easy_me()` (0137): the signed-in account's own Easy Requests switch.
  /// Throws when it cannot be asked (no signal, no session): never a guessed
  /// "not easy".
  Future<bool> isEasy();
}

class SupabaseEasyRequestsBackend implements EasyRequestsBackend {
  SupabaseEasyRequestsBackend(this._client);

  final SupabaseClient _client;

  @override
  Future<bool> isEasy() async {
    if (_client.auth.currentSession == null) throw StateError('No session to check Easy Requests with');
    return await _client.rpc('req_easy_me').timeout(const Duration(seconds: 15)) == true;
  }
}

/// Whether the signed-in account has the Easy Requests look, as the server
/// last said. Kept per account so an offline launch keeps the same look.
class EasyRequestsAccess {
  EasyRequestsAccess({required this.backend, required this.prefs});

  final EasyRequestsBackend backend;
  final SharedPreferences prefs;

  static String _key(String workerId) => 'req_easy.$workerId';

  /// The server's answer when reachable (and saved); otherwise what this phone
  /// last saved; otherwise false (the old look).
  Future<bool> decide(String workerId) async {
    try {
      final easy = await backend.isEasy();
      try {
        await prefs.setBool(_key(workerId), easy);
      } catch (_) {
        // Saving is a convenience for an offline launch: the answer stands.
      }
      return easy;
    } catch (_) {
      return prefs.getBool(_key(workerId)) ?? false;
    }
  }

  /// Sign-out: nothing about the switch outlives it (site phones are shared).
  Future<void> forget(String workerId) => prefs.remove(_key(workerId));
}
