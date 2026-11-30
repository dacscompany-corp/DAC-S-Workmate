import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/scopes/domain/held_scopes.dart';
import 'package:workmate/scopes/domain/line_scope.dart';

LineScope ls(String why, {String state = 'hold', String? name, bool toBuy = true}) =>
    LineScope(state: state, why: why, scopeName: name, toBuy: toBuy);

void main() {
  group('the held rule (the office\'s: Still to buy > 0, hold, not started)', () {
    test('held only when to_buy, on hold and not_started, on a line not cancelled', () {
      expect(isHeld(ls('not_started', name: 'Wall')), isTrue);
      expect(isHeld(ls('not_started', name: 'Wall', toBuy: false)), isFalse, reason: 'bought early, or issued from stock');
      expect(isHeld(ls('not_started', name: 'Wall'), cancelled: true), isFalse);
      for (final why in ['needs_scope', 'pick_scope', 'gone']) {
        expect(isHeld(ls(why)), isFalse, reason: why);
      }
      expect(isHeld(ls('started', state: 'now', name: 'Wall')), isFalse);
      expect(isHeld(null), isFalse);
    });

    test('heldLines and the chip count follow it', () {
      final states = {
        'a': ls('not_started', name: 'Wall'),
        'b': ls('not_started', name: 'Wall', toBuy: false),
        'c': ls('not_started', name: 'Wall'),
        'd': ls('needs_scope'),
      };
      final held = heldLines([('a', false), ('b', false), ('c', true), ('d', false), ('e', false)], states);
      expect(held, [states['a']]);
      expect(sharedHeldScope(held), 'Wall');
    });
  });

  group('what a line shows', () {
    String? text(LineScope? s, {bool cancelled = false}) => lineScopeLook(s, cancelled: cancelled)?.text;
    bool? held(LineScope? s) => lineScopeLook(s)?.held;

    test('still to buy: today\'s rule', () {
      expect(text(ls('not_started', name: 'Wall')), 'On hold until Wall starts');
      expect(held(ls('not_started', name: 'Wall')), isTrue);
      expect(text(ls('needs_scope')), 'Scope: the office picks');
      expect(text(ls('pick_scope')), 'Scope: the office picks');
      expect(text(ls('gone', name: 'Old')), 'Scope: the office picks');
      expect(text(ls('started', state: 'now', name: 'Wall')), 'Scope: Wall');
      expect(held(ls('started', state: 'now', name: 'Wall')), isFalse);
      for (final why in ['off', 'no_boq', 'tool']) {
        expect(text(ls(why, state: 'now')), isNull, reason: why);
      }
    });

    test('nothing left to buy: muted "Scope: X" when the scope has a name, else nothing', () {
      expect(text(ls('not_started', name: 'Wall', toBuy: false)), 'Scope: Wall');
      expect(held(ls('not_started', name: 'Wall', toBuy: false)), isFalse);
      expect(text(ls('started', state: 'now', name: 'Wall', toBuy: false)), 'Scope: Wall');
      expect(text(ls('gone', name: 'Old', toBuy: false)), 'Scope: Old');
      expect(text(ls('needs_scope', toBuy: false)), isNull, reason: 'never "the office picks"');
      expect(text(ls('pick_scope', toBuy: false)), isNull);
      expect(text(ls('not_started', name: '  ', toBuy: false)), isNull);
    });

    test('a cancelled line, or no state, shows nothing extra', () {
      expect(text(ls('not_started', name: 'Wall'), cancelled: true), isNull);
      expect(text(ls('not_started', name: 'Wall', toBuy: false), cancelled: true), isNull);
      expect(text(null), isNull);
    });
  });
}
