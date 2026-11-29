import '../../scopes/domain/folder_scopes.dart';
import 'request_draft.dart';
import 'request_models.dart';

/// The scopes that fit one item of a draft: the project scopes of the work it
/// is going to, narrowed by the server's own rule (the worker's contract, else
/// the request's team, else the worker's position). Empty for a tool, when no
/// destination is chosen, and when Work Readiness has nothing for that work
/// (it is off there, the server has no 0126, or the scopes were never read).
List<ScopeOption> scopeFitsFor(List<FolderScopes> folders, RequestDraft draft, DraftLine line) {
  final work = draft.destination?.workId;
  if (work == null || line.kind == ItemKind.tool) return const [];
  final folder = folders.where((f) => f.workFolderId == work).firstOrNull;
  if (folder == null) return const [];
  final ids = folder.fitsFor(draft.teamId);
  return [for (final s in folder.scopes) if (ids.contains(s.subItemId)) s];
}

/// A pick is only ever made among SEVERAL fits: with one, the server tags the
/// item itself, and with none there is nothing to choose.
bool canPickScope(List<ScopeOption> fits, String subItemId) => fits.length > 1 && fits.any((s) => s.subItemId == subItemId);

/// The line with its pick dropped when it no longer fits (a new destination or
/// team, or an item that became a tool).
DraftLine withValidPick(List<FolderScopes> folders, RequestDraft draft, DraftLine line) {
  final pick = line.scopePick;
  if (pick == null || canPickScope(scopeFitsFor(folders, draft, line), pick)) return line;
  return line.copyWith(scopePick: null);
}

/// The picks to send after the request: one per item that still has a valid
/// pick, by the item's position in the request.
List<({int position, String subItemId})> scopePicksOf(List<FolderScopes> folders, RequestDraft draft) => [
      for (var i = 0; i < draft.lines.length; i++)
        if (draft.lines[i].scopePick case final pick? when canPickScope(scopeFitsFor(folders, draft, draft.lines[i]), pick))
          (position: i, subItemId: pick),
    ];
