import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/work_type.dart';

void main() {
  // The same file as Dacs Web's tests/fixtures/work-type-positions.json, which
  // the server's att_position_is_general (0149) is tested against.
  final rows = (jsonDecode(File('test/fixtures/work_type_positions.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();

  test('who is asked: the same positions as on the server', () {
    expect(rows.length, greaterThan(15));
    for (final r in rows) {
      expect(positionIsGeneral(r['position'] as String?), r['general'], reason: '${r['position']}');
    }
  });

  test('the eight types, in the order they are shown', () {
    expect(WorkType.values.map((t) => t.label), ['Carpentry', 'Electrical', 'Ceiling', 'Painting', 'Tiling', 'Masonry', 'Plumbing', 'Other']);
    expect(WorkType.values.map((t) => t.wire), ['carpentry', 'electrical', 'ceiling', 'painting', 'tiling', 'masonry', 'plumbing', 'other']);
    for (final t in WorkType.values) {
      expect(WorkType.of(t.wire), t);
    }
    expect(WorkType.of('gardening'), isNull);
    expect(WorkType.of(null), isNull);
  });
}
