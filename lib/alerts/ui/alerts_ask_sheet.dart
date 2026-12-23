import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../../ui/wm_sheet.dart';
import '../alerts_controller.dart';

/// "Get alerts from WorkMate?", before Android's own question (which it asks
/// only twice). Closing it any other way counts as "Not now". [ojt]: an
/// intern gets the reminders only.
Future<void> showAlertsAskSheet(BuildContext context, AlertsController alerts, {bool ojt = false}) async {
  final yes = await showWmSheet<bool>(context, builder: (_) => _AskSheet(ojt: ojt));
  if (yes ?? false) {
    await alerts.turnOn();
  } else {
    await alerts.notNow();
  }
}

class _AskSheet extends StatelessWidget {
  const _AskSheet({required this.ojt});
  final bool ojt;

  @override
  Widget build(BuildContext context) => WmSheetFrame(
        title: 'Get alerts from WorkMate?',
        footer: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          WmSheetButton(
            label: 'Turn on alerts',
            icon: Icons.notifications_active_outlined,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: WmColors.textSecondary,
              textStyle: const TextStyle(fontFamily: 'Barlow', fontSize: 15, fontWeight: FontWeight.w700),
            ),
            child: const Text('Not now'),
          ),
        ]),
        children: [
          Text(
            ojt
                ? 'We remind you to Time In and Time Out.'
                : 'We remind you to Time In and Time Out, and tell you about new tasks.',
            style: const TextStyle(fontSize: 16, height: 1.4),
          ),
        ],
      );
}
