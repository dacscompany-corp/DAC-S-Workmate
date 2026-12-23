import '../../attendance/domain/work_date.dart';
import '../../scopes/domain/folder_scopes.dart';
import '../data/requests_api.dart';
import '../domain/remote_request.dart';
import '../domain/request_draft.dart';
import '../domain/request_failure.dart';
import '../domain/request_models.dart';
import '../domain/scope_pick.dart';
import 'easy_copy.dart';

/// Where a new basket goes by default: the open place of the folder the worker
/// timed in at (Main Contract first), else the last place used if it is still
/// open, else nothing (a PM or an Office worker chooses).
Destination? defaultDeliverTo({required List<Destination> open, String? timeInFolderId, Destination? last}) {
  if (timeInFolderId != null) {
    final here = open.where((d) => d.projectId == timeInFolderId).toList();
    if (here.isNotEmpty) return here.where((d) => d.isMain).firstOrNull ?? here.first;
  }
  return last != null && open.contains(last) ? last : null;
}

/// One thing the worker asked for before, offered again with its last amount.
class AskAgainItem {
  const AskAgainItem({required this.item, required this.lineId, required this.lastQuantity});

  final CatalogItem item;

  /// The worker's own request line it comes from (the Request Again link).
  final String lineId;
  final double lastQuantity;
}

/// The worker's own recent items, newest request first, one per catalogue item.
/// Cancelled lines, typed-in items and items no longer in [catalog] are left out.
List<AskAgainItem> askAgainItems(List<RequestEntry> entries, List<CatalogItem> catalog, {int max = 6}) {
  final byId = {for (final c in catalog) c.id: c};
  final mine = [for (final e in entries) ?e.remote].where((r) => r.mine).toList()
    ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
  final seen = <String>{};
  final out = <AskAgainItem>[];
  for (final r in mine) {
    final lines = [...r.lines]..sort((a, b) => a.position.compareTo(b.position));
    for (final l in lines) {
      final id = l.catalogItemId;
      final item = byId[id];
      if (l.cancelled || item == null || !seen.add(item.id)) continue;
      out.add(AskAgainItem(item: item, lineId: l.id, lastQuantity: l.needed));
      if (out.length >= max) return out;
    }
  }
  return out;
}

/// A basket line for [a]: the catalogue item, linked to the request line it came
/// from. The amount is left for the worker.
DraftLine askAgainLine(String id, AskAgainItem a) =>
    DraftLine.fromCatalog(id, a.item).copyWith(refKind: 'request_line', refId: a.lineId);

/// The worker's request that [sent] became. request_link is gone once a fresh
/// list shows the request, so it is found by drafted_at, which the server keeps.
RemoteRequest? landedRequestFor(RequestDraft sent, Iterable<RequestEntry> entries) {
  for (final e in entries) {
    final r = e.remote;
    if (r != null && r.mine && r.draftedAt != null && r.draftedAt!.isAtSameMomentAs(sent.createdAt)) return r;
  }
  return null;
}

/// The Manila day of [now] and the next three, for the urgent "needed by" choice.
List<({String iso, String label})> urgentDays(DateTime now) {
  final today = manilaDate(now);
  return [
    for (var i = 0; i < 4; i++)
      (
        iso: isoDate(today.add(Duration(days: i))),
        label: i == 0
            ? easyUrgentToday
            : i == 1
                ? easyUrgentTomorrow
                : easyWeekdayShort[today.add(Duration(days: i)).weekday - 1],
      ),
  ];
}

enum FixOpen { none, deliverTo }

/// What Fix it does for a refusal: which question to open, which lines to mark,
/// and whether the Request Again links go.
class FixPlan {
  const FixPlan({this.open = FixOpen.none, this.markLines = const {}, this.dropRefs = false});

  final FixOpen open;
  final Set<String> markLines;
  final bool dropRefs;
}

FixPlan fixPlanFor(RequestFailure reason, RequestDraft draft, List<CatalogItem> catalog) {
  switch (reason) {
    case RequestFailure.destinationClosed:
    case RequestFailure.notInTeam:
    case RequestFailure.notTeamLeader:
    case RequestFailure.badMember:
      return const FixPlan(open: FixOpen.deliverTo);
    case RequestFailure.badCatalogItem:
      final ids = {for (final c in catalog) c.id};
      return FixPlan(markLines: {
        for (final l in draft.lines)
          if (l.catalogItemId != null && !ids.contains(l.catalogItemId)) l.id,
      });
    case RequestFailure.badReference:
      return const FixPlan(dropRefs: true);
    case RequestFailure.incomplete:
    case RequestFailure.badQuantity:
    case RequestFailure.urgentNeedsReason:
      return FixPlan(markLines: {
        for (final i in draftIssues(draft))
          if (i.line != null) draft.lines[i.line!].id,
      });
    default:
      return const FixPlan();
  }
}

/// The items (by description, once each, in line order) that would lose their
/// member or their scope pick if the basket went to [to] for [team].
List<String> choicesCleared({
  required RequestDraft draft,
  required Destination to,
  required MyTeam? team,
  required List<FolderScopes> scopes,
}) {
  final moved = draft.copyWith(destination: to, teamId: team?.id, teamName: team?.name);
  final out = <String>[];
  for (final line in draft.lines) {
    final memberLost = line.memberId != null && !(team?.iLead == true && team!.members.any((m) => m.id == line.memberId));
    final pickLost = line.scopePick != null && withValidPick(scopes, moved, line).scopePick == null;
    if ((memberLost || pickLost) && !out.contains(line.description)) out.add(line.description);
  }
  return out;
}
