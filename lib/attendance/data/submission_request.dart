import 'dart:convert';

import '../domain/attendance_record.dart';
import '../domain/submission_queue.dart';
import '../domain/work_date.dart';

/// One of a Time Out's work photos after the first (0119): the file, its own
/// shutter time (burned into its caption) and whether it came from the front camera.
class WorkPhoto {
  const WorkPhoto({required this.path, required this.takenAt, this.mirrored = false});
  final String path;
  final DateTime takenAt;
  final bool mirrored;
}

/// Everything needed to record one Time In or Time Out. [eventId] is minted
/// once when the worker first taps SUBMIT and reused for every retry (the RPCs
/// are idempotent on it). [capturedAt] is the SHUTTER, never the upload time.
class SubmissionRequest {
  const SubmissionRequest({
    required this.direction,
    required this.projectSystem,
    required this.projectId,
    required this.capturedAt,
    required this.trustedAt,
    required this.photoPath,
    required this.description,
    required this.eventId,
    this.photoTakenAt,
    this.extraPhotos = const [],
    this.latitude,
    this.longitude,
    this.accuracyMetres,
    this.wasOffline = false,
    this.isMock = false,
    this.permissionDenied = false,
    this.locationStatus,
    this.workType,
  });

  final TimeDirection direction;
  final ProjectSystem projectSystem;
  final String projectId;
  final DateTime capturedAt;

  /// The shutter by the clock the worker cannot change (0078), or null.
  final DateTime? trustedAt;
  final String photoPath;

  /// When [photoPath] was taken, for its caption. Null = [capturedAt] (Time In).
  /// A Time Out's main photo is its FIRST work photo, while [capturedAt] is its last.
  final DateTime? photoTakenAt;

  /// A Time Out's other work photos, in the order taken (0119). Empty for Time In.
  final List<WorkPhoto> extraPhotos;
  final String? description;
  final String eventId;
  final double? latitude;
  final double? longitude;
  final double? accuracyMetres;
  final bool wasOffline;

  /// The two things only the device can observe (both arrive as null coordinates).
  final bool isMock;
  final bool permissionDenied;

  /// The device's own verdict, kept LOCAL so a queued row can explain itself.
  final String? locationStatus;

  /// The type of work picked at Time Out (0149, a WorkType's wire value). Null = not asked.
  final String? workType;

  /// The same request pointing at the PREPARED files (caption burned in, mirror
  /// applied), so the extras are no longer mirrored.
  SubmissionRequest withPhoto(String path, {required bool wasOffline, List<String> extraPaths = const []}) => SubmissionRequest(
        direction: direction,
        projectSystem: projectSystem,
        projectId: projectId,
        capturedAt: capturedAt,
        trustedAt: trustedAt,
        photoPath: path,
        photoTakenAt: photoTakenAt,
        extraPhotos: [
          for (var i = 0; i < extraPaths.length; i++)
            WorkPhoto(path: extraPaths[i], takenAt: i < extraPhotos.length ? extraPhotos[i].takenAt : capturedAt),
        ],
        description: description,
        eventId: eventId,
        latitude: latitude,
        longitude: longitude,
        accuracyMetres: accuracyMetres,
        wasOffline: wasOffline,
        isMock: isMock,
        permissionDenied: permissionDenied,
        locationStatus: locationStatus,
        workType: workType,
      );
}

/// One row of pending_submission: the worker's day until the upload succeeds.
class PendingSubmission {
  const PendingSubmission({
    required this.eventId,
    required this.workerId,
    required this.direction,
    required this.projectSystem,
    required this.projectId,
    required this.projectName,
    required this.capturedAtMs,
    required this.trustedAtMs,
    required this.photoLocalPath,
    this.extraPhotoLocalPaths = const [],
    required this.description,
    required this.latitude,
    required this.longitude,
    required this.accuracyMetres,
    required this.wasOffline,
    required this.isMock,
    required this.permissionDenied,
    required this.locationStatus,
    this.workType,
    required this.attempts,
    required this.lastError,
    required this.failedPermanently,
    required this.createdAtMs,
  });

  factory PendingSubmission.fromRequest(SubmissionRequest r,
          {required String workerId, required String projectName, required DateTime createdAt}) =>
      PendingSubmission(
        eventId: r.eventId,
        workerId: workerId,
        direction: r.direction.wire,
        projectSystem: r.projectSystem.wire,
        projectId: r.projectId,
        projectName: projectName,
        capturedAtMs: r.capturedAt.millisecondsSinceEpoch,
        trustedAtMs: r.trustedAt?.millisecondsSinceEpoch,
        photoLocalPath: r.photoPath,
        extraPhotoLocalPaths: [for (final p in r.extraPhotos) p.path],
        description: r.description,
        latitude: r.latitude,
        longitude: r.longitude,
        accuracyMetres: r.accuracyMetres,
        wasOffline: r.wasOffline,
        isMock: r.isMock,
        permissionDenied: r.permissionDenied,
        locationStatus: r.locationStatus,
        workType: r.workType,
        attempts: 0,
        lastError: null,
        failedPermanently: false,
        createdAtMs: createdAt.millisecondsSinceEpoch,
      );

