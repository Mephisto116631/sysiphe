import 'package:flutter/material.dart';
import 'records_screen.dart';
import '../widgets/stats/muscle_volume_view.dart';
import '../widgets/stats/exercise_search_sheet.dart';
import '../widgets/stats/stats_summary_sections.dart';
import '../app_flavor.dart';
import '../models/categorize.dart';
import '../models/muscle_progress.dart';
import '../models/muscles.dart';
import '../models/perf.dart';
import '../models/stats.dart';
import '../services/data_events.dart';
import '../services/muscle_store.dart';
import '../services/supabase_service.dart';
import '../services/ui_prefs.dart';
import '../theme.dart';
import '../widgets/load_error.dart';
import '../widgets/stats/body_stats.dart';
import '../widgets/stats/course_stats.dart';
import '../widgets/stats/multi_line_chart.dart';
import '../widgets/stats/series_legend.dart';
import '../widgets/stats/stat_cards.dart';

/// Périodes proposées (mêmes choix que l'onglet Stats du web).
enum _Period {
  d30('30 j', 30),
  m3('3 mois', 90),
  m6('6 mois', 180),
  all('Tout', null);

  final String label;
  final int? days;
  const _Period(this.label, this.days);
}

const _chartHeight = 260.0;

/// Onglet Stats : un exercice (courbe, record, tendance ; planche par
/// variante), bilan de la période (progression par exercice), suivi du
/// poids.
class StatsScreen extends StatefulWidget {
  final String userId;

  /// Historique fourni directement (tests) : pas d'accès réseau.
  final List<Perf>? initialPerfs;

  const StatsScreen({super.key, required this.userId, this.initialPerfs});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  /// Résumé, Détail, (Course), Poids.
  static const _tabCount = kCourse ? 4 : 3;

  List<Perf> _all = []; // tout l'historique, chargé une fois
  List<String> _exercices = []; // ordre alphabétique (menu)
  String? _selected;
  // Préfiltres de l'onglet Exercice : catégorie, puis groupe musculaire.
  String? _catFilter; // null : toutes
  bool _byMuscle = false;
  Muscle? _muscleFilter; // null : tous les groupes
  Map<String, String> _catOf = {};
  Map<String, DateTime> _lastDay = {};
  Map<String, Set<Muscle>> _muscleOverrides = {};
  _Period _period = _Period.all;
  // Courbe choisie : planche (effort par défaut, temps, volume) et autres
  // exercices (volume ou tonnage par défaut, meilleure série…). null : celle
  // par défaut de l'exercice.
  StatMetric? _plancheMetric;
  StatMetric? _metric;
  bool _byVariante = false; // planche : une courbe par variante
  final Set<String> _hiddenVariantes = {};
  bool _loading = true;
  Object? _error;

  void _onDataChanged() {
    if (mounted) _load();
  }

  @override
  void dispose() {
    dataVersion.removeListener(_onDataChanged);
    muscleGroupsVersion.removeListener(_loadMuscleOverrides);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    dataVersion.addListener(_onDataChanged);
    muscleGroupsVersion.addListener(_loadMuscleOverrides);
    _restorePrefs();
    _load();
  }

