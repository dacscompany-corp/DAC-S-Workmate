import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../scopes/domain/folder_scopes.dart';
import '../compose/compose_controller.dart';
import '../data/item_photos.dart';
import '../data/requests_api.dart';
import '../domain/request_draft.dart';
import '../domain/request_failure.dart';
import '../domain/request_models.dart';
import '../domain/request_op.dart';
import '../domain/scope_pick.dart';
import '../list/requests_controller.dart';
import 'easy_basket_store.dart';
import 'easy_rules.dart';

/// The Easy Requests look's state (spec C15, C16, C19, C21, C22). The basket is
/// one ordinary draft, written through the old look's own ComposeController,
/// so it saves and sends exactly what the old compose screen would.
class EasyRequestsController extends ChangeNotifier {
  EasyRequestsController({
    required RequestsController list,
    required RequestsApi api,
    required String workerId,
    required Future<String?> Function() timeInFolder,
    this.photos,
    Future<SharedPreferences> Function() prefs = SharedPreferences.getInstance,
  })  : _list = list,
        _api = api,
        _workerId = workerId,
        _timeInFolder = timeInFolder,
        _prefs = prefs;

  final RequestsController _list;
  final RequestsApi _api;
  final String _workerId;
  final Future<String?> Function() _timeInFolder;
  final Future<SharedPreferences> Function() _prefs;

  /// The office's item photos; null: every item has its drawn icon.
  final ItemPhotos? photos;

  EasyBasketStore? _store;
  Future<void>? _starting;
  bool _loading = true;
  bool _disposed = false;
  RequestReferences? _refs;

  /// Item id -> its photo's path, for [_coversOf]'s list.
  Map<String, String> _covers = const {};
  RequestReferences? _coversOf;
  RequestFailure? _refsFailure;
  List<FolderScopes> _folderScopes = const [];
  String? _timeIn;

  ComposeController? _basket;
  Future<void>? _basketLoad;
  RequestDraft? _held;
  bool _sending = false;
  RequestDraft? _lastSent;

  // Deliver to while there is no basket (R1): start's default, or the worker's
  // choice (or the last basket's place), which a later start keeps.
  Destination? _deliverTo;
  MyTeam? _team;
  bool _deliverKept = false;

  RequestFailure? _refusal;
  Set<String> _marked = const {};
  FixOpen _fixOpen = FixOpen.none;

  /// True until the first [start] has finished.
  bool get loading => _loading;
  RequestReferences? get refs => _refs;
  RequestFailure? get refsFailure => _refsFailure;

  /// The photo of an item on the office's list, for a line that names it.
  String? coverOf(String? catalogItemId) {
    if (!identical(_coversOf, _refs)) {
      _coversOf = _refs;
      _covers = {for (final i in _refs?.catalog ?? const <CatalogItem>[]) i.id: ?i.coverPath};
    }
    return _covers[catalogItemId];
  }

  /// The basket's draft, edited as the old look edits it. Null: an empty basket.
  ComposeController? get basket => _basket;
  int get basketCount => _basket?.draft.lines.length ?? 0;

  /// With a basket, its own place and team; without, where the next one goes.
  Destination? get deliverTo {
    final b = _basket;
    return b == null ? _deliverTo : b.draft.destination;
  }

  MyTeam? get team {
    final b = _basket;
    // The basket's lists may still be loading: the team is found in these.
    return b == null ? _team : b.team ?? _teamOf(b.draft.teamId);
  }

  List<MyTeam> get teams => _refs?.teams ?? const [];

  /// F5: the team's name for the Deliver to card. While no team list has ever
  /// loaded, a team basket still says its own team (the draft's own name).
  String? get teamName => team?.name ?? _basket?.draft.teamName;

  /// F3: the basket's place is no longer offered (the engine's own reading, from
  /// a fresh list only).
  bool get destinationClosed => _basket?.destinationClosed ?? false;

  /// The open place C15 matched to today's time-in ("You timed in here today").
  bool timedInAt(Destination d) {
    final t = _timeIn;
    return t != null && defaultDeliverTo(open: _refs?.destinations ?? const [], timeInFolderId: t) == d;
  }

