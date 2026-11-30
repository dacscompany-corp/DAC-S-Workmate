import 'package:flutter/material.dart';

import '../../attendance/domain/event_id.dart';
import '../../purchasing/ui/purchasing_copy.dart' show BilingualText;
import '../../ui/failure_notice.dart';
import '../../ui/theme.dart';
import '../../ui/wm_sheet.dart';
import '../data/scopes_remote.dart';
import '../domain/team_scope.dart';
import 'scopes_copy.dart';

/// Opens Team scopes (Home's row, team leaders). Reads as it opens.
Future<void> showTeamScopesSheet(BuildContext context, ScopesRemote remote) =>
    showWmSheet<void>(context, builder: (_) => TeamScopesSheet(remote: remote));

class TeamScopesSheet extends StatefulWidget {
  const TeamScopesSheet({super.key, required this.remote});

  final ScopesRemote remote;

  @override
  State<TeamScopesSheet> createState() => _TeamScopesSheetState();
}

class _TeamScopesSheetState extends State<TeamScopesSheet> {
  TeamScopesView? _view;
  bool _loading = true;
  bool _failed = false;
  ScopesFailure? _notice;
  String _noticeScope = '';
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final v = await widget.remote.teamScopes();
      if (!mounted) return;
      setState(() {
        _view = v;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _toggle(TeamFolder folder, TeamScopeCard card) async {
    final starting = !card.started;
    // A failed press may still have reached the server (a timeout after it
    // committed): after any failure, however the dialog closes, read again.
    var failed = false;
    final result = await showDialog<Object>(
      context: context,
      builder: (_) => _ScopeDialog(
          remote: widget.remote, folderId: folder.workFolderId, card: card, starting: starting, onFailure: () => failed = true),
    );
    if (!mounted) return;
    if (result is TeamScopeCard) {
      setState(() {
        _notice = null;
        _view = TeamScopesView([for (final f in _view!.folders) f.workFolderId == folder.workFolderId ? f.withCard(result) : f]);
      });
      _messenger.currentState
        ?..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(starting ? startedToast(card.label) : backToast(card.label))));
    } else if (result is ScopesFailure) {
      setState(() {
        _notice = result;
        _noticeScope = card.label;
      });
      await _load();
    } else if (failed) {
      // Cancel or Back after a failure: no notice (the press may have worked).
      setState(() => _notice = null);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    final first = view != null && view.folders.isNotEmpty ? view.folders.first : null;
    final notice = _notice;
    // The sheet's own messenger: a toast on Home's Scaffold would sit under the
    // sheet's route and never be seen.
    return ScaffoldMessenger(
        key: _messenger,
        child: Scaffold(
      backgroundColor: Colors.transparent,
      body: WmSheetFrame(
      title: teamScopesTitle,
      subtitle: first?.title,
      tall: true,
      children: [
        if (notice != null) ...[
          FailureNotice(
            key: const Key('scopes-notice'),
            english: scopesFailureCopy(notice, _noticeScope, starting: true).english,
            tagalog: scopesFailureCopy(notice, _noticeScope, starting: true).tagalog,
          ),
          const SizedBox(height: 12),
        ],
        if (view == null && _loading)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else if (view == null)
          Column(children: [
            const SizedBox(height: 24),
            BilingualText(needsSignalSheet, align: CrossAxisAlignment.center),
            TextButton(onPressed: _failed ? _load : null, child: const Text(tryAgainButton)),
          ])
        else ...[
          const Text(teamScopesIntro, style: TextStyle(fontSize: 13.5, color: WmColors.textMuted, height: 1.35)),
          if (view.folders.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 18),
              child: Text(noScopesLine, key: Key('scopes-empty'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: WmColors.textMuted)),
            ),
          for (final f in view.folders) ..._folder(f, showTitle: view.folders.length > 1),
          const SizedBox(height: 16),
          const Text(teamScopesInfo, style: TextStyle(fontSize: 12.5, color: WmColors.textMuted, height: 1.35)),
        ],
      ],
    )));
  }

