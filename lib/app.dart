import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'agreements/agreements_services.dart';
import 'alerts/alert_target.dart';
import 'alerts/alerts_controller.dart';
import 'app_controller.dart';
import 'attendance/attendance_services.dart';
import 'profile/account_services.dart';
import 'purchasing/purchasing_services.dart';
import 'purchasing/ui/buyer_shell.dart';
import 'purchasing/ui/buying_off_screen.dart';
import 'requests/requests_services.dart';
import 'scopes/data/scopes_remote.dart';
import 'scopes/data/team_scopes_memory.dart';
import 'tools/tools_services.dart';
import 'ui/gate_unavailable_screen.dart';
import 'ui/home_shell.dart';
import 'ui/loading_screen.dart';
import 'ui/login_screen.dart';
import 'ui/ready_home.dart';
import 'ui/terms_screen.dart';
import 'ui/theme.dart';
import 'ui/update_overlay.dart';
import 'update/apk_installer.dart';
import 'update/app_update_repository.dart';
import 'widget/start_flow.dart';
import 'workplan/workplan_services.dart';

class WorkMateApp extends StatefulWidget {
  const WorkMateApp({
    super.key,
    required this.controller,
    required this.updates,
    required this.installer,
    required this.versionName,
    required this.attendance,
    required this.account,
    this.onResumed,
    this.launches,
    this.requests,
    this.workPlan,
    this.purchasing,
    this.tools,
    this.agreements,
    this.scopes,
    this.scopesMemory,
    this.alerts,
    this.requestsFailedToStart = false,
    this.workPlanFailedToStart = false,
  });

  final AppController controller;
  final AppUpdateRepository updates;
  final InstallGateway installer;
  final String versionName;

  /// The attendance engine and its device services, for the signed-in app.
  final AttendanceServices attendance;

  /// Password change and the Terms date, for Profile.
  final AccountServices account;

  /// Runs on every return to the app (main.dart re-registers the sync host).
  final VoidCallback? onResumed;

  /// Widget taps MainActivity received; null in tests.
  final LaunchRequests? launches;

  /// The Requests tab (Stage 1a); null in tests that do not need it.
  final RequestsServices? requests;

  /// The My Work tab (Stage 1c); null in tests that do not need it.
  final WorkPlanServices? workPlan;

  /// A buyer's screens (Stage 2A-3b); null in tests that do not need them.
  final PurchasingServices? purchasing;

  /// Tools on the phone (Stage 3b); null shows no My tools card.
  final ToolsServices? tools;

  /// Linked Labor (0113); null shows no My agreements card.
  final AgreementsServices? agreements;

  /// Work Readiness on the phone (0126); null shows no Team scopes row.
  final ScopesRemote? scopes;

  /// Whether each worker's last online Team scopes answer showed the row.
  final TeamScopesMemory? scopesMemory;

  /// Phone alerts (0147); null shows neither the question nor the Profile row.
  final AlertsController? alerts;

  /// Requests' / My Work's phone storage failed to open at start (main.dart);
  /// Home then never claims "All sent" or "all caught up".
  final bool requestsFailedToStart;
  final bool workPlanFailedToStart;

  @override
  State<WorkMateApp> createState() => _WorkMateAppState();
}

