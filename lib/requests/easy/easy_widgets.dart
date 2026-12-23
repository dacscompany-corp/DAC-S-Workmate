/// The pieces every Easy Requests screen shares (spec §6, §7): big stepper,
/// pills, the 4-part bar, the basket bar, type tiles, cards and choice rows.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/theme.dart';
import '../domain/quantity.dart';
import 'easy_copy.dart';
import 'easy_status.dart';
import 'type_tiles.dart';

/// Fill and text colour of a tone, as the pills and the bar draw it.
({Color bg, Color fg}) easyToneColors(EasyTone tone) => switch (tone) {
      EasyTone.green => (bg: WmColors.greenTint, fg: WmColors.green),
      EasyTone.brown => (bg: WmColors.brownTint, fg: WmColors.brown),
      EasyTone.red => (bg: WmColors.dangerTint, fg: WmColors.danger),
      EasyTone.grey => (bg: WmColors.inert, fg: WmColors.textMuted),
    };

/// A white card: 20 px corners, a soft shadow, no hard border (§7).
class EasyCard extends StatelessWidget {
  const EasyCard(this.child, {super.key, this.padding = const EdgeInsets.all(16), this.onTap});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}

/// A rounded pill: "Problem", "Received", "Urgent".
class EasyPill extends StatelessWidget {
  const EasyPill(this.text, this.tone, {super.key});

  final String text;
  final EasyTone tone;

  @override
  Widget build(BuildContext context) {
    final c = easyToneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c.fg)),
    );
  }
}

/// The 4-part progress bar of a sent request: [parts] of 4 filled in [tone].
class EasyBar4 extends StatelessWidget {
  const EasyBar4(this.parts, this.tone, {super.key});

  final int parts;
  final EasyTone tone;

  @override
  Widget build(BuildContext context) {
    final fill = switch (tone) {
      EasyTone.green => WmColors.green,
      EasyTone.brown => WmColors.brownLight,
      EasyTone.red => WmColors.danger,
      EasyTone.grey => WmColors.textFaint,
    };
    return Row(children: [
      for (var i = 0; i < 4; i++) ...[
        if (i > 0) const SizedBox(width: 4),
        Expanded(
          child: Container(
            height: 6,
            decoration: BoxDecoration(color: i < parts ? fill : WmColors.inert, borderRadius: BorderRadius.circular(3)),
          ),
        ),
      ],
    ]);
  }
}

/// The dark green bar above the bottom bar while the basket has items (§6.1).
/// How far above the bottom of the Easy home a toast must float to clear its
/// basket bar (the bar's 64 px, with the padding the home gives it).
const basketBarLift = 84.0;

class BasketBar extends StatelessWidget {
  const BasketBar(this.count, this.onView, {super.key});

  final int count;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('easy-basket-bar'),
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
        decoration: BoxDecoration(
          color: WmColors.greenDeep,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Row(children: [
          const Icon(Icons.shopping_basket_outlined, color: Colors.white, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Text(easyBasketCount(count), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('easy-basket-view'),
            onPressed: onView,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: WmColors.greenDeep,
              minimumSize: const Size(88, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text(easyView, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}

IconData _iconOf(TileIcon icon) => switch (icon) {
      TileIcon.bag => Icons.shopping_bag_outlined,
      TileIcon.bars => Icons.reorder,
      TileIcon.plank => Icons.layers_outlined,
      TileIcon.screw => Icons.hardware_outlined,
      TileIcon.pipe => Icons.plumbing_outlined,
      TileIcon.bolt => Icons.bolt_outlined,
      TileIcon.roof => Icons.roofing_outlined,
      TileIcon.brush => Icons.format_paint_outlined,
      TileIcon.box => Icons.inventory_2_outlined,
      TileIcon.wrench => Icons.build_outlined,
      TileIcon.basket => Icons.shopping_basket_outlined,
      TileIcon.kitchen => Icons.countertops_outlined,
      TileIcon.hanger => Icons.checkroom_outlined,
      TileIcon.panels => Icons.view_week_outlined,
      TileIcon.bath => Icons.bathtub_outlined,
      TileIcon.slidingDoor => Icons.door_sliding_outlined,
      TileIcon.door => Icons.door_front_door_outlined,
      TileIcon.drawer => Icons.dns_outlined,
      TileIcon.lock => Icons.lock_outlined,
      TileIcon.handle => Icons.sensor_door_outlined,
      TileIcon.edge => Icons.border_style_outlined,
      TileIcon.lamp => Icons.lightbulb_outlined,
      TileIcon.floor => Icons.grid_on_outlined,
      TileIcon.bed => Icons.bed_outlined,
      TileIcon.desk => Icons.desk_outlined,
      TileIcon.sofa => Icons.chair_outlined,
      TileIcon.joint => Icons.extension_outlined,
      TileIcon.device => Icons.precision_manufacturing_outlined,
      TileIcon.more => Icons.apps_outlined,
    };

/// A soft-coloured rounded square with the type's icon.
class PictureTile extends StatelessWidget {
  const PictureTile(this.icon, {super.key, this.size = 52});

  final TileIcon icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = tileColors(icon);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(size * .32)),
      child: Icon(_iconOf(icon), color: c.fg, size: size * .5),
    );
  }
}

/// One type tile of "What do you need?": the picture and its name under it.
class TypeTileButton extends StatelessWidget {
  TypeTileButton(TypeTile tile, VoidCallback onTap) : this._(tile.tools ? 'tools' : tile.categoryKey!, tile.label, tile.icon, onTap);

  /// The last place of a long list of types: shows the rest, or hides it again.
  TypeTileButton.more({required bool open, required VoidCallback onTap}) : this._('more', open ? easyFewerTypes : easyMoreTypes, TileIcon.more, onTap);

  TypeTileButton._(String id, this.label, this.icon, this.onTap) : super(key: Key('easy-tile-$id'));

  final String label;
  final TileIcon icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 96, minWidth: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              PictureTile(icon, size: 64),
              const SizedBox(height: 6),
              _TileName(label),
            ]),
          ),
        ),
      );
}

