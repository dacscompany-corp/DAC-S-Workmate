import 'dart:math';

/// The Time Out rule (owner, 22 Nov 2026; migration 0119): no face photo, 3 to
/// 6 photos of the work, and a typed note of 15+ characters saying what was
/// done. The server checks the same numbers whenever work photos are sent.
const minWorkPhotos = 3;
const maxWorkPhotos = 6;
const minWorkNoteChars = 15;

/// How many more characters the Time Out note needs; 0 when it is long enough.
/// Counted on the trimmed note, by characters (runes), as the server counts.
int workNoteCharsMissing(String note) => max(0, minWorkNoteChars - note.trim().runes.length);
