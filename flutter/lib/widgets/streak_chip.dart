import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/streak.dart';

String _jours(int n) => n <= 1 ? '$n jour' : '$n jours';

String _fmtMean(double v) => NumberFormat('0.#', 'fr_FR').format(v);

/// 🔥 N dans la barre de la Saisie (orange le dernier jour). Touche : le
/// détail.
class StreakChip extends StatelessWidget {
  final Streak streak;
  final DateTime now;
  const StreakChip({super.key, required this.streak, required this.now});

  @override
  Widget build(BuildContext context) {
    final urgent = streak.lastChance(now);
    return Tooltip(
      message: 'Ton streak',
      child: TextButton(
        key: const ValueKey('streak-chip'),
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: urgent ? Colors.deepOrange : null,
        ),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => StreakDialog(streak: streak, now: now),
        ),
        child: Text('🔥 ${streak.current}',
            style: TextStyle(
                fontSize: 16,
                fontWeight: urgent ? FontWeight.w800 : FontWeight.w600)),
      ),
    );
  }
}

class StreakDialog extends StatelessWidget {
  final Streak streak;
  final DateTime now;
  const StreakDialog({super.key, required this.streak, required this.now});

  @override
  Widget build(BuildContext context) {
    final s = streak;
    final today = DateTime(now.year, now.month, now.day);
    final daysLeft = s.deadline.difference(today).inDays;
    final trainedToday = s.lastDay == today;
    final String status;
    if (s.current == 0) {
      status = 'Ton streak est retombé : une séance pour repartir.';
    } else if (trainedToday) {
      status = 'Séance faite aujourd\'hui ✓';
    } else if (daysLeft <= 0) {
      status = 'Dernier jour : une séance aujourd\'hui garde ton streak.';
    } else {
      status = 'Prochaine séance au plus tard '
          '${DateFormat('EEEE d MMM', 'fr_FR').format(s.deadline)}.';
    }
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text('🔥 ${s.current} séance${s.current > 1 ? 's' : ''} '
          'd\'affilée'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(status),
          const SizedBox(height: 12),
          Text('Record : ${s.best} séances', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          Text(
            'Ton repos moyen : ${_fmtMean(s.meanRest)} jour'
            '${s.meanRest >= 2 ? 's' : ''}. Le streak continue tant que tu '
            'ne dépasses pas ${_jours(s.allowedRest)} de repos (ta moyenne '
            '+ 1 jour de marge).',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('OK')),
      ],
    );
  }
}
