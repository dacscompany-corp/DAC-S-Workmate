/// Easy Requests' Sent screen (spec §6.6, P8): it waits up to 4 s for the
/// request to reach the office, then says where it stands.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../domain/request_failure.dart';
import '../domain/request_op.dart';
import '../list/requests_controller.dart';
import '../requests_services.dart';
import '../ui/requests_copy.dart';
import 'easy_controller.dart';
import 'easy_copy.dart';
import 'easy_status.dart';
import 'easy_track_screen.dart' show trackRoute;

Route<void> sentRoute(EasyRequestsController c, RequestsController list, RequestsServices s) =>
    MaterialPageRoute<void>(builder: (_) => EasySentScreen(controller: c, list: list, services: s));

/// How long the screen waits for the request to show as the office's.
const sentWait = Duration(seconds: 4);
const _pollEvery = Duration(milliseconds: 500);

enum _Where { waiting, reached, queued, refused }

class EasySentScreen extends StatefulWidget {
  const EasySentScreen({super.key, required this.controller, required this.list, required this.services});

  final EasyRequestsController controller;
  final RequestsController list;
  final RequestsServices services;

  @override
  State<EasySentScreen> createState() => _EasySentScreenState();
}

class _EasySentScreenState extends State<EasySentScreen> {
  _Where _where = _Where.waiting;
  Timer? _poll;
  Timer? _giveUp;
  RequestFailure? _reason;

  EasyRequestsController get _c => widget.controller;
  String get _id => _c.lastSent?.id ?? '';

  @override
  void initState() {
    super.initState();
    _giveUp = Timer(sentWait, () => _settle(_Where.queued));
    unawaited(_check());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _giveUp?.cancel();
    super.dispose();
  }

  void _settle(_Where where) {
    _poll?.cancel();
    _giveUp?.cancel();
    if (mounted && _where == _Where.waiting) setState(() => _where = where);
  }

  /// The list is read again until the office has the request (found by
  /// c.follow, which also follows it to the key it landed under).
  Future<void> _check() async {
    await widget.list.refresh();
    if (!mounted || _where != _Where.waiting) return;
    final e = _c.follow(_id);
    if (e != null && refusedRequest(e)) {
      final submit = e.failedOps.firstWhere((o) => o.kind == OpKind.submit);
      _reason = RequestFailure.fromStored(submit.lastError);
      return _settle(_Where.refused);
    }
    if (e?.remote != null) return _settle(_Where.reached);
    _poll = Timer(_pollEvery, _check);
  }

  /// D3 (§6.7): the request's page takes this one's place, so Back from it goes
  /// home and not back to Sent.
  void _see() {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    unawaited(widget.list.refresh());
    unawaited(Navigator.of(context).pushReplacement(trackRoute(_c, widget.list, widget.services, _c.follow(_id)?.key ?? _id)));
  }

  @override
  Widget build(BuildContext context) {
    final (icon, tone, title, body) = switch (_where) {
      _Where.reached => (Icons.check_rounded, EasyTone.green, easySentTitle, easySentBody),
      _Where.waiting => (Icons.schedule, EasyTone.brown, easySendingTitle, easySendingBody),
      _Where.queued => (Icons.schedule, EasyTone.brown, easyQueuedTitle, easyQueuedBody),
      _Where.refused => (Icons.error_outline, EasyTone.red, easyStatusProblemTitle, requestFailureCopy(_reason ?? RequestFailure.unexpected).english),
    };
    final fg = switch (tone) {
      EasyTone.green => WmColors.green,
      EasyTone.red => WmColors.danger,
      _ => WmColors.brown,
    };
    final bg = switch (tone) {
      EasyTone.green => WmColors.greenTint,
      EasyTone.red => WmColors.dangerTint,
      _ => WmColors.brownTint,
    };
    return PopScope(
      // The basket is gone: Back goes home, as the button does.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).popUntil((r) => r.isFirst);
      },
      child: Scaffold(
        backgroundColor: WmColors.canvas,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Spacer(),
              Center(
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
                  child: Center(
                    child: Container(
                      width: 104,
                      height: 104,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: fg),
                      child: Icon(icon, size: 60, color: Colors.white),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Text(title, key: const Key('easy-sent-title'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.2)),
              const SizedBox(height: 10),
              Text(body, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, color: WmColors.textSecondary, height: 1.3)),
              const Spacer(),
              FilledButton(
                key: const Key('easy-see-request'),
                onPressed: _see,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                child: const Text(easySeeMyRequest, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 10),
              TextButton(
                key: const Key('easy-back-home'),
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(56), foregroundColor: WmColors.green),
                onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                child: const Text(easyBackToHome, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
