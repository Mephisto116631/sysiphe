import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../models/body.dart';
import '../../services/data_events.dart';
import '../../services/settings_transfer.dart';
import '../../services/supabase_service.dart';
import '../../theme.dart';
import '../../screens/settings/common.dart';
import 'stat_cards.dart';

/// Profil du corps lu dans user_settings.
class BodyProfile {
  final double? weight;
  final int? heightCm;
  final int? birthYear;
  final Sex? sex;
  final Activity? activity; // null = automatique

  const BodyProfile(
      {this.weight, this.heightCm, this.birthYear, this.sex, this.activity});

  factory BodyProfile.fromSettings(Map<String, dynamic> s) => BodyProfile(
        weight: (s['weight'] as num?)?.toDouble(),
        heightCm: (s['height_cm'] as num?)?.toInt(),
        birthYear: (s['birth_year'] as num?)?.toInt(),
        sex: sexFrom(s['sex']),
        activity: activityFrom(s['activity_level']),
      );

  bool get complete =>
      weight != null && heightCm != null && birthYear != null && sex != null;
}

String _kg(double v) => '${NumberFormat('0.#', 'fr_FR').format(v)} kg';

/// Stats → Suivi du poids : courbe du poids, IMC, % de graisse estimé, calories par
/// jour, poids conseillé.
class BodyStatsTab extends StatefulWidget {
  final String userId;
  final int? days; // période (null = tout)

  /// Jours d'entraînement (activité automatique).
  final List<DateTime> sessionDays;

  /// Tests : données fournies, pas de réseau.
  final Map<String, dynamic>? initialSettings;
  final List<WeightPoint>? initialLog;
  final Future<void> Function(Map<String, dynamic>)? save;
  final DateTime? now;

  const BodyStatsTab({
    super.key,
    required this.userId,
    required this.sessionDays,
    this.days,
    this.initialSettings,
    this.initialLog,
    this.save,
    this.now,
  });

  @override
  State<BodyStatsTab> createState() => _BodyStatsTabState();
}

