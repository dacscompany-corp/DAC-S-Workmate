import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/ui/wm_build_art.dart';
import 'package:workmate/ui/wm_look.dart';
import 'package:workmate/ui/wm_nav_bar.dart';

import 'small_phone.dart';

void main() {
  setUpAll(loadAppFonts);

  Widget page(Widget child) => MaterialApp(
        theme: workMateTheme(),
        home: Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: [child])),
      );

  /// How many house parts [painter] draws in each colour.
  Map<int, int> parts(CustomPainter painter) {
    final canvas = TestRecordingCanvas();
    painter.paint(canvas, const Size(82, 82));
    final out = <int, int>{};
    for (final i in canvas.invocations) {
      if (i.invocation.memberName != #drawPath) continue;
      final color = (i.invocation.positionalArguments[1] as Paint).color.toARGB32();
      out[color] = (out[color] ?? 0) + 1;
    }
    return out;
  }

  test('the house of five parts: one lit part for each day', () {
    final green = WmColors.green.toARGB32(), grey = WmColors.border.toARGB32();
    expect(parts(const HousePartsPainter(lit: 0)), {grey: 5});
    expect(parts(const HousePartsPainter(lit: 3)), {grey: 2, green: 3});
    expect(parts(const HousePartsPainter(lit: 5)), {green: 5});
    expect(parts(const HousePartsPainter(lit: 9)), {green: 5}, reason: 'never more than the house has');
  });

  testWidgets('a row: title, small line, a chevron only when it opens something', (tester) async {
    var taps = 0;
    await tester.pumpWidget(page(Column(children: [
      WmRow(key: const Key('open'), icon: Icons.build_outlined, title: 'My tools', subtitle: '3 tools', onTap: () => taps++),
      const WmRow(key: Key('plain'), icon: Icons.mail_outline, title: 'Email for log in', subtitle: 'juan@email.com'),
      WmRow(key: const Key('own'), icon: Icons.notifications_none, title: 'Phone alerts', trailing: const Text('On'), onTap: () {}),
    ])));
    Finder inRow(String key, Finder f) => find.descendant(of: find.byKey(Key(key)), matching: f);
    expect(inRow('open', find.byIcon(Icons.chevron_right)), findsOneWidget);
    expect(inRow('plain', find.byIcon(Icons.chevron_right)), findsNothing);
    expect(inRow('own', find.byIcon(Icons.chevron_right)), findsNothing);
    expect(inRow('own', find.text('On')), findsOneWidget);
    await tester.tap(find.byKey(const Key('open')));
    expect(taps, 1);
    expect(tester.getSize(find.byKey(const Key('open'))).height, greaterThanOrEqualTo(44));
  });

  testWidgets('a row with a long title wraps on a small phone and stays whole', (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(page(WmCard(
      padding: EdgeInsets.zero,
      child: WmRow(
        icon: Icons.description_outlined,
        title: 'My agreements and every paper the office asked me to read',
        subtitle: 'averylongemailaddressofaworker@somecompany.com.ph',
        trailing: const Text('Tap to turn on'),
        onTap: () {},
      ),
    )));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a card is white, 20 px corners, and reports a tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(page(WmCard(key: const Key('c'), onTap: () => taps++, borderColor: WmColors.danger, child: const Text('Hello'))));
    final material = tester.widget<Material>(find.descendant(of: find.byKey(const Key('c')), matching: find.byType(Material)).first);
    expect(material.color, Colors.white);
    final shape = material.shape! as RoundedRectangleBorder;
    expect([shape.borderRadius, shape.side.color], [BorderRadius.circular(20), WmColors.danger]);
    await tester.tap(find.text('Hello'));
    expect(taps, 1);
  });

  testWidgets('five tabs on a small phone: every name whole, on one line, inside its own tab', (tester) async {
    useSmallPhone(tester);
    const names = ['Home', 'My Work', 'Requests', 'History', 'Profile'];
    for (var chosen = 0; chosen < 5; chosen++) {
      await tester.pumpWidget(MaterialApp(
        theme: workMateTheme(),
        home: Scaffold(
          bottomNavigationBar: WmNavBar(
            selectedIndex: chosen,
            onDestinationSelected: (_) {},
            destinations: [for (final n in names) NavigationDestination(icon: const Icon(Icons.home_outlined), label: n)],
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final n in names) {
        final p = tester.renderObject<RenderParagraph>(find.text(n));
        final lines = {for (final b in p.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: n.length))) b.top.round()};
        expect(lines.length, 1, reason: '$n is on one line');
        expect(tester.getSize(find.text(n)).width, lessThanOrEqualTo(72), reason: '$n stays inside its tab');
      }
    }
  });

  testWidgets("the buyer's four tabs fit the small phone too", (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Scaffold(
        bottomNavigationBar: WmNavBar(selectedIndex: 1, onDestinationSelected: (_) {}, destinations: const [
          NavigationDestination(icon: Icon(Icons.shopping_cart_outlined), label: 'Shopping list'),
          NavigationDestination(icon: Icon(Icons.receipt_long), label: 'My purchases'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Stock'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
        ]),
      ),
    ));
    expect(tester.takeException(), isNull);
    for (final n in ['Shopping list', 'My purchases']) {
      expect(tester.getBottomLeft(find.text(n)).dy, lessThanOrEqualTo(640), reason: '$n is not cut off');
      expect(tester.getSize(find.text(n)).width, lessThanOrEqualTo(90));
    }
  });
}