class _WorkMateAppState extends State<WorkMateApp> with WidgetsBindingObserver {
  final _inbox = StartFlowInbox();
  final _alertInbox = AlertInbox();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_gateStartFlow);
    widget.controller.addListener(_gateOpen);
    widget.controller.start();
    _takeLaunch();
    _takeOpen();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_gateStartFlow);
    widget.controller.removeListener(_gateOpen);
    _inbox.dispose();
    _alertInbox.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.checkForUpdate();
      widget.onResumed?.call();
      unawaited(widget.controller.refreshOjt());
      _takeLaunch();
      _takeOpen();
    }
  }

  Future<void> _takeLaunch() async {
    final request = await widget.launches?.take();
    if (request == null || !mounted) return;
    _inbox.put(request);
    _gateStartFlow();
  }

  /// The app-level half of resolveStartFlow: a tap that arrives at the login or
  /// Terms screen is dropped; one that arrives while starting up waits; Home
  /// decides the rest.
  void _gateStartFlow() {
    final request = _inbox.pending;
    if (request == null) return;
    if (resolveStartFlow(request, widget.controller.state, flowOpen: false) == StartFlowDecision.drop) _inbox.clear();
  }

  Future<void> _takeOpen() async {
    final target = await widget.launches?.takeOpen();
    // Decided before Home hears of it: what it opens would cover the update screen.
    if (target == null || !mounted || _alertDecision() == StartFlowDecision.drop) return;
    _alertInbox.put(target);
  }

  /// The app-level half of resolveAlert, as [_gateStartFlow].
  void _gateOpen() {
    if (_alertInbox.pending != null && _alertDecision() == StartFlowDecision.drop) _alertInbox.clear();
  }

  StartFlowDecision _alertDecision() => resolveAlert(
        widget.controller.state,
        flowOpen: false,
        promptOpen: false,
        updateRequired: widget.controller.requiredUpdate != null && !kDebugMode,
      );

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: "DAC'S WorkMate",
        debugShowCheckedModeBanner: false,
        theme: workMateTheme(),
        builder: withPhoneStrips,
        home: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final c = widget.controller;
            final Widget screen = switch (c.state) {
              Starting() => LoadingScreen(versionName: widget.versionName),
              SignedOut(:final notice) => LoginScreen(key: ValueKey(notice), initialNotice: notice, onSignIn: c.signIn),
              NeedsTerms() => TermsScreen(onAccept: c.acceptTerms),
              TermsUnavailable() => GateUnavailableScreen(onRetry: c.retryStartup, onSignOut: c.signOut),
              // A changed OJT answer rebuilds Home (its reward is chosen at
              // start), but never under an open Time In / Time Out.
              Ready(:final worker, :final ojt, :final easyRequests) => ReadyHome(
                workerId: worker.id,
                ojt: ojt,
                modules: HomeModules(
                  requests: widget.requests,
                  workPlan: widget.workPlan,
                  tools: widget.tools,
                  agreements: widget.agreements,
                  scopes: widget.scopes,
                  requestsFailedToStart: widget.requestsFailedToStart,
                  workPlanFailedToStart: widget.workPlanFailedToStart,
                ),
                builder: (key, m, onFlowChanged) => HomeShell(
                  key: key,
                  worker: worker,
                  versionName: widget.versionName,
                  onSignOut: c.signOut,
                  services: widget.attendance,
                  account: widget.account,
                  startRequests: _inbox,
                  openRequests: _alertInbox,
                  requests: m.requests,
                  workPlan: m.workPlan,
                  tools: m.tools,
                  agreements: m.agreements,
                  scopes: m.scopes,
                  scopesMemory: widget.scopesMemory,
                  alerts: widget.alerts,
                  requestsFailedToStart: m.requestsFailedToStart,
                  workPlanFailedToStart: m.workPlanFailedToStart,
                  showReward: m.showReward,
                  easyRequests: easyRequests,
                  onFlowChanged: onFlowChanged,
                ),
              ),
              BuyerReady(:final worker) => BuyerShell(
                  buyer: worker,
                  versionName: widget.versionName,
                  onSignOut: c.signOut,
                  account: widget.account,
                  purchasing: widget.purchasing,
                ),
              BuyingOff(:final worker) => FutureBuilder<int>(
                  future: widget.purchasing?.api.unsentFor(worker.id) ?? Future.value(0),
                  builder: (context, unsent) =>
                      BuyingOffScreen(onRetry: c.retryStartup, onSignOut: c.signOut, unsent: unsent.data ?? 0),
                ),
              BuyerUnavailable() => GateUnavailableScreen(
                  onRetry: c.retryStartup,
                  onSignOut: c.signOut,
                  title: 'Buying',
                  english: 'Connect to the internet once so WorkMate can check your account.',
                  tagalog: 'Kumonekta muna sa internet para ma-check ng WorkMate ang account mo.',
                ),
            };
            final update = c.requiredUpdate;
            return Stack(children: [
              screen,
              // Never in a debug build: the .debug package id can't install a
              // release APK over itself, so the overlay would be a dead end.
              // The updater is tested with release builds.
              if (update != null && !kDebugMode)
                Positioned.fill(
                  child: UpdateOverlay(
                    key: ValueKey(update.versionCode),
                    release: update,
                    updates: widget.updates,
                    installer: widget.installer,
                  ),
                ),
            ]);
          },
        ),
      );
}
