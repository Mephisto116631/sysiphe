import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../app_flavor.dart';
import '../models/course.dart';
import '../models/intensity.dart';
import '../models/stats.dart';
import '../services/data_events.dart';
import '../services/profile_prefs.dart';
import '../services/supabase_service.dart';
import '../services/ui_prefs.dart';
import '../theme.dart';
import '../widgets/load_error.dart';

/// Records, comme l'onglet Records du web : planche par combinaison
/// variante / élastique / tension, musculation par meilleure séance.
class RecordsScreen extends StatefulWidget {
  final String userId;

  /// Dans l'onglet Records de Stats : contenu seul, sans barre de titre.
  final bool embedded;

  const RecordsScreen({super.key, required this.userId, this.embedded = false});

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

enum _Filtre { tout, planche, muscu, course }

class _RecordsScreenState extends State<RecordsScreen> {
  List<PlancheRecord> _planche = [];
  List<VolumeRecord> _volume = [];
  List<CourseRecord> _course = []; // version course seulement
  _Filtre _filtre = _Filtre.tout;
  final _search = TextEditingController();
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    dataVersion.addListener(_onDataChanged);
    UiPrefs.getString('records_filtre').then((n) {
      if (!mounted) return;
      setState(() {
        for (final e in _Filtre.values) {
          if (e.name == n) _filtre = e;
        }
      });
    });
    _load();
    _search.addListener(() => setState(() {}));
  }

  void _onDataChanged() {
    if (mounted) _load();
  }

  @override
  void dispose() {
    dataVersion.removeListener(_onDataChanged);
    _search.dispose();
    super.dispose();
  }

  bool _match(String text) {
    final q = _search.text.trim().toLowerCase();
    return q.isEmpty || text.toLowerCase().contains(q);
  }

  /// Planche filtrée : la recherche porte sur variante, forme, élastique,
  /// tension.
  List<PlancheRecord> get _plancheVisible =>
      _filtre == _Filtre.muscu || _filtre == _Filtre.course
      ? const []
      : _planche
          .where((r) => _match(
              '${r.variante} ${r.best.forme} ${r.elastique} ${r.tension} planche'))
          .toList();

  List<VolumeRecord> get _volumeVisible =>
      _filtre == _Filtre.planche || _filtre == _Filtre.course
          ? const []
          : _volume.where((r) => _match(r.exercice)).toList();

