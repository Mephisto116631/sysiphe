import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/perf.dart';
import '../../services/profile_prefs.dart';
import '../../theme.dart';

String _clock(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Une série du jour : valeur, options planche, effort (en couleur
/// d'intensité pour la planche) et repos pris avant (en orange s'il a été
/// passé ou raccourci).
class PerfTile extends StatelessWidget {
  final Perf perf;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  /// Meilleur effort de planche connu (couleurs en mode automatique).
  final int bestEffort;

  const PerfTile(
      {super.key,
      required this.perf,
      required this.onDelete,
      required this.onEdit,
      this.bestEffort = 0});

  @override
  Widget build(BuildContext context) {
    // Un appui permet de corriger la série.
    return Card(
      child: ListTile(
        onTap: perf.id != null ? onEdit : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          radius: 18,
          backgroundColor: AppTheme.primaryBlue.withOpacity(0.1),
          child: Text('S${perf.serie}',
              style: const TextStyle(
                  color: AppTheme.primaryBlue,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
        ),
        title: Text(perf.exercice,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text.rich(perfDetails(perf, bestEffort)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Enregistrée hors ligne, pas encore envoyée.
            if (perf.pending) const _PendingIcon(),
            IconButton(
              icon: const Icon(Icons.delete_outline,
                  size: 20, color: Colors.grey),
              onPressed: perf.id != null ? onDelete : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingIcon extends StatelessWidget {
  const _PendingIcon();

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'En attente d\'envoi (hors ligne)',
        child: Icon(Icons.cloud_upload_outlined,
            key: const ValueKey('perf-pending'),
            size: 18,
            color: Colors.orange.shade800),
      );
}

/// Détail d'une série : valeur (ou [value]), options planche, effort, repos.
TextSpan perfDetails(Perf perf, int bestEffort,
        {String? value, bool withRest = true}) =>
    TextSpan(style: const TextStyle(fontSize: 12), children: [
            TextSpan(text: value ?? perf.displayValue),
            if (perf.isPlanche)
              TextSpan(text: ' · ${perf.variante} · ${perf.forme}'),
            if ((perf.effortPondere ?? 0) > 0) ...[
              const TextSpan(text: ' · '),
              TextSpan(
                text: '${perf.effortPondere} pts',
                style: perf.isPlanche
                    ? TextStyle(
                        fontWeight: FontWeight.w700,
                        color: intensityNotifier.value.colorFor(
                            perf.effortPondere!,
                            best: bestEffort > 0
                                ? bestEffort
                                : perf.effortPondere!))
                    : null,
              ),
            ],
            if (withRest && perf.reposS != null)
              TextSpan(
                text: perf.reposPasse
                    ? ' · repos passé (${_clock(perf.reposS!)} / '
                        '${_clock(perf.reposPrevuS!)})'
                    : ' · repos ${_clock(perf.reposS!)}',
                style: perf.reposPasse
                    ? TextStyle(
                        color: Colors.orange.shade800,
                        fontWeight: FontWeight.w600)
                    : null,
              ),
          ]);

/// Séries identiques qui se suivent (même exercice, valeur, options et
/// effort) : une seule carte « 16 × 20s », dépliable. Le repos n'entre pas
/// dans le critère : une série sans repos mesuré (première, ou lancée après
/// une autre valeur) ou à repos passé reste dans le groupe ; la carte indique
/// « N pauses passées ».
String _groupKey(Perf p) => [
      p.exercice,
      p.displayValue,
      if (p.isPlanche) ...[p.variante, p.forme],
      p.effortPondere ?? 0,
    ].join('|');

List<List<Perf>> groupPerfs(List<Perf> perfs) {
  final out = <List<Perf>>[];
  for (final p in perfs) {
    if (out.isNotEmpty && _groupKey(out.last.first) == _groupKey(p)) {
      out.last.add(p);
    } else {
      out.add([p]);
    }
  }
  return out;
}

class _GroupTile extends StatelessWidget {
  final List<Perf> perfs;
  final int bestEffort;
  final bool expanded;
  final VoidCallback onToggle;

  const _GroupTile({
    required this.perfs,
    required this.bestEffort,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final first = perfs.first;
    final series = perfs.map((p) => p.serie);
    final lo = series.reduce((a, b) => a < b ? a : b);
    final hi = series.reduce((a, b) => a > b ? a : b);
    final skipped = perfs.where((p) => p.reposPasse).length;
    Perf? normalRest;
    for (final p in perfs) {
      if (p.reposS != null && !p.reposPasse) {
        normalRest = p;
        break;
      }
    }
    return Card(
      child: ListTile(
        key: ValueKey('perf-group-${first.exercice}-$lo'),
        onTap: onToggle,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          radius: 18,
          backgroundColor: AppTheme.primaryBlue.withOpacity(0.1),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: FittedBox(
              child: Text('S$lo–$hi',
                  style: const TextStyle(
                      color: AppTheme.primaryBlue,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
          ),
        ),
        title: Text(first.exercice,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text.rich(TextSpan(children: [
          perfDetails(first, bestEffort,
              value: '${perfs.length} × ${first.displayValue}',
              withRest: false),
          if (normalRest != null)
            TextSpan(
                text: ' · repos ${_clock(normalRest.reposS!)}',
                style: const TextStyle(fontSize: 12)),
          if (skipped > 0)
            TextSpan(
                text: ' · $skipped '
                    '${skipped > 1 ? 'pauses passées' : 'pause passée'}',
                style: TextStyle(
                    fontSize: 12,
                    color: Colors.orange.shade800,
                    fontWeight: FontWeight.w600)),
        ])),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (perfs.any((p) => p.pending)) const _PendingIcon(),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(expanded ? Icons.expand_less : Icons.expand_more,
                  color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

/// Séries du jour affiché (titre de date, chargement, liste vide ou tuiles).
/// Les séries identiques qui se suivent sont regroupées (« 16 × 20s ») ; un
/// appui déplie le groupe pour corriger ou supprimer une série.
class DayPerfList extends StatefulWidget {
  final int bestEffort;
  final DateTime date;
  final bool loading;
  final List<Perf> perfs;
  final ValueChanged<Perf> onEdit;
  final ValueChanged<Perf> onDelete;

  const DayPerfList({
    super.key,
    this.bestEffort = 0,
    required this.date,
    required this.loading,
    required this.perfs,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<DayPerfList> createState() => _DayPerfListState();
}

class _DayPerfListState extends State<DayPerfList> {
  final _open = <String>{}; // groupes dépliés (exercice + première série)

  String _id(List<Perf> g) =>
      '${g.first.exercice}|${g.map((p) => p.serie).reduce((a, b) => a < b ? a : b)}';

  Widget _tile(Perf p) => PerfTile(
      bestEffort: widget.bestEffort,
      perf: p,
      onDelete: () => widget.onDelete(p),
      onEdit: () => widget.onEdit(p));

  @override
  Widget build(BuildContext context) {
    final groups = groupPerfs(widget.perfs);
    final children = <Widget>[];
    for (final g in groups) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      if (g.length == 1) {
        children.add(_tile(g.single));
        continue;
      }
      final id = _id(g);
      final open = _open.contains(id);
      children.add(_GroupTile(
        perfs: g,
        bestEffort: widget.bestEffort,
        expanded: open,
        onToggle: () => setState(() => open ? _open.remove(id) : _open.add(id)),
      ));
      if (open) {
        for (final p in g) {
          children
            ..add(const SizedBox(height: 4))
            ..add(Padding(
                padding: const EdgeInsets.only(left: 16), child: _tile(p)));
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          DateFormat('d MMMM', 'fr_FR').format(widget.date),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        if (widget.loading)
          const Center(child: CircularProgressIndicator())
        else if (widget.perfs.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Aucune saisie pour ce jour',
                  style: Theme.of(context).textTheme.bodyMedium),
            ),
          )
        else
          ...children,
      ],
    );
  }
}
