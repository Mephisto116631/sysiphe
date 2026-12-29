import 'package:flutter/material.dart';
import '../models/muscles.dart';
import '../services/data_events.dart';
import '../services/muscle_store.dart';
import '../services/supabase_service.dart';
import '../widgets/body_figure.dart';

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
    });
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
      appBar: AppBar(title: const Text('Muscles')),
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
          const SizedBox(height: 12),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: BodyFigure(
                back: _back,
                selected: _selected,
                onTap: _open,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
              "Touche un muscle pour voir ses exercices, puis un exercice "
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
  final Future<Map<String, Set<Muscle>>> Function(String, Set<Muscle>)
      onChange;

  const _MuscleSheet({
    required this.muscle,
    required this.owned,
    required this.overrides,
    required this.onChange,
  });

  @override
  State<_MuscleSheet> createState() => _MuscleSheetState();
}

class _MuscleSheetState extends State<_MuscleSheet> {
  late Map<String, Set<Muscle>> _overrides = widget.overrides;

  Future<void> _edit(String exercice) async {
    final current = musclesOf(exercice, overrides: _overrides);
    final res = await showDialog<Set<Muscle>>(
      context: context,
      builder: (_) => _GroupsDialog(exercice: exercice, initial: current),
    );
    if (res == null) return;
    final next = await widget.onChange(exercice, res);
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
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(widget.muscle.label,
                  style: theme.textTheme.titleLarge),
            ),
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

/// Choix des groupes musculaires d'un exercice.
class _GroupsDialog extends StatefulWidget {
  final String exercice;
  final Set<Muscle> initial;

  const _GroupsDialog({required this.exercice, required this.initial});

  @override
  State<_GroupsDialog> createState() => _GroupsDialogState();
}

class _GroupsDialogState extends State<_GroupsDialog> {
  late final Set<Muscle> _sel = {...widget.initial};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.exercice),
      content: SingleChildScrollView(
        child: Wrap(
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
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
            onPressed: () => Navigator.pop(context, _sel),
            child: const Text('Valider')),
      ],
    );
  }
}
