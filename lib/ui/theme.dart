import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

/// Colours and type from DACS Attendance (ui/theme/Color.kt), so the two
/// apps look like one company while workers switch over.
class WmColors {
  static const green = Color(0xFF1A5C3A);
  static const greenTint = Color(0xFFEAF2EC);
  static const brown = Color(0xFF7C5E2A);
  static const brownTint = Color(0xFFF5EFE3);
  static const danger = Color(0xFFC0392B);
  static const dangerBorder = Color(0xFFF2DFDC);
  static const dangerTint = Color(0xFFFDF5F4);
  static const canvas = Color(0xFFF6F7F4);
  static const field = Color(0xFFF4F5F1);
  static const border = Color(0xFFE6E7E1);
  static const hairline = Color(0xFFF0F0EB);
  static const text = Color(0xFF1B1B19);
  static const textSecondary = Color(0xFF3A3A37);
  static const textMuted = Color(0xFF7A7A75);

  /// Quiet text on the main screens (Design 1): darker than [textMuted], so it
  /// can be read outdoors.
  static const textSoft = Color(0xFF565A52);
  static const textMeta = Color(0xFF8A8A86);
  static const inert = Color(0xFFEDEDE8);

  // Attendance (DACS Attendance ui/theme/Color.kt).
  static const greenDeep = Color(0xFF12482D);
  static const greenPressed = Color(0xFF134428);
  static const greenBorder = Color(0xFFCBE0D2);
  static const brownLight = Color(0xFF8A6A2F);
  static const brownDeep = Color(0xFF6B4F22);
  static const textDisabled = Color(0xFFA6A6A1);
  static const textFaint = Color(0xFFC9C9C4);
  static const vacant = Color(0xFFF0F0EB);
  static const previewBackdrop = Color(0xFF131513);
  static const viewerBackdrop = Color(0xFF0F110F);
}

ThemeData workMateTheme() => ThemeData(
      useMaterial3: true,
      fontFamily: 'Barlow',
      scaffoldBackgroundColor: WmColors.canvas,
      colorScheme: ColorScheme.fromSeed(seedColor: WmColors.green, primary: WmColors.green, surface: WmColors.canvas),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: WmColors.field,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: WmColors.border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: WmColors.border)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: WmColors.green,
          minimumSize: const Size.fromHeight(58),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontFamily: 'Barlow', fontWeight: FontWeight.w800, fontSize: 16),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 72,
        indicatorColor: WmColors.green,
        indicatorShape: const StadiumBorder(),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final on = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'Barlow',
            fontSize: 13,
            letterSpacing: 0,
            fontWeight: on ? FontWeight.w800 : FontWeight.w600,
            color: on ? WmColors.green : WmColors.textSoft,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(size: 24, color: states.contains(WidgetState.selected) ? Colors.white : WmColors.textSoft),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: WmColors.text,
        contentTextStyle: const TextStyle(fontFamily: 'Barlow', color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        elevation: 6,
      ),
    );

const monoLabel = TextStyle(fontFamily: 'IBM Plex Mono', fontWeight: FontWeight.w700, fontSize: 12, letterSpacing: 1.2, color: WmColors.textMeta);

/// The two strips the phone draws around a page. Above: its clock and signal
/// icons, over the page's own colour (left alone, Android puts grey there).
/// Below: its home bar, over [bottom], the colour the page ends in (left alone,
/// black). [dark] is a page with a dark top: the icons are light.
SystemUiOverlayStyle phoneStrips({bool dark = false, Color bottom = Colors.white}) {
  final icons = dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
  return icons.copyWith(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: bottom,
    systemNavigationBarIconBrightness:
        ThemeData.estimateBrightnessForColor(bottom) == Brightness.dark ? Brightness.light : Brightness.dark,
  );
}

/// The app's frame ([MaterialApp.builder]): the strips of our light pages. A
/// page with a dark top asks for its own. Flutter keeps the last ones asked for,
/// so without this the loading screen's would stay on every page after it.
Widget withPhoneStrips(BuildContext context, Widget? child) =>
    AnnotatedRegion<SystemUiOverlayStyle>(value: phoneStrips(), child: child!);
