import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:workmate/attendance/domain/attendance_failure.dart';
import 'package:workmate/attendance/domain/attendance_record.dart';
import 'package:workmate/attendance/domain/location_verification.dart';
import 'package:workmate/attendance/domain/work_date.dart';
import 'package:workmate/attendance/domain/work_type.dart';
import 'package:workmate/attendance/flow/time_flow_controller.dart';

import '../fakes.dart';

void main() {
  late FakeAttendance attendance;
  late FakeDevice device;
  late DateTime? trusted;
  late int ids;
  final shutter = DateTime.parse('2026-08-18T23:45:00Z');

  TimeFlowController flow({TimeDirection d = TimeDirection.timeIn, String? position = 'Mason'}) => TimeFlowController(
        direction: d,
        position: position,
        attendance: attendance,
        device: device,
        trustedNow: () async => trusted,
        newId: () => 'event-${++ids}',
      );

  Future<TimeFlowController> atDescribe({TimeDirection d = TimeDirection.timeIn, bool mirrored = false, String path = '/nope/raw.jpg'}) async {
    final c = flow(d: d);
    await c.loadProjects();
    c.selectProject(abc.key);
    c.confirmProject();
    await c.photoTaken(path, shutter, mirrored: mirrored);
    c.acceptPhoto();
    return c;
  }

  setUp(() {
    attendance = FakeAttendance();
    device = FakeDevice();
    trusted = DateTime.parse('2026-08-18T23:45:02Z');
    ids = 0;
  });

  test('the projects load, and a failed load says why instead of looking empty', () async {
    final c = flow();
    expect(c.loadingProjects, isTrue);
    await c.loadProjects();
    expect(c.projects, [abc]);
    expect(c.loadingProjects, isFalse);
    expect(c.failure, isNull);
    attendance.projectsError = const SocketException('down');
    await c.loadProjects();
    expect(c.failure, AttendanceFailure.noConnection);
    expect(c.loadingProjects, isFalse);
  });

  test('the camera opens only once a project is picked', () async {
    final c = flow();
    await c.loadProjects();
    c.confirmProject();
    expect(c.step, FlowStep.pickProject);
    c.selectProject(abc.key);
    c.confirmProject();
    expect(c.step, FlowStep.takePhoto);
    expect(c.stepNumber, 2);
  });

  test('the shutter time and the trusted time are frozen at the shutter', () async {
    final c = await atDescribe();
    expect(c.photo!.capturedAt, shutter);
    expect(c.photo!.trustedAt, DateTime.parse('2026-08-18T23:45:02Z'));
    expect(c.step, FlowStep.describe);
    expect(c.stepNumber, 4);
  });

  test('retake throws the rejected photo away', () async {
    final tmp = await Directory.systemTemp.createTemp('wmflow');
    addTearDown(() => tmp.delete(recursive: true));
    final raw = File('${tmp.path}/raw.jpg')..writeAsBytesSync([1]);
    final c = flow();
    await c.loadProjects();
    c.selectProject(abc.key);
    c.confirmProject();
    await c.photoTaken(raw.path, shutter, mirrored: false);
    c.retake();
    expect(c.step, FlowStep.takePhoto);
    expect(c.photo, isNull);
    expect(raw.existsSync(), isFalse);
  });

  test('back walks one step at a time and says so on the first step', () async {
    final c = await atDescribe();
    expect(c.back(), isTrue);
    expect(c.step, FlowStep.checkPhoto);
    expect(c.back(), isTrue);
    expect(c.step, FlowStep.takePhoto);
    expect(c.photo, isNull);
    expect(c.back(), isTrue);
    expect(c.step, FlowStep.pickProject);
    expect(c.back(), isFalse);
  });

  test('SUBMIT sends the frozen shutter, the fix, the note and the mirror flag', () async {
    final c = await atDescribe(mirrored: true);
    c.setDescription('  Block A  ');
    await c.submit();
    expect(c.step, FlowStep.confirmed);
    expect(c.saved!.status, AttendanceStatus.working);
    final r = attendance.submitted.single;
    expect(r.capturedAt, shutter);
    expect(r.trustedAt, DateTime.parse('2026-08-18T23:45:02Z'));
    expect(r.photoPath, '/nope/raw.jpg');
    expect(r.description, 'Block A');
    expect(r.projectSystem, ProjectSystem.pc);
    expect(r.projectId, 'p1');
    expect(r.latitude, 14.5995);
    expect(r.accuracyMetres, 8);
    expect(r.eventId, 'event-1');
    expect(r.locationStatus, 'project_geofence_unavailable');
    expect(attendance.mirrored.single, isTrue);
  });

  test('an empty note is sent as no note', () async {
    final c = await atDescribe();
    c.setDescription('   ');
    await c.submit();
    expect(attendance.submitted.single.description, isNull);
  });

  test('a retry reuses the same event id and keeps the photo', () async {
    final c = await atDescribe();
    attendance.submitError = const SocketException('down');
    await c.submit();
    expect(c.failure, AttendanceFailure.noConnection);
    expect(c.step, FlowStep.describe);
    expect(c.photo, isNotNull);
    attendance.submitError = null;
    await c.submit();
    expect(attendance.submitted.map((r) => r.eventId).toSet(), {'event-1'});
    expect(c.step, FlowStep.confirmed);
  });

  test('a fake location is refused on the phone and never sent', () async {
    device.fix = const DeviceFix(latitude: 14.5995, longitude: 120.9842, accuracyMetres: 8, isMock: true);
    final c = await atDescribe();
    await c.submit();
    expect(c.failure, AttendanceFailure.mockLocation);
    expect(attendance.submitted, isEmpty);
    expect(c.submitting, isFalse);
  });

  test('outside the cached fence is refused on the phone', () async {
    attendance.projects = [abc.withGeofence(const Geofence(latitude: 14.5995, longitude: 120.9842, radiusMetres: 150))];
    device.fix = const DeviceFix(latitude: 14.6095, longitude: 120.9842, accuracyMetres: 8);
    final c = await atDescribe();
    await c.submit();
    expect(c.failure, AttendanceFailure.outsideRadius);
    expect(attendance.submitted, isEmpty);
  });

  test('Location switched off is refused with its own reason', () async {
    device.fix = const DeviceFix(locationDisabled: true);
    final c = await atDescribe();
    await c.submit();
    expect(c.failure, AttendanceFailure.locationDisabled);
  });

  test('a vague fix is recorded and flagged, not refused', () async {
    device.fix = const DeviceFix(latitude: 14.5995, longitude: 120.9842, accuracyMetres: 300);
    final c = await atDescribe();
    await c.submit();
    expect(attendance.submitted.single.locationStatus, 'low_accuracy');
    expect(c.step, FlowStep.confirmed);
  });

  group('Office places (0129)', () {
    const office = AttendanceProject(system: ProjectSystem.office, id: 'o1', name: "DAC's Office");
    const fence = Geofence(latitude: 14.5995, longitude: 120.9842, radiusMetres: 40);

    Future<TimeFlowController> officeDescribe() async {
      final c = flow();
      await c.loadProjects();
      c.selectProject(office.key);
      c.confirmProject();
      await c.photoTaken('/nope/raw.jpg', shutter, mirrored: false);
      c.acceptPhoto();
      return c;
    }

    test('a vague fix at an Office is refused on the phone and nothing is sent', () async {
      attendance.projects = [office.withGeofence(fence)];
      device.fix = const DeviceFix(latitude: 14.5995, longitude: 120.9842, accuracyMetres: 300);
      final c = await officeDescribe();
      await c.submit();
      expect(c.failure, AttendanceFailure.officeLocationUnsure);
      expect(attendance.submitted, isEmpty);
    });

    test('an Office with no cached fence is sent, not refused here (the server judges)', () async {
      attendance.projects = [office];
      device.fix = const DeviceFix(latitude: 14.5995, longitude: 120.9842, accuracyMetres: 8);
      final c = await officeDescribe();
      await c.submit();
      expect(c.failure, isNull);
      expect(attendance.submitted.single.projectSystem, ProjectSystem.office);
    });

    test('outside a known Office fence is still refused on the phone', () async {
      attendance.projects = [office.withGeofence(fence)];
      device.fix = const DeviceFix(latitude: 14.6095, longitude: 120.9842, accuracyMetres: 8);
      final c = await officeDescribe();
      await c.submit();
      expect(c.failure, AttendanceFailure.outsideRadius);
      expect(attendance.submitted, isEmpty);
    });

    test('crew with no fence and no fix is unchanged: recorded, not refused', () async {
      device.fix = const DeviceFix();
      final c = await atDescribe();
      await c.submit();
      expect(c.failure, isNull);
      expect(attendance.submitted.single.locationStatus, 'location_unavailable');
    });
  });
  test('a second tap while sending does nothing', () async {
    final c = await atDescribe();
    attendance.submitGate = Completer();
    final first = c.submit();
    final second = c.submit();
    expect(c.submitting, isTrue);
    attendance.submitGate!.complete();
    await Future.wait([first, second]);
    expect(attendance.submitted.length, 1);
  });

  test('chips add to the note without losing typing', () async {
    final c = await atDescribe();
    c.setDescription('Gate 2');
    c.toggleChip('Masonry');
    expect(c.description, 'Gate 2, Masonry');
    c.toggleChip('Masonry');
    expect(c.description, 'Gate 2');
  });

  test('leaving the flow deletes a photo that was never submitted', () async {
    final tmp = await Directory.systemTemp.createTemp('wmflow');
    addTearDown(() => tmp.delete(recursive: true));
    final raw = File('${tmp.path}/raw.jpg')..writeAsBytesSync([1]);
    final c = await atDescribe(path: raw.path);
    c.abandon();
    expect(raw.existsSync(), isFalse);
  });

  test('leaving after a submit never deletes the filed photo', () async {
    final tmp = await Directory.systemTemp.createTemp('wmflow');
    addTearDown(() => tmp.delete(recursive: true));
    final raw = File('${tmp.path}/raw.jpg')..writeAsBytesSync([1]);
    final c = await atDescribe(path: raw.path);
    await c.submit();
    c.abandon();
    expect(raw.existsSync(), isTrue);
  });

  test('back while sending changes nothing and keeps the photo', () async {
    final tmp = await Directory.systemTemp.createTemp('wmflow');
    addTearDown(() => tmp.delete(recursive: true));
    final raw = File('${tmp.path}/raw.jpg')..writeAsBytesSync([1]);
    final c = await atDescribe(path: raw.path);
    attendance.submitGate = Completer();
    final submitFuture = c.submit();
    // In-flight: location fix is being read, or submit is waiting on the gate.
    expect(c.step, FlowStep.describe);
    expect(c.back(), isTrue);
    expect(c.step, FlowStep.describe);
    expect(c.photo, isNotNull);
    expect(raw.existsSync(), isTrue);
    expect(c.back(), isTrue);
    expect(c.step, FlowStep.describe);
    expect(c.photo, isNotNull);
    expect(raw.existsSync(), isTrue);
    // Complete the submit and verify it succeeds.
    attendance.submitGate!.complete();
    await submitFuture;
    expect(c.step, FlowStep.confirmed);
  });

  test('leaving while sending never deletes the photo', () async {
    final tmp = await Directory.systemTemp.createTemp('wmflow');
    addTearDown(() => tmp.delete(recursive: true));
    final raw = File('${tmp.path}/raw.jpg')..writeAsBytesSync([1]);
    final c = await atDescribe(path: raw.path);
    attendance.submitGate = Completer();
    final submitFuture = c.submit();
    // In-flight: location fix is being read, or submit is waiting on the gate.
    expect(c.photo, isNotNull);
    c.abandon();
    expect(raw.existsSync(), isTrue);
    // Complete the submit and verify it succeeds.
    attendance.submitGate!.complete();
    await submitFuture;
    expect(c.step, FlowStep.confirmed);
  });

  group('Time Out work photos (0119)', () {
    late Directory tmp;
    setUp(() async => tmp = await Directory.systemTemp.createTemp('wmwork'));
    tearDown(() async {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });

    File raw(int i) => File('${tmp.path}/raw-$i.jpg')..writeAsBytesSync([i]);
    DateTime shot(int i) => DateTime.parse('2026-08-19T02:00:00Z').add(Duration(minutes: i));

    Future<TimeFlowController> atWorkPhotos(int n, {String? position = 'Mason', AttendanceProject project = abc}) async {
      final c = flow(d: TimeDirection.timeOut, position: position);
      await c.loadProjects();
      c.selectProject(project.key);
      c.confirmProject();
      for (var i = 0; i < n; i++) {
        await c.photoTaken(raw(i).path, shot(i), mirrored: false);
      }
      return c;
    }

    test('photos stay on the photo step and count up; 3 open the note', () async {
      final c = await atWorkPhotos(2);
      expect(c.takesWorkPhotos, isTrue);
      expect(c.step, FlowStep.takePhoto);
      expect(c.workPhotos.length, 2);
      expect(c.workPhotosReady, isFalse);
      c.confirmWorkPhotos();
      expect(c.step, FlowStep.takePhoto);
      await c.photoTaken(raw(2).path, shot(2), mirrored: false);
      expect(c.workPhotosReady, isTrue);
      c.confirmWorkPhotos();
      expect(c.step, FlowStep.describe);
      expect(c.stepNumber, 3);
      expect(c.totalSteps, 3);
    });

    test('a 7th photo is refused and its file deleted', () async {
      final c = await atWorkPhotos(6);
      expect(c.canAddWorkPhoto, isFalse);
      final seventh = raw(7);
      await c.photoTaken(seventh.path, shot(7), mirrored: false);
      expect(c.workPhotos.length, 6);
      expect(seventh.existsSync(), isFalse);
    });

    test('Back from the note keeps the photos; deleting one closes the gate', () async {
      final c = await atWorkPhotos(3);
      c.confirmWorkPhotos();
      expect(c.back(), isTrue);
      expect(c.step, FlowStep.takePhoto);
      expect(c.workPhotos.length, 3);
      final first = c.workPhotos.first.path;
      c.removeWorkPhoto(0);
      expect(File(first).existsSync(), isFalse);
      expect(c.workPhotos.length, 2);
      expect(c.workPhotosReady, isFalse);
    });

    test('Back to the project step keeps the photos', () async {
      final c = await atWorkPhotos(3);
      expect(c.back(), isTrue);
      expect(c.step, FlowStep.pickProject);
      expect(c.workPhotos.length, 3);
      expect(c.workPhotos.every((p) => File(p.path).existsSync()), isTrue);
    });

    test('the note gates SUBMIT', () async {
      final c = await atWorkPhotos(3);
      c.confirmWorkPhotos();
      c.setDescription('Laid blocks');
      expect(c.noteReady, isFalse);
      expect(c.noteCharsMissing, 4);
      await c.submit();
      expect(attendance.submitted, isEmpty);
      c.setDescription(' ' * 20);
      expect(c.noteReady, isFalse);
      c.setDescription('Laid hollow blocks, 2F');
      expect(c.noteReady, isTrue);
      expect(c.noteCharsMissing, 0);
    });

    test('submit refuses fewer than 3 photos even if called', () async {
      final c = await atWorkPhotos(3);
      c.confirmWorkPhotos();
      c.setDescription('Laid hollow blocks, 2F');
      c.back();
      c.removeWorkPhoto(2);
      await c.submit();
      expect(attendance.submitted, isEmpty);
    });

    test('submit sends the last shutter as the time and the first photo as the main one', () async {
      trusted = DateTime.parse('2026-08-19T02:02:05Z');
      final c = await atWorkPhotos(3);
      c.confirmWorkPhotos();
      c.setDescription('  Laid hollow blocks, 2F  ');
      await c.submit();
      final r = attendance.submitted.single;
      expect(r.direction, TimeDirection.timeOut);
      expect(r.capturedAt, shot(2));
      expect(r.trustedAt, DateTime.parse('2026-08-19T02:02:05Z'));
      expect(r.photoPath, c.workPhotos[0].path);
      expect(r.photoTakenAt, shot(0));
      expect(r.extraPhotos.map((p) => p.path), [c.workPhotos[1].path, c.workPhotos[2].path]);
      expect(r.extraPhotos.map((p) => p.takenAt), [shot(1), shot(2)]);
      expect(r.description, 'Laid hollow blocks, 2F');
      expect(c.step, FlowStep.confirmed);
      expect(c.shutterPhoto!.capturedAt, shot(2));
    });

    group('type of work (0149)', () {
      const office = AttendanceProject(system: ProjectSystem.office, id: 'o1', name: "DAC's Office");
      const note = 'Helped with boards'; // over 15 characters

      Future<TimeFlowController> atNote({String? position = 'Helper', AttendanceProject project = abc}) async {
        attendance.projects = [abc, office];
        final c = await atWorkPhotos(3, position: position, project: project);
        c.confirmWorkPhotos();
        c.setDescription(note);
        return c;
      }

      test('asked only on a Time Out, of a general position, at a project', () async {
        expect((await atNote()).asksWorkType, isTrue);
        expect((await atNote(position: 'Team Leader (Team A)')).asksWorkType, isTrue);
        expect((await atNote(position: null)).asksWorkType, isTrue);
        expect((await atNote(position: 'Mason')).asksWorkType, isFalse);
        expect((await atNote(project: office)).asksWorkType, isFalse, reason: 'the Office is not a site');
        final timeIn = flow(position: 'Helper');
        await timeIn.loadProjects();
        timeIn.selectProject(abc.key);
        expect(timeIn.asksWorkType, isFalse);
      });

      test('a helper cannot SUBMIT without one, even if called; nothing is chosen for them', () async {
        final c = await atNote();
        expect(c.workType, isNull);
        expect(c.noteReady, isTrue);
        expect(c.describeReady, isFalse);
        await c.submit();
        expect(attendance.submitted, isEmpty);
        c.selectWorkType(WorkType.ceiling);
        expect(c.describeReady, isTrue);
        c.setDescription('short');
        expect(c.describeReady, isFalse, reason: 'the note is still needed');
      });

      test('a trade needs only the note; Time In needs neither', () async {
        expect((await atNote(position: 'Mason')).describeReady, isTrue);
        expect((await atDescribe()).describeReady, isTrue);
      });

      test('another tap replaces it, and going back to the photos keeps it', () async {
        final c = await atNote();
        c.selectWorkType(WorkType.ceiling);
        c.selectWorkType(WorkType.painting);
        expect(c.workType, WorkType.painting);
        c.back();
        c.confirmWorkPhotos();
        expect(c.workType, WorkType.painting);
      });

      test('a tap on another type while it is being sent changes nothing: the confirmation shows what was sent', () async {
        final c = await atNote();
        c.selectWorkType(WorkType.ceiling);
        attendance.submitGate = Completer();
        final sending = c.submit();
        await pumpEventQueue();
        c.selectWorkType(WorkType.painting);
        attendance.submitGate!.complete();
        await sending;
        expect(c.step, FlowStep.confirmed);
        expect(attendance.submitted.single.workType, 'ceiling');
        expect(c.workType, WorkType.ceiling);
      });

      test('SUBMIT sends the type; a trade, Time In and the Office send none', () async {
        final c = await atNote();
        c.selectWorkType(WorkType.ceiling);
        await c.submit();
        expect(attendance.submitted.last.workType, 'ceiling');
        await (await atNote(position: 'Mason')).submit();
        expect(attendance.submitted.last.workType, isNull);
        await (await atDescribe()).submit();
        expect(attendance.submitted.last.workType, isNull);
        expect(attendance.submitted.length, 3);

        // Chosen for a site, then the site was changed to the Office.
        final moved = await atNote();
        moved.selectWorkType(WorkType.ceiling);
        moved.back();
        moved.back();
        moved.selectProject(office.key);
        moved.confirmProject();
        moved.confirmWorkPhotos();
        device.fix = const DeviceFix(latitude: 14.5995, longitude: 120.9842, accuracyMetres: 8);
        await moved.submit();
        expect(attendance.submitted.length, 4);
        expect(attendance.submitted.last.workType, isNull);
      });
    });

    test('abandon deletes every work photo', () async {
      final c = await atWorkPhotos(3);
      final paths = c.workPhotos.map((p) => p.path).toList();
      c.abandon();
      expect(paths.any((p) => File(p).existsSync()), isFalse);
    });

    test('Time In is untouched: four steps, the note optional', () async {
      final c = await atDescribe();
      expect(c.takesWorkPhotos, isFalse);
      expect(c.totalSteps, 4);
      expect(c.noteReady, isTrue);
      expect(c.shutterPhoto, c.photo);
    });
  });

  test('one event id per flow', () {
    final a = flow();
    final b = flow();
    expect(a.eventId, 'event-1');
    expect(b.eventId, 'event-2');
  });
}
