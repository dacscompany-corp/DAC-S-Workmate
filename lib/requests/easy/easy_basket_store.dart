import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/request_models.dart';

/// What Easy Requests keeps on the phone per account (P3, §6.4): which draft
/// is the basket, and the last Deliver to.
class EasyBasketStore {
  EasyBasketStore({required SharedPreferences prefs, required String workerId})
      : _prefs = prefs,
        _basketKey = 'req_easy.basket.$workerId',
        _deliverKey = 'req_easy.deliver.$workerId';

  final SharedPreferences _prefs;
  final String _basketKey;
  final String _deliverKey;

  /// Null: never set (C16's rule picks the basket). '': empty (after Send,
  /// Save for later or Empty). Otherwise the basket's draft id.
  String? readBasket() => _prefs.getString(_basketKey);

  Future<void> writeBasket(String idOrEmpty) async {
    await _prefs.setString(_basketKey, idOrEmpty);
  }

  /// Null when never chosen, or when what was saved can no longer be read.
  ({Destination destination, String? teamId})? readDeliverTo() {
    final raw = _prefs.getString(_deliverKey);
    if (raw == null) return null;
    try {
      final row = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      return (destination: Destination.fromRow(row), teamId: row['team_id'] as String?);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeDeliverTo(Destination d, String? teamId) async {
    await _prefs.setString(_deliverKey, jsonEncode({...d.toRow(), 'team_id': teamId}));
  }
}
