import 'package:flutter/material.dart';

import '../../ui/theme.dart';
import '../../ui/wm_sheet.dart';
import '../alerts_controller.dart';

/// Profile's Phone alerts: on or off on this phone, the way to change it, and
/// a test alert for whoever sets the phone up.
Future<void> showAlertsSheet(BuildContext context, AlertsController alerts) =>
    showWmSheet<void>(context, builder: (_) => _AlertsSheet(alerts: alerts));

class _AlertsSheet extends StatelessWidget {
  const _AlertsSheet({required this.alerts});
  final AlertsController alerts;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: alerts,
        builder: (context, _) {
          final on = alerts.allowed;
          return WmSheetFrame(
            title: 'Phone alerts',
            footer: on
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    WmSheetButton(label: 'Send a test alert', icon: Icons.notifications_outlined, onPressed: alerts.sendTest),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: alerts.openPhoneSettings,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        foregroundColor: WmColors.green,
                        side: const BorderSide(color: WmColors.border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        textStyle: const TextStyle(fontFamily: 'Barlow', fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      child: const Text('Open phone settings', textAlign: TextAlign.center),
                    ),
                  ])
                : WmSheetButton(label: 'Turn on alerts', icon: Icons.notifications_active_outlined, onPressed: alerts.turnOn),
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(on ? Icons.check_circle : Icons.notifications_off_outlined, color: on ? WmColors.green : WmColors.brown),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(on ? 'Alerts are on' : 'Alerts are off on this phone',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      on
                          ? 'Send a test alert to check this phone. If nothing shows, tell the office.'
                          : 'You will not get reminders from WorkMate.',
                      style: const TextStyle(fontSize: 14, height: 1.4, color: WmColors.textMuted),
                    ),
                  ]),
                ),
              ]),
            ],
          );
        },
      );
}
