import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:intl/intl.dart';
import '../app_flavor.dart';
import '../services/data_events.dart';
import '../services/supabase_service.dart';
import '../services/ui_prefs.dart';
import '../models/perf.dart';
import '../models/stats.dart';
import '../theme.dart';
import '../widgets/load_error.dart';

class CalendarScreen extends StatefulWidget {
  final String userId;

  const CalendarScreen({super.key, required this.userId});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  Map<DateTime, int> _activeDays = {};
  Map<DateTime, DayIntensity> _intensity = {}; // proximité des records
  Set<DateTime> _runDays = {}; // jours de course (version course)
  List<Perf> _perfs = []; // historique (repos le plus efficace)
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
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
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      // Tout l'historique : jours actifs et repos le plus efficace.
      final perfs = await SupabaseService.instance.perfs.getAllPerfs(widget.userId);
      final days = <DateTime, int>{};
      for (final p in perfs) {
        final k = DateTime(p.date.year, p.date.month, p.date.day);
        days[k] = (days[k] ?? 0) + 1;
      }
      final runs = <DateTime>{};
      if (kCourse) {
        try {
          for (final c
              in await SupabaseService.instance.courses.getCourses(widget.userId)) {
            runs.add(c.date);
          }
        } catch (_) {/* courses indisponibles : calendrier des séries */}
      }
      // Un jour de course compte comme un jour d'entraînement.
      for (final d in runs) {
        days[d] = (days[d] ?? 0) + 1;
      }
      if (!mounted) return;
      setState(() {
        _activeDays = days;
        _intensity = dayIntensities(perfs);
        _runDays = runs;
        _perfs = perfs;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e; _loading = false; });
    }
  }

  static DateTime _key(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Couleur d'un jour : proximité de tes records (à cette date).
  static Color colorForPct(double pct) {
    if (pct < 0.70) return AppTheme.primaryBlue.withOpacity(0.25);
    if (pct < 0.85) return AppTheme.primaryBlue.withOpacity(0.55);
    if (pct < 0.95) return AppTheme.primaryBlue;
    return kRecordNavy;
  }

  Widget _dayCell(DateTime day, {bool selected = false, bool today = false}) {
    final k = _key(day);
    final info = _intensity[k];
    final run = _runDays.contains(k);
    final color = info != null
        ? colorForPct(info.pct)
        : run
            ? Colors.deepOrange.withOpacity(0.15)
            : Colors.transparent;
    final dark = info != null && info.pct >= 0.70;
    final record = info != null && info.records.isNotEmpty;
    return Container(
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: selected
            ? Border.all(color: AppTheme.textPrimary, width: 2)
            : today
                ? Border.all(color: AppTheme.primaryBlue, width: 1.5)
                : null,
      ),
      alignment: Alignment.center,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Text(
            '${day.day}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: today ? FontWeight.bold : null,
              color: dark ? Colors.white : AppTheme.textPrimary,
            ),
          ),
          if (run || record)
            Positioned(
              bottom: -10,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (run)
                  const Icon(Icons.directions_run,
                      key: ValueKey('run-day'),
                      size: 11,
                      color: Colors.deepOrange),
                if (record)
                  Container(
                    key: const ValueKey('record-day'),
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: const BoxDecoration(
                        color: kRecordOrange, shape: BoxShape.circle),
                  ),
              ]),
            ),
        ],
      ),
    );
  }

  Widget _dayDetail(DateTime day) {
    final k = _key(day);
    final info = _intensity[k];
    final run = _runDays.contains(k);
    final date = DateFormat('EEEE d MMMM', 'fr_FR').format(day);
    final parts = <String>[
      if (info != null) '${info.sets} série${info.sets > 1 ? 's' : ''}',
      if (info != null) '${(info.pct * 100).round()} % de tes records',
      if (run) 'course',
    ];
    return Card(
      key: const ValueKey('day-detail'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${date[0].toUpperCase()}${date.substring(1)}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(parts.join(' · '),
                style: const TextStyle(color: AppTheme.textSecondary)),
            if (info != null && info.records.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Padding(
                  padding: EdgeInsets.only(top: 5),
                  child: _Dot(),
                ),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(
                        'Record battu : ${info.records.join(', ')}')),
              ]),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendrier'),
        actions: [
          IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _load,
              tooltip: 'Actualiser'),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? LoadError(error: _error!, onRetry: _load)
          : SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: TableCalendar(
                        locale: 'fr_FR',
                        firstDay: DateTime(2020),
                        lastDay: DateTime.now().add(const Duration(days: 1)),
                        focusedDay: _focusedDay,
                        selectedDayPredicate: (day) =>
                            isSameDay(_selectedDay, day),
                        onDaySelected: (sel, foc) =>
                            setState(() {
                              _selectedDay = sel;
                              _focusedDay = foc;
                            }),
                        onPageChanged: (d) =>
                            setState(() => _focusedDay = d),
                        calendarStyle: const CalendarStyle(
                          outsideDaysVisible: false,
                          weekendTextStyle:
                              TextStyle(color: AppTheme.textPrimary),
                          selectedDecoration: BoxDecoration(
                            color: AppTheme.primaryBlue,
                            shape: BoxShape.circle,
                          ),
                          todayDecoration: BoxDecoration(
                            color: Color(0xFFBBDEFB),
                            shape: BoxShape.circle,
                          ),
                          todayTextStyle: TextStyle(
                              color: AppTheme.primaryBlue,
                              fontWeight: FontWeight.bold),
                        ),
                        headerStyle: const HeaderStyle(
                          formatButtonVisible: false,
                          titleCentered: true,
                          titleTextStyle: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 16),
                        ),
                        calendarBuilders: CalendarBuilders(
                          defaultBuilder: (ctx, day, focusedDay) =>
                              _dayCell(day),
                          todayBuilder: (ctx, day, focusedDay) =>
                              _dayCell(day, today: true),
                          selectedBuilder: (ctx, day, focusedDay) =>
                              _dayCell(day,
                                  selected: true,
                                  today: isSameDay(day, DateTime.now())),
                        ),
                      ),
                    ),
                  ),
                  if (_selectedDay != null &&
                      (_intensity.containsKey(_key(_selectedDay!)) ||
                          _runDays.contains(_key(_selectedDay!)))) ...[
                    const SizedBox(height: 10),
                    _dayDetail(_selectedDay!),
                  ],
                  const SizedBox(height: 16),

                  // Légende
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Proximité de tes records',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 2),
                          const Text(
                              'Meilleure série du jour ÷ record à cette date',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary)),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _Legend(
                                  color: Colors.grey.shade200, label: 'repos'),
                              _Legend(color: colorForPct(0.5), label: '< 70 %'),
                              _Legend(
                                  color: colorForPct(0.75), label: '70–85 %'),
                              _Legend(
                                  color: colorForPct(0.9), label: '85–95 %'),
                              _Legend(
                                  color: colorForPct(1), label: '95 %+'),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const Row(children: [
                            _Dot(),
                            SizedBox(width: 6),
                            Text('Record battu'),
                          ]),
                          if (kCourse) ...[
                            const SizedBox(height: 8),
                            const Row(children: [
                              Icon(Icons.directions_run,
                                  size: 14, color: Colors.deepOrange),
                              SizedBox(width: 6),
                              Text('Jour de course'),
                            ]),
                          ],
                        ],
                      ),
                    ),
                  ),

                  // Stats globales
                  const SizedBox(height: 10),
                  _GlobalStats(activeDays: _activeDays),

                  // Récupération (onglet Repos du web)
                  const SizedBox(height: 10),
                  _RestCard(dates: _activeDays.keys.toList(), perfs: _perfs),
                ],
              ),
            ),
    );
  }
}

