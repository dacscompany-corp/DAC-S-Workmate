import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/attendance_api.dart';
import '../data/submission_request.dart';
import '../device/device_bridge.dart';
import '../domain/attendance_failure.dart';
import '../domain/attendance_record.dart';
import '../domain/description_chips.dart';
import '../domain/event_id.dart';
import '../domain/location_verification.dart';
import '../domain/work_date.dart';
import '../domain/work_photos.dart';
import '../domain/work_type.dart';

/// The four steps of the design, plus the confirmation that ends them.
enum FlowStep { pickProject, takePhoto, checkPhoto, describe, confirmed }

/// The documented default (§36 / migration 0068). It only changes which label
/// a flagged record carries: low accuracy is recorded, never refused.
const minAccuracyMetres = 50.0;

/// A photo on disk and its shutter moment — by the phone's clock and by the
/// clock the worker cannot change (0078; null when it cannot vouch).
class CapturedPhoto {
  const CapturedPhoto({required this.path, required this.capturedAt, required this.trustedAt, required this.mirrored});
  final String path;
  final DateTime capturedAt;
  final DateTime? trustedAt;

  /// Front camera: shown and filed mirrored, as previewed.
  final bool mirrored;
}

/// ONE flow for both directions (Time Out is "the same five, in brown").
/// Ported from DACS Attendance's TimeFlowViewModel.
///
/// Since 0119 Time Out takes no face photo: 3 to 6 WORK photos on the photo
/// step (no "Is this photo clear?" step), then a required note. Three steps.
/// Since 0149 the note step also asks a helper which type of work it was.
class TimeFlowController extends ChangeNotifier {
  TimeFlowController({
    required this.direction,
    required AttendanceApi attendance,
    required DeviceBridge device,
    required Future<DateTime?> Function() trustedNow,
    this.position,
    String Function()? newId,
  })  : _attendance = attendance,
        _device = device,
        _trustedNow = trustedNow,
        eventId = (newId ?? newEventId)();

  final TimeDirection direction;

  /// The worker's position: it decides who is asked the type of work.
  final String? position;

  /// The idempotency key for THIS submission, minted once and reused for
  /// every retry: a fresh id per attempt would turn one retried Time In into two.
  final String eventId;

  final AttendanceApi _attendance;
  final DeviceBridge _device;
  final Future<DateTime?> Function() _trustedNow;

  FlowStep _step = FlowStep.pickProject;
  List<AttendanceProject> _projects = const [];
  bool _loadingProjects = true;
  String? _selectedKey;
  CapturedPhoto? _photo;
  final List<CapturedPhoto> _workPhotos = [];
  String _description = '';
  WorkType? _workType;
  bool _submitting = false;
  AttendanceFailure? _failure;
  AttendanceRecord? _saved;
  bool _disposed = false;

  FlowStep get step => _step;
  List<AttendanceProject> get projects => _projects;
  bool get loadingProjects => _loadingProjects;
  String? get selectedKey => _selectedKey;
  CapturedPhoto? get photo => _photo;
  String get description => _description;
  bool get submitting => _submitting;
  AttendanceFailure? get failure => _failure;
  AttendanceRecord? get saved => _saved;

  /// Matched on "system:id": since 0059 an id alone is ambiguous.
  AttendanceProject? get selectedProject => _projects.where((p) => p.key == _selectedKey).firstOrNull;

  /// Time Out records work photos, not a face (0119).
  bool get takesWorkPhotos => direction == TimeDirection.timeOut;

  /// The Time Out work photos taken so far, in order.
  List<CapturedPhoto> get workPhotos => List.unmodifiable(_workPhotos);
  bool get canAddWorkPhoto => _workPhotos.length < maxWorkPhotos;
  bool get workPhotosReady => _workPhotos.length >= minWorkPhotos;

  /// Time In: the note is optional. Time Out: 15+ characters, trimmed.
  bool get noteReady => !takesWorkPhotos || noteCharsMissing == 0;
  int get noteCharsMissing => takesWorkPhotos ? workNoteCharsMissing(_description) : 0;

