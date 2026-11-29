/// A scope card of a team leader's sheet. Names, % and counts only.
class TeamScopeCard {
  const TeamScopeCard({
    required this.subItemId,
    required this.label,
    required this.started,
    this.pct,
    this.now = 0,
    this.hold = 0,
    this.changedAt,
    this.changedByName,
  });

  factory TeamScopeCard.fromJson(Map<dynamic, dynamic> j) => TeamScopeCard(
        subItemId: j['sub_item_id'] as String,
        label: (j['label'] as String?) ?? '',
        started: j['state'] == 'started',
        pct: (j['pct'] as num?)?.toDouble(),
        now: (j['now'] as num?)?.toInt() ?? 0,
        hold: (j['hold'] as num?)?.toInt() ?? 0,
        changedAt: DateTime.tryParse('${j['changed_at'] ?? ''}'),
        changedByName: j['changed_by_name'] as String?,
      );

  final String subItemId;
  final String label;
  final bool started;
  final double? pct;
  final int now;
  final int hold;
  final DateTime? changedAt;
  final String? changedByName;
}

class TeamScopeGroup {
  const TeamScopeGroup({required this.costLabel, required this.scopes});
  final String costLabel;
  final List<TeamScopeCard> scopes;
}

class TeamFolder {
  const TeamFolder({
    required this.workFolderId,
    required this.projectName,
    required this.workName,
    required this.teamNames,
    required this.groups,
  });

  factory TeamFolder.fromJson(Map<dynamic, dynamic> j) => TeamFolder(
        workFolderId: j['work_folder_id'] as String,
        projectName: (j['project_name'] as String?) ?? '',
        workName: (j['work_name'] as String?) ?? '',
        teamNames: [for (final n in (j['team_names'] as List? ?? const [])) '$n'],
        groups: [
          for (final g in (j['groups'] as List? ?? const []))
            TeamScopeGroup(
              costLabel: ((g as Map)['cost_label'] as String?) ?? '',
              scopes: [for (final s in (g['scopes'] as List? ?? const [])) TeamScopeCard.fromJson(s as Map)],
            ),
        ],
      );

  final String workFolderId;
  final String projectName;
  final String workName;
  final List<String> teamNames;
  final List<TeamScopeGroup> groups;

  Iterable<TeamScopeCard> get cards => groups.expand((g) => g.scopes);
  int get now => cards.fold(0, (a, c) => a + c.now);
  int get hold => cards.fold(0, (a, c) => a + c.hold);

  /// "{team} · {project}".
  /// An Additional Works folder adds its work name, so it never looks like
  /// the Main Contract.
  String get title =>
      '${teamNames.join(', ')} · $projectName${workName.isEmpty || workName == 'Main Contract' ? '' : ' · $workName'}';

  TeamFolder withCard(TeamScopeCard card) => TeamFolder(
        workFolderId: workFolderId,
        projectName: projectName,
        workName: workName,
        teamNames: teamNames,
        groups: [
          for (final g in groups)
            TeamScopeGroup(costLabel: g.costLabel, scopes: [for (final s in g.scopes) s.subItemId == card.subItemId ? card : s]),
        ],
      );
}

class TeamScopesView {
  const TeamScopesView(this.folders);
  const TeamScopesView.empty() : folders = const [];

  factory TeamScopesView.fromJson(Map<dynamic, dynamic> j) =>
      TeamScopesView([for (final f in (j['folders'] as List? ?? const [])) TeamFolder.fromJson(f as Map)]);

  final List<TeamFolder> folders;

  int get hold => folders.fold(0, (a, f) => a + f.hold);
}
