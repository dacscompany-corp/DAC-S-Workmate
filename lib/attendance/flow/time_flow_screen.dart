import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../../ui/theme.dart';
import '../domain/attendance_record.dart';
import '../domain/description_chips.dart';
import '../domain/total_hours.dart';
import '../domain/work_date.dart';
import '../domain/work_photos.dart';
import '../domain/work_type.dart';
import '../ui/attendance_copy.dart';
import '../ui/attendance_failure_notice.dart';
import '../ui/formats.dart';
import '../ui/photo_stamp.dart';
import 'time_flow_controller.dart';

/// Why a flow ended without a record, worth telling Home about.
enum FlowExit { cameraPermission }

/// What the camera step is given. The real one is CameraStep; tests use a fake.
class CameraStepArgs {
  const CameraStepArgs({
    required this.projectName,
    required this.onTaken,
    required this.onGiveUp,
    this.workPhotos = false,
    this.canShoot = true,
  });

  /// Shown in the preview caption, exactly as it will be burned in.
  final String projectName;

  /// The capture, its shutter time, and whether it came from the front camera.
  final void Function(String path, DateTime capturedAt, bool mirrored) onTaken;

  /// The worker declined the camera: leave the flow (Home says why).
  final VoidCallback onGiveUp;

  /// Time Out (0119): photos of the WORK. Back camera, no face circle, and the
  /// camera stays open for the next shot.
  final bool workPhotos;

  /// False once the Time Out has its 6 photos.
  final bool canShoot;
}

typedef CameraStepBuilder = Widget Function(BuildContext context, CameraStepArgs args);

/// Time In is green, Time Out brown: the same screens in two colours.
Color accentFor(TimeDirection d) => d == TimeDirection.timeIn ? WmColors.green : WmColors.brown;

Color _accentTint(TimeDirection d) => d == TimeDirection.timeIn ? WmColors.greenTint : WmColors.brownTint;

/// The headings are QUESTIONS, as the design writes them.
const _titles = {
  FlowStep.pickProject: ('Which project today?', 'Pick the site you are working on.'),
  FlowStep.takePhoto: ('Take your photo', 'Face the camera in good light. No cap or sunglasses.'),
  FlowStep.checkPhoto: ('Is this photo clear?', 'Check it before you submit'),
  FlowStep.describe: ('What are you working on?', 'Optional — you can skip this'),
};

/// Time Out's own headings (0119): work photos, then the required note.
const _timeOutTitles = {
  FlowStep.takePhoto: ('Take photos of your work', 'At least $minWorkPhotos photos'),
  FlowStep.describe: ('What did you do today?', 'Required — explain the work you did'),
};

/// The note step of a helper asks two things (0149), so the note's question moves down beside its box.
const _typedNoteTitle = ('Your work today', 'Required — tap one, then explain the work you did');

(String, String) _titleFor(TimeFlowController c) => c.step == FlowStep.describe && c.asksWorkType
    ? _typedNoteTitle
    : (c.takesWorkPhotos ? _timeOutTitles[c.step] : null) ?? _titles[c.step]!;

/// The count under the work-photo strip.
String workPhotoCountLine(int n) {
  if (n < minWorkPhotos) return '$n of $minWorkPhotos taken — take ${minWorkPhotos - n} more';
  if (n < maxWorkPhotos) return '$n photos taken';
  return '$n photos taken · Maximum $maxWorkPhotos photos';
}

/// The four-step Time In / Time Out flow and its confirmation. Modal: no tabs
/// while recording — a worker halfway through has one way forward and one back.
class TimeFlowScreen extends StatefulWidget {
  const TimeFlowScreen({
    super.key,
    required this.controller,
    required this.cameraStep,
    required this.onFinished,
    required this.onCancelled,
    required this.openSettings,
  });

  final TimeFlowController controller;
  final CameraStepBuilder cameraStep;
  final VoidCallback onFinished;
  final void Function(FlowExit? reason) onCancelled;
  final void Function(SettingsRoute route) openSettings;

  @override
  State<TimeFlowScreen> createState() => _TimeFlowScreenState();
}

class _TimeFlowScreenState extends State<TimeFlowScreen> {
  late final TextEditingController _note = TextEditingController(text: widget.controller.description);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _back() {
    final c = widget.controller;
    if (c.step == FlowStep.confirmed) {
      widget.onFinished();
    } else if (!c.back()) {
      widget.onCancelled(null);
    }
  }