  /// Time Out at a project, by someone whose position is not a trade (0149).
  /// Not at an Office: it is not a site, so it is not in the progress report.
  bool get asksWorkType =>
      takesWorkPhotos && positionIsGeneral(position) && selectedProject != null && selectedProject!.system != ProjectSystem.office;

  /// Nothing is picked for them, so yesterday's answer is never sent by mistake.
  WorkType? get workType => _workType;

  /// SUBMIT may be pressed: the note, and the type of work when it is asked.
  bool get describeReady => noteReady && (!asksWorkType || _workType != null);

  /// The photo whose shutter is the record's time: Time In's photo, or the LAST work photo.
  CapturedPhoto? get shutterPhoto => takesWorkPhotos ? _workPhotos.lastOrNull : _photo;

  /// "Step N of 4" (Time In) or "of 3" (Time Out). Confirmation is not a step.
  int get totalSteps => takesWorkPhotos ? 3 : 4;
  int get stepNumber => switch (_step) {
        FlowStep.pickProject => 1,
        FlowStep.takePhoto => 2,
        FlowStep.checkPhoto => takesWorkPhotos ? 2 : 3,
        FlowStep.describe || FlowStep.confirmed => totalSteps,
      };

  Future<void> loadProjects() async {
    _loadingProjects = true;
    _failure = null;
    _notify();
    try {
      _projects = await _attendance.activeProjects();
    } catch (e) {
      // An empty picker and a failed fetch look identical, and only one is fixed by waiting.
      _failure = AttendanceFailure.of(e);
    }
    _loadingProjects = false;
    _notify();
  }

  void selectProject(String key) {
    _selectedKey = key;
    _failure = null;
    _notify();
  }

  void confirmProject() {
    if (selectedProject == null) return;
    _step = FlowStep.takePhoto;
    _notify();
  }

  /// The capture, frozen at the shutter: its time, and the trusted time now.
  /// Time Out: added to the work photos and the camera stays open; past the
  /// cap the file is thrown away.
  Future<void> photoTaken(String path, DateTime capturedAt, {required bool mirrored}) async {
    if (takesWorkPhotos && !canAddWorkPhoto) {
      _deleteFile(path);
      return;
    }
    DateTime? trusted;
    try {
      trusted = await _trustedNow();
    } catch (_) {
      // "Cannot vouch" is null, never a guess.
    }
    final photo = CapturedPhoto(path: path, capturedAt: capturedAt, trustedAt: trusted, mirrored: mirrored);
    if (takesWorkPhotos) {
      // Checked again: two shutters can both pass the first check while waiting on the clock.
      if (!canAddWorkPhoto) {
        _deleteFile(path);
        return;
      }
      _workPhotos.add(photo);
    } else {
      _photo = photo;
      _step = FlowStep.checkPhoto;
    }
    _failure = null;
    _notify();
  }

  /// Deletes one Time Out work photo, file and all.
  void removeWorkPhoto(int index) {
    if (index < 0 || index >= _workPhotos.length) return;
    _deleteFile(_workPhotos.removeAt(index).path);
    _notify();
  }

  /// Time Out: on to the note, once there are enough work photos.
  void confirmWorkPhotos() {
    if (!takesWorkPhotos || !workPhotosReady) return;
    _step = FlowStep.describe;
    _failure = null;
    _notify();
  }

  void retake() {
    _discardPhoto();
    _step = FlowStep.takePhoto;
    _notify();
  }

  void acceptPhoto() {
    if (_photo == null) return;
    _step = FlowStep.describe;
    _notify();
  }

  void setDescription(String value) {
    _description = value;
    _notify();
  }

  /// Not while it is being sent: the confirmation must show what was sent.
  void selectWorkType(WorkType type) {
    if (_submitting) return;
    _workType = type;
    _notify();
  }

  void toggleChip(String chip) {
    _description = toggleDescriptionChip(_description, chip);
    _notify();
  }

