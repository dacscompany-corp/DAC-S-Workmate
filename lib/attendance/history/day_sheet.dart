import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../../ui/wm_look.dart';
import '../../ui/wm_sheet.dart';
import '../domain/attendance_record.dart';
import '../domain/total_hours.dart';
import '../ui/formats.dart';
import 'history_screen.dart' show PhotoUrl;
import 'photo_viewer.dart';

/// The pills of one recorded day: "Not sent yet" while it is still on the
/// phone, then its hours when finished (unless the sheet says them in words),
/// "Working" while open, or "No Time Out" when the day ended without one
/// ([noTimeOut], see [endedWithoutTimeOut]).
List<Widget> dayPills(AttendanceRecord r, {required bool noTimeOut, bool hours = true}) => [
      if (r.pending) const WmPill.brown('Not sent yet'),
      ...switch (r.status) {
        _ when noTimeOut => const [WmPill.brown('No Time Out')],
        AttendanceStatus.working => const [WmPill.green('Working')],
        _ when hours && r.totalMinutes != null => [WmPill.green(formatMinutes(r.totalMinutes))],
        _ => const <Widget>[],
      },
    ];

/// Where the Time Out happened; a leg that has not happened names no place.
String? timeOutPlace(AttendanceRecord r) => r.timeOutAt == null ? null : r.timeOutProjectName;

/// One line for the day's place: the project, or both when they differ.
String? dayPlace(AttendanceRecord r) {
  final inP = r.timeInProjectName;
  final outP = timeOutPlace(r);
  if (inP == null && outP == null) return null;
  if (outP == null || outP == inP) return inP;
  if (inP == null) return 'Out: $outP';
  return 'In: $inP · Out: $outP';
}

/// Opens one recorded day (redesign Phase 4 spec §4).
Future<void> showDaySheet(
  BuildContext context, {
  required String heading,
  required AttendanceRecord record,
  required bool noTimeOut,
  required PhotoUrl photoUrl,
}) =>
    showWmSheet<void>(context, builder: (_) => DaySheet(heading: heading, record: record, noTimeOut: noTimeOut, photoUrl: photoUrl));

/// One day as a swipe-down sheet: its hours, Time In and Time Out side by side,
/// each with its photo large, the place, then the other photos of the work. The
/// photo links are asked for here, when the day is opened — never for the list.
class DaySheet extends StatelessWidget {
  const DaySheet({super.key, required this.heading, required this.record, required this.noTimeOut, required this.photoUrl});

  final String heading;
  final AttendanceRecord record;

  /// The day ended without a Time Out: none is to come.
  final bool noTimeOut;
  final PhotoUrl photoUrl;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final pills = dayPills(r, noTimeOut: noTimeOut, hours: false);
    final noOut = noTimeOut ? 'None' : 'Not yet';
    final place = dayPlace(r);
    final extra = r.timeOutExtraPhotoPaths;
    return WmSheetFrame(
      key: const Key('day-sheet'),
      title: heading,
      children: [
        if (pills.isNotEmpty) ...[Wrap(spacing: 6, runSpacing: 6, children: pills), const SizedBox(height: 12)],
        if (r.status == AttendanceStatus.complete && r.totalMinutes != null) ...[
          WmNote(
            icon: Icons.schedule,
            bg: WmColors.greenTint,
            ink: WmColors.greenDeep,
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'You worked '),
                TextSpan(text: formatMinutes(r.totalMinutes), style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
              style: const TextStyle(fontSize: 18),
            ),
          ),
          const SizedBox(height: 14),
        ],
        WmNameColumns(
          names: [for (final t in [r.timeInAt, r.timeOutAt]) t == null ? noOut : clockTime(t)],
          style: _PhotoCard.clock,
          gap: 12,
          inset: 15,
          builder: (i) => i == 0
              ? _PhotoCard(
                  keyName: 'day-photo-in',
                  label: 'Time In',
                  icon: Icons.login,
                  accent: WmColors.green,
                  time: r.timeInAt,
                  noTime: noOut,
                  path: r.timeInPhotoPath,
                  heading: heading,
                  photoUrl: photoUrl,
                )
              : _PhotoCard(
                  keyName: 'day-photo-out',
                  label: 'Time Out',
                  icon: Icons.logout,
                  accent: WmColors.brownDeep,
                  time: r.timeOutAt,
                  noTime: noOut,
                  path: r.timeOutPhotoPath,
                  heading: heading,
                  photoUrl: photoUrl,
                ),
        ),
        if (place != null) ...[
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.place_outlined, size: 22, color: WmColors.textSoft),
            const SizedBox(width: 6),
            Expanded(child: Text(place, style: WmLook.body.copyWith(height: 1.3, color: WmColors.textSoft))),
          ]),
        ],
        // A WorkMate Time Out takes work photos (0119): the first is on the
        // Time Out card, the others here.
        if (extra.isNotEmpty) ...[
          const SizedBox(height: 18),
          const Text('Photos of your work', style: WmLook.cardTitle),
          const SizedBox(height: 10),
          for (var row = 0; row < extra.length; row += 3)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                for (var i = row; i < row + 3; i++) ...[
                  if (i > row) const SizedBox(width: 10),
                  Expanded(
                    child: i < extra.length
                        ? _WorkPhotoTile(
                            keyName: 'day-work-photo-$i',
                            path: extra[i],
                            caption: 'Time Out · work photo ${i + 2}',
                            heading: heading,
                            photoUrl: photoUrl,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ]),
            ),
        ],
      ],
    );
  }
}

