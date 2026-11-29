import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/folder_scopes.dart';
import '../domain/line_scope.dart';
import '../domain/team_scope.dart';

const _readTimeout = Duration(seconds: 15);
const _rpcTimeout = Duration(seconds: 20);

/// The 0126 functions are not on the server yet (the app shipped first): the
/// screens hide what needs them and show no error.
class ScopesUnavailable implements Exception {
  const ScopesUnavailable();
  @override
  String toString() => 'ScopesUnavailable';
}

/// A function the server does not have: PostgREST's PGRST202, or a 404 for it.
bool isMissingFunction(Object error) =>
    error is PostgrestException && (error.code == 'PGRST202' || error.code == '404' || error.message.contains('PGRST202'));

abstract interface class ScopesRemote {
  Future<Map<String, LineScope>> myLineStates();
  Future<List<FolderScopes>> myScopes();
  /// [workerId]: when given, the call is made only while that worker is signed
  /// in (a queued pick must never be filed under whoever signed in next).
  Future<void> pickScopes(String opId, String clientOpId, List<ScopePick> picks, {String? workerId});
  Future<TeamScopesView> teamScopes();
  Future<TeamScopeCard> setScope(String opId, String folderId, String subItemId, bool started, String note);
}

class SupabaseScopesRemote implements ScopesRemote {
  SupabaseScopesRemote(this._client);

  final SupabaseClient _client;

  /// Every function called, with its parameter names (held to 0126).
  static const calls = <String, List<String>>{
    'wr_my_line_states': [],
    'wr_my_scopes': [],
    'wr_pick_scopes': ['p_op', 'p_client_op', 'p_picks'],
    'wr_team_scopes': [],
    'wr_team_set_scope': ['p_op', 'p_folder', 'p_sub_item', 'p_started', 'p_note'],
  };

  Future<dynamic> _rpc(String fn, Duration timeout, [Map<String, dynamic>? params]) async {
    try {
      return await _client.rpc(fn, params: params).timeout(timeout);
    } catch (e) {
      if (isMissingFunction(e)) throw const ScopesUnavailable();
      rethrow;
    }
  }

  @override
  Future<Map<String, LineScope>> myLineStates() async {
    final r = await _rpc('wr_my_line_states', _readTimeout);
    return {if (r is Map) for (final e in r.entries) '${e.key}': LineScope.fromJson(e.value as Map)};
  }

  @override
  Future<List<FolderScopes>> myScopes() async {
    final r = await _rpc('wr_my_scopes', _readTimeout);
    return [if (r is List) for (final f in r) FolderScopes.fromJson(f as Map)];
  }

  @override
  Future<void> pickScopes(String opId, String clientOpId, List<ScopePick> picks, {String? workerId}) async {
    if (workerId != null && _client.auth.currentUser?.id != workerId) throw StateError('AUTH_REQUIRED');
    await _rpc('wr_pick_scopes', _rpcTimeout, {
      'p_op': opId,
      'p_client_op': clientOpId,
      'p_picks': [for (final p in picks) p.toJson()],
    });
  }

  @override
  Future<TeamScopesView> teamScopes() async {
    final r = await _rpc('wr_team_scopes', _readTimeout);
    return r is Map ? TeamScopesView.fromJson(r) : const TeamScopesView.empty();
  }

  @override
  Future<TeamScopeCard> setScope(String opId, String folderId, String subItemId, bool started, String note) async {
    final r = await _rpc('wr_team_set_scope', _rpcTimeout,
        {'p_op': opId, 'p_folder': folderId, 'p_sub_item': subItemId, 'p_started': started, 'p_note': note});
    return TeamScopeCard.fromJson(r as Map);
  }
}