  void _toggleChip(String chip) {
    widget.controller.toggleChip(chip);
    _note.text = widget.controller.description;
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final c = widget.controller;
            if (c.step == FlowStep.confirmed) return _Confirmation(controller: c, onDone: widget.onFinished);
            // Time In's face photo is a light screen (redesign 24 Nov 2026);
            // Time Out's work-photo camera keeps the dark one.
            final dark = c.step == FlowStep.takePhoto && c.takesWorkPhotos;
            final (title, subtitle) = _titleFor(c);
            final camera = widget.cameraStep(
              context,
              CameraStepArgs(
                projectName: c.selectedProject?.name ?? '',
                onTaken: (path, at, mirrored) => c.photoTaken(path, at, mirrored: mirrored),
                onGiveUp: () => widget.onCancelled(FlowExit.cameraPermission),
                workPhotos: c.takesWorkPhotos,
                canShoot: !c.takesWorkPhotos || c.canAddWorkPhoto,
              ),
            );
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: dark ? phoneStrips(dark: true, bottom: WmColors.previewBackdrop) : phoneStrips(),
              child: Scaffold(
                backgroundColor: dark ? WmColors.previewBackdrop : Colors.white,
                body: SafeArea(
                  child: Column(children: [
                    FlowHeader(
                      direction: c.direction,
                      step: c.stepNumber,
                      totalSteps: c.totalSteps,
                      title: title,
                      subtitle: subtitle,
                      dark: dark,
                      onBack: _back,
                    ),
                    Expanded(
                      child: switch (c.step) {
                        FlowStep.pickProject => _ProjectStep(controller: c),
                        FlowStep.takePhoto when c.takesWorkPhotos =>
                          Column(children: [Expanded(child: camera), _WorkPhotoStrip(controller: c)]),
                        FlowStep.takePhoto => camera,
                        FlowStep.checkPhoto => _CheckStep(controller: c),
                        FlowStep.describe =>
                          _DescribeStep(controller: c, note: _note, onToggleChip: _toggleChip, openSettings: widget.openSettings),
                        FlowStep.confirmed => const SizedBox.shrink(),
                      },
                    ),
                  ]),
                ),
              ),
            );
          },
        ),
      );
}

/// Back, the TIME IN / TIME OUT pill, "Step N of 4", the bar, and the question.
class FlowHeader extends StatelessWidget {
  const FlowHeader({
    super.key,
    required this.direction,
    required this.step,
    required this.title,
    required this.subtitle,
    required this.onBack,
    this.totalSteps = 4,
    this.dark = false,
  });

  final TimeDirection direction;
  final int step;

  /// 4 for Time In, 3 for Time Out (0119).
  final int totalSteps;
  final String title;
  final String subtitle;
  final VoidCallback onBack;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final accent = accentFor(direction);
    final fg = dark ? Colors.white : WmColors.text;
    final muted = dark ? Colors.white60 : WmColors.textMuted;
    final timeIn = direction == TimeDirection.timeIn;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 20, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconButton(key: const Key('flow-back'), tooltip: 'Back', onPressed: onBack, icon: Icon(Icons.arrow_back, color: fg)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: dark ? Colors.white12 : _accentTint(direction),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(timeIn ? Icons.south_west : Icons.north_east, size: 14, color: dark ? Colors.white : accent),
              const SizedBox(width: 5),
              Text(timeIn ? 'TIME IN' : 'TIME OUT', style: monoLabel.copyWith(color: dark ? Colors.white : accent)),
            ]),
          ),
          const Spacer(),
          Text('Step $step of $totalSteps', style: monoLabel.copyWith(color: muted, letterSpacing: 0.4)),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 0, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: step / totalSteps,
                minHeight: 5,
                color: dark ? Colors.white : accent,
                backgroundColor: dark ? Colors.white24 : WmColors.hairline,
              ),
            ),
            const SizedBox(height: 14),
            Text(title, style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: fg)),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 14, color: muted)),
          ]),
        ),
      ]),
    );
  }
}

class _ProjectStep extends StatelessWidget {
  const _ProjectStep({required this.controller});
  final TimeFlowController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final failure = c.failure;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 20), children: [
          if (c.loadingProjects)
            const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
          else if (failure != null)
            AttendanceFailureNotice(failure: failure, onRetry: c.loadProjects)
          else if (c.projects.isEmpty)
            const Text('No projects are listed. Call the office.',
                style: TextStyle(fontSize: 15, color: WmColors.textSecondary))
          else
            for (final p in c.projects) ...[
              _ProjectTile(
                project: p,
                selected: p.key == c.selectedKey,
                direction: c.direction,
                onTap: () => c.selectProject(p.key),
              ),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 6),
          const Text('If your project is missing, tell the admin.',
              style: TextStyle(fontSize: 13, color: WmColors.textMeta)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: accentFor(c.direction)),
          onPressed: c.selectedProject == null ? null : c.confirmProject,
          child: const Text('NEXT · TAKE PHOTO'),
        ),
      ),
    ]);
  }
}

