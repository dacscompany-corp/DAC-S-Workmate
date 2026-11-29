import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/purchasing/domain/purchase_draft.dart';
import 'package:workmate/purchasing/purchasing_services.dart';
import 'package:workmate/purchasing/record/record_screen.dart';
import 'package:workmate/ui/theme.dart';

import '../../attendance/fakes.dart' show useTallPhone;
import '../domain/early_reason_test.dart' show onHold;
import '../domain/purchase_draft_test.dart' show linked;
import '../purchasing_api_fake.dart';

void main() {
  late FakePurchasingApi api;
  late PurchasingServices services;

  setUp(() {
    api = FakePurchasingApi();
    services = PurchasingServices(api: api, takePhoto: (_) async => 'shot.jpg', pickPhoto: (_) async => 'gallery.jpg');
  });

  Future<void> open(WidgetTester tester, List<DraftPurchaseLine> lines) async {
    useTallPhone(tester);
    await tester.pumpWidget(MaterialApp(
      theme: workMateTheme(),
      home: Builder(
        builder: (context) => Scaffold(body: TextButton(onPressed: () => openRecord(context, services, lines: lines), child: const Text('open'))),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  // The form is a lazy list: bring a target in with the form's own scrollable first.
  Future<void> scrollTo(WidgetTester tester, Finder f, {double step = 200}) async {
    if (f.evaluate().isEmpty) {
      final list = find.descendant(of: find.byKey(const Key('record-form')), matching: find.byType(Scrollable)).first;
      try {
        await tester.scrollUntilVisible(f, step, scrollable: list);
      } on StateError {
        await tester.scrollUntilVisible(f, -step, scrollable: list);
      }
    }
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
  }

  Future<void> fillReceipt(WidgetTester tester) async {
    await scrollTo(tester, find.byKey(const Key('camera-supplier_invoice_url')));
    await tester.tap(find.byKey(const Key('camera-supplier_invoice_url')));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byKey(const Key('receipt-total')));
    await tester.enterText(find.byKey(const Key('receipt-total')), '500');
    await tester.pump();
  }

  testWidgets('an On-hold line asks "Why buy it before {scope} starts?"; a Can-buy-now line asks nothing', (tester) async {
    await open(tester, [onHold(), linked()]);
    expect(find.text('Why buy it before Wall Works starts?'), findsOneWidget);
    expect(find.byKey(const Key('early-reason-1')), findsOneWidget);
    expect(find.byKey(const Key('early-reason-2')), findsNothing);
  });

  testWidgets('a line that has no scope asks "Why buy it before it has a scope?"', (tester) async {
    await open(tester, [onHold(why: 'needs_scope')]);
    expect(find.text('Why buy it before it has a scope?'), findsOneWidget);
  });

  testWidgets('Send is blocked with the bilingual refusal until the reason is filled; then it goes', (tester) async {
    await open(tester, [onHold()]);
    await tester.enterText(find.byKey(const Key('qty-1')), '10');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-1')), '500');
    await tester.pumpAndSettle();
    await fillReceipt(tester);
    await scrollTo(tester, find.byKey(const Key('record-send')));
    await tester.tap(find.byKey(const Key('record-send')));
    await tester.pumpAndSettle();
    expect(api.sent, isEmpty);
    // Over the pinned button, in both languages; and by its field.
    expect(find.textContaining('Add why you are buying it early. · Ilagay kung bakit maagang binibili.', findRichText: true), findsOneWidget);
    await scrollTo(tester, find.byKey(const Key('early-reason-1')));
    expect(find.byKey(const Key('problem-earlyReasonRequired-1')), findsOneWidget);

    await scrollTo(tester, find.byKey(const Key('early-reason-1')));
    await tester.enterText(find.byKey(const Key('early-reason-1')), 'Supplier price ends Friday');
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byKey(const Key('record-send')));
    await tester.tap(find.byKey(const Key('record-send')));
    await tester.pumpAndSettle();
    expect(api.sent.single.lines.single.earlyReason, 'Supplier price ends Friday');
  });

  testWidgets('saving the draft needs no reason: typing is saved as it goes, empty or not', (tester) async {
    await open(tester, [onHold()]);
    await tester.enterText(find.byKey(const Key('qty-1')), '3');
    await tester.pump();
    expect(api.saved.last.lines.single.earlyReason, '');
    await scrollTo(tester, find.byKey(const Key('early-reason-1')));
    await tester.enterText(find.byKey(const Key('early-reason-1')), 'Price ends Friday');
    await tester.pump();
    expect(api.saved.last.lines.single.earlyReason, 'Price ends Friday');
  });
}
