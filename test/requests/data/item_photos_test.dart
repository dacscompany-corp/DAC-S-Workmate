import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/requests/data/item_photos.dart';

void main() {
  late Directory root;
  late List<String> asked;
  late Map<String, Completer<Uint8List>> gates;
  Object? error;
  var worker = 'w1';

  Uint8List bytesOf(String path) => Uint8List.fromList(path.codeUnits);

  SavedItemPhotos store() => SavedItemPhotos(
        download: (path) async {
          asked.add(path);
          if (error != null) throw error!;
          final gate = gates[path];
          return gate == null ? bytesOf(path) : gate.future;
        },
        dir: () async => root,
        currentWorkerId: () => worker,
      );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('item-photos');
    asked = [];
    gates = {};
    error = null;
    worker = 'w1';
  });
  tearDown(() => root.delete(recursive: true));

  Future<List<String>> onPhone() async => [
        await for (final f in root.list(recursive: true))
          if (f is File) f.uri.pathSegments.last,
      ]..sort();

  test('a photo is downloaded once; a later app start reads the kept copy', () async {
    final photos = store();
    expect(photos.ready('o/i1/a.jpg'), isNull);
    final file = await photos.photo('o/i1/a.jpg');
    expect(await file!.readAsBytes(), bytesOf('o/i1/a.jpg'));
    expect(photos.ready('o/i1/a.jpg')!.path, file.path, reason: 'shown at once from now on');
    await photos.photo('o/i1/a.jpg');
    expect((await store().photo('o/i1/a.jpg'))!.path, file.path);
    expect(asked, ['o/i1/a.jpg']);
    expect(await onPhone(), hasLength(1), reason: 'no half-written file is left');
  });

  test('with no signal there is no photo, and it is asked for again next time', () async {
    final photos = store();
    error = const SocketException('no signal');
    expect(await photos.photo('o/i1/a.jpg'), isNull);
    expect(photos.ready('o/i1/a.jpg'), isNull);
    expect(await onPhone(), isEmpty);
    error = null;
    expect(await photos.photo('o/i1/a.jpg'), isNotNull);
  });

  test('four at a time; one scrolled past before its turn is never downloaded', () async {
    final photos = store();
    final paths = [for (var i = 0; i < 6; i++) 'o/i$i/p.jpg'];
    for (final p in paths) {
      gates[p] = Completer();
    }
    final gone = <String>{};
    final waiting = [for (final p in paths) photos.photo(p, wanted: () => !gone.contains(p))];
    // Which four come first is the phone's storage to say, not the app's.
    while (asked.length < 4) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    await pumpEventQueue();
    expect(asked, hasLength(4));
    final late = [for (final p in paths) if (!asked.contains(p)) p];
    gone.add(late.first);
    for (final p in paths) {
      gates[p]!.complete(bytesOf(p));
    }
    final files = await Future.wait(waiting);
    expect(asked, hasLength(5));
    expect(asked, isNot(contains(late.first)));
    expect(files[paths.indexOf(late.first)], isNull);
    expect(files[paths.indexOf(late.last)], isNotNull);
  });

  test('a failed download gives its place to the next one', () async {
    final photos = store();
    error = const SocketException('no signal');
    expect(await Future.wait([for (var i = 0; i < 9; i++) photos.photo('o/i$i/p.jpg')]), everyElement(isNull));
    expect(asked, hasLength(9));
  });

  test('a photo the office took off or replaced leaves the phone', () async {
    final photos = store();
    await photos.photo('o/i1/old.jpg');
    await photos.photo('o/i2/b.jpg');
    await photos.keepPaths({'o/i1/new.jpg', 'o/i2/b.jpg'});
    expect(photos.ready('o/i1/old.jpg'), isNull);
    expect(photos.ready('o/i2/b.jpg'), isNotNull);
    expect(await onPhone(), ['o_i2_b.jpg']);
  });

  test('signed out or another worker: the saved photos go', () async {
    final photos = store();
    await photos.photo('o/i1/a.jpg');
    await photos.keepOnly('w1');
    expect(await onPhone(), hasLength(1));
    await photos.keepOnly('w2');
    expect(await onPhone(), isEmpty);
    expect(photos.ready('o/i1/a.jpg'), isNull);
    worker = 'w2';
    await photos.photo('o/i1/a.jpg');
    await photos.keepOnly('');
    expect(await onPhone(), isEmpty);
  });

  test('a download that ends after signing out is not kept', () async {
    final photos = store();
    gates['o/i1/a.jpg'] = Completer();
    final late = photos.photo('o/i1/a.jpg');
    while (asked.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    worker = '';
    await photos.keepOnly('');
    gates['o/i1/a.jpg']!.complete(bytesOf('o/i1/a.jpg'));
    expect(await late, isNull);
    expect(await onPhone(), isEmpty);
    expect(await photos.photo('o/i1/a.jpg'), isNull, reason: 'nobody is signed in');
    expect(asked, hasLength(1));
  });
}
