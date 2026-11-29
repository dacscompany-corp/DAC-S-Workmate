import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/purchasing/domain/pur_models.dart';
import 'package:workmate/purchasing/domain/purchase_draft.dart';
import 'package:workmate/scopes/domain/line_scope.dart';

import '../purchasing_fakes.dart';
import 'purchase_draft_test.dart' show draft;

Map<String, dynamic> shopRow({Map<String, dynamic>? scope, bool withScope = true}) => {
      'line_id': 'l1',
      'request_id': 'r1',
      'description': 'Cement',
      'unit': 'bag',
      'work_id': 'f1',
      'work_name': 'Main Contract',
      'project_id': 'f1',
      'project_name': 'Barlin Residence',
      'portions': <dynamic>[],
      if (withScope) 'scope': scope,
    };

ShoppingLine holdLine({String why = 'not_started', String? scope = 'Wall Works'}) => ShoppingLine(
      lineId: 'l1',
      requestId: 'r1',
      description: 'Cement',
      unit: 'bag',
      projectId: 'f1',
      projectName: 'Barlin Residence',
      workId: 'f1',
      workName: 'Main Contract',
      scope: LineScope(state: 'hold', why: why, scopeName: scope),
      portions: [portion('p1', still: 10)],
    );

DraftPurchaseLine onHold({String reason = '', String why = 'not_started'}) =>
    DraftPurchaseLine.fromShopping('k9', holdLine(why: why), [portion('p1', still: 10)])
        .copyWith(unit: 'bag', amount: '500', earlyReason: reason);

void main() {
  group('ShoppingLine.scope', () {
    test('reads the server\'s wr_line_state shape', () {
      final l = ShoppingLine.fromJson(shopRow(scope: {'state': 'hold', 'why': 'not_started', 'scope_name': 'Wall Works', 'sub_item_id': 's1'}));
      expect(l.scope!.onHold, isTrue);
      expect(l.scope!.scopeName, 'Wall Works');
      expect(l.onHold, isTrue);
    });

    test('an older server sends no scope: Can buy now', () {
      final l = ShoppingLine.fromJson(shopRow(withScope: false));
      expect(l.scope, isNull);
      expect(l.onHold, isFalse);
    });

    test('state now, and why off, are Can buy now', () {
      expect(ShoppingLine.fromJson(shopRow(scope: {'state': 'now', 'why': 'started', 'scope_name': 'Slab'})).onHold, isFalse);
      expect(ShoppingLine.fromJson(shopRow(scope: {'state': 'now', 'why': 'off'})).onHold, isFalse);
    });
  });

  group('the early-buy reason on a draft line', () {
    test('a line picked from an On-hold shopping line is marked, and an ordinary one is not', () {
      final l = onHold();
      expect(l.holdWhy, 'not_started');
      expect(l.holdScope, 'Wall Works');
      expect(l.onHold, isTrue);
      expect(linkedNow().onHold, isFalse);
    });

    test('the reason and the hold survive a save and reload', () {
      final l = onHold(reason: 'Supplier price ends Friday');
      final again = PurchaseDraft.fromJson(draft(lines: [l]).toJson()).lines.single;
      expect(again.earlyReason, 'Supplier price ends Friday');
      expect(again.holdWhy, 'not_started');
      expect(again.holdScope, 'Wall Works');
      expect(l.toJson()['early_reason'], 'Supplier price ends Friday');
    });

    test('an old saved draft has no reason and no hold', () {
      final json = linkedNow().toJson()..remove('early_reason')..remove('hold_why')..remove('hold_scope');
      final l = DraftPurchaseLine.fromJson(json);
      expect(l.earlyReason, '');
      expect(l.onHold, isFalse);
    });

    test('Send is refused until every shown reason is filled; a draft needs none to be saved', () {
      expect(purchaseProblems(draft(lines: [onHold()])).map((p) => (p.kind, p.line)), contains((ProblemKind.earlyReasonRequired, 1)));
      expect(purchaseProblems(draft(lines: [onHold(reason: '   ')])).map((p) => p.kind), contains(ProblemKind.earlyReasonRequired));
      expect(purchaseProblems(draft(lines: [onHold(reason: 'Price ends Friday')])).map((p) => p.kind), isNot(contains(ProblemKind.earlyReasonRequired)));
      expect(purchaseProblems(draft(lines: [onHold(reason: 'x' * 301)])).map((p) => p.kind), contains(ProblemKind.earlyReasonRequired));
      expect(purchaseProblems(draft(lines: [onHold(reason: 'x' * 300)])).map((p) => p.kind), isNot(contains(ProblemKind.earlyReasonRequired)));
    });

    test('a Can buy now line never asks for one', () {
      expect(purchaseProblems(draft(lines: [linkedNow()])).map((p) => p.kind), isNot(contains(ProblemKind.earlyReasonRequired)));
    });

    test('the pur_record body is the same as today: no reason in it', () {
      final withReason = onHold(reason: 'Price ends Friday');
      final without = withReason.copyWith(earlyReason: '');
      expect(purchaseBody(draft(lines: [withReason])), purchaseBody(draft(lines: [without])));
      expect(purchaseBody(draft(lines: [withReason])).toString(), isNot(contains('Price ends Friday')));
    });

    test('earlyReasons: request line id → trimmed reason, only on-hold lines with one', () {
      expect(earlyReasons(draft(lines: [onHold(reason: '  Price ends Friday ')])), {'l1': 'Price ends Friday'});
      expect(earlyReasons(draft(lines: [onHold()])), isEmpty);
      expect(earlyReasons(draft(lines: [linkedNow().copyWith(earlyReason: 'typed then line was changed')])), isEmpty);
    });
  });
}

DraftPurchaseLine linkedNow() => DraftPurchaseLine.fromShopping('k2', cement(), [portion('p1', still: 10)]).copyWith(amount: '500');
