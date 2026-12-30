import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/muscle_progress.dart';
import '../../models/stats.dart';
import '../../theme.dart';
import 'multi_line_chart.dart';

String fmtReps(double v) =>
    NumberFormat.decimalPattern('fr_FR').format(v.round());

/// 45 → « 45 s », 750 → « 12 min 30 s », 4000 → « 1 h 07 ».
String fmtDuration(double secs) {
  final s = secs.round();
  if (s < 60) return '$s s';
  if (s < 3600) {
    final m = s ~/ 60, r = s % 60;
    return r == 0 ? '$m min' : '$m min $r s';
  }
  final h = s ~/ 3600, m = (s % 3600) ~/ 60;
  return '$h h ${m.toString().padLeft(2, '0')}';
}

/// « ▲ +12 % » (vert) ou « ▼ −8 % » (rouge) ; rien sans comparaison.
InlineSpan changeSpan(double? change) {
  if (change == null) return const TextSpan();
  final up = change >= 0;
  final txt = '${up ? '▲ +' : '▼ −'}${change.abs().round()} %';
  return TextSpan(
    text: ' $txt',
    style: TextStyle(
      color: up ? Colors.green.shade700 : Colors.red.shade700,
      fontWeight: FontWeight.w600,
    ),
  );
}

/// Volume d'un groupe : total et variation, puis courbe par semaine, pour les
/// répétitions et pour les secondes. [compare] : afficher la variation.
class MuscleVolumeView extends StatelessWidget {
  final MuscleVolume volume;
  final bool compare;
  final double chartHeight;

  const MuscleVolumeView({
    super.key,
    required this.volume,
    this.compare = true,
    this.chartHeight = 170,
  });

  @override
  Widget build(BuildContext context) {
    final v = volume;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (v.reps > 0 || v.prevReps > 0)
          _block(context, 'Répétitions', fmtReps(v.reps),
              compare ? v.repsChange : null, v.repsWeekly, ' reps'),
        if (v.secs > 0 || v.prevSecs > 0)
          _block(context, 'Temps', fmtDuration(v.secs),
              compare ? v.secsChange : null, v.secsWeekly, ' s'),
      ],
    );
  }

  Widget _block(BuildContext context, String label, String total,
      double? change, List<DayPoint> weekly, String unit) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: '$label : ', style: theme.textTheme.bodyMedium),
            TextSpan(
                text: total,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            changeSpan(change),
          ])),
          const SizedBox(height: 6),
          if (weekly.length >= 2)
            SizedBox(
              height: chartHeight,
              child: MultiLineChart(
                series: [
                  ChartSeries('Par semaine', weekly, AppTheme.primaryBlue),
                ],
                unit: unit,
              ),
            )
          else
            Text('Courbe dès 2 semaines de données.',
                style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
