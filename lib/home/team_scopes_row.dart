import 'package:flutter/material.dart';

import '../ui/theme.dart';
import '../ui/wm_look.dart';

/// Home's full-width Team scopes row (team leaders only): a green icon tile,
/// the title, a status line and a chevron. Sits under Things to do.
class TeamScopesRow extends StatelessWidget {
  const TeamScopesRow({super.key, required this.status, required this.statusColor, required this.onTap});

  final String status;
  final Color statusColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: WmCard(
          key: const Key('team-scopes-row'),
          padding: const EdgeInsets.all(14),
          onTap: onTap,
          child: Row(children: [
            const WmIconTile(Icons.checklist),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Team scopes', style: WmLook.body.copyWith(fontWeight: FontWeight.w700, height: 1.25)),
                const SizedBox(height: 2),
                Text(status, key: const Key('team-scopes-status'), style: WmLook.small.copyWith(fontWeight: FontWeight.w600, color: statusColor)),
              ]),
            ),
            const Icon(Icons.chevron_right, size: 24, color: WmColors.textMuted),
          ]),
        ),
      );
}