/// One extra work photo as a small tile; a tap opens it full screen. Its link
/// is asked for when the day opens, like the cards above.
class _WorkPhotoTile extends StatefulWidget {
  const _WorkPhotoTile({
    required this.keyName,
    required this.path,
    required this.caption,
    required this.heading,
    required this.photoUrl,
  });

  final String keyName;
  final String path;
  final String caption;
  final String heading;
  final PhotoUrl photoUrl;

  @override
  State<_WorkPhotoTile> createState() => _WorkPhotoTileState();
}

class _WorkPhotoTileState extends State<_WorkPhotoTile> {
  late final Future<String?> _url = widget.photoUrl(widget.path);

  static const _gap = ColoredBox(
    color: WmColors.inert,
    child: Center(child: Icon(Icons.photo_outlined, size: 26, color: WmColors.textMuted)),
  );

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 104,
          child: FutureBuilder<String?>(
            future: _url,
            builder: (context, snapshot) {
              final url = snapshot.data;
              if (url == null) return _gap;
              return Semantics(
                button: true,
                label: '${widget.caption}, open full screen',
                excludeSemantics: true,
                child: Stack(fit: StackFit.expand, children: [
                  Image.network(
                    url,
                    fit: BoxFit.cover,
                    cacheWidth: 400,
                    loadingBuilder: (_, child, progress) => progress == null ? child : _gap,
                    errorBuilder: (_, _, _) => _gap,
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      key: Key(widget.keyName),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => PhotoViewer(image: NetworkImage(url), heading: widget.heading, caption: widget.caption),
                      )),
                    ),
                  ),
                ]),
              );
            },
          ),
        ),
      );
}

class _PhotoCard extends StatefulWidget {
  const _PhotoCard({
    required this.keyName,
    required this.label,
    required this.icon,
    required this.accent,
    required this.time,
    required this.noTime,
    required this.path,
    required this.heading,
    required this.photoUrl,
  });

  final String keyName;
  static final clock = WmLook.sectionTitle.copyWith(fontSize: 23, fontFeatures: const [FontFeature.tabularFigures()]);

  final String label;
  final IconData icon;
  final Color accent;
  final DateTime? time;

  /// In place of the time while there is none.
  final String noTime;
  final String? path;
  final String heading;
  final PhotoUrl photoUrl;

  @override
  State<_PhotoCard> createState() => _PhotoCardState();
}

class _PhotoCardState extends State<_PhotoCard> {
  /// Asked once, and only when there is a photo to ask for.
  late final Future<String?> _url = widget.path == null ? Future.value() : widget.photoUrl(widget.path);

  static const _gap = ColoredBox(
    color: WmColors.inert,
    child: Center(child: Icon(Icons.photo_outlined, size: 36, color: WmColors.textMuted)),
  );

  @override
  Widget build(BuildContext context) {
    final t = widget.time;
    final ink = t != null ? widget.accent : WmColors.textMuted;
    return WmCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 176,
          child: FutureBuilder<String?>(
            future: _url,
            builder: (context, snapshot) {
              final url = snapshot.data;
              if (url == null) return _gap;
              // The ink sits above the photo, so the tap shows; TalkBack hears what it opens.
              return Semantics(
                button: true,
                label: '${widget.label} photo, open full screen',
                excludeSemantics: true,
                child: Stack(fit: StackFit.expand, children: [
                  Image.network(
                    url,
                    fit: BoxFit.cover,
                    cacheWidth: 600,
                    loadingBuilder: (_, child, progress) => progress == null ? child : _gap,
                    errorBuilder: (_, _, _) => _gap,
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      key: Key(widget.keyName),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => PhotoViewer(
                          image: NetworkImage(url),
                          heading: widget.heading,
                          caption: t == null ? widget.label : '${widget.label} · ${clockTime(t)}',
                        ),
                      )),
                    ),
                  ),
                ]),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(widget.icon, size: 20, color: ink),
              const SizedBox(width: 7),
              Flexible(
                child: Text(widget.label, maxLines: 1, style: WmLook.small.copyWith(fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
              ),
            ]),
            const SizedBox(height: 3),
            Text(
              t != null ? clockTime(t) : widget.noTime,
              maxLines: 1,
              style: t != null ? _PhotoCard.clock : _PhotoCard.clock.copyWith(color: WmColors.textMuted),
            ),
          ]),
        ),
      ]),
    );
  }
}
