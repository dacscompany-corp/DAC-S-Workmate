/// A scope the worker can pick for a request line.
class ScopeOption {
  const ScopeOption({required this.subItemId, required this.label, this.costLabel});

  factory ScopeOption.fromJson(Map<dynamic, dynamic> j) =>
      ScopeOption(subItemId: j['sub_item_id'] as String, label: (j['label'] as String?) ?? '', costLabel: j['cost_label'] as String?);

  final String subItemId;
  final String label;
  final String? costLabel;
  Map<String, dynamic> toJson() => {'sub_item_id': subItemId, 'label': label, 'cost_label': costLabel};
}

/// One scope pick for a line of a request (by its position).
class ScopePick {
  const ScopePick({required this.position, required this.subItemId});
  final int position;
  final String subItemId;
  Map<String, dynamic> toJson() => {'position': position, 'sub_item_id': subItemId};
}

/// One project's scopes and which of them fit a request line (`wr_my_scopes`).
class FolderScopes {
  const FolderScopes({
    required this.workFolderId,
    this.scopes = const [],
    this.contract = const [],
    this.teams = const {},
    this.position = const [],
  });

  factory FolderScopes.fromJson(Map<dynamic, dynamic> j) {
    List<String> ids(Object? v) => [for (final x in (v as List? ?? const [])) x as String];
    final teams = <String, List<String>>{};
    final raw = j['teams'];
    if (raw is Map) {
      raw.forEach((k, v) => teams['$k'] = ids(v));
    }
    return FolderScopes(
      workFolderId: j['work_folder_id'] as String,
      scopes: [for (final s in (j['scopes'] as List? ?? const [])) ScopeOption.fromJson(s as Map)],
      contract: ids(j['contract']),
      teams: teams,
      position: ids(j['position']),
    );
  }

  final String workFolderId;
  final List<ScopeOption> scopes;
  final List<String> contract;
  final Map<String, List<String>> teams;
  final List<String> position;

  /// The server's own shape, for the phone's offline copy.
  Map<String, dynamic> toJson() => {
        'work_folder_id': workFolderId,
        'scopes': [for (final s in scopes) s.toJson()],
        'contract': contract,
        'teams': teams,
        'position': position,
      };

  /// The server's own rule: the contract's scopes first, else the team's,
  /// else the position's.
  List<String> fitsFor(String? teamId) {
    if (contract.isNotEmpty) return contract;
    final t = teamId == null ? null : teams[teamId];
    if (t != null && t.isNotEmpty) return t;
    return position;
  }
}
