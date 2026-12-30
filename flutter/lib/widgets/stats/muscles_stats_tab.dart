import 'package:flutter/material.dart';
import '../../models/muscle_progress.dart';
import '../../models/muscles.dart';
import '../../models/perf.dart';
import '../../services/data_events.dart';
import '../../services/muscle_store.dart';
import 'muscle_volume_view.dart';

/// Stats → Muscles : volume (répétitions et secondes) par groupe musculaire
/// sur la période choisie, avec la variation par rapport à la période
/// précédente de même durée.
class MusclesStatsTab extends StatefulWidget {
  final String userId;
  final List<Perf> perfs;
  final int? days;

  const MusclesStatsTab({
    super.key,
    required this.userId,
    required this.perfs,
    required this.days,
  });

  @override
  State<MusclesStatsTab> createState() => _MusclesStatsTabState();
}

class _MusclesStatsTabState extends State<MusclesStatsTab> {
  Map<String, Set<Muscle>> _overrides = {};

  @override
  void initState() {
    super.initState();
    muscleGroupsVersion.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    muscleGroupsVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final o = await MuscleStore.load(widget.userId);
    if (mounted) setState(() => _overrides = o);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final volumes =
        muscleProgress(widget.perfs, _overrides, days: widget.days);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text(
          'Volume par semaine de chaque groupe : répétitions et secondes '
          'séparées. Un exercice compte pour tous ses groupes ; les séries '
          'en kg ne sont pas comptées.'
          '${widget.days == null ? '' : ' Variation : période précédente de même durée.'}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (volumes.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('Aucune donnée sur cette période.')),
          )
        else
          for (final v in volumes)
            Card(
              margin: const EdgeInsets.only(top: 8),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(v.muscle.label),
                subtitle: Text.rich(TextSpan(children: [
                  if (v.reps > 0 || v.prevReps > 0) ...[
                    TextSpan(text: '${fmtReps(v.reps)} reps'),
                    if (widget.days != null) changeSpan(v.repsChange),
                  ],
                  if ((v.reps > 0 || v.prevReps > 0) &&
                      (v.secs > 0 || v.prevSecs > 0))
                    const TextSpan(text: '  ·  '),
                  if (v.secs > 0 || v.prevSecs > 0) ...[
                    TextSpan(text: fmtDuration(v.secs)),
                    if (widget.days != null) changeSpan(v.secsChange),
                  ],
                ])),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MuscleVolumeView(
                      volume: v, compare: widget.days != null),
                ],
              ),
            ),
      ],
    );
  }
}