class _ProjectTile extends StatelessWidget {
  const _ProjectTile({required this.project, required this.selected, required this.direction, required this.onTap});
  final AttendanceProject project;
  final bool selected;
  final TimeDirection direction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = accentFor(direction);
    return Material(
      color: selected ? _accentTint(direction) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: selected ? accent : WmColors.border, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: selected ? accent : WmColors.canvas, borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.apartment, color: selected ? Colors.white : WmColors.textMuted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(project.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: WmColors.text)),
                const Text('Active', style: TextStyle(fontSize: 12.5, color: WmColors.textMuted)),
              ]),
            ),
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: selected ? accent : WmColors.textFaint),
          ]),
        ),
      ),
    );
  }
}

/// A capture as the worker saw it in the preview: front-camera shots mirrored.
class CapturedPhotoView extends StatelessWidget {
  const CapturedPhotoView({super.key, required this.photo});
  final CapturedPhoto photo;

  @override
  Widget build(BuildContext context) => Transform.flip(
        flipX: photo.mirrored,
        child: Image.file(
          File(photo.path),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const ColoredBox(color: WmColors.inert),
        ),
      );
}

class _CheckStep extends StatelessWidget {
  const _CheckStep({required this.controller});
  final TimeFlowController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Column(children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            // The stamp as it will be burned into the saved file (outside the
            // mirror flip, so it reads the right way round).
            child: Stack(fit: StackFit.expand, children: [
              CapturedPhotoView(photo: c.photo!),
              Align(
                alignment: Alignment.topLeft,
                child: PhotoStamp(projectName: c.selectedProject?.name ?? '', at: c.photo!.capturedAt),
              ),
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(children: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: accentFor(c.direction)),
            onPressed: c.acceptPhoto,
            child: const Text('YES, USE THIS PHOTO'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: c.retake,
            child: const Text('Retake photo', style: TextStyle(fontWeight: FontWeight.w700, color: WmColors.textSecondary)),
          ),
        ]),
      ),
    ]);
  }
}

/// Time Out (0119): the photos taken so far under the camera, the count, and
/// NEXT once there are enough. A tap opens one large, with DELETE PHOTO.
class _WorkPhotoStrip extends StatelessWidget {
  const _WorkPhotoStrip({required this.controller});
  final TimeFlowController controller;

  Future<void> _open(BuildContext context, int index) => showDialog<void>(
        context: context,
        builder: (dialog) => Dialog(
          backgroundColor: WmColors.previewBackdrop,
          insetPadding: const EdgeInsets.all(16),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(aspectRatio: 3 / 4, child: CapturedPhotoView(photo: controller.workPhotos[index])),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(dialog).pop(),
                    child: const Text('Close', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: WmColors.brown),
                    onPressed: () {
                      controller.removeWorkPhoto(index);
                      Navigator.of(dialog).pop();
                    },
                    child: const Text('DELETE PHOTO'),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final photos = c.workPhotos;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (photos.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (var i = 0; i < photos.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Semantics(
                    button: true,
                    label: 'Work photo ${i + 1}',
                    child: GestureDetector(
                      key: Key('work-photo-$i'),
                      onTap: () => _open(context, i),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(width: 52, height: 52, child: CapturedPhotoView(photo: photos[i])),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        const SizedBox(height: 8),
        Text(workPhotoCountLine(photos.length),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
        const SizedBox(height: 10),
        FilledButton(
          key: const Key('work-photos-next'),
          style: FilledButton.styleFrom(backgroundColor: accentFor(c.direction)),
          onPressed: c.workPhotosReady ? c.confirmWorkPhotos : null,
          child: const Text('NEXT · WRITE WHAT YOU DID'),
        ),
      ]),
    );
  }
}

class _DescribeStep extends StatelessWidget {
  const _DescribeStep({required this.controller, required this.note, required this.onToggleChip, required this.openSettings});
  final TimeFlowController controller;
  final TextEditingController note;
  final void Function(String chip) onToggleChip;
  final void Function(SettingsRoute route) openSettings;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final failure = c.failure;
    // Time Out (0119): no chips — a chip names a trade, it does not say what was done.
    final work = c.takesWorkPhotos;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 20), children: [
          Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 56,
                height: 56,
                child: CapturedPhotoView(photo: work ? c.workPhotos.first : c.photo!),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(work ? '${c.workPhotos.length} work photos' : 'Photo taken',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text(c.selectedProject?.name ?? '', style: const TextStyle(fontSize: 13, color: WmColors.textMuted)),
              ]),
            ),
          ]),
          const SizedBox(height: 20),
          if (!work) ...[
            const Text('TAP ONE', style: monoLabel),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final chip in descriptionChipOptions)
                _NoteChip(
                  label: chip,
                  selected: isChipSelected(c.description, chip),
                  direction: c.direction,
                  onTap: () => onToggleChip(chip),
                ),
            ]),
            const SizedBox(height: 20),
            const Text('Or type your own', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
            const SizedBox(height: 8),
          ],
          if (c.asksWorkType) ...[
            const Text('TYPE OF WORK TODAY', style: monoLabel),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final type in WorkType.values)
                _NoteChip(
                  label: type.label,
                  selected: c.workType == type,
                  direction: c.direction,
                  onTap: () => c.selectWorkType(type),
                ),
            ]),
            if (c.workType == null) ...[
              const SizedBox(height: 6),
              const Text('Tap one', key: Key('work-type-missing'), style: TextStyle(fontSize: 13, color: WmColors.textMuted)),
            ],
            const SizedBox(height: 20),
            const Text('What did you do today?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
            const SizedBox(height: 8),
          ],
          TextField(
            key: const Key('note'),
            controller: note,
            onChanged: c.setDescription,
            minLines: work ? 3 : 1,
            maxLines: work ? 5 : 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: work ? 'e.g. Laid hollow blocks, 2F wall' : 'e.g. Gate 2, delivery came'),
          ),
          if (!c.noteReady) ...[
            const SizedBox(height: 6),
            Text('${c.noteCharsMissing} more characters needed',
                key: const Key('note-missing'), style: const TextStyle(fontSize: 13, color: WmColors.textMuted)),
          ],
          if (failure != null) ...[
            const SizedBox(height: 16),
            AttendanceFailureNotice(failure: failure, onRetry: c.submit, onOpenSettings: openSettings),
          ],
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: FilledButton(
          key: const Key('submit'),
          style: FilledButton.styleFrom(backgroundColor: accentFor(c.direction)),
          onPressed: c.submitting || !c.describeReady ? null : c.submit,
          child: c.submitting
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Text(c.direction == TimeDirection.timeIn ? 'SUBMIT TIME IN' : 'SUBMIT TIME OUT'),
        ),
      ),
    ]);
  }
}

