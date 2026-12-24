import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/auth/login_failure.dart';
import 'package:workmate/ui/login_screen.dart';
import 'package:workmate/ui/theme.dart';

import 'small_phone.dart';

void main() {
  setUpAll(loadAppFonts);

  const logIn = Key('log-in');

  Widget app({Future<LoginFailure?> Function(String, String)? onSignIn, LoginFailure? notice}) =>
      MaterialApp(theme: workMateTheme(), home: LoginScreen(onSignIn: onSignIn ?? (_, _) async => null, initialNotice: notice));

  testWidgets('a small phone with the keyboard open: Log in can be reached and pressed', (tester) async {
    useSmallPhone(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    var asked = 0;
    await tester.pumpWidget(app(onSignIn: (_, _) async {
      asked++;
      return LoginFailure.wrongCredentials;
    }));
    await tester.enterText(find.byKey(const Key('password')), 'x');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(logIn));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.byKey(logIn)).dy, lessThanOrEqualTo(640 - 280), reason: 'above the keyboard');
    await tester.tap(find.byKey(logIn));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('That email and password do not match.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a small phone with a notice: the last line can be read', (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(app(notice: LoginFailure.noWorkMateAccess));
    final last = find.text('No account? Forgot your password? Call the office.');
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(last).dy, lessThanOrEqualTo(640));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a common phone: Log in is on screen without scrolling, 62 high', (tester) async {
    useSmallPhone(tester, size: const Size(360, 800), letters: 1);
    await tester.pumpWidget(app());
    expect(tester.getBottomLeft(find.byKey(logIn)).dy, lessThanOrEqualTo(800));
    expect(tester.getSize(find.byKey(logIn)).height, 62);
  });
}