const kRecordNavy = Color(0xFF0D47A1);
const kRecordOrange = Color(0xFFFF9800);

class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) => Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
            color: kRecordOrange, shape: BoxShape.circle),
      );
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;

  const _Legend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.borderColor),
          ),
        ),
        const SizedBox(height: 4),
        Text(label,
            style: const TextStyle(
                fontSize: 11, color: AppTheme.textSecondary)),
      ],
    );
  }
}

class _GlobalStats extends StatelessWidget {
  final Map<DateTime, int> activeDays;

  const _GlobalStats({required this.activeDays});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final thisMonth = activeDays.keys
        .where((d) => d.year == now.year && d.month == now.month)
        .length;
    final thisYear = activeDays.keys.where((d) => d.year == now.year).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _StatItem(value: '$thisMonth', label: 'Ce mois'),
            _StatItem(value: '$thisYear', label: 'Cette année'),
            _StatItem(value: '${activeDays.length}', label: 'Total (6 mois)'),
          ],
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String value;
  final String label;

  const _StatItem({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value,
            style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryBlue)),
        Text(label,
            style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}

/// Repos entre séances : moyenne, habitude, plus longue coupure, prochaine
/// séance suggérée et dernières tranches de récupération.
/// Période d'analyse de la récupération (comme les Stats).
enum _RestPeriod {
  d30('30 j', 30),
  m3('3 mois', 90),
  m6('6 mois', 180),
  all('Tout', null);

  final String label;
  final int? days;
  const _RestPeriod(this.label, this.days);
}

/// Repos entre séances sur la période choisie : moyenne, habitude, plus
/// longue coupure, prochaine séance suggérée et dernières reprises.
class _RestCard extends StatefulWidget {
  final List<DateTime> dates;
  final List<Perf> perfs;

  const _RestCard({required this.dates, this.perfs = const []});

  @override
  State<_RestCard> createState() => _RestCardState();
}

class _RestCardState extends State<_RestCard> {
  _RestPeriod _period = _RestPeriod.all;

