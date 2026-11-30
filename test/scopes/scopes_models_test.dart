import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:workmate/scopes/data/scopes_remote.dart';
import 'package:workmate/scopes/domain/folder_scopes.dart';
import 'package:workmate/scopes/domain/line_scope.dart';
import 'package:workmate/scopes/domain/team_scope.dart';

LineScope ls(String why, {String state = 'hold', String? name}) => LineScope.fromJson({'state': state, 'why': why, 'scope_name': name});

void main() {
  test('scopeLine for every why', () {
    expect(ls('started', state: 'now', name: 'Wall').scopeLine(), 'Scope: Wall');
    expect(ls('not_started', name: 'Wall').scopeLine(), 'On hold until Wall starts');
    expect(ls('needs_scope').scopeLine(), 'Scope: the office picks');
    expect(ls('pick_scope').scopeLine(), 'Scope: the office picks');
    expect(ls('gone', name: 'Old').scopeLine(), 'Scope: the office picks');
    expect(ls('off', state: 'now').scopeLine(), isNull);
    expect(ls('no_boq', state: 'now').scopeLine(), isNull);
    expect(ls('tool', state: 'now').scopeLine(), isNull);
  });

  test('onHold follows the state', () {
    expect(ls('not_started').onHold, isTrue);
    expect(ls('started', state: 'now').onHold, isFalse);
  });

  test('to_buy: read from the server, a missing key reads as true, kept in the offline copy', () {
    expect(LineScope.fromJson({'state': 'hold', 'why': 'not_started'}).toBuy, isTrue, reason: 'a server before the fix');
    expect(LineScope.fromJson({'state': 'hold', 'why': 'not_started', 'to_buy': true}).toBuy, isTrue);
    expect(LineScope.fromJson({'state': 'hold', 'why': 'not_started', 'to_buy': false}).toBuy, isFalse);
    expect(LineScope.fromJson({'state': 'hold', 'why': 'not_started', 'to_buy': null}).toBuy, isTrue);
    final bought = LineScope.fromJson({'state': 'hold', 'why': 'not_started', 'scope_name': 'Wall', 'sub_item_id': 's', 'to_buy': false});
    expect(bought.toJson(), {'state': 'hold', 'why': 'not_started', 'scope_name': 'Wall', 'sub_item_id': 's', 'to_buy': false});
    expect(LineScope.fromJson(bought.toJson()).toBuy, isFalse);
  });

  test('fitsFor: the contract beats the team beats the position', () {
    FolderScopes f({List<String> contract = const [], Map<String, List<String>> teams = const {}, List<String> position = const []}) =>
        FolderScopes(workFolderId: 'f', contract: contract, teams: teams, position: position);
    expect(f(contract: ['c'], teams: {'t': ['x']}, position: ['p']).fitsFor('t'), ['c']);
    expect(f(teams: {'t': ['x']}, position: ['p']).fitsFor('t'), ['x']);
    expect(f(teams: {'t': ['x']}, position: ['p']).fitsFor('other'), ['p']);
    expect(f(teams: {'t': ['x']}, position: ['p']).fitsFor(null), ['p']);
    expect(f().fitsFor('t'), isEmpty);
  });

  test('wr_my_scopes and wr_team_scopes shapes parse', () {
    final f = FolderScopes.fromJson({
      'work_folder_id': 'f1',
      'scopes': [
        {'sub_item_id': 's1', 'label': 'Wall', 'cost_label': '03'}
      ],
      'contract': <String>[],
      'teams': {
        't1': ['s1']
      },
      'position': ['s1'],
    });
    expect(f.scopes.single.label, 'Wall');
    expect(f.fitsFor('t1'), ['s1']);
    final v = TeamScopesView.fromJson({
      'folders': [
        {
          'work_folder_id': 'f1',
          'project_name': 'P',
          'work_name': 'Main Contract',
          'team_names': ['A'],
          'tiles': {'now': 1, 'hold': 2},
          'groups': [
            {
              'cost_label': '03',
              'scopes': [
                {'sub_item_id': 's1', 'label': 'Wall', 'state': 'not_started', 'pct': 10, 'now': 0, 'hold': 2, 'changed_at': null, 'changed_by_name': null},
                {'sub_item_id': 's2', 'label': 'Slab', 'state': 'started', 'pct': 50.5, 'now': 1, 'hold': 0, 'changed_at': '2026-11-03T02:00:00Z', 'changed_by_name': 'Ana'},
              ]
            }
          ]
        }
      ]
    });
    expect(v.hold, 2);
    expect(v.folders.single.now, 1);
    expect(v.folders.single.title, 'A · P');
    expect(v.folders.single.cards.last.started, isTrue);
  });

  test('a missing server function is recognised', () {
    expect(isMissingFunction(PostgrestException(message: 'x', code: 'PGRST202')), isTrue);
    expect(isMissingFunction(PostgrestException(message: 'NOT_TEAM_SCOPE', code: 'P0001')), isFalse);
    expect(isMissingFunction(Exception('x')), isFalse);
  });
}
