import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/rest_advice.dart';
import '../../services/supabase_service.dart';
import 'common.dart';

/// Admin → Repos conseillé (Auto) : paliers d'intensité et repos, part de la
/// série à garder, limites. Réglages communs à tous les profils.
class AdminRestPage extends StatefulWidget {
  /// Tests : lecture et enregistrement fournis.
  final Future<RestAdviceConfig> Function()? load;
  final Future<void> Function(RestAdviceConfig)? save;

  const AdminRestPage({super.key, this.load, this.save});

  @override
  State<AdminRestPage> createState() => _AdminRestPageState();
}

class _AdminRestPageState extends State<AdminRestPage> {
  bool _loading = true;
  bool _saving = false;
  final _pct = List.generate(3, (_) => TextEditingController());
  final _sec = List.generate(4, (_) => TextEditingController());
  final _ret = TextEditingController();
  final _min = TextEditingController();
  final _max = TextEditingController();
  final _pairs = TextEditingController();
  final _bucket = TextEditingController();

  List<TextEditingController> get _all =>
      [..._pct, ..._sec, _ret, _min, _max, _pairs, _bucket];

  @override
  void initState() {
    super.initState();
    (widget.load ?? SupabaseService.instance.getRestAdviceConfig)()
        .catchError((_) => const RestAdviceConfig())
        .then(_fill);
  }

  void _fill(RestAdviceConfig c) {
    if (!mounted) return;
    // Toujours 4 paliers à l'écran : 3 seuils + le plancher (0 %).
    final t = [...c.table];
    while (t.length < 4) {
      t.insert(t.length - 1, t[t.length - 1]);
    }
    for (var k = 0; k < 3; k++) {
      _pct[k].text = '${(t[k].$1 * 100).round()}';
    }
    for (var k = 0; k < 4; k++) {
      _sec[k].text = '${t[k < 3 ? k : t.length - 1].$2}';
    }
    _ret.text = '${(c.retention * 100).round()}';
    _min.text = '${c.minS}';
    _max.text = '${c.maxS}';
    _pairs.text = '${c.minPairs}';
    _bucket.text = '${c.minPerBucket}';
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  int? _n(TextEditingController c) => int.tryParse(c.text.trim());

  Future<void> _save() async {
    final pct = [for (final c in _pct) _n(c)];
    final sec = [for (final c in _sec) _n(c)];
    final vals = [..._all.map(_n)];
    if (vals.contains(null)) {
      showSnack(context, 'Remplis toutes les cases avec des nombres',
          error: true);
      return;
    }
    if (!(pct[0]! > pct[1]! && pct[1]! > pct[2]! && pct[2]! > 0)) {
      showSnack(context, 'Les seuils doivent décroître (ex. 90 > 75 > 60)',
          error: true);
      return;
    }
    final c = RestAdviceConfig.fromJson({
      'paliers': [
        for (var k = 0; k < 3; k++) {'pct': pct[k], 'repos_s': sec[k]},
        {'pct': 0, 'repos_s': sec[3]},
      ],
      'retention_pct': _n(_ret),
      'min_s': _n(_min),
      'max_s': _n(_max),
      'min_paires': _n(_pairs),
      'min_par_tranche': _n(_bucket),
    });
    setState(() => _saving = true);
    try {
      await (widget.save ?? SupabaseService.instance.setRestAdviceConfig)(c);
      if (mounted) showSnack(context, 'Enregistré pour tous les profils ✓');
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(TextEditingController c, String label, String suffix,
          {Key? key}) =>
      TextField(
        key: key,
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
            labelText: label, suffixText: suffix, isDense: true),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Repos conseillé (Auto)')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                    'Réglages communs à tous les profils. Intensité d\'une '
                    'série = la série ÷ le record de l\'exercice.',
                    style: theme.textTheme.bodySmall),
                const SizedBox(height: 12),
                Text('Table de départ', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                for (var k = 0; k < 4; k++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Expanded(
                        child: k < 3
                            ? _field(_pct[k], 'Intensité dès', '%',
                                key: ValueKey('rest-pct-$k'))
                            : const Text('En dessous'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                          child: _field(_sec[k], 'Repos', 's',
                              key: ValueKey('rest-sec-$k'))),
                    ]),
                  ),
                const SizedBox(height: 8),
                Text('Apprentissage sur les données',
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                _field(_ret, 'Part de la série à garder', '%',
                    key: const ValueKey('rest-retention')),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: _field(_pairs, 'Paires min. / exercice', '')),
                  const SizedBox(width: 12),
                  Expanded(child: _field(_bucket, 'Paires min. / tranche', '')),
                ]),
                const SizedBox(height: 12),
                Text('Limites', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: _field(_min, 'Repos minimum', 's')),
                  const SizedBox(width: 12),
                  Expanded(child: _field(_max, 'Repos maximum', 's')),
                ]),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey('rest-admin-save'),
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save),
                  label: const Text('Enregistrer pour tous'),
                ),
                TextButton(
                  onPressed: () => _fill(const RestAdviceConfig()),
                  child: const Text('Valeurs par défaut'),
                ),
              ],
            ),
    );
  }
}
