import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:workmate/scopes/data/scopes_remote.dart';
import 'package:workmate/scopes/data/team_scopes_memory.dart';
import 'package:workmate/scopes/domain/folder_scopes.dart';
import 'package:workmate/scopes/domain/line_scope.dart';
import 'package:workmate/scopes/domain/team_scope.dart';

PostgrestException refusal(String code) => PostgrestException(message: code, code: 'P0001');

TeamScopeCard card(String id, String label, {bool started = false, int now = 0, int hold = 0, double pct = 12.5, String? by}) => TeamScopeCard(
      subItemId: id,
      label: label,
      started: started,
      pct: pct,
      now: now,
      hold: hold,
      changedAt: started ? DateTime.utc(2026, 11, 3, 2) : null,
      changedByName: by,
    );

TeamScopesView oneFolder(List<TeamScopeCard> cards) => TeamScopesView([
      TeamFolder(
        workFolderId: 'f1',
        projectName: 'Sample Residence',
        workName: 'Main Contract',
        teamNames: const ['Team Ana'],
        groups: [TeamScopeGroup(costLabel: '03-CONCRETE', scopes: cards)],
      ),
    ]);

/// A scripted remote. [setError] is thrown by setScope while set; every
/// setScope call records its op id.
class FakeScopesRemote implements ScopesRemote {
  FakeScopesRemote(this.view);

  TeamScopesView view;
  Object? setError;
  Object? readError;
  int reads = 0;
  final opIds = <String>[];
  final notes = <String>[];

  @override
  Future<TeamScopesView> teamScopes() async {
    reads++;
    if (readError != null) throw readError!;
    return view;
  }

  @override
  Future<TeamScopeCard> setScope(String opId, String folderId, String subItemId, bool started, String note) async {
    opIds.add(opId);
    notes.add(note);
    final e = setError;
    if (e != null) throw e;
    final old = view.folders.first.cards.firstWhere((c) => c.subItemId == subItemId);
    return TeamScopeCard(
      subItemId: subItemId,
      label: old.label,
      started: started,
      pct: old.pct,
      now: started ? old.hold : 0,
      hold: started ? 0 : old.now,
      changedAt: DateTime.utc(2026, 11, 29, 2),
      changedByName: 'Ana',
    );
  }

  @override
  Future<Map<String, LineScope>> myLineStates() async => {};
  @override
  Future<List<FolderScopes>> myScopes() async => [];
  @override
  Future<void> pickScopes(String opId, String clientOpId, List<ScopePick> picks, {required String workerId}) async {}
}

Exception noSignal() => const SocketException('no signal');

/// Team scopes memory in a map (the app keeps it in its prefs).
class FakeTeamScopesMemory implements TeamScopesMemory {
  FakeTeamScopesMemory([Map<String, bool>? seed]) : shown = {...?seed};

  final Map<String, bool> shown;

  @override
  bool? rowShown(String workerId) => shown[workerId];

  @override
  Future<void> remember(String workerId, {required bool rowShown}) async => shown[workerId] = rowShown;
}
