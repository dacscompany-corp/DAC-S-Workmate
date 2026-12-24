import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';
import 'wm_look.dart';

/// The bottom bar (redesign spec §7.1): Flutter's NavigationBar, themed in
/// workMateTheme(), with a thin line on top. Both shells use it.
class WmNavBar extends StatelessWidget {
  const WmNavBar({super.key, required this.selectedIndex, required this.onDestinationSelected, required this.destinations});

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<Widget> destinations;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        key: const Key('wm-nav-bar'),
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: WmColors.border))),
        // Big letters grow only as far as every name still fits its tab on one
        // line: a second line would be cut off at the bottom of the screen.
        child: LayoutBuilder(
          builder: (context, box) => MediaQuery.withClampedTextScaling(
            maxScaleFactor: _roomFor(context, box.maxWidth / destinations.length),
            child: NavigationBar(selectedIndex: selectedIndex, onDestinationSelected: onDestinationSelected, destinations: destinations),
          ),
        ),
      );

  /// How much the names may grow in a tab [width] wide, never under 1.
  double _roomFor(BuildContext context, double width) {
    final style = Theme.of(context).navigationBarTheme.labelTextStyle?.resolve({WidgetState.selected});
    if (style == null) return 1;
    return math.max(1, lettersThatFit([for (final d in destinations.whereType<NavigationDestination>()) d.label], style, width - 4));
  }
}

/// A red count bubble with a white ring at the icon's top right; nothing at 0.
class RingBadge extends StatelessWidget {
  const RingBadge({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return child;
    return Stack(clipBehavior: Clip.none, children: [
      child,
      Positioned(
        top: -7,
        right: -12,
        child: Container(
          key: const Key('ring-badge-bubble'),
          constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: WmColors.danger,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, height: 1)),
        ),
      ),
    ]);
  }
}
