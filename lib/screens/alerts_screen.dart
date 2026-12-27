import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../services/reminder_service.dart';

/// Asks when the reader would like to be reminded: at the hour they usually
/// read, at each prayer, or at a time of their own.
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  late final ReminderService _reminders = context.read<AppState>().reminders;
  bool _busy = false;

  Future<void> _choose(ReminderMode? mode) async {
    int? minutes;
    if (mode == ReminderMode.custom) {
      final now = _reminders.customMinutes;
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: now ~/ 60, minute: now % 60),
        helpText: 'Remind me at',
      );
      if (picked == null) return;
      minutes = picked.hour * 60 + picked.minute;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final appState = context.read<AppState>();
    setState(() => _busy = true);
    var ok = true;
    if (mode == null) {
      await _reminders.disable();
    } else {
      ok = await _reminders.enable(mode, customMinutes: minutes);
    }
    await appState.markAlertsAsked();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      messenger.showSnackBar(SnackBar(
        content: Text(mode == ReminderMode.prayer
            ? 'Prayer times need notifications and your location switched on.'
            : 'Turn on notifications for wird in your phone settings first.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mode = _reminders.enabled ? _reminders.mode : null;
    String clock(int minutes) => TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60).format(context);
    final smart = _reminders.smartTime();

    return Scaffold(
      appBar: AppBar(elevation: 0, title: const Text('Alerts')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          const Text(
            'When should we remind you?',
            style: TextStyle(fontSize: 24, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -0.4),
          ),
          const SizedBox(height: 8),
          Text(
            'Once you have read for the day, the rest of that day stays quiet.',
            style: TextStyle(fontSize: 14, height: 1.45, color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          AbsorbPointer(
            absorbing: _busy,
            child: Column(
              children: [
                _Option(
                  icon: Icons.auto_awesome_rounded,
                  title: 'Smart time',
                  detail: smart.learned
                      ? 'You usually read around ${clock(smart.minutes)}, so that is when we will nudge you. It follows you as your days change.'
                      : 'Starts at ${clock(smart.minutes)}, then moves to the hour you usually read.',
                  selected: mode == ReminderMode.smart,
                  onTap: () => _choose(ReminderMode.smart),
                ),
                _Option(
                  icon: Icons.mosque_outlined,
                  title: 'With each prayer',
                  detail: 'At Fajr, Dhuhr, Asr, Maghrib and Isha where you are. Your location stays on this phone.',
                  selected: mode == ReminderMode.prayer,
                  onTap: () => _choose(ReminderMode.prayer),
                ),
                _Option(
                  icon: Icons.schedule_rounded,
                  title: mode == ReminderMode.custom ? 'Every day at ${clock(_reminders.customMinutes)}' : 'A time I pick',
                  detail: mode == ReminderMode.custom ? 'Tap to change it.' : 'The same time every day.',
                  selected: mode == ReminderMode.custom,
                  onTap: () => _choose(ReminderMode.custom),
                ),
                _Option(
                  icon: Icons.notifications_off_outlined,
                  title: 'No reminders',
                  detail: 'You will open wird when you want to.',
                  selected: mode == null,
                  onTap: () => _choose(null),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  const _Option({
    required this.icon,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: selected ? colorScheme.primary : colorScheme.surfaceContainerLow, width: 2),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 22, color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(detail, style: TextStyle(fontSize: 13.5, height: 1.45, color: colorScheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
