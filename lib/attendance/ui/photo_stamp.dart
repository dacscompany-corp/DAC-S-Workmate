import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../domain/photo_overlay.dart';

/// The company mark: on screen here, and burned into attendance photos by
/// PhotoPreparer.kt (same file, same place).
const companyLogoAsset = 'assets/brand/dacs_logo_mark.png';

/// The white card in the photo's top-left corner: logo | project | time.
/// Shown on the camera and on "Is this photo clear?" exactly as PhotoPreparer
/// burns it into the saved file, so what the worker approves is what is filed.
class PhotoStamp extends StatelessWidget {
  const PhotoStamp({super.key, required this.projectName, required this.at});
  final String projectName;
  final DateTime at;

  @override
  Widget build(BuildContext context) {
    final (name, stamp) = photoOverlayCaptionLines(projectName, at);
    return Container(
      key: const Key('photo-stamp'),
      margin: const EdgeInsets.all(14),
      padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Image.asset(
          companyLogoAsset,
          height: 30,
          semanticLabel: "DAC's Building Design Services",
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
        const SizedBox(width: 10),
        Container(width: 1, height: 30, color: WmColors.border),
        const SizedBox(width: 10),
        Flexible(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: WmColors.text, fontWeight: FontWeight.w700, fontSize: 13.5)),
            Text(stamp,
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(color: WmColors.textSecondary, fontFamily: 'IBM Plex Mono', fontSize: 11.5)),
          ]),
        ),
      ]),
    );
  }
}
