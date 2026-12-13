import 'package:flutter/material.dart';

import '../agreements/agreements_services.dart';
import '../requests/requests_services.dart';
import '../scopes/data/scopes_remote.dart';
import '../tools/tools_services.dart';
import '../workplan/workplan_services.dart';

/// The modules Home is given, and what an account may see of them (0129).
/// An OJT intern's phone is attendance only: none of the crew modules, no
/// "failed to start" word about them, and no weekly reward.
class HomeModules {
  const HomeModules({
    this.requests,
    this.workPlan,
    this.tools,
    this.agreements,
    this.scopes,
    this.requestsFailedToStart = false,
    this.workPlanFailedToStart = false,
    this.showReward = true,
  });

  final RequestsServices? requests;
  final WorkPlanServices? workPlan;
  final ToolsServices? tools;
  final AgreementsServices? agreements;
  final ScopesRemote? scopes;
  final bool requestsFailedToStart;
  final bool workPlanFailedToStart;
  final bool showReward;

  /// What Home gets for an account: everything as given for the crew, nothing
  /// of the crew modules (and no reward) for an OJT intern.
  HomeModules forAccount({required bool ojt}) => ojt
      ? const HomeModules(showReward: false)
      : HomeModules(
          requests: requests,
          workPlan: workPlan,
          tools: tools,
          agreements: agreements,
          scopes: scopes,
          requestsFailedToStart: requestsFailedToStart,
          workPlanFailedToStart: workPlanFailedToStart,
        );
}

typedef ReadyHomeBuilder = Widget Function(Key key, HomeModules modules, ValueChanged<bool> onFlowChanged);

/// Mounts Home for a signed-in worker and applies a changed OJT answer by
/// rebuilding it (its controllers are made once, at start) - but never while a
/// Time In / Time Out is open: abandoning it would delete the worker's photos
/// and note. A changed answer waits until the flow ends, then applies.
class ReadyHome extends StatefulWidget {
  const ReadyHome({super.key, required this.workerId, required this.ojt, required this.modules, required this.builder});

  final String workerId;
  final bool ojt;
  final HomeModules modules;
  final ReadyHomeBuilder builder;

  @override
  State<ReadyHome> createState() => _ReadyHomeState();
}

class _ReadyHomeState extends State<ReadyHome> {
  late bool _applied = widget.ojt;
  bool _flowOpen = false;

  @override
  void didUpdateWidget(ReadyHome old) {
    super.didUpdateWidget(old);
    if (old.workerId != widget.workerId) {
      _applied = widget.ojt;
      _flowOpen = false;
    } else if (!_flowOpen) {
      _applied = widget.ojt;
    }
  }

  void _onFlowChanged(bool open) {
    if (_flowOpen == open) return;
    _flowOpen = open;
    if (!open && _applied != widget.ojt) {
      // After this frame: the flow screen is still being torn down.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_flowOpen) setState(() => _applied = widget.ojt);
      });
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(ValueKey('${widget.workerId}${_applied ? '.ojt' : ''}'), widget.modules.forAccount(ojt: _applied), _onFlowChanged);
}
