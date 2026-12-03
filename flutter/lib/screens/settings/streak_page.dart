import 'package:flutter/material.dart';
import '../../services/data_events.dart';
import '../../services/reminders.dart';
import '../../services/ui_prefs.dart';

/// Réglages → Streak : afficher ou non le streak (par profil). Le rappel du
/// dernier jour se règle dans Réglages → Rappels.
class StreakPage extends StatefulWidget {
  final String userId;
  const StreakPage({super.key, required this.userId});

  @override
  State<StreakPage> createState() => _StreakPageState();
}

class _StreakPageState extends State<StreakPage> {
  bool? _on;

  @override
  void initState() {
    super.initState();
    StreakPrefs.enabled(widget.userId).then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  Future<void> _set(bool v) async {
    setState(() => _on = v);
    await UiPrefs.setBool(StreakPrefs.onKey(widget.userId), v);
    notifyDataChanged(); // la Saisie et les rappels suivent
  }

  @override
  Widget build(BuildContext context) {
    final sub = Theme.of(context).textTheme.bodySmall;
    return Scaffold(
      appBar: AppBar(title: const Text('Streak')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: SwitchListTile(
              key: const ValueKey('streak-on'),
              secondary: const Text('🔥', style: TextStyle(fontSize: 22)),
              title: const Text('Streak'),
              subtitle: const Text('Tes séances d\'affilée : un pop-up '
                  'après ta première série du jour, et sous « Changer de '
                  'profil »'),
              value: _on ?? true,
              onChanged: _on == null ? null : _set,
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Le streak suit ton rythme : il continue tant que ton repos '
              'entre deux séances ne dépasse pas ton repos moyen (8 dernières '
              'semaines, arrondi au-dessus) + 1 jour de marge. Il apparaît '
              'après 4 jours de séance.\n\n'
              'Le rappel « dernier jour pour ton streak » se règle dans '
              'Réglages → Rappels.',
              style: sub,
            ),
          ),
        ],
      ),
    );
  }
}
