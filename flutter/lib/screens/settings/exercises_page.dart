import 'package:flutter/material.dart';
import '../../models/categorize.dart';
import '../../models/muscles.dart';
import '../../models/perf.dart';
import '../../services/muscle_store.dart';
import '../../widgets/muscle_groups_dialog.dart';
import '../../services/data_events.dart';
import '../../services/profile_prefs.dart';
import '../../services/role.dart';
import '../../services/supabase_service.dart';
import '../../theme.dart';
import '../../widgets/category_picker.dart';
import '../../widgets/intensity_dialog.dart';
import '../model_screen.dart';
import '../muscle_assign_screen.dart';
import '../../widgets/load_error.dart';
import 'common.dart';

/// Opérations sur les exercices (injectables pour les tests).
class ExerciseOps {
  final Future<List<Perf>> Function() loadPerfs;
  final Future<Set<String>> Function() loadAssistables;
  final Future<void> Function(String from, String to) rename;
  final Future<void> Function(String exercice, String categorie) setCategory;

  /// Renomme (ou fusionne) une catégorie sur tout l'historique ; null : pas
  /// de renommage proposé.
  final Future<void> Function(String from, String to)? renameCategory;
  final Future<void> Function(Set<String> assistables) saveAssistables;

  /// Réglages du profil : planche activée, couleurs d'intensité.
  final Future<void> Function(Map<String, dynamic> settings) saveSettings;

  /// Profil, pour ouvrir son Modèle de la planche (null : pas de lien).
  final String? userId;

  const ExerciseOps({
    required this.loadPerfs,
    required this.loadAssistables,
    required this.rename,
    required this.setCategory,
    required this.saveAssistables,
    required this.saveSettings,
    this.renameCategory,
    this.userId,
  });

  factory ExerciseOps.supabase(String userId) {
    final s = SupabaseService.instance;
    return ExerciseOps(
      loadPerfs: () => s.perfs.getAllPerfs(userId),
      loadAssistables: () async {
        final a = (await s.settings.getSettings(userId))['assistable_exercises'];
        return a is List ? a.map((e) => '$e'.trim()).toSet() : <String>{};
      },
      rename: (from, to) => s.perfs.renameExercice(userId, from, to),
      setCategory: (ex, c) => s.perfs.setExerciseCategory(userId, ex, c),
      renameCategory: (a, b) => s.perfs.renameCategory(userId, a, b),
      saveAssistables: (a) =>
          s.settings.saveSettings(userId, {'assistable_exercises': a.toList()..sort()}),
      saveSettings: (m) => s.settings.saveSettings(userId, m),
      userId: userId,
    );
  }
}

enum _Action {
  rename,
  category,
  groups,
  assistable,
  planche,
  model,
  intensity
}

/// Réglages → Exercices : une ligne par exercice ; un appui ouvre sa fiche
/// (renommer, catégorie, assistable). Remplace les anciens écrans « Profils et
/// exercices » (partie exercices), « Catégories » et « Assistables ».
class ExercisesPage extends StatefulWidget {
  final ExerciseOps ops;
  const ExercisesPage({super.key, required this.ops});

  @override
  State<ExercisesPage> createState() => _ExercisesPageState();
}

