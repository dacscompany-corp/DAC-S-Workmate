import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'alerts_remote.dart';

/// The Android side of phone alerts (AlertsBridge.kt): it keeps the plan and
/// shows every alert, with the app closed and no signal.
abstract interface class AlertsNative {
  /// Saves whose alerts these are and sets the next alarm.
  Future<void> apply(String userId, List<ReminderTime> reminders);

  /// Forgets the plan, the alarm and every alert on the screen.
  Future<void> clear();

  /// A Time In or Time Out: a reminder it answers leaves the screen.
  Future<void> todayChanged();

  Future<void> showTest();

  /// Firebase's id for this phone; null when it has none (reminders still work).
  Future<String?> register();
}

class ChannelAlertsNative implements AlertsNative {
  const ChannelAlertsNative();

  static const _channel = MethodChannel('com.dacs.workmate/alerts');

  @override
  Future<void> apply(String userId, List<ReminderTime> reminders) => _channel.invokeMethod<void>('apply', {
        'userId': userId,
        'reminders': [
          for (final r in reminders) {'kind': r.kind, 'at': r.at.millisecondsSinceEpoch},
        ],
      });

  @override
  Future<void> clear() => _channel.invokeMethod<void>('clear');

  @override
  Future<void> todayChanged() => _channel.invokeMethod<void>('todayChanged');

  @override
  Future<void> showTest() => _channel.invokeMethod<void>('showTest');

  @override
  Future<String?> register() => _channel.invokeMethod<String>('register');
}

/// [noQuestion]: Android did not ask, because it was refused before or is older
/// than 13. Only the phone's settings can turn alerts on then.
enum PermissionAnswer { allowed, refused, noQuestion }

/// Android's permission to show alerts.
abstract interface class NotificationPermission {
  Future<bool> allowed();
  Future<PermissionAnswer> request();
  Future<void> openSettings();
}

class PhoneNotificationPermission implements NotificationPermission {
  const PhoneNotificationPermission({required this.sdkInt});

  final int sdkInt;

  @override
  Future<bool> allowed() => Permission.notification.isGranted;

  @override
  Future<PermissionAnswer> request() async {
    final status = await Permission.notification.request();
    if (status.isGranted) return PermissionAnswer.allowed;
    // Before Android 13 (33) there is no question to ask.
    return sdkInt < 33 || status.isPermanentlyDenied ? PermissionAnswer.noQuestion : PermissionAnswer.refused;
  }

  @override
  Future<void> openSettings() => openAppSettings();
}
