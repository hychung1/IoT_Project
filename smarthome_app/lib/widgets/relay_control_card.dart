import 'package:flutter/material.dart';

class RelayControlCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isOn;
  final bool isOverride;
  final int timerMinutes;
  final int remainingSec;
  final bool enabled;
  final ValueChanged<bool> onTogglePower;
  final ValueChanged<bool> onToggleOverride;
  final ValueChanged<int?> onSelectTimer;

  const RelayControlCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isOn,
    required this.isOverride,
    required this.timerMinutes,
    required this.remainingSec,
    this.enabled = true,
    required this.onTogglePower,
    required this.onToggleOverride,
    required this.onSelectTimer,
  });

  String _formatRemaining(int sec) =>
      '${(sec ~/ 60).toString().padLeft(2, '0')}:${(sec % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Theme.of(context).textTheme.titleMedium),
                      Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Switch(value: isOn, onChanged: enabled ? onTogglePower : null),
              ],
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(child: Text('Override sensor auto-control')),
                Switch(value: isOverride, onChanged: enabled ? onToggleOverride : null),
              ],
            ),
            Row(
              children: [
                const Expanded(child: Text('Auto-off timer')),
                DropdownButton<int>(
                  value: timerMinutes,
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('Off')),
                    DropdownMenuItem(value: 1, child: Text('1 min')),
                    DropdownMenuItem(value: 5, child: Text('5 min')),
                    DropdownMenuItem(value: 15, child: Text('15 min')),
                    DropdownMenuItem(value: 30, child: Text('30 min')),
                    DropdownMenuItem(value: 60, child: Text('60 min')),
                  ],
                  onChanged: enabled ? onSelectTimer : null,
                ),
              ],
            ),
            if (remainingSec > 0)
              Text(
                'Turns off in: ${_formatRemaining(remainingSec)}',
                style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
              ),
          ],
        ),
      ),
    );
  }
}
