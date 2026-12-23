import 'package:supabase_flutter/supabase_flutter.dart';

const _timeout = Duration(seconds: 15);

/// One reminder of the next 14 days. [kind] is the server's name for it (in1,
/// in2, out1, out2); the phone skips one it does not know.
class ReminderTime {
  const ReminderTime(this.kind, this.at);

  final String kind;
  final DateTime at;
}

/// `al_me()` (0147): the signed-in account's own switch and reminder times.
class AlertsPlan {
  const AlertsPlan({required this.on, this.reminders = const []});

  /// Throws on an answer that is not `al_me`'s: a guess would turn alerts off.
  factory AlertsPlan.fromJson(Object? json) {
    if (json is! Map || json['on'] is! bool) throw const FormatException('Not an al_me answer');
    final rows = json['reminders'];
    return AlertsPlan(on: json['on'] as bool, reminders: [
      if (rows is List)
        for (final row in rows) ?_reminder(row),
    ]);
  }

  static ReminderTime? _reminder(Object? row) {
    if (row is! Map) return null;
    final kind = row['kind'];
    final at = DateTime.tryParse('${row['at']}');
    return kind is String && at != null ? ReminderTime(kind, at) : null;
  }

  final bool on;
  final List<ReminderTime> reminders;
}

/// The server's side of phone alerts (0147). Every call throws when it cannot
/// be made (no signal, no session): never a guessed "off".
abstract interface class AlertsRemote {
  Future<AlertsPlan> me();

  /// Puts this phone on the signed-in account's name. [address] is Firebase's
  /// id for the phone; null = reminders only.
  Future<void> saveDevice({required String installId, String? address, required bool allowed, required int version});

  Future<void> removeDevice(String installId);
}

class SupabaseAlertsRemote implements AlertsRemote {
  SupabaseAlertsRemote(this._client);

  final SupabaseClient _client;

  Future<Object?> _rpc(String name, [Map<String, dynamic>? params]) async {
    if (_client.auth.currentSession == null) throw StateError('No session for phone alerts');
    return await _client.rpc(name, params: params).timeout(_timeout);
  }

  @override
  Future<AlertsPlan> me() async => AlertsPlan.fromJson(await _rpc('al_me'));

  @override
  Future<void> saveDevice(
          {required String installId, String? address, required bool allowed, required int version}) =>
      _rpc('al_device_save',
          {'p_install': installId, 'p_address': address, 'p_allowed': allowed, 'p_version': version});

  @override
  Future<void> removeDevice(String installId) => _rpc('al_device_remove', {'p_install': installId});
}