class _BodyStatsTabState extends State<BodyStatsTab> {
  BodyProfile? _p;
  List<WeightPoint> _log = const [];
  Object? _error;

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
    try {
      final s = widget.initialSettings ??
          await SupabaseService.instance.settings.getSettings(widget.userId);
      final log = widget.initialLog ??
          await SupabaseService.instance.settings.getWeightLog(widget.userId);
      if (mounted) {
        setState(() {
          _p = BodyProfile.fromSettings(s);
          _log = log;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save(Map<String, dynamic> data) async {
    try {
      if (widget.save != null) {
        await widget.save!(data);
      } else {
        await SupabaseService.instance.settings.saveSettings(widget.userId, data);
        if (data.containsKey('weight')) {
          // Le poids entre dans l'effort de la planche.
          await recalcPlancheEfforts(widget.userId);
        }
      }
      if (widget.initialSettings != null) {
        // Tests : on applique localement.
        final p = _p!;
        setState(() => _p = BodyProfile.fromSettings({
              'weight': p.weight,
              'height_cm': p.heightCm,
              'birth_year': p.birthYear,
              'sex': p.sex == null ? null : sexCode(p.sex!),
              'activity_level': p.activity?.name,
              ...data,
            }));
      } else {
        notifyDataChanged();
      }
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _editProfile() async {
    final p = _p!;
    final r = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ProfileDialog(profile: p),
    );
    if (r != null) await _save(r);
  }

  Future<void> _newWeight() async {
    final ctrl = TextEditingController(
        text: _p?.weight == null ? '' : fmtStat(_p!.weight!));
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvelle pesée'),
        content: TextField(
          key: const ValueKey('body-weight'),
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))
          ],
          decoration:
              const InputDecoration(labelText: 'Poids', suffixText: 'kg'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler')),
          FilledButton(
            key: const ValueKey('body-weight-ok'),
            onPressed: () {
              final w = double.tryParse(ctrl.text.replaceAll(',', '.'));
              if (w != null && w >= 20 && w <= 400) Navigator.pop(ctx, w);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (v == null) return;
    if (widget.initialLog != null) {
      setState(() => _log = [..._log, WeightPoint(_now, v)]);
    }
    await _save({'weight': v});
  }

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) {
      return _error != null
          ? const Center(child: Text('Données indisponibles'))
          : const Center(child: CircularProgressIndicator());
    }
    final theme = Theme.of(context);
    final from = widget.days == null
        ? null
        : _now.subtract(Duration(days: widget.days!));
    final pts = [
      for (final w in _log)
        if (from == null || !w.date.isBefore(from)) w
    ];
    final autoAct = activityFromSessions(widget.sessionDays, _now);
    final act = p.activity ?? autoAct;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(children: [
          Expanded(child: Text('Poids', style: theme.textTheme.titleMedium)),
          TextButton.icon(
            key: const ValueKey('body-new-weight'),
            onPressed: _newWeight,
            icon: const Icon(Icons.monitor_weight_outlined, size: 18),
            label: const Text('Nouvelle pesée'),
          ),
        ]),
        if (pts.length >= 2)
          _WeightChart(points: pts)
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
                p.weight == null
                    ? 'Aucun poids enregistré.'
                    : 'Poids actuel : ${_kg(p.weight!)}. La courbe apparaîtra '
                        'dès la prochaine pesée.',
                style: theme.textTheme.bodyMedium),
          ),
        if (pts.length >= 2)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_deltaText(pts), style: theme.textTheme.bodySmall),
          ),
        const SizedBox(height: 16),
        if (!p.complete)
          Card(
            child: ListTile(
              leading:
                  const Icon(Icons.person_outline, color: AppTheme.primaryBlue),
              title: const Text('Complète ton profil'),
              subtitle: const Text(
                  'Taille, année de naissance et sexe pour calculer IMC, '
                  'calories et poids conseillé.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _editProfile,
            ),
          )
        else
          ..._measures(context, p, act, autoAct),
      ],
    );
  }

  String _deltaText(List<WeightPoint> pts) {
    final d = pts.last.kg - pts.first.kg;
    final sign = d > 0 ? '+' : (d < 0 ? '−' : '');
    final since = DateFormat('d MMM yyyy', 'fr_FR').format(pts.first.date);
    return '$sign${_kg(d.abs())} depuis le $since';
  }

  List<Widget> _measures(
      BuildContext context, BodyProfile p, Activity act, Activity autoAct) {
    final theme = Theme.of(context);
    final age = ageFrom(p.birthYear!, _now);
    final b = bmi(p.weight!, p.heightCm!);
    final fat = bodyFatPct(b, age, p.sex!);
    final kcal = bmr(p.weight!, p.heightCm!, age, p.sex!) * act.factor;
    final adv = advisedWeight(p.heightCm!, p.sex!);
    final (lo, hi) = normalWeightRange(p.heightCm!);
    final nf = NumberFormat('0.0', 'fr_FR');
    return [
      Row(children: [
        Expanded(
            child:
                StatCard(label: 'IMC\n${bmiCategory(b)}', value: nf.format(b))),
        Expanded(
            child: StatCard(
                label: 'Masse grasse\nestimée', value: '${nf.format(fat)} %')),
      ]),
      Row(children: [
        Expanded(
            child: StatCard(
                label: 'Calories / jour\npour garder ton poids',
                value: NumberFormat('#,##0', 'fr_FR').format(kcal.round()))),
        Expanded(
            child: StatCard(
                label: 'Poids conseillé\n${lo.round()} – ${hi.round()} kg',
                value: _kg(adv.roundToDouble()))),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Text('Activité', style: theme.textTheme.bodyMedium),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButton<Activity?>(
            key: const ValueKey('body-activity'),
            isExpanded: true,
            value: p.activity,
            items: [
              DropdownMenuItem(
                  value: null, child: Text('Auto (${autoAct.label})')),
              for (final a in Activity.values)
                DropdownMenuItem(value: a, child: Text(a.label)),
            ],
            onChanged: (a) => _save({'activity_level': a?.name}),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      Text(
        'Estimations à partir de ta taille, ton poids, ton âge et ton sexe. '
        'L\'IMC et la masse grasse peuvent être surestimés pour les profils '
        'très musclés. Activité « Auto » : d\'après tes séances des 4 '
        'dernières semaines.',
        style: theme.textTheme.bodySmall,
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('body-edit-profile'),
          onPressed: _editProfile,
          icon: const Icon(Icons.edit, size: 18),
          label: Text('${p.heightCm} cm · né(e) en ${p.birthYear} · '
              '${p.sex == Sex.homme ? 'homme' : 'femme'}'),
        ),
      ),
    ];
  }
}

class _WeightChart extends StatelessWidget {
  final List<WeightPoint> points;
  const _WeightChart({required this.points});

  @override
  Widget build(BuildContext context) {
    final t0 = points.first.date;
    double x(DateTime d) => d.difference(t0).inHours / 24;
    final ys = points.map((p) => p.kg);
    final minY = (ys.reduce((a, b) => a < b ? a : b) - 1).floorToDouble();
    final maxY = (ys.reduce((a, b) => a > b ? a : b) + 1).ceilToDouble();
    final span = x(points.last.date);
    return SizedBox(
      height: 200,
      child: LineChart(LineChartData(
        minY: minY,
        maxY: maxY,
        lineBarsData: [
          LineChartBarData(
            spots: [for (final p in points) FlSpot(x(p.date), p.kg)],
            color: AppTheme.primaryBlue,
            barWidth: 2.5,
            dotData: const FlDotData(show: true),
          ),
        ],
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: AppTheme.borderColor, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 34,
              getTitlesWidget: (v, _) => Text(v.toStringAsFixed(0),
                  style: const TextStyle(
                      fontSize: 10, color: AppTheme.textSecondary)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: span <= 0 ? 1 : span / 3,
              getTitlesWidget: (v, meta) {
                final d = t0.add(Duration(hours: (v * 24).round()));
                return Text(DateFormat('d/MM').format(d),
                    style: const TextStyle(
                        fontSize: 10, color: AppTheme.textSecondary));
              },
            ),
          ),
        ),
      )),
    );
  }
}

