import 'package:flutter/material.dart';
import '../models/muscles.dart';
import '../services/muscle_store.dart';
import '../services/supabase_service.dart';
import '../widgets/muscle_groups_dialog.dart';

/// Classement des exercices par groupe musculaire : on coche un ou plusieurs
/// exercices, puis on leur assigne un ou plusieurs groupes (en plus ou à la
/// place des groupes actuels). Sert de base au filtre et aux progrès par
/// groupe.
class MuscleAssignScreen extends StatefulWidget {
  final String userId;

  const MuscleAssignScreen({super.key, required this.userId});

  @override
  State<MuscleAssignScreen> createState() => _MuscleAssignScreenState();
}

class _MuscleAssignScreenState extends State<MuscleAssignScreen> {
  List<String> _owned = [];
  Map<String, Set<Muscle>> _overrides = {};
  final Set<String> _sel = {};
  bool _onlyEmpty = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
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
      _loading = false;
    });
  }

  Set<Muscle> _groups(String e) => musclesOf(e, overrides: _overrides);

  Future<void> _persist(Map<String, Set<Muscle>> next) async {
    setState(() => _overrides = next);
    final ok = await MuscleStore.save(widget.userId, next);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enregistré sur cet appareil seulement.')));
    }
  }

  Future<void> _assignSelected() async {
    final res = await showDialog<(Set<Muscle>, bool)>(
      context: context,
      builder: (_) => MuscleGroupsDialog(
        title: '${_sel.length} exercice${_sel.length > 1 ? 's' : ''}',
        bulk: true,
      ),
    );
    if (res == null) return;
    final names = {..._sel};
    setState(_sel.clear);
    await _persist(assignGroups(_overrides, names, res.$1, add: res.$2));
  }

  Future<void> _resetSelected() async {
    final names = {..._sel};
    setState(_sel.clear);
    await _persist(resetGroups(_overrides, names));
  }

  Future<void> _editOne(String e) async {
    final res = await showDialog<(Set<Muscle>, bool)>(
      context: context,
      builder: (_) => MuscleGroupsDialog(title: e, initial: _groups(e)),
    );
    if (res == null) return;
    await _persist(assignGroups(_overrides, [e], res.$1, add: false));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final without = _owned.where((e) => _groups(e).isEmpty).length;
    final shown = _onlyEmpty
        ? _owned.where((e) => _groups(e).isEmpty).toList()
        : _owned;
    final selecting = _sel.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: selecting
            ? IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Annuler la sélection',
                onPressed: () => setState(_sel.clear))
            : null,
        title: Text(selecting
            ? '${_sel.length} sélectionné${_sel.length > 1 ? 's' : ''}'
            : 'Classer mes exercices'),
        actions: [
          if (selecting) ...[
            IconButton(
                icon: const Icon(Icons.label_outline),
                tooltip: 'Assigner des groupes',
                onPressed: _assignSelected),
            IconButton(
                icon: const Icon(Icons.restart_alt),
                tooltip: 'Classement automatique',
                onPressed: _resetSelected),
          ] else
            IconButton(
                icon: const Icon(Icons.select_all),
                tooltip: 'Tout sélectionner',
                onPressed: () => setState(() => _sel.addAll(shown))),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Tous'),
                        selected: !_onlyEmpty,
                        onSelected: (_) => setState(() => _onlyEmpty = false),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text('Sans groupe ($without)'),
                        selected: _onlyEmpty,
                        onSelected: (_) => setState(() => _onlyEmpty = true),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    'Coche des exercices, puis assigne-leur un ou plusieurs '
                    'groupes. Touche le crayon pour un seul exercice.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Expanded(
                  child: shown.isEmpty
                      ? const Center(child: Text('Aucun exercice.'))
                      : ListView(
                          children: [
                            for (final e in shown)
                              ListTile(
                                leading: Checkbox(
                                  value: _sel.contains(e),
                                  onChanged: (_) => _toggle(e),
                                ),
                                title: Text(e, overflow: TextOverflow.ellipsis),
                                subtitle: Text(_groups(e).isEmpty
                                    ? 'Aucun groupe'
                                    : _groups(e).map((m) => m.label).join(', ')),
                                trailing: IconButton(
                                  icon: const Icon(Icons.edit_outlined),
                                  tooltip: 'Groupes de cet exercice',
                                  onPressed: () => _editOne(e),
                                ),
                                onTap: () => _toggle(e),
                              ),
                          ],
                        ),
                ),
              ],
            ),
    );
  }

  void _toggle(String e) =>
      setState(() => _sel.contains(e) ? _sel.remove(e) : _sel.add(e));
}
