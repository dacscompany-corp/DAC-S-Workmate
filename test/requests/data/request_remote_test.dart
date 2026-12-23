import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmate/requests/data/request_remote.dart';

/// The server's own limit on one answer: it stops at 1,000 rows and says nothing about the rest.
const _serverMax = 1000;

void main() {
  late SupabaseClient client;
  late List<Uri> asked;

  void serve(int items) {
    final rows = [
      for (var i = 0; i < items; i++)
        {'id': 'i${'$i'.padLeft(5, '0')}', 'kind': 'material', 'name': 'Item $i', 'spec': '', 'unit': 'pc', 'category': 'Boards'},
    ];
    asked = [];
    client = SupabaseClient(
      'https://example.test',
      'anon-key',
      httpClient: MockClient((req) async {
        asked.add(req.url);
        final q = req.url.queryParameters;
        final from = int.parse(q['offset'] ?? '0');
        final want = int.parse(q['limit'] ?? '$_serverMax');
        final page = rows.skip(from).take(want < _serverMax ? want : _serverMax).toList();
        return http.Response(jsonEncode(page), 200, headers: {'content-type': 'application/json; charset=utf-8'}, request: req);
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
  }

  test('a list longer than one answer is read to its end, each item once', () async {
    serve(1908);
    final items = await SupabaseRequestRemote(client).catalog();
    expect(items, hasLength(1908));
    expect(items.map((i) => i.id).toSet(), hasLength(1908));
    expect(items.last.name, 'Item 1907');
    expect(asked.map((u) => u.pathSegments.last).toSet(), {'pr_catalog'});
    // One fixed order for every page, ending in the id, so no item can fall between two.
    expect(asked.map((u) => u.queryParameters['order']).toSet(), hasLength(1));
    expect(asked.first.queryParameters['order'], allOf(startsWith('kind.asc'), contains('name.asc'), contains('spec.asc'), contains(',id.asc')));
  });

  test('exactly full pages end too; a short or empty list is one answer', () async {
    serve(2000);
    expect(await SupabaseRequestRemote(client).catalog(), hasLength(2000));
    serve(3);
    expect(await SupabaseRequestRemote(client).catalog(), hasLength(3));
    expect(asked, hasLength(1));
    serve(0);
    expect(await SupabaseRequestRemote(client).catalog(), isEmpty);
  });
}
