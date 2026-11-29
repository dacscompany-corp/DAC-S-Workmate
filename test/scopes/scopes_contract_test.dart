import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmate/scopes/data/scopes_remote.dart';
import 'package:workmate/scopes/domain/folder_scopes.dart';
import 'package:workmate/scopes/ui/scopes_copy.dart';

/// The real SupabaseScopesRemote over a fake HTTP server, held to 0126's
/// signatures. PostgREST answers PGRST202 for a wrong PARAMETER name too, so a
/// typo would silently look like "0126 not applied": this fences the names.
void main() {
  late List<(String fn, Map<String, dynamic> body)> sent;
  late SupabaseClient client;
  late http.Response Function(http.BaseRequest) answer;

  http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

  setUp(() {
    sent = [];
    answer = (_) => json(<String, dynamic>{});
    client = SupabaseClient(
      'https://example.test',
      'anon-key',
      httpClient: MockClient((req) async {
        final decoded = req.body.trim().isEmpty ? null : jsonDecode(req.body);
        sent.add((req.url.pathSegments.last, decoded is Map ? Map<String, dynamic>.from(decoded) : <String, dynamic>{}));
        final r = answer(req);
        return http.Response(r.body, r.statusCode, headers: r.headers, request: req);
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });

  Future<void> signIn(String id) {
    String part(Map<String, dynamic> m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
    final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    final token = '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'sub': id, 'exp': exp, 'aud': 'authenticated', 'role': 'authenticated'})}.c2ln';
    return client.auth.recoverSession(jsonEncode({
      'access_token': token,
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': exp,
      'refresh_token': 'refresh',
      'user': {
        'id': id, 'aud': 'authenticated', 'role': 'authenticated', 'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{}, 'created_at': '2026-11-29T00:00:00Z',
      },
    }));
  }

  tearDown(() => client.dispose());

  test('a pick is sent only while its own worker is signed in: another session is AUTH_REQUIRED and no RPC goes out', () async {
    final r = SupabaseScopesRemote(client);
    const picks = [ScopePick(position: 0, subItemId: 's1')];
    await expectLater(r.pickScopes('op', 'client', picks, workerId: 'u1'), throwsA(predicate((e) => e.toString().contains('AUTH_REQUIRED'))), reason: 'nobody signed in');
    await signIn('u2');
    await expectLater(r.pickScopes('op', 'client', picks, workerId: 'u1'), throwsA(predicate((e) => e.toString().contains('AUTH_REQUIRED'))));
    expect(sent, isEmpty);
    answer = (_) => json(<String, dynamic>{'applied': 1, 'skipped': 0});
    await r.pickScopes('op', 'client', picks, workerId: 'u2');
    expect(sent.single.$1, 'wr_pick_scopes');
  });

  test('the five functions and their parameter names are 0126\'s', () async {
    expect(SupabaseScopesRemote.calls, {
      'wr_my_line_states': <String>[],
      'wr_my_scopes': <String>[],
      'wr_pick_scopes': ['p_op', 'p_client_op', 'p_picks'],
      'wr_team_scopes': <String>[],
      'wr_team_set_scope': ['p_op', 'p_folder', 'p_sub_item', 'p_started', 'p_note'],
    });
    final r = SupabaseScopesRemote(client);
    answer = (_) => json(<String, dynamic>{});
    await r.myLineStates();
    answer = (_) => json(<dynamic>[]);
    await r.myScopes();
    answer = (_) => json(<String, dynamic>{'applied': 1, 'skipped': 0});
    await signIn('u1');
    await r.pickScopes('op', 'client', const [ScopePick(position: 0, subItemId: 's1')], workerId: 'u1');
    answer = (_) => json(<String, dynamic>{'folders': <dynamic>[]});
    await r.teamScopes();
    answer = (_) => json(<String, dynamic>{'sub_item_id': 's1', 'label': 'Wall', 'state': 'started'});
    await r.setScope('op', 'f1', 's1', true, 'note');
    expect(sent.map((s) => s.$1), SupabaseScopesRemote.calls.keys.toList());
    for (final (fn, body) in sent) {
      expect(body.keys.toSet(), SupabaseScopesRemote.calls[fn]!.toSet(), reason: fn);
    }
    expect(sent[2].$2['p_picks'], [
      {'position': 0, 'sub_item_id': 's1'}
    ]);
    expect(sent[4].$2['p_started'], true);
  });

  test('a PGRST202 or 404 answer is ScopesUnavailable', () async {
    final r = SupabaseScopesRemote(client);
    answer = (_) => json({'code': 'PGRST202', 'message': 'Could not find the function public.wr_team_scopes without parameters', 'details': null, 'hint': null}, 404);
    await expectLater(r.teamScopes(), throwsA(isA<ScopesUnavailable>()));
    await expectLater(r.setScope('op', 'f1', 's1', true, ''), throwsA(isA<ScopesUnavailable>()));
  });

  test('a P0001 refusal is read as the leader or project refusal, not as a missing function', () async {
    final r = SupabaseScopesRemote(client);
    answer = (_) => json({'code': 'P0001', 'message': 'NOT_TEAM_SCOPE', 'details': null, 'hint': null}, 400);
    Object? error;
    try {
      await r.setScope('op', 'f1', 's1', true, '');
    } catch (e) {
      error = e;
    }
    expect(error, isA<PostgrestException>());
    expect(ScopesFailure.of(error!), ScopesFailure.notTeamScope);
    answer = (_) => json({'code': 'P0001', 'message': 'WR_OFF', 'details': null, 'hint': null}, 400);
    try {
      await r.setScope('op', 'f1', 's1', true, '');
    } catch (e) {
      error = e;
    }
    expect(ScopesFailure.of(error), ScopesFailure.off);
  });
}
