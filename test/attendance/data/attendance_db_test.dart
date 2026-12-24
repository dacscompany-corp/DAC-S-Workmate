import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workmate/attendance/data/attendance_db.dart';
import 'package:workmate/attendance/data/submission_request.dart';
import 'package:workmate/attendance/domain/attendance_record.dart';
import 'package:workmate/attendance/domain/location_verification.dart';
import 'package:workmate/attendance/domain/work_date.dart';

SubmissionRequest request({String eventId = 'e1', TimeDirection d = TimeDirection.timeIn, String captured = '2026-08-18T23:45:00Z', ProjectSystem system = ProjectSystem.pc}) =>
    SubmissionRequest(
      direction: d,
      projectSystem: system,
      projectId: 'p1',
      capturedAt: DateTime.parse(captured),
      trustedAt: DateTime.parse('2026-08-18T23:45:03Z'),
      photoPath: '/files/attendance-photos/$eventId.jpg',
      description: 'Block A',
      eventId: eventId,
      latitude: 14.5,
      longitude: 121.0,
      accuracyMetres: 9,
      wasOffline: true,
      isMock: false,
      permissionDenied: false,
      locationStatus: 'verified',
    );

void main() {
  late AttendanceDb db;
  setUpAll(sqfliteFfiInit);
  setUp(() async => db = await AttendanceDb.open(databaseFactoryFfi, inMemoryDatabasePath, singleInstance: false));
  tearDown(() => db.close());

  test('an office place round-trips through the offline queue', () async {
    await db.insertPending(PendingSubmission.fromRequest(request(system: ProjectSystem.office), workerId: 'w1', projectName: 'Office', createdAt: DateTime.parse('2026-08-18T23:46:00Z')));
    final back = (await db.sendable('w1')).single.toRequest()!;
    expect(back.projectSystem, ProjectSystem.office);
    expect(back.projectId, 'p1');
  });

  test('a queued submission round-trips every field the upload needs', () async {
    await db.insertPending(PendingSubmission.fromRequest(request(), workerId: 'w1', projectName: 'ABC', createdAt: DateTime.parse('2026-08-18T23:46:00Z')));
    final row = (await db.sendable('w1')).single;
    final back = row.toRequest()!;
    expect(back.capturedAt, DateTime.parse('2026-08-18T23:45:00Z'));
    expect(back.trustedAt, DateTime.parse('2026-08-18T23:45:03Z'));
    expect(back.projectSystem, ProjectSystem.pc);
    expect(back.wasOffline, isTrue);
    expect(back.description, 'Block A');
    expect(row.projectName, 'ABC');
    expect(row.toQueued().workerId, 'w1');
  });

  test("the queue is per worker: another worker's rows are invisible", () async {
    await db.insertPending(PendingSubmission.fromRequest(request(), workerId: 'w1', projectName: 'A', createdAt: DateTime.now()));
    expect(await db.sendable('w2'), isEmpty);
    expect(await db.hasPendingFor('w2'), isFalse);
    expect(await db.hasPendingFor('w1'), isTrue);
  });

  test('re-inserting the same event id replaces, never duplicates', () async {
    final p = PendingSubmission.fromRequest(request(), workerId: 'w1', projectName: 'A', createdAt: DateTime.now());
    await db.insertPending(p);
    await db.insertPending(p);
    expect((await db.sendable('w1')).length, 1);
  });

  test('attempts count up; a failed row leaves the sendable queue but stays visible', () async {
    await db.insertPending(PendingSubmission.fromRequest(request(), workerId: 'w1', projectName: 'A', createdAt: DateTime.now()));
    await db.recordAttempt('e1', 'noConnection');
    expect((await db.pendingById('e1'))!.attempts, 1);
    await db.markFailed('e1', 'outsideRadius');
    expect(await db.sendable('w1'), isEmpty);
    expect(await db.hasPendingFor('w1'), isFalse);
    expect((await db.failed('w1')).single.lastError, 'outsideRadius');
  });

  test('hasAnySendable: empty false, any worker true, failed-only false', () async {
    expect(await db.hasAnySendable(), isFalse);
    await db.insertPending(PendingSubmission.fromRequest(request(), workerId: 'w9', projectName: 'A', createdAt: DateTime.now()));
    expect(await db.hasAnySendable(), isTrue);
    await db.markFailed('e1', 'OUTSIDE_RADIUS');
    expect(await db.hasAnySendable(), isFalse);
  });

  test('sendable is oldest first', () async {
    await db.insertPending(PendingSubmission.fromRequest(request(eventId: 'late'), workerId: 'w1', projectName: 'A', createdAt: DateTime.parse('2026-08-19T01:00:00Z')));
    await db.insertPending(PendingSubmission.fromRequest(request(eventId: 'early'), workerId: 'w1', projectName: 'A', createdAt: DateTime.parse('2026-08-19T00:00:00Z')));
    expect((await db.sendable('w1')).map((p) => p.eventId), ['early', 'late']);
  });

  test('a row whose project system is unknown cannot become a request', () async {
    final p = PendingSubmission.fromRequest(request(), workerId: 'w1', projectName: 'A', createdAt: DateTime.now());
    expect(p.copyWithSystem('').toRequest(), isNull);
  });

  test('the record mirror is per worker and per Manila date', () async {
    final r = AttendanceRecord(id: 'r1', workDate: '2026-08-19', status: AttendanceStatus.working, timeInAt: DateTime.parse('2026-08-18T23:45:00Z'), timeInProjectName: 'ABC');
    await db.upsertRecord('w1', r, pending: true);
    final back = (await db.recordFor('w1', '2026-08-19'))!;
    expect(back.pending, isTrue);
    expect(back.timeInAt, DateTime.parse('2026-08-18T23:45:00Z'));
    expect(await db.recordFor('w2', '2026-08-19'), isNull);
    await db.clearRecord('w1', '2026-08-19');
    expect(await db.recordFor('w1', '2026-08-19'), isNull);
  });

  test('history between two dates is newest first', () async {
    for (final d in ['2026-08-17', '2026-08-19', '2026-08-18', '2026-08-25']) {
      await db.upsertRecord('w1', AttendanceRecord(id: d, workDate: d, status: AttendanceStatus.complete, totalMinutes: 480), pending: false);
    }
    expect((await db.recordsBetween('w1', '2026-08-17', '2026-08-19')).map((r) => r.workDate), ['2026-08-19', '2026-08-18', '2026-08-17']);
  });

  test('the project cache replaces (a deactivated project disappears) and keeps fences', () async {
    await db.replaceProjects('w1', [
      const AttendanceProject(system: ProjectSystem.pc, id: 'a', name: 'Alpha', geofence: Geofence(latitude: 14.5, longitude: 121, radiusMetres: 150)),
      const AttendanceProject(system: ProjectSystem.pc, id: 'b', name: 'Beta'),
    ]);
    await db.replaceProjects('w1', [const AttendanceProject(system: ProjectSystem.pc, id: 'a', name: 'Alpha', geofence: Geofence(latitude: 14.5, longitude: 121, radiusMetres: 150))]);
    final list = await db.projects('w1');
    expect(list.map((p) => p.id), ['a']);
    expect(list.single.geofence!.radiusMetres, 150);
    expect(await db.projects('w2'), isEmpty);
  });

  test('a Time Out\'s extra work photos survive the round trip, in order (0119)', () async {
    final r = SubmissionRequest(
      direction: TimeDirection.timeOut,
      projectSystem: ProjectSystem.pc,
      projectId: 'p1',
      capturedAt: DateTime.parse('2026-08-19T09:32:00Z'),
      trustedAt: null,
      photoPath: '/files/e1.jpg',
      photoTakenAt: DateTime.parse('2026-08-19T09:30:00Z'),
      extraPhotos: [
        WorkPhoto(path: '/files/e1-2.jpg', takenAt: DateTime.parse('2026-08-19T09:31:00Z')),
        WorkPhoto(path: '/files/e1-3.jpg', takenAt: DateTime.parse('2026-08-19T09:32:00Z')),
      ],
      description: 'Laid hollow blocks, 2F wall',
      eventId: 'e1',
    );
    await db.insertPending(PendingSubmission.fromRequest(r, workerId: 'w1', projectName: 'A', createdAt: DateTime.now()));
    final row = (await db.sendable('w1')).single;
    expect(row.extraPhotoLocalPaths, ['/files/e1-2.jpg', '/files/e1-3.jpg']);
    expect(row.allPhotoLocalPaths, ['/files/e1.jpg', '/files/e1-2.jpg', '/files/e1-3.jpg']);
    expect(row.toRequest()!.extraPhotos.map((p) => p.path), ['/files/e1-2.jpg', '/files/e1-3.jpg']);
  });

  test('a row with no extras stores null, never an empty list', () async {
    await db.insertPending(PendingSubmission.fromRequest(request(), workerId: 'w1', projectName: 'A', createdAt: DateTime.now()));
    final row = (await db.sendable('w1')).single;
    expect(row.toMap()['extra_photo_local_paths'], isNull);
    expect(row.extraPhotoLocalPaths, isEmpty);
  });

  test('a v1 queue (WorkMate 1029) upgrades to v2 and its Time Out still reads, with no extras (0119)', () async {
    final dir = await Directory.systemTemp.createTemp('wmdbv1');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}${Platform.pathSeparator}attendance.db';
    // The v1 table exactly as 1029 created it.
    final v1 = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, _) => d.execute('''
            create table pending_submission (
              event_id text primary key, worker_id text not null, direction text not null,
              project_system text not null, project_id text not null, project_name text not null,
              captured_at integer not null, trusted_at integer, photo_local_path text not null,
              description text, latitude real, longitude real, accuracy_metres real,
              was_offline integer not null, is_mock integer not null default 0,
              permission_denied integer not null default 0, location_status text,
              attempts integer not null default 0, last_error text,
              failed_permanently integer not null default 0, created_at integer not null)'''),
        ));
    await v1.insert('pending_submission', {
      'event_id': 'old', 'worker_id': 'w1', 'direction': 'OUT', 'project_system': 'pc', 'project_id': 'p1',
      'project_name': 'A', 'captured_at': 1, 'photo_local_path': '/files/old.jpg', 'was_offline': 1, 'created_at': 1,
    });
    await v1.close();

    final upgraded = await AttendanceDb.open(databaseFactoryFfi, path, singleInstance: false);
    addTearDown(upgraded.close);
    final row = (await upgraded.sendable('w1')).single;
    expect(row.eventId, 'old');
    expect(row.extraPhotoLocalPaths, isEmpty);
    expect(row.allPhotoLocalPaths, ['/files/old.jpg']);
    expect(row.toRequest()!.extraPhotos, isEmpty);
    expect(row.workType, isNull, reason: 'both steps ran: 1 to 2 to 3');
  });

  test('the type of work survives the round trip, and is null when there is none (0149)', () async {
    final base = request(d: TimeDirection.timeOut);
    final r = SubmissionRequest(
      direction: base.direction, projectSystem: base.projectSystem, projectId: base.projectId, capturedAt: base.capturedAt,
      trustedAt: base.trustedAt, photoPath: base.photoPath, description: base.description, eventId: 'typed', workType: 'ceiling',
    );
    await db.insertPending(PendingSubmission.fromRequest(r, workerId: 'w1', projectName: 'A', createdAt: DateTime.parse('2026-08-19T09:00:00Z')));
    await db.insertPending(PendingSubmission.fromRequest(request(eventId: 'plain'), workerId: 'w1', projectName: 'A', createdAt: DateTime.parse('2026-08-19T09:01:00Z')));
    final rows = await db.sendable('w1');
    expect(rows.map((p) => p.workType), ['ceiling', null]);
    expect(rows.map((p) => p.toRequest()!.workType), ['ceiling', null]);
    // Preparing the photo files keeps it too.
    expect(r.withPhoto('/files/x.jpg', wasOffline: true).workType, 'ceiling');
  });

  test('a v2 queue (WorkMate 0.24) upgrades to v3 and its waiting Time Out still reads, with no type (0149)', () async {
    final dir = await Directory.systemTemp.createTemp('wmdbv2');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}${Platform.pathSeparator}attendance.db';
    // The v2 table exactly as 0.24 creates it.
    final v2 = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (d, _) => d.execute('''
            create table pending_submission (
              event_id text primary key, worker_id text not null, direction text not null,
              project_system text not null, project_id text not null, project_name text not null,
              captured_at integer not null, trusted_at integer, photo_local_path text not null,
              extra_photo_local_paths text,
              description text, latitude real, longitude real, accuracy_metres real,
              was_offline integer not null, is_mock integer not null default 0,
              permission_denied integer not null default 0, location_status text,
              attempts integer not null default 0, last_error text,
              failed_permanently integer not null default 0, created_at integer not null)'''),
        ));
    await v2.insert('pending_submission', {
      'event_id': 'old', 'worker_id': 'w1', 'direction': 'OUT', 'project_system': 'pc', 'project_id': 'p1',
      'project_name': 'A', 'captured_at': 1, 'photo_local_path': '/files/old.jpg', 'extra_photo_local_paths': '["/files/old-2.jpg","/files/old-3.jpg"]',
      'description': 'Laid hollow blocks, 2F wall', 'was_offline': 1, 'created_at': 1,
    });
    await v2.close();

    final upgraded = await AttendanceDb.open(databaseFactoryFfi, path, singleInstance: false);
    addTearDown(upgraded.close);
    final row = (await upgraded.sendable('w1')).single;
    expect(row.allPhotoLocalPaths, ['/files/old.jpg', '/files/old-2.jpg', '/files/old-3.jpg']);
    expect(row.description, 'Laid hollow blocks, 2F wall');
    expect(row.workType, isNull);
    expect(row.toRequest()!.workType, isNull);
  });
}