/// A tile's name, whole. On a narrow phone or with big letters it is drawn just
/// small enough for its longest word to stay on one line ("Accessories").
class _TileName extends StatelessWidget {
  const _TileName(this.name);

  final String name;

  static const _style = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.15, color: WmColors.textSecondary);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final style = DefaultTextStyle.of(context).style.merge(_style);
        final scaler = MediaQuery.textScalerOf(context);
        var longest = 0.0;
        for (final word in name.split(RegExp(r'\s+'))) {
          final p = TextPainter(text: TextSpan(text: word, style: style), textDirection: TextDirection.ltr, textScaler: scaler)..layout();
          if (p.width > longest) longest = p.width;
          p.dispose();
        }
        final fit = longest < box.maxWidth ? 1.0 : (box.maxWidth - 1) / longest;
        return Text(
          name,
          textAlign: TextAlign.center,
          style: style.copyWith(fontSize: style.fontSize! * fit, letterSpacing: (style.letterSpacing ?? 0) * fit),
        );
      });
}

/// "How many?": a big −, the amount (typed or stepped) with its unit, a big +.
/// − is off at 1 or less and when the text is not an amount; from between 1 and
/// 2 it goes to exactly 1 ("1.5" → "1"), otherwise it takes 1 off ("2.5" → "1.5");
/// + adds 1 and keeps the decimals ("2.5" → "3.5"). What it reports is always plain digits, so the
/// server can read it.
class BigStepper extends StatefulWidget {
  const BigStepper({super.key, required this.text, required this.unit, required this.onChanged, this.onBin});

  final String text;
  final String unit;
  final ValueChanged<String> onChanged;

  /// When set, − at 1 (or less) becomes a bin that calls this instead (the
  /// basket's remove, C12).
  final VoidCallback? onBin;

  @override
  State<BigStepper> createState() => _BigStepperState();
}

class _BigStepperState extends State<BigStepper> {
  late final _field = TextEditingController(text: widget.text);

  @override
  void didUpdateWidget(BigStepper old) {
    super.didUpdateWidget(old);
    // Stepped from outside the field: show it. What was just typed stays as typed.
    if (widget.text != _field.text) _field.text = widget.text;
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  double? get _value => parseQuantity(widget.text);

  String _plain(double v) => formatQuantity(v).replaceAll(',', '');

  void _step(double by) {
    final v = _value;
    if (v == null) return;
    // − never goes below 1 (§6.5): from 1.5 it lands on 1, not 0.5.
    widget.onChanged(_plain(by < 0 && v - 1 < 1 ? 1 : v + by));
  }

  @override
  Widget build(BuildContext context) {
    final v = _value;
    final canMinus = v != null && v > 1;
    final canPlus = v != null && v + 1 <= maxQuantity;
    final bin = widget.onBin != null && v != null && v <= 1;
    return Row(children: [
      if (bin)
        _StepButton(key: const Key('easy-stepper-bin'), icon: Icons.delete_outline, label: easyRemove, caption: easyRemove, danger: true, onTap: widget.onBin)
      else
        _StepButton(key: const Key('easy-stepper-minus'), icon: Icons.remove, label: easyLess, onTap: canMinus ? () => _step(-1) : null),
      const SizedBox(width: 12),
      Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            key: const Key('easy-stepper-field'),
            controller: _field,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
            decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 12)),
            onChanged: widget.onChanged,
          ),
          if (widget.unit.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(widget.unit, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WmColors.textMuted)),
            ),
        ]),
      ),
      const SizedBox(width: 12),
      _StepButton(key: const Key('easy-stepper-plus'), icon: Icons.add, label: easyMore, onTap: canPlus ? () => _step(1) : null),
    ]);
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({super.key, required this.icon, required this.label, required this.onTap, this.caption, this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  /// A word under the icon (the bin says Remove).
  final String? caption;
  final bool danger;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        child: Material(
          color: onTap == null ? WmColors.inert : (danger ? WmColors.dangerTint : WmColors.green),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: SizedBox(
              width: 64,
              height: 64,
              child: caption == null
                  ? Icon(icon, size: 32, color: onTap == null ? WmColors.textDisabled : Colors.white)
                  : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(icon, size: 26, color: WmColors.danger),
                      Text(caption!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: WmColors.danger)),
                    ]),
            ),
          ),
        ),
      );
}