  List<Widget> _folder(TeamFolder f, {required bool showTitle}) => [
        if (showTitle) Padding(padding: const EdgeInsets.only(top: 18), child: Text(f.title, style: const TextStyle(fontWeight: FontWeight.w800))),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _Tile(count: f.now, label: tileNowLabel, color: WmColors.green, tint: WmColors.greenTint)),
          const SizedBox(width: 10),
          Expanded(child: _Tile(count: f.hold, label: tileHoldLabel, color: WmColors.brown, tint: WmColors.brownTint)),
        ]),
        for (final g in f.groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 8),
            child: Text(g.costLabel,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w700, color: WmColors.textMuted)),
          ),
          for (final c in g.scopes) _ScopeCard(card: c, onToggle: () => _toggle(f, c)),
        ],
      ];
}

class _Tile extends StatelessWidget {
  const _Tile({required this.count, required this.label, required this.color, required this.tint});
  final int count;
  final String label;
  final Color color;
  final Color tint;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$count', style: TextStyle(fontFamily: 'IBM Plex Mono', fontSize: 24, fontWeight: FontWeight.w800, color: color)),
          Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
        ]),
      );
}

class _ScopeCard extends StatelessWidget {
  const _ScopeCard({required this.card, required this.onToggle});
  final TeamScopeCard card;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final started = card.started;
    final holdLine = !started && card.hold > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WmColors.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(card.label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WmColors.text))),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: started ? WmColors.greenTint : WmColors.inert, borderRadius: BorderRadius.circular(99)),
            child: Text(started ? pillStarted : pillNotStarted,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: started ? WmColors.green : const Color(0xFF5F5F5B))),
          ),
        ]),
        const SizedBox(height: 6),
        Text(scopeCountLine(card),
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: holdLine ? WmColors.brown : (card.now > 0 ? WmColors.green : WmColors.textMuted))),
        if (scopeProgressLine(card) case final line?) ...[
          const SizedBox(height: 2),
          Text(line, style: const TextStyle(fontSize: 12.5, color: WmColors.textMuted)),
        ],
        const SizedBox(height: 12),
        started
            ? OutlinedButton(key: Key('scope-back-${card.subItemId}'), onPressed: onToggle, child: const Text(notStartedButton))
            : FilledButton(key: Key('scope-start-${card.subItemId}'), onPressed: onToggle, child: const Text(startButton)),
      ]),
    );
  }
}

/// The confirm dialog. One op id is minted when it opens and reused by every
/// retry inside it, so a press that lost its answer records once.
class _ScopeDialog extends StatefulWidget {
  const _ScopeDialog({required this.remote, required this.folderId, required this.card, required this.starting, required this.onFailure});

  final ScopesRemote remote;
  final String folderId;
  final TeamScopeCard card;
  final bool starting;

  /// Told of every failed press, so the sheet reads again once this closes.
  final VoidCallback onFailure;

  @override
  State<_ScopeDialog> createState() => _ScopeDialogState();
}

class _ScopeDialogState extends State<_ScopeDialog> {
  final String _opId = newEventId();
  final _note = TextEditingController();
  bool _busy = false;
  ScopesFailure? _failure;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final card = await widget.remote.setScope(
          _opId, widget.folderId, widget.card.subItemId, widget.starting, widget.starting ? '' : _note.text.trim());
      if (mounted) Navigator.of(context).pop(card);
    } catch (e) {
      final f = ScopesFailure.of(e);
      widget.onFailure();
      if (!mounted) return;
      if (f.reloads) {
        Navigator.of(context).pop(f);
      } else {
        setState(() {
          _busy = false;
          _failure = f;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.card;
    final failure = _failure;
    return PopScope(
        canPop: !_busy,
        child: AlertDialog(
      title: Text(widget.starting ? startTitle(c.label) : backTitle(c.label)),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.starting ? startBody(c.hold) : backBody(c.now)),
          if (!widget.starting) ...[
            const SizedBox(height: 12),
            TextField(controller: _note, enabled: !_busy, decoration: const InputDecoration(labelText: noteLabel, counterText: ''), maxLength: 300),
          ],
          if (failure != null) ...[
            const SizedBox(height: 12),
            FailureNotice(
              english: scopesFailureCopy(failure, c.label, starting: widget.starting).english,
              tagalog: scopesFailureCopy(failure, c.label, starting: widget.starting).tagalog,
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: _busy ? null : _confirm, child: Text(widget.starting ? 'Start' : 'Switch back')),
      ],
    ));
  }
}
