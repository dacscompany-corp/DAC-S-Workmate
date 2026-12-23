import 'package:flutter/foundation.dart';

import '../app_controller.dart';
import '../widget/start_flow.dart';

/// What a tapped news alert opens (0147's `target`).
sealed class AlertTarget {
  const AlertTarget();
}

class OpenTask extends AlertTarget {
  const OpenTask(this.id);
  final String id;
}

class OpenRequest extends AlertTarget {
  const OpenRequest(this.id);
  final String id;
}

/// My Work itself: tasks to read, or a cancelled task.
class OpenWork extends AlertTarget {
  const OpenWork();
}

/// Exact forms only. Anything else is no target, never a guess.
AlertTarget? alertTargetFrom(String? raw) {
  if (raw == 'work') return const OpenWork();
  return switch (raw?.split(':')) {
    ['task', final id] when id.isNotEmpty => OpenTask(id),
    ['request', final id] when id.isNotEmpty => OpenRequest(id),
    _ => null,
  };
}

/// The one tapped alert, between the app (which receives it) and Home (which
/// opens it).
class AlertInbox extends ChangeNotifier {
  AlertTarget? _pending;
  AlertTarget? get pending => _pending;

  void put(AlertTarget target) {
    _pending = target;
    notifyListeners();
  }

  void clear() {
    if (_pending == null) return;
    _pending = null;
    notifyListeners();
  }
}

/// As [resolveStartFlow]: it waits through start-up, and is dropped (not kept
/// for later) at sign-in, the Terms, a required update, the temporary-password
/// prompt, and during a Time In or Time Out.
StartFlowDecision resolveAlert(AppState state,
    {required bool flowOpen, required bool promptOpen, bool updateRequired = false}) {
  if (updateRequired) return StartFlowDecision.drop;
  if (state is Starting) return StartFlowDecision.wait;
  if (state is! Ready || flowOpen || promptOpen) return StartFlowDecision.drop;
  return StartFlowDecision.open;
}
