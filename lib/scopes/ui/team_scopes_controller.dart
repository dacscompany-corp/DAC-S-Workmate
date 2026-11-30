import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/scopes_remote.dart';
import '../data/team_scopes_memory.dart';
import '../domain/team_scope.dart';
import 'scopes_copy.dart';

/// What Home needs of Team scopes: whether to show the row and its status.
/// A missing server function hides the row quietly; no signal keeps the last
/// good answer, or says "Needs signal" when this session has none yet and the
/// last online answer [memory] holds for this worker showed the row (nothing
/// on a first launch, or when that answer had no scopes).
class TeamScopesController extends ChangeNotifier {
  TeamScopesController(this._remote, {TeamScopesMemory? memory, String? workerId})
      : _memory = workerId == null ? null : memory,
        _workerId = workerId ?? '',
        _remembered = workerId == null ? null : memory?.rowShown(workerId);

  final ScopesRemote _remote;
  final TeamScopesMemory? _memory;
  final String _workerId;
  bool? _remembered;

  TeamScopesView? _view;
  bool _unavailable = false;
  bool _failed = false;
  bool _refreshing = false;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// The row shows when at least one folder came back, or (as "Needs signal")
  /// when no read has worked this session and the last online answer showed
  /// it. Never while loading, never when the server lacks the function, never
  /// for a leader with no scopes.
  bool get visible => !_unavailable && (_view == null ? _failed && _remembered == true : _view!.folders.isNotEmpty);

  bool get unavailable => _unavailable;

  /// This session has no successful fetch.
  bool get needsSignal => _view == null && _failed;

  String get status => _view == null ? homeStatusNoSignal : homeStatus(_view!.hold);

  /// True while the answer is one of items on hold (the brown line).
  bool get hasHold => (_view?.hold ?? 0) > 0;

  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final v = await _remote.teamScopes();
      _view = v;
      _failed = false;
      _unavailable = false;
      _remember(v.folders.isNotEmpty);
    } on ScopesUnavailable {
      _unavailable = true;
      _remember(false);
    } catch (_) {
      _failed = true;
    } finally {
      _refreshing = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// An online answer only; a failure to save it changes nothing on screen.
  void _remember(bool shown) {
    final m = _memory;
    _remembered = shown;
    if (m == null) return;
    unawaited(m.remember(_workerId, rowShown: shown).catchError((Object e) => debugPrint('Team scopes row not remembered: $e')));
  }
}
