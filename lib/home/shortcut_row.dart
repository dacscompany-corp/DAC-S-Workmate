import 'package:flutter/material.dart';

import '../ui/theme.dart';

/// One Home shortcut (redesign spec §4.7). English only: the Tagalog title
/// stays inside the screen or sheet it opens.
class ShortcutTile {
  const ShortcutTile({required this.id, required this.icon, required this.label, required this.onTap});

  /// The tile's key is 'shortcut-$id'.
  final String id;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// The shortcuts that are shown sit in a two-column grid (gap 10), in order,
/// as 52 px white buttons with a one-line label; a null tile (its feature is
/// off) closes up. No tile at all shows nothing. (Work Readiness R2 design.)
class ShortcutRow extends StatelessWidget {
  const ShortcutRow({super.key, required this.tiles, this.topGap = 20});

  final List<ShortcutTile?> tiles;

  /// 20 under Needs you; 10 under the Team scopes row.
  final double topGap;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final shown = [for (final t in tiles) ?t];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: topGap),
      child: Column(children: [
        for (var i = 0; i < shown.length; i += 2) ...[
          if (i > 0) const SizedBox(height: _gap),
          Row(children: [
            Expanded(child: _Tile(tile: shown[i])),
            const SizedBox(width: _gap),
            Expanded(child: i + 1 < shown.length ? _Tile(tile: shown[i + 1]) : const SizedBox.shrink()),
          ]),
        ],
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.tile});

  final ShortcutTile tile;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: WmColors.border)),
        child: InkWell(
          key: Key('shortcut-${tile.id}'),
          onTap: tile.onTap,
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Icon(tile.icon, size: 22, color: WmColors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(tile.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: WmColors.text)),
                ),
              ]),
            ),
          ),
        ),
      );
}
