import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/history/photo_viewer.dart';
import 'package:workmate/ui/loading_screen.dart';
import 'package:workmate/ui/theme.dart';

/// The phone's own clock and signal icons: dark on our light pages, light on
/// the dark ones. Flutter keeps the last colour asked for, so without a rule
/// for the whole app the loading screen's white icons stay on every page.
void main() {
  testWidgets('light pages, dark pages, and back', (tester) async {
    // As in the app: the frame is built once, the pages change inside it.
    final page = ValueNotifier<Widget>(const SizedBox());
    addTearDown(page.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      builder: darkPhoneIcons,
      home: ValueListenableBuilder(valueListenable: page, builder: (_, p, _) => p),
    ));
    Future<Brightness?> iconsOn(WidgetTester tester, Widget p) async {
      page.value = p;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      return SystemChrome.latestStyle?.statusBarIconBrightness;
    }

    expect(await iconsOn(tester, const LoadingScreen(versionName: '0.26.0')), Brightness.light);
    expect(await iconsOn(tester, const Scaffold(body: Text('Home'))), Brightness.dark, reason: 'after the loading screen');
    expect(await iconsOn(tester, PhotoViewer(image: MemoryImage(Uint8List(0)), heading: 'h', caption: 'c')), Brightness.light);
    expect(await iconsOn(tester, const Scaffold(body: Text('Home'))), Brightness.dark);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
