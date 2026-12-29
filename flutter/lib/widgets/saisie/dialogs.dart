import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/muscles.dart';
import '../../models/perf.dart';
import '../../theme.dart';

/// Confirmation de suppression (bouton rouge). true si confirmé.
Future<bool> confirmDelete(BuildContext context,
    {required String title, required String content}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(content),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: const Text('Supprimer'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Correction d'une série enregistrée : nouvelle valeur, poids (charge en
/// salle, lest) et, pour la planche, variante, forme, élastique et tension.
class PerfEdit {
  final double value;
  final String variante, forme, elastique, tension;

  /// Poids en kg ; null : inchangé (champ non proposé).
  final double? charge;
  const PerfEdit(
      this.value, this.variante, this.forme, this.elastique, this.tension,
      {this.charge});

  bool changes(Perf p) =>
      value != p.performance ||
      (charge != null && charge != p.charge) ||
      variante != p.variante ||
      forme != p.forme ||
      elastique != p.elastique ||
      tension != p.tension;
}

/// Listes des options de la planche (coefficients du modèle).
class PlancheChoices {
  final List<String> variantes, formes, elastiques, tensions;
  const PlancheChoices(
      this.variantes, this.formes, this.elastiques, this.tensions);
}

/// Boîte de correction (null si annulé ou invalide). [planche] : options de
/// la planche, modifiables aussi.
Future<PerfEdit?> askPerfEdit(BuildContext context, Perf p,
        {PlancheChoices? planche}) =>
    showDialog<PerfEdit>(
        context: context, builder: (_) => _PerfValueDialog(p, planche));

/// Le champ appartient à la boîte : libéré seulement quand elle disparaît
/// (pas pendant son animation de fermeture).
class _PerfValueDialog extends StatefulWidget {
  final Perf perf;
  final PlancheChoices? planche;
  const _PerfValueDialog(this.perf, this.planche);

  @override
  State<_PerfValueDialog> createState() => _PerfValueDialogState();
}

class _PerfValueDialogState extends State<_PerfValueDialog> {
  late final _ctrl = TextEditingController(text: _num(widget.perf.performance));

  /// Poids modifiable : charge en salle (obligatoire), lest s'il y en a un.
  late final bool _withCharge =
      widget.perf.isGym || (widget.perf.unite == 'Reps' && widget.perf.charge > 0);
  late final _charge = TextEditingController(
      text: widget.perf.charge > 0 ? _num(widget.perf.charge) : '');

  static String _num(double v) =>
      v % 1 == 0 ? v.toInt().toString() : v.toString();
  late String _variante = widget.perf.variante,
      _forme = widget.perf.forme,
      _elastique = widget.perf.elastique,
      _tension = widget.perf.tension;

  @override
  void dispose() {
    _ctrl.dispose();
    _charge.dispose();
    super.dispose();
  }

  Widget _drop(String label, String value, List<String> items,
      ValueChanged<String> onChanged) {
    final all = items.contains(value) ? items : [value, ...items];
    return DropdownButtonFormField<String>(
      key: ValueKey('edit-$label'),
      value: value,
      isExpanded: true,
      isDense: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        for (final i in all)
          DropdownMenuItem(
              value: i, child: Text(i, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: (v) => v == null ? null : setState(() => onChanged(v)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.perf;
    final c = widget.planche;
    return AlertDialog(
      title: Text('${p.exercice} · S${p.serie}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('edit-value'),
              controller: _ctrl,
              autofocus: c == null,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))
              ],
              decoration: InputDecoration(
                  labelText: switch (p.unite) {
                'Sec' => 'Temps (s)',
                'Kg' => 'Répétitions',
                _ => 'Valeur',
              }),
            ),
            if (_withCharge) ...[
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('edit-charge'),
                controller: _charge,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))
                ],
                decoration: InputDecoration(
                    labelText: p.isGym ? 'Charge (kg)' : 'Lest (kg)'),
              ),
            ],
            if (c != null) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: _drop('Variante', _variante, c.variantes,
                        (v) => _variante = v)),
                const SizedBox(width: 8),
                Expanded(
                    child: _drop(
                        'Forme', _forme, c.formes, (v) => _forme = v)),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: _drop('Élastique', _elastique, c.elastiques, (v) {
                  _elastique = v;
                  if (v == 'Aucun') _tension = 'N/A';
                })),
                const SizedBox(width: 8),
                Expanded(
                    child: _drop('Tension', _tension, c.tensions,
                        (v) => _tension = v)),
              ]),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        TextButton(
          key: const ValueKey('edit-ok'),
          onPressed: () {
            final v = double.tryParse(_ctrl.text.replaceAll(',', '.'));
            if (v == null || v <= 0) return;
            double? charge;
            if (_withCharge) {
              final t = _charge.text.trim().replaceAll(',', '.');
              charge = t.isEmpty ? 0 : double.tryParse(t);
              // Salle : une charge est obligatoire.
              if (charge == null || charge < 0) return;
              if (p.isGym && charge <= 0) return;
            }
            Navigator.pop(
                context,
                PerfEdit(v, _variante, _forme, _elastique, _tension,
                    charge: charge));
          },
          child: const Text('Valider'),
        ),
      ],
    );
  }
}

/// « + Ajouter un exercice » : liste des exercices connus, ou '' pour
/// « Nouvel exercice… » ; null si fermé. Avec [groups] (exercice → groupes
/// musculaires), des puces permettent de filtrer par groupe.
Future<String?> pickExerciseSheet(BuildContext context, List<String> choices,
        {Map<String, Set<Muscle>> groups = const {}}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _ExercisePicker(choices: choices, groups: groups),
    );

class _ExercisePicker extends StatefulWidget {
  final List<String> choices;
  final Map<String, Set<Muscle>> groups;

  const _ExercisePicker({required this.choices, required this.groups});

  @override
  State<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<_ExercisePicker> {
  Muscle? _filter;

  @override
  Widget build(BuildContext context) {
    final available = [
      for (final m in Muscle.values)
        if (widget.choices.any((e) => widget.groups[e]?.contains(m) ?? false))
          m,
    ];
    final shown = [
      for (final e in widget.choices)
        if (_filter == null || (widget.groups[e]?.contains(_filter) ?? false))
          e,
    ];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.add_circle_outline,
                  color: AppTheme.primaryBlue),
              title: const Text('Nouvel exercice…'),
              onTap: () => Navigator.pop(context, ''),
            ),
            if (available.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Tous'),
                      selected: _filter == null,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _filter = null),
                    ),
                    for (final m in available) ...[
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: Text(m.label),
                        selected: _filter == m,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => _filter = m),
                      ),
                    ],
                  ],
                ),
              ),
            for (final e in shown)
              ListTile(
                leading: const Icon(Icons.history),
                title: Text(e, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(context, e),
              ),
          ],
        ),
      ),
    );
  }
}