  factory PendingSubmission.fromMap(Map<String, Object?> m) => PendingSubmission(
        eventId: m['event_id']! as String,
        workerId: m['worker_id']! as String,
        direction: m['direction']! as String,
        projectSystem: m['project_system']! as String,
        projectId: m['project_id']! as String,
        projectName: m['project_name']! as String,
        capturedAtMs: m['captured_at']! as int,
        trustedAtMs: m['trusted_at'] as int?,
        photoLocalPath: m['photo_local_path']! as String,
        extraPhotoLocalPaths: _extraPaths(m['extra_photo_local_paths'] as String?),
        description: m['description'] as String?,
        latitude: (m['latitude'] as num?)?.toDouble(),
        longitude: (m['longitude'] as num?)?.toDouble(),
        accuracyMetres: (m['accuracy_metres'] as num?)?.toDouble(),
        wasOffline: m['was_offline'] == 1,
        isMock: m['is_mock'] == 1,
        permissionDenied: m['permission_denied'] == 1,
        locationStatus: m['location_status'] as String?,
        workType: m['work_type'] as String?,
        attempts: m['attempts']! as int,
        lastError: m['last_error'] as String?,
        failedPermanently: m['failed_permanently'] == 1,
        createdAtMs: m['created_at']! as int,
      );

  final String eventId;
  final String workerId;
  final String direction;
  final String projectSystem;
  final String projectId;
  final String projectName;
  final int capturedAtMs;
  final int? trustedAtMs;
  final String photoLocalPath;

  /// A Time Out's other work photos, in order (0119). Empty on rows queued by
  /// WorkMate 1029 and on every Time In: those send exactly as before.
  final List<String> extraPhotoLocalPaths;
  final String? description;
  final double? latitude;
  final double? longitude;
  final double? accuracyMetres;
  final bool wasOffline;
  final bool isMock;
  final bool permissionDenied;
  final String? locationStatus;

  /// Null on a Time In, on a Time Out that was not asked, and on rows queued before 0.25.
  final String? workType;
  final int attempts;
  final String? lastError;
  final bool failedPermanently;
  final int createdAtMs;

  DateTime get capturedAt => DateTime.fromMillisecondsSinceEpoch(capturedAtMs, isUtc: true);

  /// Every photo file this row owns, the main one first.
  List<String> get allPhotoLocalPaths => [photoLocalPath, ...extraPhotoLocalPaths];

  static List<String> _extraPaths(String? json) =>
      json == null || json.isEmpty ? const [] : List<String>.from(jsonDecode(json) as List);

  Map<String, Object?> toMap() => {
        'event_id': eventId,
        'worker_id': workerId,
        'direction': direction,
        'project_system': projectSystem,
        'project_id': projectId,
        'project_name': projectName,
        'captured_at': capturedAtMs,
        'trusted_at': trustedAtMs,
        'photo_local_path': photoLocalPath,
        'extra_photo_local_paths': extraPhotoLocalPaths.isEmpty ? null : jsonEncode(extraPhotoLocalPaths),
        'description': description,
        'latitude': latitude,
        'longitude': longitude,
        'accuracy_metres': accuracyMetres,
        'was_offline': wasOffline ? 1 : 0,
        'is_mock': isMock ? 1 : 0,
        'permission_denied': permissionDenied ? 1 : 0,
        'location_status': locationStatus,
        'work_type': workType,
        'attempts': attempts,
        'last_error': lastError,
        'failed_permanently': failedPermanently ? 1 : 0,
        'created_at': createdAtMs,
      };

  /// Null when the row names a project system this build does not know: there
  /// is nothing to send it against.
  SubmissionRequest? toRequest() {
    final system = ProjectSystem.of(projectSystem);
    if (system == null) return null;
    return SubmissionRequest(
      direction: TimeDirection.parse(direction),
      projectSystem: system,
      projectId: projectId,
      capturedAt: capturedAt,
      trustedAt: trustedAtMs == null ? null : DateTime.fromMillisecondsSinceEpoch(trustedAtMs!, isUtc: true),
      photoPath: photoLocalPath,
      extraPhotos: [for (final p in extraPhotoLocalPaths) WorkPhoto(path: p, takenAt: capturedAt)],
      description: description,
      eventId: eventId,
      latitude: latitude,
      longitude: longitude,
      accuracyMetres: accuracyMetres,
      wasOffline: wasOffline,
      isMock: isMock,
      permissionDenied: permissionDenied,
      locationStatus: locationStatus,
      workType: workType,
    );
  }

  QueuedSubmission toQueued() => QueuedSubmission(
        eventId: eventId,
        direction: TimeDirection.parse(direction),
        createdAt: DateTime.fromMillisecondsSinceEpoch(createdAtMs, isUtc: true),
        workerId: workerId,
      );

  /// Test/support helper: the same row with another project system value.
  PendingSubmission copyWithSystem(String system) => PendingSubmission.fromMap({...toMap(), 'project_system': system});
}
