import 'package:flutter/material.dart';
import '../models/muscle_progress.dart';
import '../models/muscles.dart';
import '../models/perf.dart';
import '../services/data_events.dart';
import '../services/muscle_store.dart';
import '../services/supabase_service.dart';
import '../widgets/body_figure.dart';
import '../widgets/muscle_groups_dialog.dart';
import '../widgets/stats/muscle_volume_view.dart';
import 'muscle_assign_screen.dart';

/// Bonhomme de face / de dos : un appui sur un groupe musculaire liste ses
/// exercices (les tiens, puis les exercices pré-enregistrés).
class MusclesScreen extends StatefulWidget {
  final String userId;

  const MusclesScreen({super.key, required this.userId});

  @override
  State<MusclesScreen> createState() => _MusclesScreenState();
}

class _MusclesScreenState extends State<MusclesScreen> {
  bool _back = false;
  Muscle? _selected;
  List<String> _owned = [];
  Map<String, Set<Muscle>> _overrides = {};
  List<Perf> _perfs = [];
  bool _heat = false;
  int _heatDays = 30;

  @override
  void initState() {
    super.initState();
    dataVersion.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    dataVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final overrides = await MuscleStore.load(widget.userId);
    var owned = _owned;
    var perfs = _perfs;
    try {
      perfs = await SupabaseService.instance.perfs.getAllPerfs(widget.userId);
    } catch (_) {/* hors ligne : historique précédent */}
    try {
      final meta =
          await SupabaseService.instance.perfs.getExerciceMeta(widget.userId);
      owned = meta.keys.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    } catch (_) {/* hors ligne : liste précédente */}
    if (!mounted) return;
    setState(() {
      _overrides = overrides;
      _owned = owned;
      _perfs = perfs;
    });
  }

  /// Intensité relative (0..1) de chaque groupe : séries / groupe le plus
  /// travaillé de la période.
  Map<Muscle, double> _heatMap() {
    final sets = muscleHeat(_perfs, _overrides, days: _heatDays);
    final max = sets.values.fold<int>(0, (a, b) => a > b ? a : b);
    return {
      for (final m in Muscle.values) m: max == 0 ? 0 : (sets[m] ?? 0) / max,
    };
  }

  Future<void> _open(Muscle m) async {
    setState(() => _selected = m);
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _MuscleSheet(
        muscle: m,
        owned: _owned,
        overrides: _overrides,
        perfs: _perfs,
        onChange: _setGroups,
      ),
    );
    if (mounted) setState(() => _selected = null);
    if (picked != null) pendingExercise.value = picked;
  }

  /// Nouveaux groupes d'un exercice ; retourne les réglages mis à jour.
  Future<Map<String, Set<Muscle>>> _setGroups(
      String exercice, Set<Muscle> groups) async {
    final next = {..._overrides};
    if (groups.isEmpty) {
      next.remove(exercice);
    } else {
      next[exercice] = groups;
    }
    setState(() => _overrides = next);
    final ok = await MuscleStore.save(widget.userId, next);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enregistré sur cet appareil seulement.')));
    }
    return next;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Groupes musculaires'),
        actions: [
          IconButton(
            icon: const Icon(Icons.checklist),
            tooltip: 'Classer mes exercices',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => MuscleAssignScreen(userId: widget.userId)),
              );
              await _load();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Face')),
              ButtonSegment(value: true, label: Text('Dos')),
            ],
            selected: {_back},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _back = v.first),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilterChip(
                avatar: const Icon(Icons.local_fire_department, size: 18),
                label: const Text('Chaleur'),
                selected: _heat,
                onSelected: (v) => setState(() => _heat = v),
              ),
              if (_heat)
                for (final d in const [7, 30, 90]) ...[
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text('$d j'),
                    selected: _heatDays == d,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _heatDays = d),
                  ),
                ],
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: BodyFigure(
                back: _back,
                selected: _selected,
                onTap: _open,
                heat: _heat ? _heatMap() : null,
              ),
            ),
          ),
          if (_heat) ...[
            const SizedBox(height: 8),
            Container(
              height: 8,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                gradient: LinearGradient(colors: [
                  heatColor(0.05),
                  heatColor(0.5),
                  heatColor(1),
                ]),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Peu', style: theme.textTheme.bodySmall),
                Text('Séries sur $_heatDays jours',
                    style: theme.textTheme.bodySmall),
                Text('Beaucoup', style: theme.textTheme.bodySmall),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(
              "Touche un groupe musculaire pour voir ses exercices, puis un exercice "
              "pour l'ajouter dans Saisie.",
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _MuscleSheet extends StatefulWidget {
  final Muscle muscle;
  final List<String> owned;
  final Map<String, Set<Muscle>> overrides;
  final List<Perf> perfs;
  final Future<Map<String, Set<Muscle>>> Function(String, Set<Muscle>)
      onChange;

  const _MuscleSheet({
    required this.muscle,
    required this.owned,
    required this.overrides,
    required this.perfs,
    required this.onChange,
  });

  @override
  State<_MuscleSheet> createState() => _MuscleSheetState();
}

class _MuscleSheetState extends State<_MuscleSheet> {
  late Map<String, Set<Muscle>> _overrides = widget.overrides;

  Future<void> _edit(String exercice) async {
    final current = musclesOf(exercice, overrides: _overrides);
    final res = await showDialog<(Set<Muscle>, bool)>(
      context: context,
      builder: (_) => MuscleGroupsDialog(title: exercice, initial: current),
    );
    if (res == null) return;
    final next = await widget.onChange(exercice, res.$1);
    if (mounted) setState(() => _overrides = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = [
      for (final e in widget.owned)
        if (musclesOf(e, overrides: _overrides).contains(widget.muscle)) e,
    ];
    final presets = [
      for (final p in kMusclePresets[widget.muscle] ?? const <String>[])
        if (!mine.any((e) => sameExercise(e, p))) p,
    ];
    final volume = muscleProgress(widget.perfs, _overrides, days: 90)
        .where((v) => v.muscle == widget.muscle)
        .firstOrNull;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(widget.muscle.label,
                  style: theme.textTheme.titleLarge),
            ),
            if (volume != null) ...[
              _header(theme, 'Progrès · 3 derniers mois'),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: MuscleVolumeView(volume: volume, chartHeight: 140),
              ),
            ],
            if (mine.isNotEmpty) ...[
              _header(theme, 'Tes exercices'),
              for (final e in mine)
                ListTile(
                  leading: const Icon(Icons.history),
                  title: Text(e, overflow: TextOverflow.ellipsis),
                  subtitle: _others(e),
                  onTap: () => Navigator.pop(context, e),
                  trailing: IconButton(
                    icon: const Icon(Icons.tune),
                    tooltip: 'Groupes musculaires',
                    onPressed: () => _edit(e),
                  ),
                ),
            ],
            if (presets.isNotEmpty) ...[
              _header(theme, 'Exercices proposés'),
              for (final p in presets)
                ListTile(
                  leading: const Icon(Icons.fitness_center_outlined),
                  title: Text(p, overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.add_circle_outline),
                  onTap: () => Navigator.pop(context, p),
                ),
            ],
            if (mine.isEmpty && presets.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Aucun exercice pour ce groupe.'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Text(text, style: theme.textTheme.labelLarge),
      );

  Widget? _others(String exercice) {
    final others = musclesOf(exercice, overrides: _overrides)
        .where((m) => m != widget.muscle)
        .map((m) => m.label)
        .toList();
    return others.isEmpty ? null : Text('Aussi : ${others.join(', ')}');
  }
}
