import 'dart:io';

import '../device/device_bridge.dart';
import '../domain/attendance_record.dart';
import '../domain/photo_overlay.dart';
import '../domain/today_reconcile.dart';
import '../domain/work_date.dart';
import '../sync/upload_scheduler.dart';
import 'attendance_api.dart';
import 'attendance_db.dart';
import 'attendance_remote.dart';
import 'submission_request.dart';

/// Offline-first attendance. The UI never waits on the network to confirm
/// attendance: SUBMIT writes the photo, queues the row, updates the mirror and
/// returns — all on the phone. The upload happens afterwards in the background.
class AttendanceRepository implements AttendanceApi {
  AttendanceRepository({
    required this.db,
    required this.remote,
    required this.device,
    required this.scheduler,
    required this.currentWorkerId,
    required this.photoDir,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AttendanceDb db;
  final AttendanceRemote remote;
  final DeviceBridge device;
  final UploadScheduler scheduler;

  /// The worker the app let in (signed in, eligible, Terms accepted: the Ready
  /// state), or '' when nobody; never a guess from the session. Scope for EVERY
  /// local read and write.
  final String Function() currentWorkerId;

  /// App-private directory for queued photos (never the gallery).
  final Future<Directory> Function() photoDir;
  final DateTime Function() _now;

  @override
  Future<AttendanceRecord> submit(SubmissionRequest r, {bool mirrorPhoto = false}) async {
    final workerId = currentWorkerId();
    // Nothing may be queued or mirrored under nobody.
    if (workerId.isEmpty) throw StateError('AUTH_REQUIRED');
    final workDate = WorkDate.of(r.capturedAt).iso;
    // Matched on the PAIR — an id alone is ambiguous across systems.
    final projectName = (await db.projects(workerId))
            .where((p) => p.id == r.projectId && p.system == r.projectSystem)
            .map((p) => p.name)
            .firstOrNull ??
        '';

    // Caption burned in and compressed BEFORE the row is queued: a pending row
    // must point at the exact bytes that will be uploaded.
    final dir = await photoDir();
    await dir.create(recursive: true);
    final prepared = await _prepare(
      source: r.photoPath,
      target: '${dir.path}${Platform.pathSeparator}${r.eventId}.jpg',
      caption: photoOverlayCaption(projectName, r.photoTakenAt ?? r.capturedAt),
      mirror: mirrorPhoto,
    );
    // A Time Out's other work photos (0119), each stamped with its OWN shutter.
    final extras = <String>[];
    for (var i = 0; i < r.extraPhotos.length; i++) {
      final photo = r.extraPhotos[i];
      extras.add(await _prepare(
        source: photo.path,
        target: '${dir.path}${Platform.pathSeparator}${r.eventId}-${i + 2}.jpg',
        caption: photoOverlayCaption(projectName, photo.takenAt),
        mirror: photo.mirrored,
      ));
    }
    // Decided HERE, at capture time — the upload happens later, with signal by definition.
    final queued = r.withPhoto(prepared, wasOffline: !await device.isOnline(), extraPaths: extras);

    await db.insertPending(PendingSubmission.fromRequest(queued, workerId: workerId, projectName: projectName, createdAt: _now()));
    final mirror = await _mirrorAfter(workerId, queued, workDate, projectName);
    await db.upsertRecord(workerId, mirror, pending: true);
    try {
      await scheduler.enqueue(r.eventId);
    } catch (_) {
      // The row is saved; the periodic sweeper is the backstop.
    }
    return mirror;
  }

  /// Today from the mirror; the network only CORRECTS it. Throws the network
  /// error only when there is genuinely nothing to show (Unknown).
  @override
  Future<AttendanceRecord?> today() async {
    final workerId = currentWorkerId();
    final workDate = WorkDate.of(_now()).iso;
    final cached = await db.recordFor(workerId, workDate);
    final hasPending = (await db.sendable(workerId)).any((p) => WorkDate.of(p.capturedAt).iso == workDate);

    AttendanceRecord? fresh;
    Object? error;
    var answered = false;
    try {
      fresh = await remote.today(workDate);
      answered = true;
    } catch (e) {
      error = e;
    }

    switch (reconcileToday(serverAnswered: answered, server: fresh, cached: cached, hasPending: hasPending)) {
      case TodayUse(:final record):
        // Only write back what the SERVER said, and never over a mirror that a queued row still owns.
        if (answered && fresh != null && !hasPending) await db.upsertRecord(workerId, record, pending: hasPending);
        return record.copyWith(pending: hasPending);
      case TodayClear():
        await db.clearRecord(workerId, workDate);
        return null;
      case TodayUnknown():
        throw error!;
    }
  }

  @override
  Future<String?> timeInFolderToday() async {
    try {
      final workDate = WorkDate.of(_now()).iso;
      final unsent = (await db.sendable(currentWorkerId()))
          .where((p) =>
              p.direction == TimeDirection.timeIn.wire &&
              p.projectSystem == ProjectSystem.pc.wire &&
              WorkDate.of(p.capturedAt).iso == workDate)
          .toList()
        ..sort((a, b) => a.capturedAtMs.compareTo(b.capturedAtMs));
      if (unsent.isNotEmpty) return unsent.last.projectId;
      return (await today())?.timeInFolderId;
    } catch (_) {
      return null;
    }
  }

  /// History, mirrored as it is fetched; served from the mirror offline. An
  /// empty mirror and an unreachable server are different answers.
  @override
  Future<HistoryAnswer> history(String from, String to) async {
    final workerId = currentWorkerId();
    try {
      final records = await remote.history(from, to);
      // Days with a sendable queue row belong to the phone until they upload.
      final pendingDates = (await db.sendable(workerId)).map((p) => WorkDate.of(p.capturedAt).iso).toSet();
      final out = <AttendanceRecord>[];
      final seen = <String>{};
      for (final r in records) {
        seen.add(r.workDate);
        if (pendingDates.contains(r.workDate)) {
          final mirror = await db.recordFor(workerId, r.workDate);
          out.add(mirror?.copyWith(pending: true) ?? r);
          continue;
        }
        await db.upsertRecord(workerId, r, pending: false);
        out.add(r);
      }
      for (final d in pendingDates) {
        if (seen.contains(d) || d.compareTo(from) < 0 || d.compareTo(to) > 0) continue;
        final mirror = await db.recordFor(workerId, d);
        if (mirror != null) out.add(mirror.copyWith(pending: true));
      }
      out.sort((a, b) => b.workDate.compareTo(a.workDate));
      return HistoryAnswer(records: out, fromServer: true);
    } catch (_) {
      final cached = await db.recordsBetween(workerId, from, to);
      if (cached.isNotEmpty) return HistoryAnswer(records: cached, fromServer: false);
      rethrow;
    }
  }

  /// Projects, cached per worker (a different worker may have a different owner).
  @override
  Future<List<AttendanceProject>> activeProjects() async {
    final workerId = currentWorkerId();
    try {
      final fetched = await remote.activeProjects();
      // 0129: a fence fetch that failed comes back with no fences. Never let that wipe a
      // cached Office fence (crew places are cached exactly as before).
      final projects = await _keepOfficeFences(workerId, fetched);
      if (projects.isNotEmpty) await db.replaceProjects(workerId, projects);
      return projects;
    } catch (_) {
      final cached = await db.projects(workerId);
      if (cached.isNotEmpty) return cached;
      rethrow;
    }
  }

  Future<List<AttendanceProject>> _keepOfficeFences(String workerId, List<AttendanceProject> fetched) async {
    if (!fetched.any((p) => p.system == ProjectSystem.office && p.geofence == null)) return fetched;
    final cached = {for (final p in await db.projects(workerId)) p.key: p};
    return [
      for (final p in fetched)
        p.system == ProjectSystem.office && p.geofence == null && cached[p.key]?.geofence != null
            ? p.withGeofence(cached[p.key]!.geofence)
            : p,
    ];
  }

  @override
  Future<List<PendingSubmission>> refusedSubmissions() async {
    final workerId = currentWorkerId();
    if (workerId.isEmpty) return const [];
    return db.failed(workerId);
  }

  @override
  Future<int> waitingCount() async {
    final workerId = currentWorkerId();
    if (workerId.isEmpty) return 0;
    return (await db.sendable(workerId)).length;
  }

  @override
  Future<void> dismissRefused(String eventId) async {
    final row = await db.pendingById(eventId);
    // Only this worker's own, and only a refused row: a sendable one is still owed to the server.
    if (row == null || row.workerId != currentWorkerId() || !row.failedPermanently) return;
    await db.deletePending(eventId);
    for (final path in row.allPhotoLocalPaths) {
      try {
        await File(path).delete();
      } catch (_) {
        // Already gone; the row was the thing that mattered.
      }
    }
  }

  /// The preparer deletes each raw capture once its copy is made. If a later
  /// photo of the same Time Out fails, the retry (same event id, same targets)
  /// reuses the copies already made instead of failing on the missing raw file.
  Future<String> _prepare({required String source, required String target, required String caption, required bool mirror}) async {
    if (!File(source).existsSync() && File(target).existsSync()) return target;
    return device.preparePhoto(source: source, target: target, caption: caption, mirror: mirror);
  }

  Future<AttendanceRecord> _mirrorAfter(String workerId, SubmissionRequest r, String workDate, String projectName) async {
    final existing = await db.recordFor(workerId, workDate);
    if (r.direction == TimeDirection.timeIn) {
      return AttendanceRecord(
        id: existing?.id ?? workDate,
        workDate: workDate,
        status: AttendanceStatus.working,
        timeInAt: r.capturedAt.toUtc(),
        timeInProjectName: projectName,
        pending: true,
      );
    }
    final timeIn = existing?.timeInAt;
    return AttendanceRecord(
      id: existing?.id ?? workDate,
      workDate: workDate,
      status: AttendanceStatus.complete,
      timeInAt: timeIn,
      timeOutAt: r.capturedAt.toUtc(),
      timeInProjectName: existing?.timeInProjectName,
      timeOutProjectName: projectName,
      // Optimistic; replaced by the server's own calculation when the upload lands.
      totalMinutes: timeIn == null ? null : r.capturedAt.difference(timeIn).inMinutes,
      pending: true,
    );
  }
}