  /// The items that would lose a member or a scope pick if the basket went to
  /// [d] for [team] (§6.4's warning). Nothing without a basket.
  List<String> clearedBy(Destination d, MyTeam? team) {
    final b = _basket;
    return b == null ? const [] : choicesCleared(draft: b.draft, to: d, team: team, scopes: _folderScopes);
  }

  /// P9: the basket's id, or the id the next basket will have, taken from
  /// newDraft and held (not saved) so a new item's photos are filed under it.
  String get pendingDraftId => _basket?.draft.id ?? _heldDraft().id;

  DraftLine? lineFor(String catalogItemId) =>
      _basket?.draft.lines.where((l) => l.catalogItemId == catalogItemId).firstOrNull;

  /// The scopes that fit [line] where the basket goes (or the next one would).
  List<ScopeOption> scopeFits(DraftLine line) => scopeFitsFor(
        _folderScopes,
        _basket?.draft ?? _heldDraft().copyWith(destination: deliverTo, teamId: team?.id),
        line,
      );

  RequestDraft? get lastSent => _lastSent;

  /// Fix it's red box (C19): why the request was refused, the items to mark,
  /// and the question to open by itself. Cleared when the basket empties.
  RequestFailure? get basketRefusal => _refusal;
  Set<String> get markedLines => _marked;
  FixOpen get fixOpen => _fixOpen;

  /// Reads what the look needs and picks the basket. Safe to call again (pull
  /// to refresh, selecting the tab; R2): it keeps a basket whose draft is still
  /// unsent, with its state on screen, and a Deliver to kept this session.
  Future<void> start() => _starting ??= _start().whenComplete(() => _starting = null);

  Future<void> _start() async {
    try {
      final store = await _openStore();
      await _pickBasket(store);
      final timeIn = _readTimeIn();
      await _readRefs();
      await _readScopes();
      _timeIn = await timeIn;
      if (_basket == null && !_deliverKept) _defaultDeliverTo(store);
    } finally {
      _loading = false;
      _notify();
    }
    await _basketLoad;
  }

  /// P3, C16: the draft the pointer names while it is unsent; never set, the
  /// draft changed last; otherwise none. An open basket stays while its draft
  /// is unsent (R2).
  Future<void> _pickBasket(EasyBasketStore store) async {
    final open = _basket;
    final pointer = store.readBasket();
    final List<RequestDraft> drafts;
    final String? lastChanged;
    try {
      drafts = await _api.drafts();
      lastChanged = open == null && pointer == null ? await _api.lastChangedDraft() : null;
    } catch (_) {
      return; // The phone's drafts cannot be read now: nothing is decided on a guess.
    }
    // A basket started or opened during the read is newer than it.
    if (_disposed || !identical(_basket, open)) return;
    // F6: a basket being sent is left alone: a load that ends after the send
    // could save the sent request again, as a draft.
    if (open != null && _sending) return;
    if (open != null) {
      if (drafts.any((d) => d.id == open.draft.id)) {
        // Fresh lists and scopes; the draft on screen stays as it is.
        _basketLoad = open.load();
        return;
      }
      _leave(open); // Sent or deleted elsewhere.
    }
    final id = pointer ?? lastChanged;
    final draft = drafts.where((d) => d.id == id).firstOrNull;
    if (draft == null) {
      await store.writeBasket('');
      return;
    }
    _open(draft);
    if (pointer != draft.id) await store.writeBasket(draft.id);
  }

  /// C15 (R1): today's time-in project, else the last Deliver to, else none.
  /// The last team is kept only while the worker is still in it.
  void _defaultDeliverTo(EasyBasketStore store) {
    final last = store.readDeliverTo();
    _deliverTo = defaultDeliverTo(open: _refs?.destinations ?? const [], timeInFolderId: _timeIn, last: last?.destination);
    _team = _teamOf(last?.teamId);
  }

  /// Moves the basket (team first, which drops members it cannot keep), and
  /// keeps the choice on the phone for the next basket.
  Future<void> chooseDeliverTo(Destination d, MyTeam? team) async {
    _deliverTo = d;
    _team = team;
    _deliverKept = true;
    final b = _basket;
    if (b != null) {
      await b.setTeam(team);
      await b.setDestination(d);
    }
    _notify();
    await (await _openStore()).writeDeliverTo(d, team?.id);
  }

