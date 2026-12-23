import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_controller.dart';
import '../attendance/domain/event_id.dart';
import 'alerts_native.dart';
import 'alerts_remote.dart';

/// Phone alerts for the signed-in worker (0147): fetches their reminder times,
/// hands them to Android and keeps this phone on their name. Site phones are
/// shared, so everything here follows who is signed in.
///
/// Nothing here throws: attendance never depends on alerts.
class AlertsController extends ChangeNotifier {
  AlertsController({
    required AlertsRemote remote,
    required AlertsNative native,
    required NotificationPermission permission,
    required SharedPreferences prefs,
    required int versionCode,
    String Function()? newId,
  })  : _remote = remote,
        _native = native,
        _permission = permission,
        _prefs = prefs,
        _versionCode = versionCode,
        _newId = newId ?? newEventId;

  static const _onPrefix = 'alerts_on.';
  static const _installKey = 'alerts_install';
  static String _askedKey(String userId) => 'alerts_asked.$userId';

  final AlertsRemote _remote;
  final AlertsNative _native;
  final NotificationPermission _permission;
  final SharedPreferences _prefs;
  final int _versionCode;
  final String Function() _newId;

  String? _user;

  /// Goes up whenever the account changes: an answer asked for before is dropped.
  int _turn = 0;
  bool _on = false;

  /// Null until Android has said.
  bool? _allowed;
  bool _cleared = false;

  /// The office turned phone alerts on for this worker.
  bool get on => _on;

  /// This phone may show alerts.
  bool get allowed => _allowed ?? false;

  /// Ask once per worker, and only when Android has said alerts are off.
  bool get shouldAsk {
    final user = _user;
    return user != null && _on && _allowed == false && !(_prefs.getBool(_askedKey(user)) ?? false);
  }

  void onAppState(AppState state) {
    switch (state) {
      case Ready(:final worker):
        if (worker.id != _user) _enter(worker.id);
      case Starting() || NeedsTerms() || TermsUnavailable():
        break; // passing screens decide nothing
      case SignedOut() || BuyerReady() || BuyingOff() || BuyerUnavailable():
        _leave();
    }
  }

  void _enter(String userId) {
    _turn++;
    _user = userId;
    _on = _prefs.getBool('$_onPrefix$userId') ?? false;
    _allowed = null;
    _cleared = false;
    // Another worker's switch still saved = their sign-out never finished here.
    if (_forgetSwitches(except: userId)) unawaited(_quietly(_native.clear));
    unawaited(refresh());
  }

  void _leave() {
    if (_cleared) return;
    _cleared = true;
    _turn++;
    _user = null;
    _on = false;
    _allowed = null;
    _forgetSwitches();
    unawaited(_quietly(_native.clear).then((ok) {
      if (!ok) _cleared = false; // try again on the next state
    }));
    notifyListeners();
  }

  /// Whether there was one to forget.
  bool _forgetSwitches({String? except}) {
    final keys = _prefs.getKeys().where((k) => k.startsWith(_onPrefix) && k != '$_onPrefix$except').toList();
    for (final key in keys) {
      unawaited(_quietly(() => _prefs.remove(key)));
    }
    return keys.isNotEmpty;
  }

  /// On sign-in and on every return to the app. Unreachable: the saved switch
  /// counts, and the phone keeps the plan it has.
  Future<void> refresh() async {
    final user = _user;
    if (user == null) return;
    final turn = _turn;
    bool left() => turn != _turn;
    Future<void> readAllowed() async {
      bool? allowed;
      await _quietly(() async => allowed = await _permission.allowed());
      if (left()) return;
      _allowed = allowed;
      notifyListeners();
    }

    // Needs no signal, so Profile's row does not wait for the server.
    final known = _on;
    if (known) await readAllowed();
    if (left()) return;

    AlertsPlan? plan;
    await _quietly(() async => plan = await _remote.me());
    if (left()) return;
    final answer = plan;
    if (answer != null) {
      _on = answer.on;
      await _quietly(() => _prefs.setBool('$_onPrefix$user', answer.on));
      if (left()) return;
      await _quietly(() => answer.on ? _native.apply(user, answer.reminders) : _native.clear());
      if (left()) return;
    }
    notifyListeners();
    if (_on && !known) await readAllowed();
    if (left() || answer == null || !_on) return;

    String? address;
    if (allowed) await _quietly(() async => address = await _native.register());
    if (left()) return;
    await _quietly(() => _remote.saveDevice(
        installId: _installId(), address: address, allowed: allowed, version: _versionCode));
  }

  String _installId() {
    final saved = _prefs.getString(_installKey);
    if (saved != null) return saved;
    final id = _newId();
    unawaited(_quietly(() => _prefs.setString(_installKey, id)));
    return id;
  }

  /// "Turn on alerts". True when this phone may show them now.
  Future<bool> turnOn() async {
    await _markAsked();
    var answer = PermissionAnswer.refused;
    await _quietly(() async => answer = await _permission.request());
    if (answer == PermissionAnswer.noQuestion) await openPhoneSettings();
    if (answer != PermissionAnswer.allowed) return false;
    _allowed = true;
    notifyListeners();
    unawaited(refresh());
    return true;
  }

  Future<void> notNow() => _markAsked();

  Future<void> _markAsked() async {
    final user = _user;
    if (user == null) return;
    await _quietly(() => _prefs.setBool(_askedKey(user), true));
    notifyListeners();
  }

  Future<void> sendTest() => _quietly(_native.showTest);

  Future<void> openPhoneSettings() => _quietly(_permission.openSettings);

  /// Sign-out, while the session still works: takes this phone off the
  /// worker's name. With no signal the account check on the phone covers it.
  Future<void> signingOut() async {
    _turn++;
    _user = null;
    final id = _prefs.getString(_installKey);
    if (id != null) await _quietly(() => _remote.removeDevice(id));
  }

  /// Whether it worked.
  Future<bool> _quietly(Future<Object?> Function() action) async {
    try {
      await action();
      return true;
    } catch (e) {
      debugPrint('Phone alerts: $e');
      return false;
    }
  }
}