class _NoteChip extends StatelessWidget {
  const _NoteChip({required this.label, required this.selected, required this.direction, required this.onTap});
  final String label;
  final bool selected;
  final TimeDirection direction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = accentFor(direction);
    return Material(
      color: selected ? _accentTint(direction) : Colors.white,
      shape: StadiumBorder(side: BorderSide(color: selected ? accent : WmColors.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Text(label,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: selected ? accent : WmColors.textSecondary)),
        ),
      ),
    );
  }
}

/// The confirmation. A worker walks away from this screen and cannot check it
/// again until the record reaches the server, so it repeats every fact just
/// filed under their name.
class _Confirmation extends StatelessWidget {
  const _Confirmation({required this.controller, required this.onDone});
  final TimeFlowController controller;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final accent = accentFor(c.direction);
    final timeIn = c.direction == TimeDirection.timeIn;
    final photo = c.shutterPhoto!;
    final saved = c.saved!;
    final note = c.description.trim();
    final rows = <(String, String, bool)>[
      (timeIn ? 'Time in' : 'Time out', clockTime(photo.capturedAt), true),
      ('Date', shortDate(photo.capturedAt), false),
      ('Project', c.selectedProject?.name ?? '—', false),
      if (c.takesWorkPhotos) ('Photos', '${c.workPhotos.length} work photos', false),
      if (c.asksWorkType) ('Type of work', c.workType!.label, false),
      ('Note', note.isEmpty ? '—' : note, false),
      if (!timeIn) ('Total hours', formatMinutes(saved.totalMinutes), true),
    ];
    return Scaffold(
      backgroundColor: accent,
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 32, 20, 20), children: [
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: Icon(Icons.check, size: 40, color: accent),
                ),
              ),
              const SizedBox(height: 18),
              Text(timeIn ? 'All done!' : 'Day complete!',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white)),
              const SizedBox(height: 4),
              Text(timeIn ? 'Your Time In has been recorded' : 'Your Time Out has been recorded',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Colors.white70)),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                child: Column(children: [
                  for (final (label, value, mono) in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(width: 96, child: Text(label, style: const TextStyle(fontSize: 13.5, color: WmColors.textMuted))),
                        Expanded(
                          child: Text(
                            value,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: WmColors.text,
                              fontFamily: mono ? 'IBM Plex Mono' : null,
                            ),
                          ),
                        ),
                      ]),
                    ),
                  if (saved.pending) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: WmColors.greenTint, borderRadius: BorderRadius.circular(999)),
                      child: const Text('Saved on your phone',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WmColors.green)),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 18),
              Text(
                timeIn ? 'When you head home, time out and pick your project again.' : 'Thank you. See you tomorrow.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14.5, color: Colors.white),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: accent),
              onPressed: onDone,
              child: const Text('BACK TO HOME'),
            ),
          ),
        ]),
      ),
    );
  }
}