  /// Adds the line, or replaces the one with its id. The first item starts the basket.
  ///
  /// D1: when the phone cannot save it, the basket goes back to what it held
  /// (the engine changes its draft in memory before it saves), so a line that
  /// was not saved never looks added.
  Future<void> putLine(DraftLine line) async {
    final b = _basket;
    if (b == null) return _startWith((b) => b.putLine(line));
    final before = b.draft.lines.where((l) => l.id == line.id).firstOrNull;
    try {
      await b.putLine(line);
    } catch (_) {
      try {
        if (before != null) {
          await b.putLine(before);
        } else {
          // Photos off first: removeLine deletes them, and the open sheet still holds them.
          try {
            await b.putLine(line.copyWith(photos: const []));
          } catch (_) {
            // Off on screen, which is what removeLine reads.
          }
          await b.removeLine(line.id);
        }
      } catch (_) {
        // Back as it was on screen; the phone could not write that either.
      }
      rethrow;
    }
  }

  Future<void> removeLine(String lineId) async {
    await _basket?.removeLine(lineId);
  }

  /// With no basket, a written note starts one rather than being lost.
  Future<void> setNote(String note) async {
    final b = _basket;
    if (b != null) return b.setNote(note);
    if (note.trim().isEmpty) return;
    return _startWith((b) => b.setNote(note));
  }

  /// The basket's draft under the held id (P9), going where Deliver to shows,
  /// saved at once by [change], then named by the pointer. The basket is set
  /// before any wait, so a second tap adds to it instead of starting another.
  Future<void> _startWith(Future<void> Function(ComposeController b) change) async {
    final held = _heldDraft();
    final b = _open(held.copyWith(destination: deliverTo, teamId: team?.id, teamName: team?.name));
    _held = null;
    try {
      await change(b);
    } catch (_) {
      // D1: not saved, so there is no basket yet; the held id waits for the next item.
      if (identical(_basket, b)) _leave(b);
      _held = held;
      _notify();
      rethrow;
    }
    await (await _openStore()).writeBasket(b.draft.id);
  }

  /// The basket's own Send. True once queued: the basket empties and the list
  /// is read again. A second tap while one is sending queues nothing.
  Future<bool> send() async {
    final b = _basket;
    if (b == null || _sending) return false;
    _sending = true;
    try {
      // F6: its load may still be running; it ends first, so nothing it saves
      // can come after the send.
      await _basketLoad;
      if (_disposed) return false;
      if (!await b.send()) return false;
    } finally {
      _sending = false;
    }
    _lastSent = b.draft;
    final wasBasket = identical(_basket, b);
    if (wasBasket) _leave(b);
    _notify();
    final store = await _openStore();
    if (wasBasket) await store.writeBasket('');
    // The place it went is the last one used (C15).
    final d = b.draft.destination;
    if (d != null) await store.writeDeliverTo(d, b.draft.teamId);
    unawaited(_list.refresh());
    return true;
  }

  /// C21: the draft stays, a Draft in My requests; the basket empties.
  Future<void> saveForLater() async {
    final b = _basket;
    if (b != null) _leave(b);
    await _emptied();
  }

  /// Today's delete-draft: the draft and its photos leave the phone.
  Future<void> emptyBasket() async {
    final b = _basket;
    if (b != null) {
      await b.discard();
      if (identical(_basket, b)) _leave(b);
    }
    await _emptied();
  }

  Future<void> _emptied() async {
    _clearFix();
    _notify();
    await (await _openStore()).writeBasket('');
    unawaited(_list.refresh());
  }

  /// [draftId] becomes the basket. True when a basket with items was set aside
  /// for it: that one stays a draft in My requests (P6).
  Future<bool> openDraft(String draftId) async {
    final RequestDraft? draft;
    try {
      // The phone's own copy: the list's may be older than the last edit.
      draft = (await _api.drafts()).where((d) => d.id == draftId).firstOrNull;
    } catch (_) {
      return false;
    }
    final current = _basket;
    if (_disposed || draft == null || current?.draft.id == draftId) return false;
    final setAside = current != null && current.draft.lines.isNotEmpty;
    if (current != null) _leave(current);
    _open(draft);
    _notify();
    await (await _openStore()).writeBasket(draftId);
    if (current != null) unawaited(_list.refresh());
    return setAside;
  }

