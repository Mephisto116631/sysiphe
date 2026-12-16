import 'package:flutter/material.dart';
import '../app_flavor.dart';
import '../models/perf.dart';
import '../models/stats.dart';
import '../services/data_events.dart';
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
  List<Perf> _all = []; // tout l'historique, chargé une fois
  List<String> _exercices = []; // ordre alphabétique (menu)
  String? _selected;
  _Period _period = _Period.all;
  bool _plancheTime = false; // planche : effort (défaut) ou temps
  bool _bestSet = false; // autres exercices : volume (défaut) ou meilleure série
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
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    dataVersion.addListener(_onDataChanged);
    _restorePrefs();
    _load();
  }

  /// Filtres mémorisés sur l'appareil : période, mode de la planche, options
  /// de comparaison (l'exercice est restauré au chargement, par profil).
  Future<void> _restorePrefs() async {
    final p = await UiPrefs.getString('stats_period');
    final t = await UiPrefs.getBool('stats_planche_time');
    final b = await UiPrefs.getBool('stats_best_set');
    final v = await UiPrefs.getBool('stats_par_variante');
    if (!mounted) return;
    setState(() {
      for (final e in _Period.values) {
        if (e.name == p) _period = e;
      }
      _plancheTime = t ?? _plancheTime;
      _bestSet = b ?? _bestSet;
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
      final saved = await UiPrefs.getString('stats_exercice_${widget.userId}');
      if (!mounted) return;
      setState(() {
        _all = all;
        _exercices = names;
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
      length: kCourse ? 4 : 3,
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
            labelPadding: EdgeInsets.symmetric(horizontal: 8),
            tabs: [
              Tab(text: 'Exercice'),
              Tab(text: 'Bilan'),
              if (kCourse) Tab(text: 'Course'),
              Tab(text: 'Suivi du poids'),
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
                              _exerciseTab(context),
                              Builder(builder: _bilanTab),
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

  Widget _exerciseTab(BuildContext context) {
    final perfs = _inPeriod.where((p) => p.exercice == _selected).toList();
    final isPlanche = perfs.isNotEmpty && perfs.first.isPlanche;
    final metric = isPlanche && _plancheTime
        ? StatMetric.best
        : metricFor(perfs, best: _bestSet);
    // Volume possible (reps ou secondes seulement) : choix volume / meilleure.
    final canVolume = !isPlanche &&
        perfs.isNotEmpty &&
        metricFor(perfs) != StatMetric.best;
    final points = dailySeries(perfs, metric);
    final unit = metric.unit(perfs.isEmpty ? 'Sec' : perfs.first.unite);
    final variantes = isPlanche && _byVariante
        ? forwardFill(seriesByVariante(perfs, time: _plancheTime))
        : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          value: _selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Exercice'),
          items: _exercices
              .map((e) => DropdownMenuItem(
                  value: e, child: Text(e, overflow: TextOverflow.ellipsis)))
              .toList(),
          onChanged: (v) {
            setState(() => _selected = v);
            if (v != null) {
              UiPrefs.setString('stats_exercice_${widget.userId}', v);
            }
          },
        ),
        if (canVolume) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              key: const ValueKey('stats-volume-best'),
              segments: const [
                ButtonSegment(
                    value: false,
                    label: Text('Volume'),
                    icon: Icon(Icons.stacked_bar_chart, size: 18)),
                ButtonSegment(
                    value: true,
                    label: Text('Meilleure série'),
                    icon: Icon(Icons.emoji_events_outlined, size: 18)),
              ],
              selected: {_bestSet},
              onSelectionChanged: (s) {
                setState(() => _bestSet = s.first);
                UiPrefs.setBool('stats_best_set', s.first);
              },
            ),
          ),
        ],
        if (isPlanche) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                    value: false,
                    label: Text('Effort'),
                    icon: Icon(Icons.bolt, size: 18)),
                ButtonSegment(
                    value: true,
                    label: Text('Temps'),
                    icon: Icon(Icons.timer_outlined, size: 18)),
              ],
              selected: {_plancheTime},
              onSelectionChanged: (s) {
                setState(() => _plancheTime = s.first);
                UiPrefs.setBool('stats_planche_time', s.first);
              },
            ),
          ),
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

  void _openExercise(BuildContext context, String e) {
    setState(() => _selected = e);
    UiPrefs.setString('stats_exercice_${widget.userId}', e);
    DefaultTabController.of(context).animateTo(0);
  }

  Widget _bilanTab(BuildContext context) {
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
      ],
    );
  }
}
