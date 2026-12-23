import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app_controller.dart';

/// The saved item photos go on sign-out or account switch, as item history's
/// copy does (HistoryAccountWipe): once a worker is let in only theirs are
/// kept; signed out, none. Startup and the Terms screens decide nothing.
class ItemPhotosWipe {
  ItemPhotosWipe(this.keepOnly);

  /// SavedItemPhotos.keepOnly.
  final Future<void> Function(String workerId) keepOnly;
  String? _kept;

  void onAppState(AppState s) {
    final keep = switch (s) {
      Ready(:final worker) => worker.id,
      SignedOut() => '',
      _ => null,
    };
    if (keep == null || keep == _kept) return;
    _kept = keep;
    unawaited(keepOnly(keep).catchError((Object e) {
      debugPrint('Item photos wipe failed: $e');
      if (_kept == keep) _kept = null; // try again on the next state
    }));
  }
}