/// One choice of an [EasySwitch].
class EasyOption {
  const EasyOption(this.label, this.key, {this.color = WmColors.green});

  final String label;
  final Key key;

  /// The fill when chosen (Urgent is red).
  final Color color;
}

/// A switch of two or three big choices on a grey track; the chosen one is filled.
class EasySwitch extends StatelessWidget {
  const EasySwitch({super.key, required this.options, required this.selected, required this.onChanged});

  final List<EasyOption> options;
  final int? selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: WmColors.inert, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                button: true,
                selected: selected == i,
                child: Material(
                  key: options[i].key,
                  color: selected == i ? options[i].color : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onChanged(i),
                    child: SizedBox(
                      height: 52,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            options[i].label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: selected == i ? Colors.white : WmColors.textSecondary),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ]),
      );
}

/// A rounded choice (a unit, a day, a scope, a member): 48 px tall.
class EasyChoice extends StatelessWidget {
  const EasyChoice(this.label, {super.key, required this.selected, required this.onTap, this.color = WmColors.green});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? color : Colors.white,
          shape: StadiumBorder(side: BorderSide(color: selected ? color : WmColors.border, width: 1.5)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Center(
                  widthFactor: 1,
                  child: Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: selected ? Colors.white : WmColors.textSecondary)),
                ),
              ),
            ),
          ),
        ),
      );
}

/// The four buttons over My requests, each with how many it shows. All of them
/// are always on the page, so none is only a swipe away (§7).
class EasyFilterBar extends StatelessWidget {
  const EasyFilterBar({super.key, required this.counts, required this.selected, required this.onTap});

  final Map<EasyFilter, int> counts;
  final EasyFilter selected;
  final ValueChanged<EasyFilter> onTap;

  static const _labels = {
    EasyFilter.all: easyFilterAll,
    EasyFilter.notSent: easyFilterNotSent,
    EasyFilter.sent: easyFilterSent,
    EasyFilter.cancelled: easyFilterCancelled,
  };

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, f) in EasyFilter.values.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _button(f)),
          ],
        ]),
      );

  Widget _button(EasyFilter f) {
    final on = f == selected;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        key: Key('easy-filter-${f.name}'),
        color: on ? WmColors.green : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: on ? WmColors.green : WmColors.border, width: 1.5)),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onTap(f),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('${counts[f] ?? 0}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.15, color: on ? Colors.white : WmColors.text)),
              // One line at any letter size.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_labels[f]!, maxLines: 1, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: on ? Colors.white : WmColors.textSecondary)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A section title inside a sheet: "How many?".
class EasyHeading extends StatelessWidget {
  const EasyHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WmColors.text)),
      );
}

/// The red line naming what is missing.
class EasyMissing extends StatelessWidget {
  const EasyMissing(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WmColors.danger)),
      );
}

/// The office's size text in two: what a worker reads ("400mm, Iron Gray") and
/// the supplier's code after it ("Code MIR.GSB-2.CDL-400"). Either can be ''.
({String size, String code}) easySplitSpec(String spec) {
  final s = spec.trim();
  final code = RegExp(r'(?:^|,\s*)(Code\s+\S.*)$').firstMatch(s);
  return code == null ? (size: s, code: '') : (size: s.substring(0, code.start).trim(), code: code[1]!);
}

/// An item under its name: its size and unit ("Tool" after them for a tool),
/// then the supplier's code, small. Some items differ only by that code.
class EasyItemLines extends StatelessWidget {
  const EasyItemLines(this.spec, this.unit, {super.key, required this.tool});

  final String spec;
  final String unit;
  final bool tool;

  @override
  Widget build(BuildContext context) {
    final (:size, :code) = easySplitSpec(spec);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        [if (size.isNotEmpty) size, unit].join(' · ') + (tool ? easyToolSuffix : ''),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: WmColors.textSecondary),
      ),
      if (code.isNotEmpty) Text(code, style: const TextStyle(fontSize: 13, color: WmColors.textMuted)),
    ]);
  }
}

/// The same under a sheet's title, the code on its own line.
String easySheetSub(String spec, List<String> more) {
  final (:size, :code) = easySplitSpec(spec);
  final first = [if (size.isNotEmpty) size, ...more].join(' · ');
  return [if (first.isNotEmpty) first, if (code.isNotEmpty) code].join('\n');
}

/// A big outlined action with an icon and its word (Add photo, Remove).
class EasyAction extends StatelessWidget {
  const EasyAction({super.key, required this.icon, required this.label, required this.onTap, this.color = WmColors.green});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fg = onTap == null ? WmColors.textDisabled : color;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: onTap == null ? WmColors.border : color.withValues(alpha: .35), width: 1.5)),
      child: InkWell(
        customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 24, color: fg),
              const SizedBox(width: 8),
              Flexible(child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: fg))),
            ]),
          ),
        ),
      ),
    );
  }
}
