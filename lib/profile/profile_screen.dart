import 'package:flutter/material.dart';

import '../agreements/ui/agreements_controller.dart';
import '../alerts/alerts_controller.dart';
import '../alerts/ui/alerts_sheet.dart';
import '../attendance/ui/formats.dart';
import '../auth/worker_profile.dart';
import '../tools/ui/tools_controller.dart';
import '../ui/terms_screen.dart';
import '../ui/theme.dart';
import '../ui/wm_build_art.dart';
import '../ui/wm_look.dart';
import '../ui/wm_sheet.dart';
import 'account_services.dart';
import 'change_password_sheet.dart';

/// "2 tools with you · 1 problem reported" (redesign spec §7.2).
String toolsLine(int tools, int problems) {
  final base = tools == 0 ? 'No tools with you' : '$tools tool${tools == 1 ? '' : 's'} with you';
  return problems == 0 ? base : '$base · $problems problem${problems == 1 ? '' : 's'} reported';
}

/// Profile (Design 1, 24 Dec 2026): the worker's ID card, what is theirs (My
/// tools, My agreements), their account, Log out. A buyer (2A-3b) has no worker
/// ID, accepted no Attendance Terms (Q23) and has no "My things".
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.worker,
    required this.versionName,
    required this.onSignOut,
    required this.account,
    this.buyer = false,
    this.tools,
    this.onOpenTools,
    this.agreements,
    this.onOpenAgreements,
    this.alerts,
  });

  final WorkerProfile worker;
  final String versionName;
  final Future<void> Function() onSignOut;
  final AccountServices account;
  final bool buyer;

  /// My tools (Stage 3b): its row shows when tools are on for this worker.
  final ToolsController? tools;
  final VoidCallback? onOpenTools;

  /// Linked Labor (0113): its row shows only after this session's read
  /// found an agreement. Never an amount.
  final AgreementsController? agreements;
  final VoidCallback? onOpenAgreements;

  /// Phone alerts (0147): its row shows while the office has them on for this worker.
  final AlertsController? alerts;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  DateTime? _acceptedAt;

  @override
  void initState() {
    super.initState();
    if (!widget.buyer) _loadAcceptedAt();
  }

  Future<void> _loadAcceptedAt() async {
    try {
      final at = await widget.account.termsAcceptedAt();
      if (mounted) setState(() => _acceptedAt = at);
    } catch (_) {
      // The row then simply offers the terms, with no date.
    }
  }

  Future<void> _changePassword() async {
    final changed = await showWmSheet<bool>(context, builder: (_) => ChangePasswordSheet(onSave: widget.account.changePassword));
    if (changed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your password has been changed.')));
    }
  }

  void _openTerms() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TermsReaderScreen(acceptedAt: _acceptedAt)));

  @override
  Widget build(BuildContext context) {
    final w = widget.worker;
    final at = _acceptedAt;
    final email = w.email?.trim() ?? '';
    final mine = <Listenable>[?widget.tools, ?widget.agreements];
    final alerts = widget.alerts;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 28), children: [
      const Text('Profile', style: WmLook.pageTitle),
      const SizedBox(height: 16),
      _IdCard(key: const Key('profile-id'), worker: w, buyer: widget.buyer),
      if (!widget.buyer && mine.isNotEmpty) ListenableBuilder(listenable: Listenable.merge(mine), builder: (context, _) => _myThings()),
      const SizedBox(height: 22),
      const WmSectionTitle('My account'),
      const SizedBox(height: 8),
      ListenableBuilder(
        listenable: Listenable.merge([alerts]),
        builder: (context, _) => _Rows([
          WmRow(icon: Icons.mail_outline, title: 'Email for log in', subtitle: email.isEmpty ? 'No email saved' : email),
          WmRow(
            key: const Key('profile-change-password'),
            icon: Icons.lock_outline,
            title: 'Change password',
            subtitle: 'Use at least 8 letters or numbers',
            onTap: _changePassword,
          ),
          if (!widget.buyer)
            WmRow(
              key: const Key('profile-terms'),
              icon: Icons.description_outlined,
              title: 'Terms and Conditions',
              subtitle: at == null ? 'Read what you agreed to' : 'You agreed on ${shortDate(at)}',
              onTap: _openTerms,
            ),
          if (alerts != null && alerts.on)
            WmRow(
              key: const Key('profile-alerts'),
              icon: Icons.notifications_outlined,
              title: 'Phone alerts',
              subtitle: alerts.allowed ? 'WorkMate can remind you' : 'Tap to turn on',
              trailing: alerts.allowed ? const WmPill.green('On') : const WmPill.brown('Off'),
              onTap: () => showAlertsSheet(context, alerts),
            ),
        ]),
      ),
      const SizedBox(height: 22),
      OutlinedButton.icon(
        onPressed: widget.onSignOut,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(60),
          foregroundColor: WmColors.text,
          backgroundColor: Colors.white,
          side: const BorderSide(color: WmColors.textFaint, width: 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: WmLook.cardTitle.copyWith(fontFamily: 'Barlow', fontSize: 19),
        ),
        icon: const Icon(Icons.logout, size: 24),
        label: const Text('Log out'),
      ),
      const SizedBox(height: 16),
      Text('WorkMate version ${widget.versionName}', textAlign: TextAlign.center, style: WmLook.small),
    ]);
  }

  Widget _myThings() {
    final tools = widget.tools;
    final agreements = widget.agreements;
    final rows = [
      if (tools != null && tools.showCard)
        WmRow(
          key: const Key('profile-tools'),
          icon: Icons.handyman_outlined,
          title: 'My tools',
          subtitle: toolsLine(tools.mine.length, tools.openProblems),
          onTap: widget.onOpenTools ?? () {},
        ),
      if (agreements != null && agreements.showCard)
        WmRow(
          key: const Key('profile-agreements'),
          icon: Icons.handshake_outlined,
          title: 'My agreements',
          subtitle: '${agreements.agreements.length} agreement${agreements.agreements.length == 1 ? '' : 's'}',
          onTap: widget.onOpenAgreements ?? () {},
        ),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 22),
      const WmSectionTitle('My things'),
      const SizedBox(height: 8),
      _Rows(rows),
    ]);
  }
}

