import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/app_controller.dart';
import 'package:workmate/auth/worker_profile.dart';
import 'package:workmate/requests/data/item_photos_wipe.dart';

void main() {
  const u1 = WorkerProfile(id: 'u1');
  const u2 = WorkerProfile(id: 'u2');

  test('signed in keeps only that worker; signed out keeps nothing; a failed wipe is tried again', () async {
    final kept = <String>[];
    Object? error;
    final wipe = ItemPhotosWipe((w) async {
      kept.add(w);
      final e = error;
      if (e != null) throw e;
    });
    wipe.onAppState(Starting());
    expect(kept, isEmpty, reason: 'startup decides nothing');
    wipe.onAppState(Ready(u1));
    wipe.onAppState(Ready(u1));
    expect(kept, ['u1'], reason: 'once per change');
    wipe.onAppState(NeedsTerms(u2));
    expect(kept, ['u1'], reason: 'not let in yet');
    error = Exception('disk');
    wipe.onAppState(SignedOut());
    await pumpEventQueue();
    error = null;
    wipe.onAppState(SignedOut());
    expect(kept, ['u1', '', '']);
  });
}
