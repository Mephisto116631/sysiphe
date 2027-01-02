import 'package:flutter/material.dart';
import '../../models/muscle_progress.dart';
import '../../models/muscles.dart';
import '../../models/perf.dart';
import '../../models/stats.dart';
import 'muscle_volume_view.dart';

String _num(double v) => v == v.roundToDouble()
    ? v.round().toString()
    : v.toStringAsFixed(1).replaceAll('.', ',');

/// Un record récent, prêt à afficher.
class RecentRecord {
  final String title;
  final String value;
  final DateTime date;
  final String exercice;

  const RecentRecord(this.title, this.value, this.date, this.exercice);
}

/// Records établis sur les [days] derniers jours (tout l'historique si null),
/// du plus récent au plus ancien, [limit] au plus.
List<RecentRecord> recentRecords(
  List<Perf> perfs, {
  int? days,
  DateTime? now,
  int limit = 5,
}) {
  final from = days == null
      ? null
      : (now ?? DateTime.now()).subtract(Duration(days: days));
  bool inRange(DateTime d) => from == null || !d.isBefore(from);
  final out = <RecentRecord>[
    for (final r in volumeRecords(perfs))
      if (inRange(r.date))
        RecentRecord(
          r.exercice,
          r.gym
              ? '${_num(r.bestSerie)} kg · meilleure série'
              : r.tonnage
                  ? '${_num(r.volume)} kg · meilleure séance'
                  : '${_num(r.volume)} reps · meilleure séance',
          r.date,
          r.exercice,
        ),
    for (final r in plancheRecords(perfs))
      if (inRange(r.best.date))
        RecentRecord(
          'Planche · ${r.variante}',
          '${_num(r.best.performance)} s',
          r.best.date,
          r.best.exercice,
        ),
  ]..sort((a, b) => b.date.compareTo(a.date));
  return out.take(limit).toList();
}

/// Résumé : séries de chaque groupe musculaire sur la période, en barres,
/// avec la variation par rapport à la période précédente.
class MuscleBarsSection extends StatelessWidget {
  final List<Perf> perfs;
  final Map<String, Set<Muscle>> overrides;
  final int? days;
  final ValueChanged<Muscle> onOpen;

  const MuscleBarsSection({
    super.key,
    required this.perfs,
    required this.overrides,
    required this.days,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final span = days ?? 36500;
    final cur = muscleHeat(perfs, overrides, days: span);
    final prev = days == null
        ? const <Muscle, int>{}
        : muscleHeat(perfs, overrides,
            days: span, now: DateTime.now().subtract(Duration(days: span)));
    final rows = cur.entries.toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : a.key.label.compareTo(b.key.label);
      });
    final max = rows.isEmpty ? 1 : rows.first.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Groupes musculaires', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text('Séries par groupe sur la période. Touche un groupe pour le détail.',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: Text('Aucune série sur cette période.')),
          )
        else
          Card(
            child: Column(
              children: [
                for (final e in rows)
                  InkWell(
                    key: ValueKey('resume-group-${e.key.name}'),
                    onTap: () => onOpen(e.key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 92,
                            child: Text(e.key.label,
                                overflow: TextOverflow.ellipsis),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                  value: e.value / max, minHeight: 10),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 96,
                            child: Text.rich(
                              TextSpan(children: [
                                TextSpan(text: '${e.value}'),
                                changeSpan(_pct(e.value, prev[e.key])),
                              ]),
                              textAlign: TextAlign.end,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  static double? _pct(int cur, int? prev) =>
      prev == null || prev == 0 ? null : (cur - prev) / prev * 100;
}

/// Résumé : records récents (période choisie) et accès à tous les records.
class RecentRecordsSection extends StatelessWidget {
  final List<Perf> perfs;
  final int? days;
  final ValueChanged<String> onOpenExercise;
  final VoidCallback onAll;

  const RecentRecordsSection({
    super.key,
    required this.perfs,
    required this.days,
    required this.onOpenExercise,
    required this.onAll,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final records = recentRecords(perfs, days: days);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
                child: Text('Records récents',
                    style: theme.textTheme.titleMedium)),
            TextButton(
              key: const ValueKey('resume-all-records'),
              onPressed: onAll,
              child: const Text('Tous les records'),
            ),
          ],
        ),
        if (records.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Aucun nouveau record sur cette période.'),
          )
        else
          Card(
            child: Column(
              children: [
                for (final r in records)
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.emoji_events,
                        color: Colors.amber.shade700),
                    title: Text(r.title, overflow: TextOverflow.ellipsis),
                    subtitle: Text(r.value),
                    trailing: Text('${r.date.day}/${r.date.month}',
                        style: theme.textTheme.bodySmall),
                    onTap: () => onOpenExercise(r.exercice),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
