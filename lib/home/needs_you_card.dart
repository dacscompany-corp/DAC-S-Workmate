import 'package:flutter/material.dart';

import '../attendance/ui/formats.dart' show longDay;
import '../ui/theme.dart';
import '../ui/wm_look.dart';
import 'needs_you.dart';

/// Rows shown before "Show N more" (owner decision, 11 Nov 2026).
const needsYouShown = 5;

/// Home's "Things to do" (redesign spec §5): one row per thing to do, each with
/// its own button. Off Home while nothing is known; "all caught up" only
/// once every source was read.
class NeedsYouCard extends StatefulWidget {
  const NeedsYouCard({super.key, required this.needs, required this.onOpen});

  final NeedsYou needs;
  final void Function(NeedsRow row) onOpen;

  @override
  State<NeedsYouCard> createState() => _NeedsYouCardState();
}

class _NeedsYouCardState extends State<NeedsYouCard> {
  bool _all = false;

  void _open(NeedsRow row) {
    setState(() => _all = false);
    widget.onOpen(row);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.needs;
    if (n.hidden) return const SizedBox.shrink();
    final rows = n.rows;
    final more = rows.length > needsYouShown;
    final shown = _all || !more ? rows : rows.take(needsYouShown).toList();
    final items = <Widget>[
      if (n.caughtUp) const _CaughtUp(),
      for (final r in shown) _NeedsRowView(key: Key('needs-${r.id}'), row: r, onTap: () => _open(r)),
      if (more)
        _MoreRow(
          key: const Key('needs-more'),
          label: _all ? 'Show fewer' : 'Show ${rows.length - needsYouShown} more',
          open: _all,
          onTap: () => setState(() => _all = !_all),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (rows.isNotEmpty) ...[
          WmSectionTitle('Things to do', trailing: _Count(rows.length)),
          const SizedBox(height: 10),
        ],
        WmCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const Divider(height: 1, thickness: 1, color: WmColors.border),
              items[i],
            ],
          ]),
        ),
      ]),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.n);
  final int n;

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('needs-count'),
        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: WmColors.danger, borderRadius: BorderRadius.circular(13)),
        child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, height: 1)),
      );
}

class _NeedsRowView extends StatelessWidget {
  const _NeedsRowView({super.key, required this.row, required this.onTap});

  final NeedsRow row;
  final VoidCallback onTap;

  static IconData _icon(NeedsKind k) => switch (k) {
        NeedsKind.read => Icons.menu_book_outlined,
        NeedsKind.check => Icons.fact_check_outlined,
        NeedsKind.finishDraft => Icons.edit_note,
        NeedsKind.notAccepted || NeedsKind.fixRequest || NeedsKind.toolUnresolved || NeedsKind.toolRecords => Icons.report_outlined,
      };

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            WmIconTile(
              _icon(row.kind),
              bg: row.quiet ? WmColors.brownTint : WmColors.dangerTint,
              fg: row.quiet ? WmColors.brownDeep : WmColors.danger,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(row.title,
                    maxLines: 3, overflow: TextOverflow.ellipsis, style: WmLook.body.copyWith(fontWeight: FontWeight.w700, height: 1.25)),
                const SizedBox(height: 2),
                Text(row.line, style: WmLook.small),
              ]),
            ),
            const SizedBox(width: 10),
            // The whole row is the button; this is the word on it.
            Container(
              constraints: const BoxConstraints(minHeight: 46),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: WmColors.green, borderRadius: BorderRadius.circular(15)),
              child: Text(row.action, style: WmLook.body.copyWith(color: Colors.white, fontWeight: FontWeight.w700, height: 1.2)),
            ),
          ]),
        ),
      );
}

class _CaughtUp extends StatelessWidget {
  const _CaughtUp();

  @override
  Widget build(BuildContext context) => const WmRow(
        key: Key('needs-caught-up'),
        icon: Icons.done_all,
        title: 'Nothing to do right now',
        subtitle: 'You are all caught up.',
      );
}

class _MoreRow extends StatelessWidget {
  const _MoreRow({super.key, required this.label, required this.open, required this.onTap});

  final String label;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Expanded(child: Text(label, style: WmLook.body.copyWith(fontWeight: FontWeight.w700, color: WmColors.green))),
            Icon(open ? Icons.expand_less : Icons.expand_more, color: WmColors.green),
          ]),
        ),
      );
}

/// The green line under "Things to do" (owner decision: kept on Home).
class NextDeliveryLine extends StatelessWidget {
  const NextDeliveryLine({super.key, required this.iso});

  /// "2026-10-14".
  final String iso;

  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(iso);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        key: const Key('next-delivery'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: WmColors.greenTint, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          const Icon(Icons.local_shipping_outlined, size: 26, color: WmColors.greenDeep),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Next delivery:', style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: ' ${date == null ? iso : longDay(date)}'),
              ]),
              style: WmLook.body.copyWith(color: WmColors.greenDeep),
            ),
          ),
        ]),
      ),
    );
  }
}
