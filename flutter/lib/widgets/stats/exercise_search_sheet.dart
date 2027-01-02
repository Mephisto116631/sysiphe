import 'package:flutter/material.dart';

/// Choix d'un exercice avec recherche : les plus récents d'abord.
Future<String?> pickStatsExercise(
  BuildContext context,
  List<String> names, {
  required Map<String, DateTime> lastDay,
  String? current,
}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ExerciseSearch(
        names: names,
        lastDay: lastDay,
        current: current,
      ),
    );

/// Minuscules sans accents, pour chercher « developpe » dans « Développé ».
String foldText(String s) {
  const from = 'àâäéèêëîïôöùûüç';
  const to = 'aaaeeeeiioouuuc';
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    final i = from.indexOf(c);
    b.write(i < 0 ? c : to[i]);
  }
  return b.toString();
}

class _ExerciseSearch extends StatefulWidget {
  final List<String> names;
  final Map<String, DateTime> lastDay;
  final String? current;

  const _ExerciseSearch({
    required this.names,
    required this.lastDay,
    required this.current,
  });

  @override
  State<_ExerciseSearch> createState() => _ExerciseSearchState();
}

class _ExerciseSearchState extends State<_ExerciseSearch> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = foldText(_query.trim());
    final shown = [
      for (final e in widget.names)
        if (q.isEmpty || foldText(e).contains(q)) e,
    ]..sort((a, b) {
        final c = (widget.lastDay[b] ?? DateTime(0))
            .compareTo(widget.lastDay[a] ?? DateTime(0));
        return c != 0 ? c : a.compareTo(b);
      });
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.75),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  key: const ValueKey('stats-search'),
                  autofocus: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Rechercher un exercice',
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Flexible(
                child: shown.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Aucun exercice trouvé.'),
                      )
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final e in shown)
                            ListTile(
                              title: Text(e, overflow: TextOverflow.ellipsis),
                              selected: e == widget.current,
                              trailing: e == widget.current
                                  ? const Icon(Icons.check)
                                  : null,
                              onTap: () => Navigator.pop(context, e),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
