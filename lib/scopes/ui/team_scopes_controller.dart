import 'package:flutter/foundation.dart';

import '../data/scopes_remote.dart';
import '../domain/team_scope.dart';
import 'scopes_copy.dart';

/// What Home needs of Team scopes: whether to show the row and its status.
/// A missing server function hides the row quietly; no signal keeps the last
/// good answer (or says "Needs signal" when there never was one).
class TeamScopesController extends ChangeNotifier {
  TeamScopesController(this._remote);

  final ScopesRemote _remote;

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
  /// when no read has worked yet. Never while loading, never when the server
  /// lacks the function, never for a leader with no scopes.
  bool get visible => !_unavailable && (_view == null ? _failed : _view!.folders.isNotEmpty);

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
      _view = await _remote.teamScopes();
      _failed = false;
      _unavailable = false;
    } on ScopesUnavailable {
      _unavailable = true;
    } catch (_) {
      _failed = true;
    } finally {
      _refreshing = false;
      if (!_disposed) notifyListeners();
    }
  }
}
