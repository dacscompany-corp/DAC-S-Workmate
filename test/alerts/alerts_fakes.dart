import 'dart:async';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/alerts/alerts_controller.dart';
import 'package:workmate/alerts/alerts_native.dart';
import 'package:workmate/alerts/alerts_remote.dart';

class FakeAlertsRemote implements AlertsRemote {
  AlertsPlan plan = AlertsPlan(on: true, reminders: [ReminderTime('in1', DateTime.utc(2026, 12, 24, 0, 50))]);
  bool offline = false;
  int asked = 0;

  /// Holds `me()` back (still travelling) while set.
  Completer<void>? gate;

  final saved = <({String installId, String? address, bool allowed, int version})>[];
  final removed = <String>[];

  @override
  Future<AlertsPlan> me() async {
    asked++;
    final answer = plan;
    await gate?.future;
    if (offline) throw const SocketException('down');
    return answer;
  }

  @override
  Future<void> saveDevice(
      {required String installId, String? address, required bool allowed, required int version}) async {
    if (offline) throw const SocketException('down');
    saved.add((installId: installId, address: address, allowed: allowed, version: version));
  }

  @override
  Future<void> removeDevice(String installId) async {
    removed.add(installId);
    if (offline) throw const SocketException('down');
  }
}

class FakeAlertsNative implements AlertsNative {
  /// Every call in order: 'apply u1 1', 'clear', 'todayChanged', 'showTest', 'register'.
  final calls = <String>[];
  String? address = 'fid-1';
  bool broken = false;

  void _call(String name) {
    calls.add(name);
    if (broken) throw StateError('no channel');
  }

  @override
  Future<void> apply(String userId, List<ReminderTime> reminders) async => _call('apply $userId ${reminders.length}');
  @override
  Future<void> clear() async => _call('clear');
  @override
  Future<void> todayChanged() async => _call('todayChanged');
  @override
  Future<void> showTest() async => _call('showTest');
  @override
  Future<String?> register() async {
    _call('register');
    return address;
  }
}

class FakeNotificationPermission implements NotificationPermission {
  bool isAllowed = false;
  PermissionAnswer answer = PermissionAnswer.allowed;
  bool broken = false;
  int requests = 0;
  int settingsOpened = 0;

  @override
  Future<bool> allowed() async {
    if (broken) throw StateError('no plugin');
    return isAllowed;
  }

  @override
  Future<PermissionAnswer> request() async {
    requests++;
    if (broken) throw StateError('no plugin');
    if (answer == PermissionAnswer.allowed) isAllowed = true;
    return answer;
  }

  @override
  Future<void> openSettings() async {
    settingsOpened++;
    if (broken) throw StateError('no plugin');
  }
}

/// A controller over the three fakes above, for the widget tests too.
Future<AlertsController> buildAlerts({
  required FakeAlertsRemote remote,
  required FakeAlertsNative native,
  required FakeNotificationPermission permission,
}) async =>
    AlertsController(
      remote: remote,
      native: native,
      permission: permission,
      prefs: await SharedPreferences.getInstance(),
      versionCode: 1041,
      newId: () => 'install-1',
    );
