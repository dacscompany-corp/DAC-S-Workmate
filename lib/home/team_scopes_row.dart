import 'package:flutter/material.dart';

import '../ui/theme.dart';

/// Home's full-width Team scopes row (team leaders only): a green icon tile,
/// the title, a status line and a chevron. Sits above the shortcut grid.
class TeamScopesRow extends StatelessWidget {
  const TeamScopesRow({super.key, required this.status, required this.statusColor, required this.onTap});

  final String status;
  final Color statusColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: WmColors.border)),
          child: InkWell(
            key: const Key('team-scopes-row'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: WmColors.greenTint, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.flag_outlined, size: 22, color: WmColors.green),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Team scopes', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: WmColors.text)),
                    const SizedBox(height: 2),
                    Text(status, key: const Key('team-scopes-status'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: statusColor)),
                  ]),
                ),
                const Icon(Icons.chevron_right, color: WmColors.textMeta),
              ]),
            ),
          ),
        ),
      );
}
