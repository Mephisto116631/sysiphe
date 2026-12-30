import 'package:flutter/material.dart';
import '../models/muscles.dart';

/// Choix de groupes musculaires. Renvoie (groupes, ajouter) : [ajouter] vaut
/// vrai pour « Ajouter aux groupes actuels » (mode [bulk] seulement), faux
/// pour « Remplacer ».
class MuscleGroupsDialog extends StatefulWidget {
  final String title;
  final Set<Muscle> initial;

  /// Plusieurs exercices à la fois : propose Ajouter / Remplacer.
  final bool bulk;

  const MuscleGroupsDialog({
    super.key,
    required this.title,
    this.initial = const {},
    this.bulk = false,
  });

  @override
  State<MuscleGroupsDialog> createState() => _MuscleGroupsDialogState();
}

class _MuscleGroupsDialogState extends State<MuscleGroupsDialog> {
  late final Set<Muscle> _sel = {...widget.initial};
  late bool _add = widget.bulk;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.bulk) ...[
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Ajouter')),
                  ButtonSegment(value: false, label: Text('Remplacer')),
                ],
                selected: {_add},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => _add = v.first),
              ),
              const SizedBox(height: 12),
            ],
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final m in Muscle.values)
                  FilterChip(
                    label: Text(m.label),
                    selected: _sel.contains(m),
                    visualDensity: VisualDensity.compact,
                    onSelected: (on) =>
                        setState(() => on ? _sel.add(m) : _sel.remove(m)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              widget.bulk && _add
                  ? 'Les groupes choisis s\'ajoutent à ceux de chaque exercice.'
                  : 'Aucun groupe choisi : classement automatique.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
            onPressed: () => Navigator.pop(context, (_sel, _add)),
            child: const Text('Valider')),
      ],
    );
  }
}
