import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

/// The office's photos of the items on its list (pr_catalog's cover_path,
/// 0140). An interface so screens test without a server.
abstract interface class ItemPhotos {
  /// The photo when this app run already has it, so it is drawn at once.
  File? ready(String path);

  /// The photo as a file on this phone, downloaded and kept on first use; null
  /// when it cannot be shown now. Downloads wait their turn, and one that is no
  /// longer [wanted] when its turn comes (a row scrolled past) is skipped.
  Future<File?> photo(String path, {bool Function()? wanted});
}

/// Downloads at the same time: a fast scroll must not choke a weak signal.
const _atOnce = 4;

/// [ItemPhotos] kept as files, in a folder of their own per worker. Each photo's
/// path is new when the office changes it, so a saved file never goes stale;
/// [keepPaths] drops the ones the list no longer names.
class SavedItemPhotos implements ItemPhotos {
  SavedItemPhotos({required this.download, required this.dir, required this.currentWorkerId});

  final Future<Uint8List> Function(String path) download;

  /// App-private folder (never the phone's gallery).
  final Future<Directory> Function() dir;

  /// The worker the app let in, or ''.
  final String Function() currentWorkerId;

  final _known = <String, File>{};
  final _waiting = Queue<Completer<void>>();
  var _running = 0;
  var _parts = 0;

  /// Goes up at every wipe: a download that started before it is thrown away.
  var _wipes = 0;

  static String _nameOf(String path) => path.replaceAll('/', '_');

  @override
  File? ready(String path) => _known[path];

  @override
  Future<File?> photo(String path, {bool Function()? wanted}) async {
    final worker = currentWorkerId();
    if (worker.isEmpty) return null;
    final wipes = _wipes;
    try {
      final file = File('${(await dir()).path}${Platform.pathSeparator}$worker${Platform.pathSeparator}${_nameOf(path)}');
      if (!await file.exists()) {
        await _turn();
        try {
          if (wanted != null && !wanted()) return null;
          // Another row of the same item may have brought it meanwhile.
          if (!await file.exists()) {
            final bytes = await download(path);
            if (wipes != _wipes) return null;
            await file.parent.create(recursive: true);
            // Written beside, then renamed: a photo is whole or not there.
            final part = File('${file.path}.${_parts++}.part');
            await part.writeAsBytes(bytes, flush: true);
            await part.rename(file.path);
          }
        } finally {
          _next();
        }
      }
      if (wipes != _wipes) return null;
      return _known[path] = file;
    } catch (_) {
      return null; // No signal, or no longer readable: the drawn icon stays.
    }
  }

  Future<void> _turn() async {
    if (_running < _atOnce) {
      _running++;
      return;
    }
    final turn = Completer<void>();
    _waiting.add(turn);
    await turn.future;
  }

  /// Hands the place to the next one waiting, or frees it.
  void _next() {
    if (_waiting.isEmpty) {
      _running--;
    } else {
      _waiting.removeFirst().complete();
    }
  }

  /// Deletes every saved photo of this worker the office's list no longer names.
  Future<void> keepPaths(Set<String> paths) async {
    final worker = currentWorkerId();
    if (worker.isEmpty) return;
    final names = {for (final p in paths) _nameOf(p)};
    _known.removeWhere((p, _) => !paths.contains(p));
    final mine = Directory('${(await dir()).path}${Platform.pathSeparator}$worker');
    if (!await mine.exists()) return;
    await for (final f in mine.list()) {
      final name = f.uri.pathSegments.last;
      if (f is! File || names.contains(name)) continue;
      // Being written now; a forgotten one goes when nothing is downloading.
      if (name.endsWith('.part') && _running > 0) continue;
      await _delete(f);
    }
  }

  /// Deletes every other worker's photos; '' deletes them all (signed out).
  Future<void> keepOnly(String workerId) async {
    _wipes++;
    _known.clear();
    final root = await dir();
    if (!await root.exists()) return;
    await for (final d in root.list()) {
      if (d.uri.pathSegments.where((s) => s.isNotEmpty).last != workerId) await _delete(d);
    }
  }

  static Future<void> _delete(FileSystemEntity e) async {
    try {
      await e.delete(recursive: true);
    } catch (_) {
      // Already gone.
    }
  }
}