  List<CourseRecord> get _courseVisible =>
      (_filtre == _Filtre.tout || _filtre == _Filtre.course) &&
              _match('course ${_course.map((r) => r.label).join(' ')}')
          ? _course
          : const [];

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final all = await SupabaseService.instance.perfs.getAllPerfs(widget.userId);
      var course = <CourseRecord>[];
      if (kCourse) {
        try {
          final c = await SupabaseService.instance.courses.getCourses(widget.userId);
          if (c.isNotEmpty) course = courseRecords(c);
        } catch (_) {/* courses indisponibles */}
      }
      if (!mounted) return;
      setState(() {
        _planche = plancheRecords(all);
        _volume = volumeRecords(all);
        _course = course;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? LoadError(error: _error!, onRetry: _load)
            : _planche.isEmpty && _volume.isEmpty && _course.isEmpty
                ? Center(
                    child: Text('Aucun record',
                        style: theme.textTheme.bodyMedium))
                : _buildList(theme);
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Records'),
        actions: [
          IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _load,
              tooltip: 'Actualiser'),
        ],
      ),
      body: body,
    );
  }

  Widget _buildList(ThemeData theme) {
    final planche = _plancheVisible;
    final volume = _volumeVisible;
    final course = _courseVisible;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            children: [
              SegmentedButton<_Filtre>(
                segments: const [
                  ButtonSegment(value: _Filtre.tout, label: Text('Tout')),
                  ButtonSegment(value: _Filtre.planche, label: Text('Planche')),
                  // 4 filtres dans la version course : libellé raccourci.
                  ButtonSegment(
                      value: _Filtre.muscu,
                      label: Text(kCourse ? 'Muscu' : 'Musculation')),
                  if (kCourse)
                    ButtonSegment(value: _Filtre.course, label: Text('Course')),
                ],
                selected: {_filtre},
                showSelectedIcon: false,
                onSelectionChanged: (v) {
                  setState(() => _filtre = v.first);
                  UiPrefs.setString('records_filtre', v.first.name);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _search,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search),
                  hintText: _filtre == _Filtre.planche
                      ? 'Variante, élastique… (ex. Straddle)'
                      : 'Rechercher un exercice',
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: _search.clear,
                        ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: planche.isEmpty && volume.isEmpty && course.isEmpty
              ? Center(
                  child: Text('Aucun record pour ce filtre',
                      style: theme.textTheme.bodyMedium))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    if (course.isNotEmpty) ...[
                      Text('Course', style: theme.textTheme.titleMedium),
                      Text('Meilleur temps sur la distance, d\'un seul tenant',
                          style: theme.textTheme.bodySmall),
                      const SizedBox(height: 8),
                      for (final r in course) _CourseTile(r: r),
                      const SizedBox(height: 20),
                    ],
                    if (planche.isNotEmpty) ...[
                      Text('Planche', style: theme.textTheme.titleMedium),
                      Text('Meilleure série par variante, élastique et tension',
                          style: theme.textTheme.bodySmall),
                      const SizedBox(height: 8),
                      for (var i = 0; i < planche.length; i++)
                        _PlancheTile(
                          r: planche[i],
                          // Couleur selon les seuils du profil (ou relative
                          // au meilleur effort en mode automatique).
                          ratio: intensityNotifier.value.ratio(
                              planche[i].best.effortPondere ?? 0,
                              best: _planche.first.best.effortPondere ?? 1),
                          first: identical(planche[i], _planche.first),
                        ),
                      const SizedBox(height: 20),
                    ],
                    if (volume.isNotEmpty) ...[
                      Text('Musculation', style: theme.textTheme.titleMedium),
                      Text('Meilleure séance (volume ou tonnage) et meilleure série',
                          style: theme.textTheme.bodySmall),
                      const SizedBox(height: 8),
                      for (final r in volume) _VolumeTile(r: r),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

String _fmt(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1);
String _date(DateTime d) => DateFormat('d MMM yyyy', 'fr_FR').format(d);

class _PlancheTile extends StatelessWidget {
  final PlancheRecord r;
  final double ratio;
  final bool first;

  const _PlancheTile({required this.r, required this.ratio, required this.first});

  @override
  Widget build(BuildContext context) {
    final color = intensityColor(ratio);
    final aide = r.elastique == 'Aucun'
        ? 'Sans élastique'
        : '${r.elastique} · ${r.tension}';
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.15),
          child: Icon(first ? Icons.emoji_events : Icons.bolt, color: color),
        ),
        title: Text('${r.variante} · ${r.best.forme}'),
        subtitle: Text('$aide\n${_date(r.best.date)}'),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('${r.best.effortPondere} pts',
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            Text('${_fmt(r.best.performance)} s',
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _VolumeTile extends StatelessWidget {
  final VolumeRecord r;

  const _VolumeTile({required this.r});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFFFF8E1),
          child: Icon(Icons.emoji_events, color: Color(0xFFFFC107)),
        ),
        title: Text(r.exercice),
        subtitle: Text(r.gym
            ? 'Charge max : ${_fmt(r.bestSerie)} kg · ${_date(r.date)}'
            : 'Meilleure série : ${_fmt(r.bestSerie)} · ${_date(r.date)}'),
        trailing: Text(
          r.tonnage ? '${_fmt(r.volume)} kg' : _fmt(r.volume),
          style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryBlue),
        ),
      ),
    );
  }
}

class _CourseTile extends StatelessWidget {
  final CourseRecord r;
  const _CourseTile({required this.r});

  @override
  Widget build(BuildContext context) {
    final c = r.course;
    final t = r.timeS;
    final longest = r.label == 'Plus longue';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.directions_run, color: Colors.deepOrange),
        title: Text(r.label),
        subtitle: Text(c == null
            ? 'Pas encore de course aussi longue'
            : longest
                ? '${formatKm(r.meters)} · ${_date(c.debut)}'
                : '${formatPace(t! / r.meters * 1000)} /km · ${_date(c.debut)}'),
        trailing: Text(
            c == null || t == null ? '—' : formatDuration(t.round()),
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
      ),
    );
  }
}
