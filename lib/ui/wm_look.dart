import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// The look of the main screens (Design 1, 24 Dec 2026): Log in, Home, My
/// Work, History and Profile. The letter sizes, the white card, the picture
/// tile and the row live here, so a size is changed in one place.
abstract final class WmLook {
  static const pageTitle = TextStyle(fontSize: 30, height: 1.15, letterSpacing: 0, fontWeight: FontWeight.w800, color: WmColors.text);
  static const sectionTitle = TextStyle(fontSize: 21, height: 1.2, letterSpacing: 0, fontWeight: FontWeight.w800, color: WmColors.text);
  static const cardTitle = TextStyle(fontSize: 20, height: 1.25, letterSpacing: 0, fontWeight: FontWeight.w800, color: WmColors.text);
  static const body = TextStyle(fontSize: 17, height: 1.35, letterSpacing: 0, color: WmColors.text);
  static const small = TextStyle(fontSize: 15, height: 1.3, letterSpacing: 0, color: WmColors.textSoft);

  static const cardRadius = BorderRadius.all(Radius.circular(20));
}

/// A white card with 20 px corners. [borderColor] marks one that needs the
/// worker (red); [onTap] makes the whole card a button.
class WmCard extends StatelessWidget {
  const WmCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.borderColor});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: WmLook.cardRadius,
          side: BorderSide(color: borderColor ?? WmColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          child: SizedBox(width: double.infinity, child: Padding(padding: padding, child: child)),
        ),
      );
}

/// A soft-coloured rounded square with an icon in it.
class WmIconTile extends StatelessWidget {
  const WmIconTile(this.icon, {super.key, this.size = 44, this.bg = WmColors.greenTint, this.fg = WmColors.green});

  final IconData icon;
  final double size;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * .32)),
        child: Icon(icon, color: fg, size: size * .52),
      );
}

/// One line of a list inside a [WmCard]: a picture tile, a name, a small line
/// under it, and at the right [trailing] or, when it opens something, a chevron.
class WmRow extends StatelessWidget {
  const WmRow({super.key, required this.icon, required this.title, this.subtitle, this.trailing, this.onTap});

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final trailing = this.trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right, size: 24, color: WmColors.textMuted));
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            WmIconTile(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: WmLook.body.copyWith(fontWeight: FontWeight.w700, height: 1.25)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle, style: WmLook.small),
                ],
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 10), trailing],
          ]),
        ),
      ),
    );
  }
}

/// A small rounded word: "New", "Working", "9h 15m".
class WmPill extends StatelessWidget {
  const WmPill(this.text, {super.key, required this.bg, required this.ink});
  const WmPill.green(this.text, {super.key})
      : bg = WmColors.greenTint,
        ink = WmColors.green;
  const WmPill.brown(this.text, {super.key})
      : bg = WmColors.brownTint,
        ink = WmColors.brownDeep;
  const WmPill.red(this.text, {super.key})
      : bg = WmColors.dangerTint,
        ink = WmColors.danger;

  final String text;
  final Color bg;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: WmLook.small.copyWith(height: 1.2, fontWeight: FontWeight.w700, color: ink)),
      );
}

/// A soft box with a picture and a line or two: what happens next, or why
/// something cannot be shown.
class WmNote extends StatelessWidget {
  const WmNote({super.key, required this.icon, required this.bg, required this.ink, required this.child});

  final IconData icon;
  final Color bg;
  final Color ink;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Icon(icon, size: 24, color: ink),
          const SizedBox(width: 10),
          Expanded(child: DefaultTextStyle.merge(style: WmLook.small.copyWith(fontSize: 16, color: ink), child: child)),
        ]),
      );
}

/// The name of a part of a page ("Things to do"), with an optional button or
/// count at its right.
class WmSectionTitle extends StatelessWidget {
  const WmSectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 30),
        child: Row(children: [
          Expanded(child: Text(text, style: WmLook.sectionTitle)),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ]),
      );
}

/// How far letters may grow so that the longest of [names] still fits [width]
/// on one line. Draw [style] as wide as the names ever get (their bold form).
double lettersThatFit(Iterable<String> names, TextStyle style, double width) {
  var widest = 0.0;
  for (final n in names) {
    final p = TextPainter(text: TextSpan(text: n, style: style), textDirection: TextDirection.ltr, maxLines: 1)..layout();
    widest = math.max(widest, p.width);
    p.dispose();
  }
  return widest == 0 ? 1 : width / widest;
}

/// Equal columns side by side, each holding one of [names] on one line. With
/// big letters they grow together, only as far as the longest name fits: none
/// is cut, and none is smaller than its neighbour.
class WmNameColumns extends StatelessWidget {
  const WmNameColumns({super.key, required this.names, required this.style, required this.builder, this.gap = 0, this.inset = 0});

  final List<String> names;

  /// The names' boldest look, to measure with.
  final TextStyle style;
  final Widget Function(int index) builder;

  /// Between two columns.
  final double gap;

  /// Kept free at each side of a name, inside its column.
  final double inset;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final width = (box.maxWidth - gap * (names.length - 1)) / names.length - 2 * inset;
          return MediaQuery.withClampedTextScaling(
            // A hair under, so rounding never makes a name wrap.
            maxScaleFactor: lettersThatFit(names, DefaultTextStyle.of(context).style.merge(style), width) * .99,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < names.length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(child: builder(i)),
              ],
            ]),
          );
        },
      );
}