/// The worker's ID, drawn like the card on a lanyard: the company on green,
/// then the initials, the name, the position and the number.
class _IdCard extends StatelessWidget {
  const _IdCard({super.key, required this.worker, required this.buyer});

  final WorkerProfile worker;
  final bool buyer;

  static const _initials = 88.0;

  @override
  Widget build(BuildContext context) {
    final position = buyer ? 'Buyer' : worker.position?.trim() ?? '';
    return WmCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: WmColors.green,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(children: [
            // The slot of the lanyard.
            Container(
              width: 62,
              height: 12,
              decoration: BoxDecoration(color: WmColors.canvas, borderRadius: BorderRadius.circular(6)),
            ),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const CustomPaint(painter: HouseMarkPainter(), size: Size(34, 34)),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Dacs Building Design Services',
                  style: WmLook.body.copyWith(height: 1.2, fontWeight: FontWeight.w700, color: Colors.white),
                ),
              ),
            ]),
          ]),
        ),
        // The initials stand on the edge of the green. It reaches one pixel up,
        // so no line shows between its two halves.
        Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
          const Positioned(
            key: Key('profile-id-edge'),
            top: -1,
            left: 0,
            right: 0,
            height: _initials * .4 + 1,
            child: ColoredBox(color: WmColors.green),
          ),
          Container(
            width: _initials,
            height: _initials,
            padding: const EdgeInsets.all(8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: WmColors.brownTint,
              border: Border.all(color: Colors.white, width: 4),
              borderRadius: BorderRadius.circular(26),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ExcludeSemantics(
                child: Text(worker.initials, style: WmLook.pageTitle.copyWith(fontSize: 32, color: WmColors.brownDeep)),
              ),
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: Column(children: [
            Text(worker.displayName ?? worker.firstName, textAlign: TextAlign.center, style: WmLook.pageTitle.copyWith(fontSize: 25)),
            if (position.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(position,
                  key: const Key('profile-position'), textAlign: TextAlign.center, style: WmLook.body.copyWith(color: WmColors.textSoft)),
            ],
            if (!buyer && worker.workerNo != null) ...[
              const SizedBox(height: 14),
              Container(
                key: const Key('profile-number'),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                decoration: BoxDecoration(
                  color: WmColors.canvas,
                  border: Border.all(color: WmColors.border),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  worker.workerIdLabel,
                  style: WmLook.sectionTitle.copyWith(fontSize: 22, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// A white card of rows with a line between them.
class _Rows extends StatelessWidget {
  const _Rows(this.rows);
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => WmCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: WmColors.border),
            rows[i],
          ],
        ]),
      );
}