  /// One step back. False on the first step (and after confirming): the
  /// caller leaves the flow.
  bool back() {
    // Do not navigate while submit() is reading the photo from disk.
    if (_submitting) return true;
    switch (_step) {
      case FlowStep.pickProject:
      case FlowStep.confirmed:
        return false;
      case FlowStep.takePhoto:
        // Time Out keeps its work photos: the caption is burned in at SUBMIT,
        // with the project picked then.
        _step = FlowStep.pickProject;
      case FlowStep.checkPhoto:
        _discardPhoto();
        _step = FlowStep.takePhoto;
      case FlowStep.describe:
        _step = takesWorkPhotos ? FlowStep.takePhoto : FlowStep.checkPhoto;
    }
    _failure = null;
    _notify();
    return true;
  }

  Future<void> submit() async {
    // Guards the commonest duplicate: a slow phone and a second tap.
    if (_submitting) return;
    final project = selectedProject;
    final photo = shutterPhoto;
    if (project == null || photo == null) return;
    // The app enforces the Time Out rule itself; the server only re-checks it.
    if (takesWorkPhotos && !(workPhotosReady && describeReady)) return;
    _submitting = true;
    _failure = null;
    _notify();

    // The location is read NOW, a few seconds after the shutter, standing in
    // the same place — the shutter itself never waits on GPS.
    final fix = await _device.currentFix();
    // The same rule the server applies (0069), with the fence the phone cached,
    // so an OFFLINE worker is told at the gate instead of days later.
    final check = checkLocation(fix, project.geofence, minAccuracyMetres: minAccuracyMetres);
    // requireGeofence stays FALSE on the device: whether a fence is mandatory
    // is the server's ruling, against config the phone does not hold. An Office
    // the phone holds no fence for is likewise sent, never refused here (0129).
    // 0129: an Office is strict - anything short of verified refuses.
    final strict = project.system == ProjectSystem.office;
    if (locationRefuses(check.status, requireGeofence: false, strict: strict)) {
      _failure = failureForRefusal(check.status, strict: strict) ?? AttendanceFailure.unexpected;
      _submitting = false;
      _notify();
      return;
    }

    try {
      final note = _description.trim();
      // Time Out: the main photo is the FIRST work photo; the time is the LAST one's shutter.
      final main = takesWorkPhotos ? _workPhotos.first : photo;
      _saved = await _attendance.submit(
        SubmissionRequest(
          direction: direction,
          projectSystem: project.system,
          projectId: project.id,
          capturedAt: photo.capturedAt,
          trustedAt: photo.trustedAt,
          photoPath: main.path,
          photoTakenAt: takesWorkPhotos ? main.capturedAt : null,
          extraPhotos: takesWorkPhotos
              ? [for (final p in _workPhotos.skip(1)) WorkPhoto(path: p.path, takenAt: p.capturedAt, mirrored: p.mirrored)]
              : const [],
          description: note.isEmpty ? null : note,
          eventId: eventId,
          latitude: fix.latitude,
          longitude: fix.longitude,
          accuracyMetres: fix.accuracyMetres,
          isMock: fix.isMock,
          permissionDenied: fix.permissionDenied,
          locationStatus: check.status.wire,
          // Only what was asked: a type picked for a site is not sent for an Office.
          workType: asksWorkType ? _workType?.wire : null,
        ),
        mirrorPhoto: main.mirrored,
      );
      _step = FlowStep.confirmed;
    } catch (e) {
      // Stay on Describe with the photo intact: the photo is the evidence of when they arrived.
      _failure = AttendanceFailure.of(e);
    }
    _submitting = false;
    _notify();
  }

  /// The worker left the flow: photos that were never submitted are deleted.
  void abandon() {
    if (_step != FlowStep.confirmed && !_submitting) {
      _discardPhoto();
      for (final p in _workPhotos) {
        _deleteFile(p.path);
      }
      _workPhotos.clear();
    }
  }

  void _discardPhoto() {
    final p = _photo;
    _photo = null;
    if (p != null) _deleteFile(p.path);
  }

  void _deleteFile(String path) {
    try {
      File(path).deleteSync();
    } catch (_) {
      // Already gone.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