  @override
  void initState() {
    super.initState();
    UiPrefs.getString('calendar_rest_period').then((n) {
      if (!mounted) return;
      setState(() {
        for (final e in _RestPeriod.values) {
          if (e.name == n) _period = e;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dates = sessionDatesSince(widget.dates, _period.days);
    final r = computeRest(dates);
    final sessions = {for (final d in dates) DateTime(d.year, d.month, d.day)}.length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Récupération', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<_RestPeriod>(
                segments: [
                  for (final p in _RestPeriod.values)
                    ButtonSegment(value: p, label: Text(p.label)),
                ],
                selected: {_period},
                showSelectedIcon: false,
                onSelectionChanged: (s) {
                  setState(() => _period = s.first);
                  UiPrefs.setString('calendar_rest_period', s.first.name);
                },
              ),
            ),
            const SizedBox(height: 12),
            if (r == null)
              Text(
                sessions == 0
                    ? 'Aucune séance sur cette période.'
                    : 'Une seule séance sur cette période : il en faut au moins '
                        'deux pour analyser la récupération.',
                style: theme.textTheme.bodyMedium,
              )
            else ...[
              Text('$sessions séances analysées',
                  style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _RestMetric('${r.mean.round()} j', 'Repos moyen'),
                  _RestMetric('${r.mode} j', 'Habituel'),
                  _RestMetric('${r.longest} j', 'Plus longue\ncoupure'),
                ],
              ),
              const SizedBox(height: 12),
              BestRest(perfs: [
                for (final p in widget.perfs)
                  if (_period.days == null ||
                      !p.date.isBefore(DateTime.now()
                          .subtract(Duration(days: _period.days!))))
                    p
              ]),
              const SizedBox(height: 12),
              _NextSession(next: r.nextSession),
              const SizedBox(height: 12),
              Text('Dernières reprises', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              for (final g in r.gaps.reversed.take(5))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(DateFormat('EEEE d MMMM yyyy', 'fr_FR')
                            .format(g.resume)),
                      ),
                      Text(g.restDays == 0
                          ? 'enchaîné'
                          : '${g.restDays} j de repos'),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RestMetric extends StatelessWidget {
  final String value;
  final String label;

  const _RestMetric(this.value, this.label);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value,
            style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryBlue)),
        Text(label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _NextSession extends StatelessWidget {
  final DateTime next;

  const _NextSession({required this.next});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final delta = next.difference(today).inDays;
    final (String text, Color color) = delta > 0
        ? ('Prochaine séance conseillée : '
              '${DateFormat('EEEE d MMMM', 'fr_FR').format(next)}',
            Colors.green.shade700)
        : delta == 0
            ? ('Séance conseillée aujourd\'hui', Colors.green.shade700)
            : ('Séance conseillée depuis le '
                  '${DateFormat('d MMMM', 'fr_FR').format(next)} '
                  '(${-delta} j de retard)',
                Colors.orange.shade800);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text, style: TextStyle(color: color)),
    );
  }
}

/// Repos le plus efficace : jours de repos qui précèdent tes meilleures
/// séances (chaque exercice comparé à sa propre moyenne).
class BestRest extends StatelessWidget {
  final List<Perf> perfs;
  const BestRest({super.key, required this.perfs});

  static String _pct(double s) {
    final d = ((s - 1) * 100).round();
    return '${d >= 0 ? '+' : ''}$d %';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final o = optimalRest(perfs);
    if (o == null) {
      return Text(
          'Repos le plus efficace : pas encore assez de séances pour le '
          'calculer.',
          key: const ValueKey('best-rest-none'),
          style: theme.textTheme.bodySmall);
    }
    final best = o.bestDays;
    String days(int d) => d >= kRestBucketMax
        ? '$kRestBucketMax jours ou plus'
        : d == 0
            ? 'Sans repos (jours qui se suivent)'
            : '$d jour${d > 1 ? 's' : ''} de repos';
    return Column(
      key: const ValueKey('best-rest'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Icon(Icons.bolt, size: 18, color: Colors.green),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
                'Tes meilleures séances arrivent après '
                '${best == 0 ? 'aucun jour de repos' : days(best).toLowerCase()}',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 4),
        Text(
            'Pour chaque durée de repos avant une séance : la performance de '
            'ces séances comparée à ta moyenne, et combien il y en a eu.',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        for (final b in o.buckets)
          Container(
            key: ValueKey('best-rest-${b.days}'),
            margin: const EdgeInsets.symmetric(vertical: 1),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: b.days == best ? Colors.green.shade50 : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(children: [
              Expanded(child: Text(days(b.days))),
              SizedBox(
                width: 56,
                child: Text(_pct(b.score),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: b.score >= 1
                            ? Colors.green.shade700
                            : Colors.orange.shade800)),
              ),
              SizedBox(
                width: 84,
                child: Text(
                    '${b.sessions} séance${b.sessions > 1 ? 's' : ''}',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.bodySmall),
              ),
            ]),
          ),
      ],
    );
  }
}