class _ExercisesPageState extends State<ExercisesPage> {
  List<ExerciseCategory> _items = [];
  Set<String> _assistables = {};
  // Sélection multiple : changer la catégorie de plusieurs exercices.
  bool _selecting = false;
  final Set<String> _selected = {};
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await Future.wait(
          [widget.ops.loadPerfs(), widget.ops.loadAssistables()]);
      if (!mounted) return;
      setState(() {
        _items = exerciseCategories(r[0] as List<Perf>);
        // La fiche Planche est toujours là, pour pouvoir l'activer.
        if (!_items.any((i) => Perf.isPlancheRawName(i.exercice))) {
          _items = [
            const ExerciseCategory('Planche', 'Planche', {}),
            ..._items
          ];
        }
        _assistables = r[1] as Set<String>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  List<String> get _categories {
    final c = <String, int>{};
    for (final i in _items) {
      i.counts.forEach((k, v) => c[k] = (c[k] ?? 0) + v);
    }
    return c.keys.toList()..sort((a, b) => c[b]!.compareTo(c[a]!));
  }

  String _subtitle(ExerciseCategory i) {
    if (Perf.isPlancheRawName(i.exercice)) {
      final on = plancheEnabledNotifier.value;
      return [
        on ? 'Planche activée' : 'Planche désactivée',
        if (i.sets > 0) '${i.sets} série${i.sets > 1 ? 's' : ''}',
      ].join(' · ');
    }
    final cat = i.mixed
        ? 'Mélangé : ${(i.counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).map((e) => '${e.key} ${e.value}').join(' · ')}'
        : i.main;
    final n = '${i.sets} série${i.sets > 1 ? 's' : ''}';
    return [cat, n, if (_assistables.contains(i.exercice)) 'assistable']
        .join(' · ');
  }

  Future<void> _run(Future<void> Function() f, String ok) async {
    try {
      await f();
      notifyDataChanged(); // Saisie et Stats relisent
      if (mounted) showSnack(context, ok);
    } catch (e) {
      if (!mounted) return;
      final dup = '$e'.contains('duplicate') || '$e'.contains('23505');
      showSnack(context, dup ? 'Ce nom existe déjà' : errorText(e),
          error: true);
    }
    await _load();
  }

  Future<void> _open(ExerciseCategory i) async {
    final planche = Perf.isPlancheRawName(i.exercice);
    final plancheOn = plancheEnabledNotifier.value;
    final intensity = intensityNotifier.value;
    final assist = _assistables.contains(i.exercice);
    final action = await showModalBottomSheet<_Action>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true, // fiche Planche plus longue : défilante
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
            child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(i.exercice,
                  style: Theme.of(ctx).textTheme.titleMedium,
                  textAlign: TextAlign.center),
            ),
            if (planche) ...[
              // La planche est reconnue par son nom : pas de renommage.
              SwitchListTile(
                secondary: const Icon(Icons.accessibility_new,
                    color: AppTheme.primaryBlue),
                title: const Text('Activer la planche'),
                subtitle: const Text(
                    'Options, effort pondéré et stats de la planche'),
                value: plancheOn,
                onChanged: (_) => Navigator.pop(ctx, _Action.planche),
              ),
              // Modèle mathématique : réservé à l'admin ; les autres profils
              // règlent seulement leur poids (Réglages → Entraînement).
              if (plancheOn && widget.ops.userId != null && isAdminNotifier.value)
                ListTile(
                  leading:
                      const Icon(Icons.functions, color: AppTheme.primaryBlue),
                  title: const Text('Modèle de la planche'),
                  subtitle:
                      const Text('Coefficients de l\'effort (admin)'),
                  onTap: () => Navigator.pop(ctx, _Action.model),
                ),
              if (plancheOn)
                ListTile(
                  leading: const Icon(Icons.palette_outlined,
                      color: AppTheme.primaryBlue),
                  title: const Text('Couleurs d\'intensité'),
                  subtitle: Text(intensity.auto
                      ? 'Automatique (relatif à ton meilleur effort)'
                      : 'Orange dès ${intensity.orange} pts · '
                          'rouge dès ${intensity.rouge} pts'),
                  onTap: () => Navigator.pop(ctx, _Action.intensity),
                ),
            ] else
              ListTile(
                leading: const Icon(Icons.edit_outlined,
                    color: AppTheme.primaryBlue),
                title: const Text('Renommer'),
                subtitle: const Text('Dans tout l\'historique'),
                onTap: () => Navigator.pop(ctx, _Action.rename),
              ),
            if (i.sets > 0)
              ListTile(
                leading: const Icon(Icons.category_outlined,
                    color: AppTheme.primaryBlue),
                title: const Text('Catégorie'),
                subtitle: Text(i.mixed ? 'Mélangée' : i.main),
                onTap: () => Navigator.pop(ctx, _Action.category),
              ),
            if (widget.ops.userId != null)
              ListTile(
                leading: const Icon(Icons.accessibility_new_outlined,
                    color: AppTheme.primaryBlue),
                title: const Text('Groupes musculaires'),
                subtitle: const Text('Pour le filtre et les progrès'),
                onTap: () => Navigator.pop(ctx, _Action.groups),
              ),
            if (!planche)
              SwitchListTile(
                secondary: const Icon(Icons.fitness_center_outlined,
                    color: AppTheme.primaryBlue),
                title: const Text('Assistable'),
                subtitle: const Text(
                    'Élastique, tension et écartement dans la saisie'),
                value: assist,
                onChanged: (_) => Navigator.pop(ctx, _Action.assistable),
              ),
            const SizedBox(height: 8),
          ],
        )),
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _Action.rename:
        await _rename(i.exercice);
      case _Action.category:
        await _category(i);
      case _Action.groups:
        await _groups(i.exercice);
      case _Action.planche:
        await _run(() async {
          await widget.ops.saveSettings({'include_planche': !plancheOn});
          applyProfilePrefs({
            'include_planche': !plancheOn,
            'intensity_config': intensity.toSettings(),
          });
        }, plancheOn ? 'Planche désactivée' : 'Planche activée');
      case _Action.model:
        await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => ModelScreen(userId: widget.ops.userId!)));
      case _Action.intensity:
        final cfg = await askIntensity(context, intensity);
        if (cfg == null || !mounted) return;
        await _run(() async {
          await widget.ops.saveSettings({'intensity_config': cfg.toSettings()});
          intensityNotifier.value = cfg;
        }, 'Couleurs d\'intensité enregistrées');
      case _Action.assistable:
        final next = assist
            ? _assistables.where((e) => e != i.exercice).toSet()
            : {..._assistables, i.exercice};
        await _run(
            () => widget.ops.saveAssistables(next),
            assist
                ? '« ${i.exercice} » n\'est plus assistable'
                : '« ${i.exercice} » est assistable');
    }
  }

  /// Groupes musculaires d'un exercice (choix gardé par l'utilisateur).
  Future<void> _groups(String ex) async {
    final uid = widget.ops.userId;
    if (uid == null) return;
    final overrides = await MuscleStore.load(uid);
    if (!mounted) return;
    final res = await showDialog<(Set<Muscle>, bool)>(
      context: context,
      builder: (_) => MuscleGroupsDialog(
          title: ex, initial: musclesOf(ex, overrides: overrides)),
    );
    if (res == null) return;
    await MuscleStore.save(
        uid, assignGroups(overrides, [ex], res.$1, add: false));
  }

  Future<void> _rename(String ex) async {
    final name = await askName(context, 'Renommer « $ex »', initial: ex);
    if (name == null || !mounted) return;
    final exists = _items.any((i) => i.exercice == name);
    if (exists &&
        !await confirmAction(context, '« $name » existe déjà',
            'Les séries de « $ex » seront fusionnées dans « $name ».')) {
      return;
    }
    await _run(() async {
      await widget.ops.rename(ex, name);
      if (_assistables.contains(ex)) {
        await widget.ops
            .saveAssistables({..._assistables.where((e) => e != ex), name});
      }
    }, '« $ex » → « $name » dans tout l\'historique');
  }

  Future<void> _category(ExerciseCategory item) async {
    // Proposition apprise des AUTRES exercices.
    final learner = CategoryLearner({
      for (final i in _items)
        if (i.exercice != item.exercice) i.exercice: i.main
    });
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => CategoryPickerDialog(
        exercice: item.exercice,
        current: item.main,
        categories: _categories,
        suggestion: learner.suggest(item.exercice),
      ),
    );
    if (picked == null || (picked == item.main && !item.mixed)) return;
    await _run(() => widget.ops.setCategory(item.exercice, picked),
        '« ${item.exercice} » → $picked');
  }

  /// Exercices sélectionnables (la planche est reconnue par son nom : sa
  /// catégorie ne change pas).
  List<ExerciseCategory> get _selectable =>
      [for (final i in _items) if (!Perf.isPlancheRawName(i.exercice)) i];

  void _toggleSelect(String ex) => setState(() {
        if (!_selected.remove(ex)) _selected.add(ex);
        if (_selected.isEmpty) _selecting = false;
      });

  void _exitSelect() => setState(() {
        _selecting = false;
        _selected.clear();
      });

  Future<void> _bulkCategory() async {
    final chosen = [for (final i in _items) if (_selected.contains(i.exercice)) i];
    if (chosen.isEmpty) return;
    final mains = {for (final i in chosen) i.main};
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => CategoryPickerDialog(
        exercice: '${chosen.length} exercice${chosen.length > 1 ? 's' : ''}',
        current: mains.length == 1 ? mains.first : '',
        categories: _categories,
        suggestion: null,
      ),
    );
    if (picked == null || !mounted) return;
    final todo = [
      for (final i in chosen)
        if (i.main != picked || i.mixed) i.exercice
    ];
    _exitSelect();
    await _run(() async {
      for (final ex in todo) {
        await widget.ops.setCategory(ex, picked);
      }
    }, '${chosen.length} exercice${chosen.length > 1 ? 's' : ''} → $picked');
  }

  /// Écran de classement par groupe musculaire (même que dans Groupes).
  Future<void> _classify() async {
    final uid = widget.ops.userId;
    if (uid == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MuscleAssignScreen(userId: uid)),
    );
  }

  /// Groupes musculaires des exercices cochés (ajouter ou remplacer).
  Future<void> _bulkGroups() async {
    final uid = widget.ops.userId;
    if (uid == null || _selected.isEmpty) return;
    final names = {..._selected};
    final res = await showDialog<(Set<Muscle>, bool)>(
      context: context,
      builder: (_) => MuscleGroupsDialog(
        title: '${names.length} exercice${names.length > 1 ? 's' : ''}',
        bulk: true,
      ),
    );
    if (res == null) return;
    final overrides = await MuscleStore.load(uid);
    await MuscleStore.save(
        uid, assignGroups(overrides, names, res.$1, add: res.$2));
    if (!mounted) return;
    _exitSelect();
    showSnack(context,
        '${names.length} exercice${names.length > 1 ? 's' : ''} classé${names.length > 1 ? 's' : ''}');
  }

  /// Catégories utilisées : nom, nombre d'exercices et de séries.
  Map<String, (int, int)> get _categoryStats {
    final out = <String, (int, int)>{};
    for (final i in _items) {
      i.counts.forEach((k, v) {
        final cur = out[k] ?? (0, 0);
        out[k] = (cur.$1 + 1, cur.$2 + v);
      });
    }
    return out;
  }

  Future<void> _renameCategory() async {
    final rename = widget.ops.renameCategory;
    if (rename == null) return;
    final stats = _categoryStats;
    final names = stats.keys.toList()
      ..sort((a, b) => stats[b]!.$2.compareTo(stats[a]!.$2));
    final from = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Renommer une catégorie',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            ),
            for (final c in names)
              ListTile(
                leading: const Icon(Icons.label_outline),
                title: Text(c),
                subtitle: Text(
                    '${stats[c]!.$1} exercice${stats[c]!.$1 > 1 ? 's' : ''} · '
                    '${stats[c]!.$2} séries'),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
    if (from == null || !mounted) return;
    final to = await showDialog<String>(
      context: context,
      builder: (_) => _RenameCategoryDialog(from: from, existing: names),
    );
    if (to == null || to == from) return;
    await _run(() => rename(from, to), 'Catégorie « $from » → « $to »');
  }

  @override
  Widget build(BuildContext context) {
    final selectable = _selectable;
    final allSelected =
        selectable.isNotEmpty && _selected.length == selectable.length;
    return Scaffold(
      appBar: _selecting
          ? AppBar(
              leading: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Annuler',
                  onPressed: _exitSelect),
              title: Text('${_selected.length} sélectionné'
                  '${_selected.length > 1 ? 's' : ''}'),
              actions: [
                TextButton(
                  key: const ValueKey('select-all'),
                  onPressed: () => setState(() => allSelected
                      ? _selected.clear()
                      : _selected.addAll(selectable.map((i) => i.exercice))),
                  child: Text(allSelected ? 'Aucun' : 'Tout'),
                ),
              ],
            )
          : AppBar(
              title: const Text('Exercices'),
              actions: [
                if (widget.ops.userId != null)
                  IconButton(
                    key: const ValueKey('classify-groups'),
                    icon: const Icon(Icons.accessibility_new_outlined),
                    tooltip: 'Classer par groupe musculaire',
                    onPressed: _classify,
                  ),
                if (widget.ops.renameCategory != null)
                  IconButton(
                    key: const ValueKey('rename-category'),
                    icon: const Icon(Icons.drive_file_rename_outline),
                    tooltip: 'Renommer une catégorie',
                    onPressed: _renameCategory,
                  ),
                if (selectable.length > 1)
                  IconButton(
                    key: const ValueKey('select-mode'),
                    icon: const Icon(Icons.checklist),
                    tooltip: 'Changer plusieurs catégories',
                    onPressed: () => setState(() => _selecting = true),
                  ),
              ],
            ),
      bottomNavigationBar: !_selecting
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('bulk-category'),
                        icon: const Icon(Icons.label_outline),
                        label: const Text('Catégorie'),
                        onPressed: _selected.isEmpty ? null : _bulkCategory,
                      ),
                    ),
                    if (widget.ops.userId != null) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          key: const ValueKey('bulk-groups'),
                          icon: const Icon(Icons.accessibility_new_outlined),
                          label: const Text('Groupes'),
                          onPressed: _selected.isEmpty ? null : _bulkGroups,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? LoadError(error: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                        _selecting
                            ? 'Coche les exercices, puis « Changer la '
                                'catégorie » : une seule fois pour tous.'
                            : 'Touche un exercice pour le renommer, changer '
                                'sa catégorie (tes propres catégories : elles '
                                'servent à proposer celle des nouveaux '
                                'exercices) ou le rendre assistable. Plusieurs '
                                'à la fois : ☑ en haut, ou appui long.',
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 12),
                    Card(
                      child: _items.isEmpty
                          ? const ListTile(
                              title: Text('Aucun exercice pour le moment'),
                              subtitle: Text('Enregistre une première série : '
                                  'l\'exercice apparaîtra ici.'))
                          : Column(
                              children: [
                                for (final i in _items)
                                  if (_selecting &&
                                      !Perf.isPlancheRawName(i.exercice))
                                    CheckboxListTile(
                                      key: ValueKey('sel-${i.exercice}'),
                                      title: Text(i.exercice),
                                      subtitle: Text(_subtitle(i)),
                                      value: _selected.contains(i.exercice),
                                      onChanged: (_) =>
                                          _toggleSelect(i.exercice),
                                    )
                                  else
                                    ListTile(
                                      title: Text(i.exercice),
                                      subtitle: Text(_subtitle(i)),
                                      enabled: !_selecting,
                                      trailing: _selecting
                                          ? null
                                          : const Icon(Icons.chevron_right,
                                              color: AppTheme.textSecondary),
                                      onTap: () => _open(i),
                                      onLongPress:
                                          Perf.isPlancheRawName(i.exercice)
                                              ? null
                                              : () => setState(() {
                                                    _selecting = true;
                                                    _selected.add(i.exercice);
                                                  }),
                                    ),
                              ],
                            ),
                    ),
                  ],
                ),
    );
  }
}

/// Nouveau nom d'une catégorie ; un nom déjà utilisé fusionne les deux.
class _RenameCategoryDialog extends StatefulWidget {
  final String from;
  final List<String> existing;

  const _RenameCategoryDialog({required this.from, required this.existing});

  @override
  State<_RenameCategoryDialog> createState() => _RenameCategoryDialogState();
}

class _RenameCategoryDialogState extends State<_RenameCategoryDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.from);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _value => _name.text.trim();

  bool get _merge =>
      _value != widget.from && widget.existing.contains(_value);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Renommer « ${widget.from} »'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nouveau nom'),
            onChanged: (_) => setState(() {}),
          ),
          if (_merge)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Cette catégorie existe déjà : les exercices la rejoindront.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
          onPressed: _value.isEmpty || _value == widget.from
              ? null
              : () => Navigator.pop(context, _value),
          child: Text(_merge ? 'Fusionner' : 'Renommer'),
        ),
      ],
    );
  }
}
