import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/perf.dart';
import '../models/session.dart';
import '../services/rest_timer.dart';
import '../theme.dart';
import 'chrono.dart';

/// Délai avant l'enregistrement automatique d'une valeur tapée.
const kAutoSaveDelay = Duration(seconds: 1);

/// Type d'exercice : détermine les options affichées dans la carte.
enum CardKind { plain, planche, assist }

/// Une série saisie dans une carte, avec ses options.
class CardEntry {
  final double value;
  final int serie;
  final String unite;
  final double lest;
  final String variante, forme, elastique, tension, ecartement;

  /// Série déjà enregistrée aujourd'hui sous ce numéro : on la corrige au
  /// lieu d'en ajouter une deuxième.
  final int? existingId;
  const CardEntry({
    this.existingId,
    required this.value,
    required this.serie,
    required this.unite,
    required this.lest,
    required this.variante,
    required this.forme,
    required this.elastique,
    required this.tension,
    required this.ecartement,
  });
}

String _fmt(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

/// Carte d'exercice complète, identique au formulaire principal : série
/// (− / +), unité, valeur, options (planche / assistable), Enregistrer.
/// Une seule saisie par série ; enregistrement automatique 3 s après la
/// dernière frappe.
class ExerciseCard extends StatefulWidget {
  final String exercice;
  final String unite;
  final CardKind kind;
  final int done; // séries déjà enregistrées aujourd'hui

  /// Séries déjà enregistrées aujourd'hui, par numéro (S1, S2…).
  final Map<int, Perf> todaySets;
  final ExerciseTemplate? last; // dernière séance (indices + préremplissage)
  final String? helper; // ex. « Dernière fois le 10 nov. · record série 30 »
  final Widget? insight; // record, moyenne, % vs moyenne
  final bool enableCharges;
  final List<String> variantes, formes, elastiques, tensions, ecartements;
  final Future<bool> Function(CardEntry) onSave;

  /// Repos de la Saisie : le chrono enchaîne la série suivante après lui.
  final RestTimer? rest;

  /// Ouvre le minuteur sur cet exercice (exercices en secondes).
  final VoidCallback? onTimer;

  const ExerciseCard({
    super.key,
    required this.exercice,
    required this.unite,
    required this.kind,
    required this.done,
    required this.last,
    required this.helper,
    required this.insight,
    required this.enableCharges,
    required this.variantes,
    required this.formes,
    required this.elastiques,
    required this.tensions,
    required this.ecartements,
    required this.onSave,
    this.rest,
    this.onTimer,
    this.todaySets = const {},
  });

  @override
  State<ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<ExerciseCard> {
  final _value = TextEditingController();
  final _lest = TextEditingController();
  Timer? _auto;
  late int _serie;
  late String _unite;
  String _variante = 'Full', _forme = 'Normal';
  String _elastique = 'Aucun', _tension = 'N/A', _ecartement = 'Standard';
  String? _lestHint;
  bool _showOptions = false;
  bool _saving = false;
  String? _error, _lestError;

  /// Champ poids : charge soulevée en salle (obligatoire), lest optionnel
  /// pour les reps si activé dans les Réglages.
  bool get _withLest =>
      _unite == 'Kg' || (_unite == 'Reps' && widget.enableCharges);

  @override
  void initState() {
    super.initState();
    _serie = widget.done + 1;
    _unite = widget.unite;
    final p = widget.last?.series.last;
    if (p != null) {
      if (widget.variantes.contains(p.variante)) _variante = p.variante;
      if (widget.formes.contains(p.forme)) _forme = p.forme;
      if (widget.elastiques.contains(p.elastique)) _elastique = p.elastique;
      if (widget.tensions.contains(p.tension)) _tension = p.tension;
      if (widget.ecartements.contains(p.ecartement)) {
        _ecartement = p.ecartement;
      }
      if (p.charge > 0) _lestHint = _fmt(p.charge); // exemple, pas une saisie
      // Salle : la charge de la dernière fois est reprise (modifiable).
      if (_unite == 'Kg' && p.charge > 0) _lest.text = _fmt(p.charge);
    }
    _showOptions = widget.kind == CardKind.assist;
  }

  @override
  void didUpdateWidget(ExerciseCard old) {
    super.didUpdateWidget(old);
    if (old.done != widget.done) {
      _serie = widget.done + 1;
      _syncExisting();
    }
  }

  /// Série affichée déjà enregistrée aujourd'hui (null sinon).
  Perf? get _existing => widget.todaySets[_serie];
  bool _showingExisting = false;

  /// Une série déjà faite réapparaît dans le champ (pour la corriger) ;
  /// en la quittant, le champ redevient vide.
  void _syncExisting() {
    final e = _existing;
    if (e != null) {
      _value.text = _fmt(e.performance);
      _lest.text = e.charge > 0 ? _fmt(e.charge) : '';
      _showingExisting = true;
    } else if (_showingExisting) {
      _value.clear();
      // Salle : la charge reste pour la série suivante.
      if (_unite != 'Kg') _lest.clear();
      _showingExisting = false;
    }
  }

  void _setSerie(int s) {
    _auto?.cancel();
    setState(() {
      _serie = s;
      _syncExisting();
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _value.dispose();
    _lest.dispose();
    super.dispose();
  }

  /// Indice gris : la même série de la dernière fois.
  String? get _hint {
    final t = widget.last;
    if (t == null) return null;
    return 'ex. ${_fmt(t.seriesFor(_serie).performance)}';
  }

  /// Enregistrement automatique 1 s après la dernière frappe, une fois la
  /// saisie complète (valeur et, en salle, charge).
  void _scheduleAuto() {
    _auto?.cancel();
    if (_value.text.trim().isEmpty) return;
    if (_unite == 'Kg' && _lest.text.trim().isEmpty) return;
    _auto = Timer(kAutoSaveDelay, () {
      if (mounted) _save();
    });
  }

  /// Enregistre la série ; true si réussi (enchaînement du chrono).
  Future<bool> _save() async {
    _auto?.cancel();
    if (_saving) return false;
    final v = double.tryParse(_value.text.trim().replaceAll(',', '.'));
    if (v == null || v <= 0) {
      if (_value.text.trim().isNotEmpty) {
        setState(() => _error = 'Valeur invalide');
      }
      return false;
    }
    final lest = _withLest
        ? (double.tryParse(_lest.text.trim().replaceAll(',', '.')) ?? 0)
        : 0.0;
    if (_unite == 'Kg' && lest <= 0) {
      setState(() => _lestError = 'Requis');
      return false;
    }
    final existing = _existing;
    if (existing != null &&
        v == existing.performance &&
        (!_withLest || lest == existing.charge)) {
      // Série déjà faite, inchangée : rien à enregistrer.
      _setSerie(widget.done + 1);
      return true;
    }
    setState(() {
      _saving = true;
      _error = null;
      _lestError = null;
    });
    final ok = await widget.onSave(CardEntry(
      existingId: existing?.id,
      value: v,
      serie: _serie,
      unite: _unite,
      lest: lest,
      variante: _variante,
      forme: _forme,
      elastique: _elastique,
      tension: _tension,
      ecartement: _ecartement,
    ));
    if (!mounted) return ok;
    setState(() {
      _saving = false;
      if (ok) {
        _value.clear();
        _showingExisting = false;
        // Après une correction, retour à la prochaine série à faire.
        _serie = existing != null ? widget.done + 1 : _serie + 1;
      }
    });
    return ok;
  }

  Widget _drop(String label, String value, Iterable<String> items,
      ValueChanged<String> onChanged) {
    final list = items.toList();
    return DropdownButtonFormField<String>(
      value: list.contains(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final i in list)
          DropdownMenuItem(
              value: i, child: Text(i, overflow: TextOverflow.ellipsis))
      ],
      onChanged: (v) => v == null ? null : setState(() => onChanged(v)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final label =
        switch (_unite) { 'Sec' => 'Temps (s)', _ => 'Reps' };
    final k = widget.kind;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.exercice,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            if (widget.insight != null) ...[
              const SizedBox(height: 6),
              widget.insight!,
            ],
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    const Text('Série',
                        style: TextStyle(
                            color: AppTheme.textSecondary, fontSize: 12)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        IconButton.filledTonal(
                          onPressed:
                              _serie > 1 ? () => _setSerie(_serie - 1) : null,
                          icon: const Icon(Icons.remove),
                        ),
                        SizedBox(
                          width: 32,
                          child: Text('$_serie',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w700)),
                        ),
                        IconButton.filledTonal(
                          onPressed: () => _setSerie(_serie + 1),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _drop('Unité', _unite, const ['Reps', 'Sec', 'Kg'],
                      (v) => _unite = v),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              // En haut : le texte d'aide sous la valeur décalait le Lest.
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _value,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))
                    ],
                    decoration: InputDecoration(
                      labelText: label,
                      hintText: _hint,
                      errorText: _error,
                      helperText: _existing != null
                          ? 'S$_serie déjà faite · modifier la corrige'
                          : 'Enregistré après 1 s',
                      helperStyle: const TextStyle(fontSize: 10),
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                      _scheduleAuto();
                    },
                    onSubmitted: (_) => _save(),
                  ),
                ),
                if (_withLest) ...[
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      key: const ValueKey('card-lest'),
                      controller: _lest,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))
                      ],
                      decoration: InputDecoration(
                          labelText: _unite == 'Kg' ? 'Charge (kg)' : 'Lest (kg)',
                          errorText: _lestError,
                          hintText:
                              _lestHint == null ? null : 'ex. $_lestHint'),
                      onChanged: (_) {
                        if (_lestError != null) {
                          setState(() => _lestError = null);
                        }
                        _scheduleAuto();
                      },
                    ),
                  ),
                ],
              ],
            ),
            if (_unite == 'Sec') ...[
              const SizedBox(height: 10),
              Chrono(
                  exercice: widget.exercice,
                  rest: widget.rest,
                  onChainStop: (sec) async {
                    _value.text = '$sec';
                    _auto?.cancel();
                    return _save();
                  },
                  onStop: (sec) {
                    _value.text = '$sec';
                    _auto?.cancel();
                    _auto = Timer(kAutoSaveDelay, () {
                      if (mounted) _save();
                    });
                  }),
              if (widget.onTimer != null)
                MinuteurLink(onPressed: widget.onTimer!),
            ],
            if (k == CardKind.planche) ...[
              InkWell(
                onTap: () => setState(() => _showOptions = !_showOptions),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      const Text('Options planche',
                          style: TextStyle(
                              color: AppTheme.primaryBlue,
                              fontWeight: FontWeight.w600)),
                      Icon(_showOptions ? Icons.expand_less : Icons.expand_more,
                          color: AppTheme.primaryBlue),
                    ],
                  ),
                ),
              ),
              if (_showOptions) ...[
                Row(children: [
                  Expanded(
                      child: _drop('Variante', _variante, widget.variantes,
                          (v) => _variante = v)),
                  const SizedBox(width: 10),
                  Expanded(
                      child: _drop(
                          'Forme', _forme, widget.formes, (v) => _forme = v)),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                      child: _drop('Élastique', _elastique, widget.elastiques,
                          (v) => _elastique = v)),
                  const SizedBox(width: 10),
                  Expanded(
                      child: _drop('Tension', _tension, widget.tensions,
                          (v) => _tension = v)),
                ]),
              ],
            ],
            if (k == CardKind.assist) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: _drop('Élastique', _elastique, widget.elastiques,
                        (v) => _elastique = v)),
                const SizedBox(width: 10),
                Expanded(
                    child: _drop('Tension', _tension, widget.tensions,
                        (v) => _tension = v)),
              ]),
              const SizedBox(height: 10),
              _drop('Écartement des mains', _ecartement, widget.ecartements,
                  (v) => _ecartement = v),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save),
                label: Text(_saving
                    ? 'Enregistrement…'
                    : _existing != null
                        ? 'Corriger S$_serie'
                        : 'Enregistrer'),
              ),
            ),
            if (widget.helper != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(widget.helper!,
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }
}

/// « Minuteur (Tabata, HIIT…) » sous le chrono d'une carte : ouvre le
/// minuteur sur l'exercice, avec ses réglages de la dernière fois.
class MinuteurLink extends StatelessWidget {
  final VoidCallback onPressed;
  const MinuteurLink({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: onPressed,
          icon: const Icon(Icons.timer_outlined, size: 18),
          label: const Text('Minuteur (Tabata, HIIT…)'),
        ),
      );
}
