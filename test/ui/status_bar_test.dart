import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/history/photo_viewer.dart';
import 'package:workmate/purchasing/ui/pay_widgets.dart';
import 'package:workmate/requests/camera/request_camera_screen.dart';
import 'package:workmate/ui/loading_screen.dart';
import 'package:workmate/ui/login_screen.dart';
import 'package:workmate/ui/theme.dart';
import 'package:workmate/ui/wm_build_art.dart';

/// A picture of one dot.
const _dot = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

/// The phone's own clock and signal icons: dark on our light pages, light on
/// the dark ones. Flutter keeps the last colour asked for, so without a rule
/// for the whole app the loading screen's white icons stay on every page.
///
/// Behind them the page shows through (Android's own strip is grey), and the
/// strip under the page has the page's colour (Android's own is black).
void main() {
  const clear = Colors.transparent;
  testWidgets('light pages, dark pages, and back', (tester) async {
    // The camera is not allowed: its page is drawn all the same.
    const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        permissions, (call) async => call.method == 'requestPermissions' ? {for (final p in call.arguments as List) p: 0} : 0);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(permissions, null));

    // As in the app: the frame is built once, the pages change inside it.
    final page = ValueNotifier<Widget>(const SizedBox());
    addTearDown(page.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      builder: withPhoneStrips,
      home: ValueListenableBuilder(valueListenable: page, builder: (_, p, _) => p),
    ));
    Future<void> expectStrips(Widget p, {required Brightness icons, required Color bottom, required String reason}) async {
      page.value = p;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final s = SystemChrome.latestStyle!;
      expect(s.statusBarIconBrightness, icons, reason: reason);
      expect(s.statusBarColor, clear, reason: reason);
      expect(s.systemNavigationBarColor, bottom, reason: reason);
      expect(s.systemNavigationBarIconBrightness, bottom == Colors.white ? Brightness.dark : Brightness.light, reason: reason);
    }

    const home = Scaffold(body: Text('Home'));
    await expectStrips(const LoadingScreen(versionName: '0.26.0'),
        icons: Brightness.light, bottom: WmArtColors.night, reason: 'the loading screen');
    await expectStrips(LoginScreen(onSignIn: (_, _) async => null),
        icons: Brightness.light, bottom: Colors.white, reason: 'Log in, green above and white below');
    await expectStrips(home, icons: Brightness.dark, bottom: Colors.white, reason: 'after Log in');
    await expectStrips(PhotoViewer(image: MemoryImage(Uint8List(0)), heading: 'h', caption: 'c'),
        icons: Brightness.light, bottom: WmColors.viewerBackdrop, reason: 'a photo');
    await expectStrips(home, icons: Brightness.dark, bottom: Colors.white, reason: 'after a photo');
    await expectStrips(Scaffold(appBar: AppBar(title: const Text('My tools'))),
        icons: Brightness.dark, bottom: Colors.white, reason: 'a page with a title bar');
    await expectStrips(const RequestCameraScreen(),
        icons: Brightness.light, bottom: WmColors.previewBackdrop, reason: 'the camera of a request');
    await expectStrips(ReceiptPhotoPage(base64Decode(_dot)),
        icons: Brightness.light, bottom: WmColors.viewerBackdrop, reason: "a receipt's photo");
    await expectStrips(home, icons: Brightness.dark, bottom: Colors.white, reason: "after a receipt's photo");
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
