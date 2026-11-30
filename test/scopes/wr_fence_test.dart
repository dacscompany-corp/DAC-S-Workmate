import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The phone's version of the web's "only js/work-readiness*.js calls wr_*":
/// a Work Readiness function is named only in lib/scopes/data/ and in
/// Purchasing's remote (wr_pur_record / wr_pur_correct, only with a reason).
const _allowedDir = 'lib/scopes/data/';
const _allowedFile = 'lib/purchasing/data/purchasing_remote.dart';

bool _names(String text) => text.contains("'wr_") || text.contains('"wr_');

void main() {
  final files = [
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) (f.path.replaceAll(r'\', '/'), f),
  ];

  test("only lib/scopes/data/ and purchasing_remote.dart hold a 'wr_ string", () {
    final offenders = [
      for (final (path, f) in files)
        if (!path.startsWith(_allowedDir) && path != _allowedFile && _names(f.readAsStringSync())) path,
    ];
    expect(offenders, isEmpty, reason: 'wr_* is called from lib/scopes/data/ and $_allowedFile only');
  });

  test('the fence reads the real tree (both allowed places do name wr_ functions)', () {
    expect(files.length, greaterThan(50));
    expect(_names(File(_allowedFile).readAsStringSync()), isTrue);
    expect(files.any((e) => e.$1.startsWith(_allowedDir) && _names(e.$2.readAsStringSync())), isTrue);
  });
}
