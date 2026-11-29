import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/work_photos.dart';

void main() {
  test('the Time Out rule (0119): 3 to 6 photos, a note of 15+ characters', () {
    expect([minWorkPhotos, maxWorkPhotos, minWorkNoteChars], [3, 6, 15]);
  });

  test('characters still needed count the trimmed note', () {
    expect(workNoteCharsMissing('Laid blocks'), 4);
    expect(workNoteCharsMissing(' ' * 20), 15);
    expect(workNoteCharsMissing('\n\n  Laid blocks  \n'), 4);
    expect(workNoteCharsMissing('Laid hollow blocks'), 0);
  });
}