  /// C19: the refused request goes back into the basket as today's
  /// onEditDraft does, then its reason opens a question or marks items
  /// (§6.7). False when the phone refused (P7): nothing changed.
  Future<bool> fixIt(RequestEntry e) async {
    // First: returning it to Drafts deletes the failed submit, and the reason with it.
    final submit = e.failedOps.where((o) => o.kind == OpKind.submit).firstOrNull;
    final id = submit?.draftId;
    if (submit == null || id == null) return false;
    final reason = RequestFailure.fromStored(submit.lastError);
    if (!await _list.returnToDrafts(id)) return false;
    await openDraft(id);
    final b = _basket;
    final loaded = _basketLoad;
    if (b == null || b.draft.id != id) return false;
    final FixPlan plan;
    if (reason == RequestFailure.badCatalogItem) {
      // R9a, §6.7: gone items are judged only against the fresh catalogue the
      // basket's load has just read (as ComposeController.destinationClosed):
      // a cached copy may simply be old, and a missing one would call every item gone.
      await loaded;
      final fresh = b.refs;
      plan = fresh == null || fresh.fromCache ? const FixPlan() : fixPlanFor(reason, b.draft, fresh.catalog);
    } else {
      plan = fixPlanFor(reason, b.draft, const []);
    }
    if (reason == RequestFailure.badMember || reason == RequestFailure.notTeamLeader) {
      // RF2: the engine's own rule (setTeam keeps members only of a team the
      // worker leads) is applied to the fresh team list the load has read, so
      // Done then Send is not refused for the same member again.
      await loaded;
      final fresh = b.refs;
      // Only a fresh list can say who is in the team (as the engine's own drop).
      if (!_disposed && identical(_basket, b) && fresh != null && !fresh.fromCache) await b.setTeam(b.team);
    }
    if (plan.dropRefs) {
      for (final l in b.draft.lines) {
        if (l.refKind != null) await b.putLine(l.withoutRef());
      }
    }
    _refusal = reason;
    _marked = plan.markLines;
    _fixOpen = plan.open;
    _notify();
    return true;
  }

  /// The entry for [key]; once [lastSent] has landed under the server's key,
  /// the request it became (P1: found by drafted_at).
  RequestEntry? follow(String key) {
    final e = _list.entry(key);
    if (e != null) return e;
    final sent = _lastSent;
    if (sent == null || sent.id != key) return null;
    final r = landedRequestFor(sent, _list.all);
    return r == null ? null : _list.entry(r.id);
  }

  ComposeController _open(RequestDraft draft) {
    final b = ComposeController(api: _api, draft: draft)..addListener(_notify);
    _basket = b;
    _basketLoad = b.load();
    return b;
  }

  /// The basket empties. Its place and team stay the Deliver to for this
  /// session (§6.6); a basket that had no place leaves the last one as it was.
  void _leave(ComposeController b) {
    final d = b.draft.destination;
    if (d != null) {
      _deliverTo = d;
      _team = b.team ?? _teamOf(b.draft.teamId);
      _deliverKept = true;
    }
    b.removeListener(_notify);
    b.dispose();
    _basket = null;
    _basketLoad = null;
    _clearFix();
  }

  void _clearFix() {
    _refusal = null;
    _marked = const {};
    _fixOpen = FixOpen.none;
  }

  RequestDraft _heldDraft() => _held ??= _api.newDraft();

  MyTeam? _teamOf(String? id) => id == null ? null : _refs?.teams.where((t) => t.id == id).firstOrNull;

  Future<EasyBasketStore> _openStore() async => _store ??= EasyBasketStore(prefs: await _prefs(), workerId: _workerId);

  Future<void> _readRefs() async {
    try {
      _refs = await _api.references();
      _refsFailure = null;
    } catch (e) {
      // A copy read earlier stays: an old list beats none.
      _refsFailure = RequestFailure.of(e);
    }
  }

  Future<void> _readScopes() async {
    try {
      _folderScopes = await _api.folderScopes();
    } catch (_) {
      // Never thrown by the api; the scopes read earlier stay.
    }
  }

  Future<String?> _readTimeIn() async {
    try {
      return await _timeInFolder();
    } catch (_) {
      return null;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    final b = _basket;
    if (b != null) {
      b.removeListener(_notify);
      b.dispose();
    }
    _basket = null;
    super.dispose();
  }
}