  /// Filtres mémorisés sur l'appareil : période, mode de la planche, options
  /// de comparaison (l'exercice est restauré au chargement, par profil).
  Future<void> _restorePrefs() async {
    final p = await UiPrefs.getString('stats_period');
    final pm = await UiPrefs.getString('stats_metric_planche');
    final m = await UiPrefs.getString('stats_metric');
    // Anciens réglages (avant le choix du volume partout).
    final t = await UiPrefs.getBool('stats_planche_time');
    final b = await UiPrefs.getBool('stats_best_set');
    StatMetric? byName(String? n) =>
        StatMetric.values.where((e) => e.name == n).firstOrNull;
    final v = await UiPrefs.getBool('stats_par_variante');
    final cat = await UiPrefs.getString('stats_cat_${widget.userId}');
    final byMuscle = await UiPrefs.getBool('stats_par_muscle');
    final muscle = await UiPrefs.getString('stats_muscle_${widget.userId}');
    if (!mounted) return;
    setState(() {
      _catFilter = (cat == null || cat.isEmpty) ? null : cat;
      _byMuscle = byMuscle ?? _byMuscle;
      _muscleFilter = Muscle.byName(muscle ?? '');
      _syncSelection();
      for (final e in _Period.values) {
        if (e.name == p) _period = e;
      }
      _plancheMetric =
          byName(pm) ?? (t == true ? StatMetric.best : _plancheMetric);
      _metric = byName(m) ?? (b == true ? StatMetric.best : _metric);
      _byVariante = v ?? _byVariante;
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final all = widget.initialPerfs ??
          await SupabaseService.instance.perfs.getAllPerfs(widget.userId);
      if (!mounted) return;
      final names = {
        for (final p in all)
          if (p.exercice.isNotEmpty) p.exercice
      }.toList()
        ..sort();
      final lastDay = <String, DateTime>{};
      for (final p in all) {
        final d = lastDay[p.exercice];
        if (d == null || p.date.isAfter(d)) lastDay[p.exercice] = p.date;
      }
      final recent = [...names]
        ..sort((a, b) => lastDay[b]!.compareTo(lastDay[a]!));
      // Tests (données fournies) : pas d'accès au profil.
      final overrides = widget.initialPerfs != null
          ? const <String, Set<Muscle>>{}
          : await MuscleStore.load(widget.userId);
      final saved = await UiPrefs.getString('stats_exercice_${widget.userId}');
      if (!mounted) return;
      setState(() {
        _all = all;
        _exercices = names;
        _lastDay = lastDay;
        _muscleOverrides = overrides;
        _catOf = {for (final c in exerciseCategories(all)) c.exercice: c.main};
        if (_selected == null && saved != null && names.contains(saved)) {
          _selected = saved; // dernier exercice regardé
        }
        if (_selected == null || !names.contains(_selected)) {
          // Par défaut : la planche si elle existe, sinon l'exercice le
          // plus récent.
          final planche = names.where(Perf.isPlancheName);
          _selected = planche.isNotEmpty
              ? planche.first
              : (recent.isNotEmpty ? recent.first : null);
        }
        _syncSelection();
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

  Future<void> _loadMuscleOverrides() async {
    final o = await MuscleStore.load(widget.userId);
    if (!mounted) return;
    setState(() {
      _muscleOverrides = o;
      _syncSelection();
    });
  }

  /// Catégories présentes : les habituelles d'abord, puis les autres.
  List<String> get _categoryChoices {
    final cats = {..._catOf.values};
    const usual = ['Musculation', 'Force Iso', 'Cardio'];
    return [
      for (final c in usual)
        if (cats.contains(c)) c,
      ...(cats.where((c) => !usual.contains(c)).toList()..sort()),
    ];
  }

  Set<Muscle> _groupsOf(String e) =>
      musclesOf(e, overrides: _muscleOverrides);

  bool _inCategory(String e) => _catFilter == null || _catOf[e] == _catFilter;

  /// Groupes qui ont au moins un exercice dans la catégorie choisie.
  List<Muscle> get _muscleChoices => [
        for (final m in Muscle.values)
          if (_exercices.any((e) => _inCategory(e) && _groupsOf(e).contains(m)))
            m,
      ];

  /// Exercices proposés dans le menu : catégorie, puis groupe si activé.
  List<String> get _visibleExercices => [
        for (final e in _exercices)
          if (_inCategory(e)) e,
      ];

  /// Garde l'exercice affiché dans la liste filtrée : sinon le plus récent.
  void _syncSelection() {
    final visible = _visibleExercices;
    if (visible.contains(_selected)) return;
    if (visible.isEmpty) {
      _selected = null;
      return;
    }
    _selected = visible.reduce((a, b) =>
        (_lastDay[a] ?? DateTime(0)).isAfter(_lastDay[b] ?? DateTime(0))
            ? a
            : b);
  }

  /// Séries de la période choisie (tous exercices).
  List<Perf> get _inPeriod {
    final days = _period.days;
    if (days == null) return _all;
    final from = DateTime.now().subtract(Duration(days: days));
    return _all.where((p) => !p.date.isBefore(from)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _tabCount,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Stats'),
          actions: [
            IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _load,
                tooltip: 'Actualiser'),
          ],
          bottom: const TabBar(
            isScrollable: kCourse,
            tabAlignment: kCourse ? TabAlignment.start : null,
            tabs: [
              Tab(text: 'Résumé'),
              Tab(text: 'Détail'),
              if (kCourse) Tab(text: 'Course'),
              Tab(text: 'Poids'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? LoadError(error: _error!, onRetry: _load)
                : Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                            child: _periodSelector(),
                          ),
                          Expanded(
                            child: TabBarView(children: [
                              Builder(builder: _summaryTab),
                              _exerciseTab(context),
                              if (kCourse)
                                CourseStatsTab(
                                    userId: widget.userId,
                                    days: _period.days),
                              BodyStatsTab(
                                  userId: widget.userId,
                                  days: _period.days,
                                  sessionDays: [for (final p in _all) p.date]),
                            ]),
                          ),
                        ],
                      ),
      ),
    );
  }

  Widget _periodSelector() => SizedBox(
        width: double.infinity,
        child: SegmentedButton<_Period>(
          segments: [
            for (final p in _Period.values)
              ButtonSegment(value: p, label: Text(p.label)),
          ],
          selected: {_period},
          showSelectedIcon: false,
          onSelectionChanged: (s) {
            setState(() => _period = s.first);
            UiPrefs.setString('stats_period', s.first.name);
          },
        ),
      );

  Widget _empty(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Text(text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium),
        ),
      );

  // ─── Onglet Exercice ──────────────────────────────────────────────────────

  static String _metricLabel(StatMetric m,
          {required bool planche, bool gym = false}) =>
      switch (m) {
        StatMetric.effort => 'Effort',
        StatMetric.tonnage => 'Tonnage',
        StatMetric.volume => gym ? 'Reps' : 'Volume',
        StatMetric.best => planche
            ? 'Temps'
            : gym
                ? 'Charge max'
                : 'Meilleure série',
      };

  static IconData _metricIcon(StatMetric m, {required bool planche}) =>
      switch (m) {
        StatMetric.effort => Icons.bolt,
        StatMetric.tonnage => Icons.fitness_center,
        StatMetric.volume => Icons.stacked_bar_chart,
        StatMetric.best =>
          planche ? Icons.timer_outlined : Icons.emoji_events_outlined,
      };

  void _setCat(String? c) {
    setState(() {
      _catFilter = c;
      if (_muscleFilter != null && !_muscleChoices.contains(_muscleFilter)) {
        _muscleFilter = null;
      }
      _syncSelection();
    });
    UiPrefs.setString('stats_cat_${widget.userId}', c ?? '');
  }

  Future<void> _pickExercise(List<String> visible) async {
    final e = await pickStatsExercise(context, visible,
        lastDay: _lastDay, current: _selected);
    if (e == null || !mounted) return;
    setState(() => _selected = e);
    await UiPrefs.setString('stats_exercice_${widget.userId}', e);
  }

  void _setByMuscle(bool on) {
    setState(() {
      _byMuscle = on;
      _syncSelection();
    });
    UiPrefs.setBool('stats_par_muscle', on);
  }

  void _setMuscle(Muscle? m) {
    setState(() {
      _muscleFilter = m;
      _syncSelection();
    });
    UiPrefs.setString('stats_muscle_${widget.userId}', m?.name ?? '');
  }

  /// Puces de catégorie puis interrupteur « Par groupe musculaire ».
  List<Widget> _filterHeader() {
    final cats = _categoryChoices;
    return [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            key: const ValueKey('stats-mode'),
            segments: const [
              ButtonSegment(
                  value: false,
                  label: Text('Par exercice'),
                  icon: Icon(Icons.fitness_center, size: 18)),
              ButtonSegment(
                  value: true,
                  label: Text('Par groupe'),
                  icon: Icon(Icons.accessibility_new, size: 18)),
            ],
            selected: {_byMuscle},
            showSelectedIcon: false,
            onSelectionChanged: (v) => _setByMuscle(v.first),
          ),
        ),
        const SizedBox(height: 8),
        if (cats.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  key: const ValueKey('stats-cat-all'),
                  label: const Text('Toutes'),
                  selected: _catFilter == null,
                  onSelected: (_) => _setCat(null),
                ),
                for (final c in cats) ...[
                  const SizedBox(width: 6),
                  ChoiceChip(
                    key: ValueKey('stats-cat-$c'),
                    label: Text(c),
                    selected: _catFilter == c,
                    onSelected: (_) => _setCat(c),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 8),
    ];
  }

  /// Mode « par groupe musculaire » : on reste au niveau du groupe (volume en
  /// répétitions et en secondes), sans refiltrer sur les exercices.
  Widget _muscleLevelTab(BuildContext context) {
    final theme = Theme.of(context);
    final days = _period.days;
    final volumes = muscleProgress(
      [
        for (final p in _all)
          if (_inCategory(p.exercice)) p,
      ],
      _muscleOverrides,
      days: days,
    );
    final choices = _muscleChoices;
    final current = choices.contains(_muscleFilter)
        ? _muscleFilter
        : (volumes.isNotEmpty ? volumes.first.muscle : null) ??
            (choices.isNotEmpty ? choices.first : null);
    final volume = volumes.where((v) => v.muscle == current).firstOrNull;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ..._filterHeader(),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final m in choices) ...[
                  ChoiceChip(
                    key: ValueKey('stats-muscle-${m.name}'),
                    label: Text(m.label),
                    selected: current == m,
                    onSelected: (_) => _setMuscle(m),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ),
        if (current == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('Aucun groupe pour ces exercices.')),
          )
        else if (volume == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('Aucune série sur cette période.')),
          )
        else ...[
          Text(current.label, style: theme.textTheme.titleLarge),
          const SizedBox(height: 2),
          Text('${volume.sets} séries sur la période',
              style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          MuscleVolumeView(
              volume: volume, compare: days != null, chartHeight: _chartHeight),
        ],
      ],
    );
  }

  Widget _exerciseTab(BuildContext context) {
    if (_byMuscle) return _muscleLevelTab(context);
    final perfs = _inPeriod.where((p) => p.exercice == _selected).toList();
    final isPlanche = perfs.isNotEmpty && perfs.first.isPlanche;
    final isGym = perfs.isNotEmpty && perfs.every((p) => p.isGym);
    final choices = metricsFor(perfs);
    final chosen = isPlanche ? _plancheMetric : _metric;
    final metric = chosen != null && choices.contains(chosen)
        ? chosen
        : metricFor(perfs);
    final points = dailySeries(perfs, metric);
    final unit = metric.unit(perfs.isEmpty ? 'Sec' : perfs.first.unite);
    final variantes = isPlanche && _byVariante
        ? forwardFill(seriesByVariante(perfs, metric: metric))
        : null;

    final visible = _visibleExercices;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ..._filterHeader(),
        InkWell(
          key: const ValueKey('stats-pick-exercise'),
          onTap: visible.isEmpty ? null : () => _pickExercise(visible),
          child: InputDecorator(
            decoration: const InputDecoration(
                labelText: 'Exercice', suffixIcon: Icon(Icons.search)),
            child: Text(
              visible.contains(_selected)
                  ? _selected!
                  : (visible.isEmpty ? 'Aucun exercice' : 'Choisir…'),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        if (choices.length > 1) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<StatMetric>(
              key: const ValueKey('stats-metric'),
              segments: [
                for (final m in choices)
                  ButtonSegment(
                    value: m,
                    label: Text(
                        _metricLabel(m, planche: isPlanche, gym: isGym),
                        maxLines: 1, softWrap: false),
                    // Trois choix : sans icône, pour que tout tienne.
                    icon: choices.length > 2
                        ? null
                        : Icon(_metricIcon(m, planche: isPlanche), size: 18),
                  ),
              ],
              selected: {metric},
              showSelectedIcon: false,
              onSelectionChanged: (s) {
                setState(() => isPlanche
                    ? _plancheMetric = s.first
                    : _metric = s.first);
                UiPrefs.setString(
                    isPlanche ? 'stats_metric_planche' : 'stats_metric',
                    s.first.name);
              },
            ),
          ),
        ],
        if (isPlanche) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              avatar: const Icon(Icons.stacked_line_chart, size: 18),
              label: const Text('Par variante'),
              selected: _byVariante,
              showCheckmark: false,
              onSelected: (v) {
                setState(() => _byVariante = v);
                UiPrefs.setBool('stats_par_variante', v);
              },
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (points.isEmpty)
          _empty(context, 'Aucune séance sur cette période')
        else ...[
          StatRow(points: points, unit: unit),
          const SizedBox(height: 12),
          TrendBadge(result: detectPlateau(points)),
          const SizedBox(height: 16),
          Text(
              variantes == null ? metric.label : '${metric.label} par variante',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          if (variantes == null)
            SizedBox(
              height: _chartHeight,
              child: MultiLineChart(series: [
                ChartSeries(_selected ?? '', points, AppTheme.primaryBlue)
              ], unit: unit),
            )
          else ...[
            SeriesLegend(
              items: [
                for (final (i, v) in variantes.keys.indexed)
                  (v, AppTheme.seriesColor(i))
              ],
              hidden: _hiddenVariantes,
              onToggle: (v) => setState(() => _hiddenVariantes.contains(v)
                  ? _hiddenVariantes.remove(v)
                  : _hiddenVariantes.add(v)),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: _chartHeight,
              child: MultiLineChart(series: [
                for (final (i, e) in variantes.entries.indexed)
                  if (!_hiddenVariantes.contains(e.key))
                    ChartSeries(e.key, e.value, AppTheme.seriesColor(i)),
              ], unit: unit),
            ),
          ],
        ],
      ],
    );
  }

  // ─── Onglet Bilan ─────────────────────────────────────────────────────────

  static int _sessions(Iterable<Perf> l) =>
      {for (final p in l) DateTime(p.date.year, p.date.month, p.date.day)}
          .length;

  /// « +3 » / « −2 » / « = » par rapport à la période précédente.
  static String _delta(int now, int before) {
    final d = now - before;
    return d > 0 ? '+$d' : (d < 0 ? '−${-d}' : '=');
  }

  /// Ouvre l'exercice dans l'onglet Détail.
  void _openExercise(BuildContext context, String e) {
    setState(() {
      _byMuscle = false;
      _catFilter = null;
      _selected = e;
    });
    UiPrefs.setString('stats_exercice_${widget.userId}', e);
    UiPrefs.setBool('stats_par_muscle', false);
    UiPrefs.setString('stats_cat_${widget.userId}', '');
    DefaultTabController.of(context).animateTo(1);
  }

  /// Ouvre le groupe musculaire dans l'onglet Détail.
  void _openGroup(BuildContext context, Muscle m) {
    setState(() {
      _byMuscle = true;
      _catFilter = null;
      _muscleFilter = m;
    });
    UiPrefs.setBool('stats_par_muscle', true);
    UiPrefs.setString('stats_cat_${widget.userId}', '');
    UiPrefs.setString('stats_muscle_${widget.userId}', m.name);
    DefaultTabController.of(context).animateTo(1);
  }

  Widget _summaryTab(BuildContext context) {
    final period = _inPeriod;
    final days = _period.days;
    List<Perf>? prev;
    if (days != null) {
      final now = DateTime.now();
      final to = now.subtract(Duration(days: days));
      final from = now.subtract(Duration(days: days * 2));
      prev = [
        for (final p in _all)
          if (!p.date.isBefore(from) && p.date.isBefore(to)) p
      ];
    }
    final progress = progressByExercise(period);
    final theme = Theme.of(context);
    String sub(String label, int now, int Function(List<Perf>) of) =>
        prev == null || prev.isEmpty
            ? label
            : '$label\n${_delta(now, of(prev))} vs avant';
    final nSessions = _sessions(period);
    final nExos = {for (final p in period) p.exercice}.length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(children: [
          Expanded(
              child: StatCard(
                  label: sub('Séances', nSessions, _sessions),
                  value: '$nSessions')),
          Expanded(
              child: StatCard(
                  label: sub('Séries', period.length, (l) => l.length),
                  value: '${period.length}')),
          Expanded(
              child: StatCard(
                  label: sub('Exercices', nExos,
                      (l) => {for (final p in l) p.exercice}.length),
                  value: '$nExos')),
        ]),
        const SizedBox(height: 16),
        Text('Progression par exercice', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
            'Premières séances de la période contre les dernières (volume, '
            'ou effort pour la planche). Touche un exercice pour sa courbe.',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        if (progress.isEmpty)
          _empty(context, 'Pas encore 2 séances d\'un même exercice '
              'sur cette période')
        else
          Card(
            child: Column(children: [
              for (final e in progress)
                ListTile(
                  key: ValueKey('bilan-${e.exercice}'),
                  dense: true,
                  leading: Icon(
                    switch (e.trend) {
                      ProgressTrend.up => Icons.trending_up,
                      ProgressTrend.flat => Icons.trending_flat,
                      ProgressTrend.down => Icons.trending_down,
                    },
                    color: switch (e.trend) {
                      ProgressTrend.up => Colors.green.shade700,
                      ProgressTrend.flat => AppTheme.textSecondary,
                      ProgressTrend.down => Colors.red.shade700,
                    },
                  ),
                  title: Text(e.exercice, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${e.sessions} séances'),
                  trailing: Text(
                    e.pct == null
                        ? '—'
                        : '${e.pct! >= 0 ? '+' : '−'}'
                            '${e.pct!.abs().round()} %',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  onTap: () => _openExercise(context, e.exercice),
                ),
            ]),
          ),
        const SizedBox(height: 24),
        MuscleBarsSection(
          perfs: _all,
          overrides: _muscleOverrides,
          days: days,
          onOpen: (m) => _openGroup(context, m),
        ),
        const SizedBox(height: 24),
        RecentRecordsSection(
          perfs: _all,
          days: days,
          onOpenExercise: (e) => _openExercise(context, e),
          onAll: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => RecordsScreen(userId: widget.userId)),
          ),
        ),
      ],
    );
  }
}
