import 'package:flutter/material.dart';

import '../ui/wm_look.dart';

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

/// The shortcuts that are shown sit two to a row, in order, as white cards
/// with a picture over a name; a null tile (its feature is off) closes up. No
/// tile at all shows nothing.
class ShortcutRow extends StatelessWidget {
  const ShortcutRow({super.key, required this.tiles});

  final List<ShortcutTile?> tiles;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final shown = [for (final t in tiles) ?t];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(children: [
        for (var i = 0; i < shown.length; i += 2) ...[
          if (i > 0) const SizedBox(height: _gap),
          // Two cards of one row are as tall as the longer name needs.
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _Tile(tile: shown[i])),
              const SizedBox(width: _gap),
              Expanded(child: i + 1 < shown.length ? _Tile(tile: shown[i + 1]) : const SizedBox.shrink()),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.tile});

  final ShortcutTile tile;

  @override
  Widget build(BuildContext context) => WmCard(
        key: Key('shortcut-${tile.id}'),
        padding: const EdgeInsets.all(14),
        onTap: tile.onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          WmIconTile(tile.icon),
          const SizedBox(height: 10),
          Text(tile.label, style: WmLook.body.copyWith(fontWeight: FontWeight.w700, height: 1.2)),
        ]),
      );
}
