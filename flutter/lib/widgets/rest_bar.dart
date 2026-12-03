import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import '../models/interval_plan.dart' show clock;
import '../theme.dart';

/// Repos entre les séries. Au repos : une ligne bleue compacte (décompte,
/// −15 s / +15 s, Passer). Sinon : le choix discret de la durée du repos
/// automatique (« Sans » désactive), mémorisé sur l'appareil.
class RestBar extends StatelessWidget {
  static const choices = [0, 60, 90, 120, 180];

  final int seconds; // réglage (0 = sans repos automatique)
  final ValueChanged<int> onConfig;
  final ValueListenable<Duration?> left; // null = pas de repos en cours
  final VoidCallback onSkip;
  final ValueChanged<int> onAdjust; // ± secondes

  /// Mode Auto : pourquoi ce repos (affiché sous le décompte).
  final ValueListenable<String?>? reason;

  const RestBar({
    this.reason,
    super.key,
    required this.seconds,
    required this.onConfig,
    required this.left,
    required this.onSkip,
    required this.onAdjust,
  });

  static String label(int s) => s == 0
      ? 'Sans'
      : s < 0
          ? 'Auto'
          : s % 60 == 0
          ? '${s ~/ 60} min'
          : '$s s';

  Widget _small(String text, VoidCallback onTap) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            minimumSize: const Size(40, 36),
            padding: const EdgeInsets.symmetric(horizontal: 6)),
        child: Text(text, style: const TextStyle(color: Colors.white)),
      );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration?>(
      valueListenable: left,
      builder: (context, d, _) {
        if (d != null) {
          final r = reason;
          // Pendant le repos : une seule ligne bleue, compacte (et, en mode
          // Auto, la raison du repos en dessous).
          final bar = Card(
            color: Colors.blue.shade700,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 6, 2),
              child: Row(
                children: [
                  const Icon(Icons.hourglass_bottom,
                      color: Colors.white, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(clock(d),
                          key: const ValueKey('rest-time'),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                  _small('−15', () => onAdjust(-15)),
                  _small('+15', () => onAdjust(15)),
                  const SizedBox(width: 4),
                  FilledButton.tonal(
                    onPressed: onSkip,
                    style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 12)),
                    child: const Text('Passer'),
                  ),
                ],
              ),
            ),
          );
          if (r == null) return bar;
          return ValueListenableBuilder<String?>(
            valueListenable: r,
            builder: (context, why, _) => why == null
                ? bar
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      bar,
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
                        child: Text('Repos auto : $why',
                            key: const ValueKey('rest-reason'),
                            style: const TextStyle(
                                fontSize: 12, color: AppTheme.textSecondary)),
                      ),
                    ],
                  ),
          );
        }
        // Hors repos : choix discret de la durée.
        return Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Icon(Icons.hourglass_empty,
                size: 16, color: AppTheme.textSecondary),
            const Text('Repos',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
            for (final c in choices)
              ChoiceChip(
                label: Text(label(c)),
                selected: seconds == c,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onConfig(c),
              ),
            ChoiceChip(
              key: const ValueKey('rest-auto'),
              avatar: const Icon(Icons.auto_awesome, size: 16),
              label: const Text('Auto'),
              tooltip: 'Repos conseillé selon l\'intensité de la série',
              selected: seconds < 0,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => onConfig(-1),
            ),
          ],
        );
      },
    );
  }
}


/// Repos en cours, en petit dans la barre du haut : visible quand le
/// bandeau bleu est sorti de l'écran (défilement). Toucher le temps remonte
/// au bandeau ; ⏭ passe le repos.
class RestAppBarChip extends StatelessWidget {
  final ValueListenable<Duration?> left;
  final VoidCallback onSkip;
  final VoidCallback onTap;

  const RestAppBarChip(
      {super.key,
      required this.left,
      required this.onSkip,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration?>(
      valueListenable: left,
      builder: (context, d, _) {
        if (d == null) return const SizedBox.shrink();
        return Material(
          key: const ValueKey('rest-appbar'),
          color: Colors.blue.shade700,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.hourglass_bottom,
                      color: Colors.white, size: 16),
                  const SizedBox(width: 4),
                  Text(clock(d),
                      key: const ValueKey('rest-appbar-time'),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()])),
                  IconButton(
                    tooltip: 'Passer le repos',
                    visualDensity: VisualDensity.compact,
                    onPressed: onSkip,
                    icon: const Icon(Icons.skip_next,
                        color: Colors.white, size: 20),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
