import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmate/requests/easy_requests_access.dart';

class FakeEasyBackend implements EasyRequestsBackend {
  bool answer = true;
  bool offline = false;
  int asked = 0;

  /// Holds the answer back (still travelling) while set.
  Completer<void>? gate;

  @override
  Future<bool> isEasy() async {
    asked++;
    final g = gate;
    if (g != null) await g.future;
    if (offline) throw const SocketException('down');
    return answer;
  }
}

void main() {
  late FakeEasyBackend backend;
  late SharedPreferences prefs;
  late EasyRequestsAccess access;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeEasyBackend();
    prefs = await SharedPreferences.getInstance();
    access = EasyRequestsAccess(backend: backend, prefs: prefs);
  });

  test('the server answer is used and saved per worker id under req_easy.<id>', () async {
    expect(await access.decide('w1'), isTrue);
    expect(prefs.getBool('req_easy.w1'), isTrue);
    backend.answer = false;
    expect(await access.decide('w2'), isFalse);
    expect(prefs.getBool('req_easy.w2'), isFalse);
    expect(prefs.getBool('req_easy.w1'), isTrue, reason: 'another worker is untouched');
  });

  test('unreachable: the saved value; nothing saved: not easy', () async {
    await access.decide('w1');
    backend.offline = true;
    expect(await access.decide('w1'), isTrue);
    expect(await access.decide('w9'), isFalse);
  });

  test('the server turning the switch off replaces the saved value', () async {
    await access.decide('w1');
    backend.answer = false;
    expect(await access.decide('w1'), isFalse);
    backend.offline = true;
    expect(await access.decide('w1'), isFalse);
  });

  test('a failing save never loses the server answer', () async {
    final failing = EasyRequestsAccess(backend: backend, prefs: _FailingPrefs(prefs));
    expect(await failing.decide('w1'), isTrue);
  });

  test('forget removes the saved answer', () async {
    await access.decide('w1');
    await access.forget('w1');
    expect(prefs.containsKey('req_easy.w1'), isFalse);
    backend.offline = true;
    expect(await access.decide('w1'), isFalse);
  });
}

/// A SharedPreferences whose writes fail (a full or damaged store).
class _FailingPrefs implements SharedPreferences {
  _FailingPrefs(this._real);
  final SharedPreferences _real;

  @override
  Future<bool> setBool(String key, bool value) => throw StateError('disk full');

  @override
  bool? getBool(String key) => _real.getBool(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
