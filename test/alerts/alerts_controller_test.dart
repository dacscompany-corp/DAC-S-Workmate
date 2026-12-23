import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/alerts/alerts_controller.dart';
import 'package:workmate/alerts/alerts_native.dart';
import 'package:workmate/alerts/alerts_remote.dart';
import 'package:workmate/app_controller.dart';
import 'package:workmate/auth/worker_profile.dart';

import 'alerts_fakes.dart';

WorkerProfile who(String id) => WorkerProfile.fromRow({'id': id, 'role': 'worker', 'status': 'active'});

void main() {
  late FakeAlertsRemote remote;
  late FakeAlertsNative native;
  late FakeNotificationPermission permission;
  late SharedPreferences prefs;

  Future<AlertsController> build() => buildAlerts(remote: remote, native: native, permission: permission);

  Future<AlertsController> readyFor(String id) async {
    final c = await build();
    c.onAppState(Ready(who(id)));
    await pumpEventQueue();
    return c;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    remote = FakeAlertsRemote();
    native = FakeAlertsNative();
    permission = FakeNotificationPermission()..isAllowed = true;
  });

  test('Ready with the switch on: plan applied for u1, device saved with allowed and version', () async {
    final c = await readyFor('u1');
    expect(c.on, isTrue);
    expect(c.allowed, isTrue);
    expect(native.calls, ['apply u1 1', 'register']);
    expect(remote.saved, [(installId: 'install-1', address: 'fid-1', allowed: true, version: 1041)]);
    expect(prefs.getBool('alerts_on.u1'), isTrue);
    expect(prefs.getString('alerts_install'), 'install-1');
  });

  test('not allowed: the phone is still saved, without contacting Google', () async {
    permission.isAllowed = false;
    await readyFor('u1');
    expect(native.calls, ['apply u1 1']);
    expect(remote.saved, [(installId: 'install-1', address: null, allowed: false, version: 1041)]);
  });

  test('Ready again for the same worker asks nothing; coming back to the app does', () async {
    final c = await readyFor('u1');
    c.onAppState(Ready(who('u1'), ojt: true));
    await pumpEventQueue();
    expect(remote.asked, 1);
    await c.refresh();
    expect(remote.asked, 2);
  });

  test('switch off: native cleared, no device saved, shouldAsk false', () async {
    remote.plan = const AlertsPlan(on: false);
    permission.isAllowed = false;
    final c = await readyFor('u1');
    expect(c.on, isFalse);
    expect(c.shouldAsk, isFalse);
    expect(native.calls, ['clear']);
    expect(remote.saved, isEmpty);
    expect(prefs.getBool('alerts_on.u1'), isFalse);
  });

  test('offline: the saved answer counts and the phone keeps its plan (no apply, no clear)', () async {
    await prefs.setBool('alerts_on.u1', true);
    remote.offline = true;
    final c = await readyFor('u1');
    expect(c.on, isTrue);
    expect(c.allowed, isTrue);
    expect(native.calls, isEmpty);
  });

  test('what Android allows is known at once, not only after the server gives up answering', () async {
    await prefs.setBool('alerts_on.u1', true);
    remote.gate = Completer<void>(); // never answers
    final c = await readyFor('u1');
    expect(c.on, isTrue);
    expect(c.allowed, isTrue);
  });

  test('offline and nothing saved: off', () async {
    remote.offline = true;
    final c = await readyFor('u1');
    expect(c.on, isFalse);
    expect(c.shouldAsk, isFalse);
  });

  test('sign-out: signingOut removes the device, then SignedOut clears the phone and forgets alerts_on.u1', () async {
    final c = await readyFor('u1');
    native.calls.clear();
    c.onAppState(Starting());
    await c.signingOut();
    expect(remote.removed, ['install-1']);
    expect(native.calls, isEmpty);
    c.onAppState(SignedOut());
    await pumpEventQueue();
    expect(native.calls, ['clear']);
    expect(prefs.containsKey('alerts_on.u1'), isFalse);
    expect(prefs.getString('alerts_install'), 'install-1', reason: 'the phone keeps its own id');
    expect(c.on, isFalse);
  });

  test('signing out with no signal, or never having had alerts, does not throw', () async {
    final c = await readyFor('u1');
    remote.offline = true;
    await c.signingOut();
    SharedPreferences.setMockInitialValues({});
    await (await build()).signingOut();
    expect(remote.removed, ['install-1'], reason: 'a phone that never had alerts has nothing to remove');
  });

  test('the Terms screens and Starting change nothing; BuyerReady clears', () async {
    final c = await readyFor('u1');
    native.calls.clear();
    for (final s in [Starting(), NeedsTerms(who('u1')), TermsUnavailable(who('u1'))]) {
      c.onAppState(s);
    }
    await pumpEventQueue();
    expect(native.calls, isEmpty);
    expect(prefs.getBool('alerts_on.u1'), isTrue);
    c.onAppState(BuyerReady(who('b1')));
    c.onAppState(BuyerReady(who('b1')));
    await pumpEventQueue();
    expect(native.calls, ['clear'], reason: 'once, not on every rebuild');
    expect(prefs.containsKey('alerts_on.u1'), isFalse);
  });

  test("u1's answer arriving after u2 signed in is ignored", () async {
    final c = await build();
    final gate = remote.gate = Completer<void>();
    c.onAppState(Ready(who('u1')));
    await pumpEventQueue();
    await c.signingOut();
    c.onAppState(SignedOut());
    remote
      ..gate = null
      ..plan = const AlertsPlan(on: false);
    c.onAppState(Ready(who('u2')));
    await pumpEventQueue();
    gate.complete();
    await pumpEventQueue();
    expect(native.calls.where((x) => x.startsWith('apply')), isEmpty);
    expect(remote.saved, isEmpty);
    expect(prefs.containsKey('alerts_on.u1'), isFalse);
    expect(c.on, isFalse);
  });

  test("u1's plan left behind (the app was killed at sign-out) goes when u2 is let in, even offline", () async {
    await prefs.setBool('alerts_on.u1', true);
    remote.offline = true;
    final c = await readyFor('u2');
    expect(native.calls, ['clear']);
    expect(prefs.containsKey('alerts_on.u1'), isFalse);
    expect(c.on, isFalse);
  });

  test('shouldAsk once: after notNow or turnOn it stays false for u1, and is true for u2', () async {
    permission.isAllowed = false;
    var c = await readyFor('u1');
    expect(c.shouldAsk, isTrue);
    await c.notNow();
    expect(c.shouldAsk, isFalse);
    c = await readyFor('u1');
    expect(c.shouldAsk, isFalse);

    c.onAppState(SignedOut());
    permission.answer = PermissionAnswer.refused;
    c = await readyFor('u2');
    expect(c.shouldAsk, isTrue);
    expect(await c.turnOn(), isFalse);
    expect(c.shouldAsk, isFalse);
    expect(permission.settingsOpened, 0, reason: 'they just said no: the settings page would be nagging');
  });

  test('turnOn allowed: the phone registers at once', () async {
    permission.isAllowed = false;
    final c = await readyFor('u1');
    expect(await c.turnOn(), isTrue);
    await pumpEventQueue();
    expect(c.allowed, isTrue);
    expect(remote.saved.last, (installId: 'install-1', address: 'fid-1', allowed: true, version: 1041));
  });

  test("turnOn when Android no longer shows its question opens the phone's settings", () async {
    permission
      ..isAllowed = false
      ..answer = PermissionAnswer.noQuestion;
    final c = await readyFor('u1');
    expect(await c.turnOn(), isFalse);
    expect(permission.settingsOpened, 1);
  });

  test('a throwing native or permission never escapes refresh, turnOn or sendTest', () async {
    native.broken = true;
    permission.broken = true;
    final c = await readyFor('u1');
    await c.refresh();
    expect(await c.turnOn(), isFalse);
    await c.sendTest();
    await c.openPhoneSettings();
    c.onAppState(SignedOut());
    await pumpEventQueue();
    expect(prefs.containsKey('alerts_on.u1'), isFalse);
  });

  test('a clear that failed is tried again on the next state', () async {
    final c = await build();
    native.broken = true;
    c.onAppState(SignedOut());
    await pumpEventQueue();
    native.broken = false;
    c.onAppState(SignedOut());
    await pumpEventQueue();
    c.onAppState(SignedOut());
    await pumpEventQueue();
    expect(native.calls, ['clear', 'clear']);
  });

  group('AlertsPlan.fromJson', () {
    test("reads al_me's answer", () {
      final p = AlertsPlan.fromJson({
        'on': true,
        'reminders': [
          {'kind': 'in1', 'at': '2026-12-24T00:50:00Z', 'day': '2026-12-24'},
        ],
      });
      expect(p.on, isTrue);
      expect(p.reminders.single.kind, 'in1');
      expect(p.reminders.single.at, DateTime.utc(2026, 12, 24, 0, 50));
    });

    test('a broken row is skipped; a broken answer throws and is never read as off', () {
      final p = AlertsPlan.fromJson({
        'on': true,
        'reminders': [
          {'kind': 'in1'},
          'x',
          {'kind': 'out1', 'at': '2026-12-24T09:30:00Z'},
        ],
      });
      expect(p.reminders.map((r) => r.kind), ['out1']);
      expect(() => AlertsPlan.fromJson(null), throwsFormatException);
    });
  });

  test('the channel sends what the phone reads', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final seen = <MethodCall>[];
    const channel = MethodChannel('com.dacs.workmate/alerts');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      seen.add(call);
      return call.method == 'register' ? 'fid-9' : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const n = ChannelAlertsNative();
    final at = DateTime.utc(2026, 12, 24, 0, 50);
    await n.apply('u1', [ReminderTime('in1', at)]);
    expect(await n.register(), 'fid-9');
    await n.clear();
    await n.todayChanged();
    await n.showTest();
    expect(seen.map((c) => c.method), ['apply', 'register', 'clear', 'todayChanged', 'showTest']);
    expect(seen.first.arguments, {
      'userId': 'u1',
      'reminders': [
        {'kind': 'in1', 'at': at.millisecondsSinceEpoch},
      ],
    });
  });
}
