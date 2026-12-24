import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth/login_failure.dart';
import 'theme.dart';
import 'wm_build_art.dart';
import 'wm_look.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onSignIn, this.initialNotice});

  /// Returns the failure to show, or null when signed in.
  final Future<LoginFailure?> Function(String email, String password) onSignIn;
  final LoginFailure? initialNotice;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _show = false;
  bool _busy = false;
  LoginFailure? _failure;

  @override
  void initState() {
    super.initState();
    _failure = widget.initialNotice;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    final failure = await widget.onSignIn(_email.text, _password.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final failure = _failure;
    final wrongPassword = failure == LoginFailure.wrongCredentials;
    // The green top gives its room away while the worker types or has a notice to read.
    final small = failure != null || MediaQuery.viewInsetsOf(context).bottom > 0;
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: ListView(padding: EdgeInsets.zero, children: [
          _GreenTop(small: small, height: top + (small ? 132 : math.min(300, MediaQuery.sizeOf(context).height * .36))),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Log in', style: WmLook.pageTitle),
                const SizedBox(height: 16),
                const Text('Email from the office', style: _label),
                const SizedBox(height: 7),
                TextField(
                  key: const Key('email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  style: _typed,
                  decoration: _box(),
                ),
                const SizedBox(height: 16),
                const Text('Password', style: _label),
                const SizedBox(height: 7),
                TextField(
                  key: const Key('password'),
                  controller: _password,
                  obscureText: !_show,
                  style: _typed,
                  decoration: _box(wrong: wrongPassword).copyWith(
                    suffixIcon: Padding(
                      padding: const EdgeInsets.all(7),
                      child: TextButton(
                        onPressed: () => setState(() => _show = !_show),
                        style: TextButton.styleFrom(
                          backgroundColor: WmColors.greenTint,
                          foregroundColor: WmColors.green,
                          minimumSize: const Size(76, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          textStyle: const TextStyle(fontFamily: 'Barlow', fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                        child: Text(_show ? 'Hide' : 'Show'),
                      ),
                    ),
                  ),
                ),
                if (failure != null) ...[
                  const SizedBox(height: 16),
                  _Notice(failure: failure, tip: wrongPassword ? 'Tap Show to see what you typed.' : null),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  key: const Key('log-in'),
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(62),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    textStyle: const TextStyle(fontFamily: 'Barlow', fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  child: _busy
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                      : const Text('Log in'),
                ),
                const SizedBox(height: 18),
                Padding(
                  // Narrower than the page, so the last line is never one lone word.
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Text('No account? Forgot your password? Call the office.',
                      textAlign: TextAlign.center, style: WmLook.body.copyWith(color: WmColors.textSoft)),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

const _label = TextStyle(fontSize: 17, height: 1.25, letterSpacing: 0, fontWeight: FontWeight.w700, color: WmColors.text);
const _typed = TextStyle(fontSize: 19, letterSpacing: 0, fontWeight: FontWeight.w600, color: WmColors.text);

InputDecoration _box({bool wrong = false}) {
  OutlineInputBorder line(Color color) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: color, width: 2));
  return InputDecoration(
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
    enabledBorder: line(wrong ? WmColors.danger : WmColors.textFaint),
    focusedBorder: line(wrong ? WmColors.danger : WmColors.green),
  );
}

/// The green top with the house. The tall one stands the house on the edge of
/// the page with the name inside it; the small one puts them side by side.
/// It is a picture, so its letters do not follow the phone's letter size.
class _GreenTop extends StatelessWidget {
  const _GreenTop({required this.small, required this.height});
  final bool small;
  final double height;

  static const _company = 'Dacs Building Design Services';

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    TextStyle letters(double size, FontWeight weight, Color color) =>
        TextStyle(fontSize: size, height: 1.1, fontWeight: weight, color: color);
    final room = height - top;
    final house = room * .84;
    return MediaQuery.withNoTextScaling(
      child: Container(
        height: height,
        color: WmColors.green,
        padding: EdgeInsets.only(top: top),
        child: small
            ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const CustomPaint(painter: HouseMarkPainter(), size: Size(76, 76)),
                const SizedBox(width: 14),
                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('WorkMate', style: letters(26, FontWeight.w800, Colors.white)),
                  const SizedBox(height: 4),
                  Text(_company, style: letters(14, FontWeight.w600, WmArtColors.mint)),
                ]),
              ])
            : Stack(clipBehavior: Clip.hardEdge, alignment: Alignment.topCenter, children: [
                Positioned(top: 14, child: Text(_company, style: letters(16, FontWeight.w600, WmArtColors.mint))),
                Positioned(
                  bottom: -house * .1,
                  child: CustomPaint(painter: const HouseMarkPainter(), size: Size(house, house)),
                ),
                Positioned(bottom: house * .33, child: Text('WorkMate', style: letters(house * .118, FontWeight.w800, Colors.white))),
              ]),
      ),
    );
  }
}

/// Why log in failed, in both languages, with an optional [tip] in black.
class _Notice extends StatelessWidget {
  const _Notice({required this.failure, this.tip});
  final LoginFailure failure;
  final String? tip;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: WmColors.dangerTint,
          border: Border.all(color: WmColors.dangerBorder),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.warning_amber_rounded, color: WmColors.danger, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(failure.english, style: _label.copyWith(color: WmColors.danger)),
              const SizedBox(height: 3),
              Text(failure.tagalog, style: WmLook.small.copyWith(color: WmColors.danger)),
              if (tip case final tip?) ...[
                const SizedBox(height: 6),
                Text(tip, style: WmLook.small.copyWith(color: WmColors.text)),
              ],
            ]),
          ),
        ]),
      );
}