/// Taille, année de naissance, sexe.
class _ProfileDialog extends StatefulWidget {
  final BodyProfile profile;
  const _ProfileDialog({required this.profile});

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final _h =
      TextEditingController(text: widget.profile.heightCm?.toString() ?? '');
  late final _y =
      TextEditingController(text: widget.profile.birthYear?.toString() ?? '');
  late final _w = TextEditingController(
      text:
          widget.profile.weight == null ? '' : fmtStat(widget.profile.weight!));
  late Sex? _sex = widget.profile.sex;
  String? _err;

  @override
  void dispose() {
    _h.dispose();
    _y.dispose();
    _w.dispose();
    super.dispose();
  }

  void _ok() {
    final h = int.tryParse(_h.text.trim());
    final y = int.tryParse(_y.text.trim());
    final w = double.tryParse(_w.text.replaceAll(',', '.'));
    final year = DateTime.now().year;
    if (h == null || h < 100 || h > 250) {
      setState(() => _err = 'Taille entre 100 et 250 cm');
    } else if (y == null || y < year - 110 || y > year - 10) {
      setState(() => _err = 'Année de naissance invalide');
    } else if (w == null || w < 20 || w > 400) {
      setState(() => _err = 'Poids invalide');
    } else if (_sex == null) {
      setState(() => _err = 'Choisis homme ou femme');
    } else {
      Navigator.pop(context, {
        'height_cm': h,
        'birth_year': y,
        'sex': sexCode(_sex!),
        if (w != widget.profile.weight) 'weight': w,
      });
    }
  }

  Widget _num(TextEditingController c, String label, String suffix, Key key,
          {bool decimal = false}) =>
      TextField(
        key: key,
        controller: c,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(decimal ? r'[\d.,]' : r'\d'))
        ],
        decoration: InputDecoration(labelText: label, suffixText: suffix),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Mon profil'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _num(_h, 'Taille', 'cm', const ValueKey('body-height')),
          _num(_y, 'Année de naissance', '', const ValueKey('body-year')),
          _num(_w, 'Poids', 'kg', const ValueKey('body-profile-weight'),
              decimal: true),
          const SizedBox(height: 12),
          SegmentedButton<Sex>(
            segments: const [
              ButtonSegment(value: Sex.homme, label: Text('Homme')),
              ButtonSegment(value: Sex.femme, label: Text('Femme')),
            ],
            emptySelectionAllowed: true,
            selected: {if (_sex != null) _sex!},
            showSelectedIcon: false,
            onSelectionChanged: (s) =>
                setState(() => _sex = s.isEmpty ? null : s.first),
          ),
          if (_err != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_err!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
            key: const ValueKey('body-profile-ok'),
            onPressed: _ok,
            child: const Text('Enregistrer')),
      ],
    );
  }
}
