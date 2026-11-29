import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmate/purchasing/data/purchasing_remote.dart';

/// The real SupabasePurchasingRemote over a fake HTTP server, held to 0124's
/// wr_pur_record / wr_pur_correct signatures (a wrong parameter name also
/// answers PGRST202, which would look like "0124 not applied").
void main() {
  late List<(String fn, Map<String, dynamic> body)> sent;
  late SupabaseClient client;
  late http.Response Function(String fn) answer;

  http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

  final missing = json({'code': 'PGRST202', 'message': 'Could not find the function public.wr_pur_record', 'details': null, 'hint': null}, 404);

  setUp(() {
    sent = [];
    answer = (_) => json({'purchase_id': 'pu1'});
    client = SupabaseClient(
      'https://example.test',
      'anon-key',
      httpClient: MockClient((req) async {
        final decoded = req.body.trim().isEmpty ? null : jsonDecode(req.body);
        final fn = req.url.pathSegments.last;
        sent.add((fn, decoded is Map ? Map<String, dynamic>.from(decoded) : <String, dynamic>{}));
        final r = answer(fn);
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

  const body = {'source': 'workmate', 'lines': <dynamic>[]};

  test('with no reason the plain pur_record is called, exactly as before', () async {
    await signIn('u1');
    await SupabasePurchasingRemote(client).record('op1', body, userId: 'u1');
    expect(sent.single.$1, 'pur_record');
    expect(sent.single.$2, {'p_op': 'op1', 'p_body': body});
  });

  test('with a reason wr_pur_record is called with p_reasons = {request line id: reason}', () async {
    await signIn('u1');
    final r = await SupabasePurchasingRemote(client).record('op1', body, userId: 'u1', reasons: {'l1': 'Price ends Friday'});
    expect(r['purchase_id'], 'pu1');
    expect(sent.single.$1, 'wr_pur_record');
    expect(sent.single.$2, {'p_op': 'op1', 'p_body': body, 'p_reasons': {'l1': 'Price ends Friday'}});
  });

  test('PGRST202 (a server without 0124) falls back to pur_record with the SAME op id and the SAME body', () async {
    await signIn('u1');
    answer = (fn) => fn == 'wr_pur_record' ? missing : json({'purchase_id': 'pu1'});
    final r = await SupabasePurchasingRemote(client).record('op1', body, userId: 'u1', reasons: {'l1': 'Price ends Friday'});
    expect(r['purchase_id'], 'pu1');
    expect(sent.map((s) => s.$1), ['wr_pur_record', 'pur_record']);
    expect(sent[1].$2, {'p_op': 'op1', 'p_body': body});
    expect(sent[1].$2['p_op'], sent[0].$2['p_op']);
    expect(sent[1].$2['p_body'], sent[0].$2['p_body']);
  });

  test('any other refusal of wr_pur_record is NOT swallowed, and plain pur_record is not tried', () async {
    await signIn('u1');
    answer = (_) => json({'code': 'P0001', 'message': 'BAD_REASON', 'details': null, 'hint': null}, 400);
    await expectLater(SupabasePurchasingRemote(client).record('op1', body, userId: 'u1', reasons: {'l1': 'x'}), throwsA(isA<PostgrestException>()));
    expect(sent.map((s) => s.$1), ['wr_pur_record']);
  });

  test('another account signed in: AUTH_REQUIRED, no call', () async {
    await signIn('u2');
    await expectLater(SupabasePurchasingRemote(client).record('op1', body, userId: 'u1', reasons: {'l1': 'x'}),
        throwsA(predicate((e) => e.toString().contains('AUTH_REQUIRED'))));
    expect(sent, isEmpty);
  });

  test('a correction: pur_correct when plain, wr_pur_correct with reasons, fallback on PGRST202', () async {
    await signIn('u1');
    final r = SupabasePurchasingRemote(client);
    await r.correct('op2', 'pu1', body, 'Wrong qty', userId: 'u1');
    expect(sent.last.$1, 'pur_correct');
    expect(sent.last.$2, {'p_op': 'op2', 'p_purchase': 'pu1', 'p_body': body, 'p_reason': 'Wrong qty'});
    await r.correct('op3', 'pu1', body, 'Wrong qty', userId: 'u1', reasons: {'l1': 'Price ends Friday'});
    expect(sent.last.$1, 'wr_pur_correct');
    expect(sent.last.$2, {'p_op': 'op3', 'p_purchase': 'pu1', 'p_body': body, 'p_reason': 'Wrong qty', 'p_reasons': {'l1': 'Price ends Friday'}});
    sent.clear();
    answer = (fn) => fn == 'wr_pur_correct' ? missing : json({'purchase_id': 'pu1'});
    await r.correct('op4', 'pu1', body, 'Wrong qty', userId: 'u1', reasons: {'l1': 'x'});
    expect(sent.map((s) => s.$1), ['wr_pur_correct', 'pur_correct']);
    expect(sent[1].$2, {'p_op': 'op4', 'p_purchase': 'pu1', 'p_body': body, 'p_reason': 'Wrong qty'});
  });
}
