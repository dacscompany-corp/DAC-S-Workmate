import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the app's real letters. The test font draws every letter as a full
/// square, so without this a test cannot tell what fits a phone. Call it in
/// setUpAll, in a test file of its own: the letters stay loaded for the file.
Future<void> loadAppFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const files = {
    'Barlow': ['barlow_regular', 'barlow_semibold', 'barlow_bold', 'barlow_extrabold'],
    'IBM Plex Mono': ['ibm_plex_mono_regular', 'ibm_plex_mono_bold'],
  };
  for (final MapEntry(key: family, value: names) in files.entries) {
    final loader = FontLoader(family);
    for (final n in names) {
      loader.addFont(rootBundle.load('assets/fonts/$n.ttf'));
    }
    await loader.load();
  }
}

/// The smallest phone every screen must fit: 360 x 640 with letters at 1.3.
void useSmallPhone(WidgetTester tester, {Size size = const Size(360, 640), double letters = 1.3}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = letters;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
