import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../app_flavor.dart';
import '../../app_version.dart';
import '../../services/error_log.dart';
import '../../theme.dart';

/// Une rubrique du mode d'emploi.
class HelpSection {
  final IconData icon;
  final String title;
  final List<String> lines;
  final bool courseOnly;
  const HelpSection(this.icon, this.title, this.lines,
      {this.courseOnly = false});
}

const kHelp = <HelpSection>[
  HelpSection(Icons.fitness_center, 'Saisir une séance', [
    'Onglet Saisie : choisis l\'exercice, tape le nombre de répétitions (ou '
        'de secondes), puis Enregistrer. Le numéro de série (S1, S2…) avance '
        'tout seul.',
    'Plusieurs séries d\'un coup : écris « 12 10 8 » dans le champ.',
    'Exercices de salle (unité « Kg », ou « Reps × kg » à la création) : '
        'tape les répétitions et la charge soulevée. La charge est '
        'obligatoire ; celle de la dernière fois est reprise et reste d\'une '
        'série à l\'autre. Le record en série est ta charge la plus lourde, '
        'la moyenne et le total du jour sont en kg (reps × kg).',
    'Les petites cartes en dessous reprennent ta séance précédente : tape une '
        'valeur, elle s\'enregistre au bout d\'une seconde.',
    'Te tromper n\'est pas grave : touche une série de la liste du jour pour '
        'la corriger, ou la corbeille pour la supprimer.',
    'Les séries identiques qui se suivent tiennent sur une carte (« 16 × '
        '20s ») : touche-la pour la déplier et corriger une série.',
  ]),
  HelpSection(Icons.timer_outlined, 'Chrono et repos', [
    'Pour un exercice en secondes (gainage, planche…), lance le chrono : il '
        'remplit la valeur tout seul quand tu l\'arrêtes.',
    'Choisis un objectif (30 s, 1 min…) et un nombre de séries : le repos puis '
        'la série suivante s\'enchaînent seuls, sans nouvelle préparation : le '
        'repos en tient lieu. Le chrono s\'arrête à '
        'l\'objectif (Réglages → Entraînement pour continuer au-delà).',
    'Pendant la préparation, la série ou le repos : ⏸ pour faire une pause. '
        'En plein écran, comme le minuteur : Pause · Passer (ou Couper) · ✕. '
        'En enchaînement, « Couper » termine la série en cours (la suite '
        'continue), ✕ arrête tout.',
    'Le bouton son passe de voix + bips à bips seuls, puis à muet.',
    'Après chaque série, le repos démarre (bandeau bleu) : −15 / +15 pour '
        'l\'ajuster, Passer pour l\'arrêter. Le vrai temps de repos est noté.',
    'Repos « Auto » : la durée se règle après chaque série selon son '
        'intensité (série ÷ ton record des 3 derniers mois), puis selon tes '
        'propres séries : le repos le plus court qui te fait garder au moins '
        '90 % de la série.',
    'Si tu atteins souvent ton record (au moins 95 %) sur tes 10 dernières '
        'séances de l\'exercice, le repos Auto raccourcit : −15 % dès 4 '
        'séances sur 10, −25 % dès 6, −35 % dès 8. Un nouveau record le '
        'rallonge, le temps que ce niveau devienne facile.',
    'Minuteur (icône chrono en haut de la Saisie) : HIIT, Tabata ou tes '
        'propres durées. À la fin (ou si tu arrêtes), enregistre la séance : '
        'une série par cycle, avec le repos choisi et le repos pris.',
    'Exercice « Libre » (− sous 5 s, ou le préréglage) : le temps monte, '
        'appuie sur « Fini » à la fin de chaque série ; le repos reste minuté.',
    'Donne au minuteur le nom d\'un exercice déjà fait (ex. Planche) : ses '
        'cycles s\'ajoutent à tes séries du jour, avec sa catégorie (et pour la '
        'planche, la variante de la dernière fois et l\'effort). Sinon : '
        'Cardio. Un exercice compté en Reps ou en Kg ne peut pas être pris.',
    'Le minuteur retient ses réglages par exercice : choisis « Planche » et '
        'il reprend le Tabata ou les temps de la dernière fois. Sur la carte '
        'd\'un exercice en secondes, « Minuteur (Tabata, HIIT…) » l\'ouvre '
        'directement sur cet exercice.',
    '« Série supplémentaire » (écran du minuteur) : choisis le nombre de '
        'séries et les réglages (les tiens ou un préréglage) ; elles '
        's\'ajoutent à la suite de tes séries du jour, sans rien ressaisir.',
  ]),
  HelpSection(Icons.accessibility_new, 'La planche', [
    'Réglages → Exercices → Planche : active ou désactive la planche pour ton '
        'profil.',
    'Activée, chaque série de planche reçoit un « effort » calculé avec ton '
        'poids, la variante, l\'élastique et la tension : on peut comparer des '
        'séries différentes.',
    'Ton poids se règle dans Réglages → Entraînement ; les efforts sont '
        'recalculés.',
    'Couleurs d\'intensité : automatiques, ou tes propres seuils (fiche '
        'Planche).',
  ]),
  HelpSection(Icons.bar_chart, 'Stats, Calendrier, Records', [
    'Stats : la courbe d\'un exercice (planche : une courbe par variante), le '
        'bilan de la période (ce qui progresse, ce qui recule) et le suivi '
        'du poids.',
    'Au-dessus de la courbe, choisis ce qu\'elle montre : le volume (total '
        'du jour : reps ou secondes) est proposé pour tous les exercices, '
        'planche comprise ; aussi l\'effort et le temps pour la planche, le '
        'tonnage pour les exercices lestés, et la meilleure série.',
    'Exercices de salle : tonnage (reps × kg du jour, par défaut), reps du '
        'jour ou charge max.',
    'Calendrier : chaque jour est coloré selon ta proximité de tes records '
        'à cette date (meilleure série du jour ÷ record), plus foncé quand tu '
        'en étais proche. Un point orange marque un record battu. Touche un '
        'jour pour son détail. Tu y trouves aussi ton temps de récupération. « Repos le plus efficace » : '
        'les jours de repos qui précèdent tes meilleures séances.',
    'Stats → Résumé : ta progression par exercice, le volume par groupe '
        'musculaire et tes records récents ; touche une ligne pour ouvrir le '
        'détail. Détail : un exercice (avec recherche) ou un groupe.',
    'Records : ta meilleure série et ta meilleure séance pour chaque '
        'exercice.',
    'Groupes musculaires : touche un groupe sur l\'illustration (Face / Dos) pour voir ses '
        'exercices. L\'icône liste en haut classe plusieurs exercices d\'un '
        'coup dans un ou plusieurs groupes. L\'icône de réglage à côté d\'un exercice change ses '
        'groupes.',
    'Groupes musculaires → Chaleur : colore les zones selon le nombre de '
        'séries sur 7, 30 ou 90 jours.',
    'Stats → Poids : la courbe de ton poids (chaque changement est gardé), '
        'ton IMC, ta masse grasse estimée, tes calories par jour et ton poids '
        'conseillé. « Nouvelle pesée » pour noter ton poids ; touche la ligne '
        'taille · année · sexe pour modifier ton profil.',
    'Ce sont des estimations : l\'IMC peut surestimer la corpulence des '
        'profils très musclés.',
  ]),
  HelpSection(Icons.directions_run, 'La course', [
    'Onglet Course : choisis un objectif (distance ou durée), puis Démarrer. '
        'Tu peux éteindre l\'écran et mettre le téléphone en poche.',
    'Une voix annonce chaque kilomètre ; le chrono se met en pause tout seul '
        'aux feux rouges.',
    'Pour finir : appui long sur Terminer, puis Enregistrer.',
    'Tes courses comptent dans le Calendrier, les Stats et les Records.',
  ], courseOnly: true),
  HelpSection(Icons.label_outline, 'Exercices et catégories', [
    'Réglages → Exercices : touche un exercice pour le renommer, changer sa '
        'catégorie ou le rendre assistable (élastique).',
    'Plusieurs à la fois : appui long sur un exercice (ou ☑ en haut), coche, '
        'puis Changer la catégorie.',
  ]),
  HelpSection(Icons.cloud_off, 'Sans réseau', [
    'Tout fonctionne sans réseau : tes séries sont gardées sur le téléphone '
        '(petit nuage orange sur la série) et partent dès que le réseau '
        'revient.',
    'Le bandeau « Hors ligne » en haut de la Saisie a un bouton Réessayer.',
  ]),
  HelpSection(Icons.person_outline, 'Profil, photo et réglages', [
    'Touche le rond de ton profil en haut des Réglages pour choisir une '
        'couleur, une image ou ta photo.',
    'Streak 🔥 (pop-up après ta première série du jour, et Réglages sous '
        '« Changer de profil ») : tes séances d\'affilée. Il continue '
        'tant que ton repos ne dépasse pas ton repos moyen + 1 jour. '
        'Réglages → Streak pour le désactiver ; le rappel du dernier jour est '
        'dans Réglages → Rappels.',
    'Rappels : une notification quand une séance est conseillée (après ton '
        'repos habituel, optimal ou choisi), ou après quelques jours sans '
        'séance.',
    'Application → Exporter mes paramètres : un fichier pour retrouver tous '
        'tes réglages sur un autre téléphone (Importer).',
    'Compte et sécurité : associe ton compte Google pour retrouver tes '
        'profils sans PIN sur un autre téléphone.',
  ]),
  HelpSection(Icons.system_update, 'Mises à jour', [
    'L\'app te propose les nouvelles versions au démarrage. Tes données ne '
        'sont jamais touchées : elles sont sur le serveur.',
    'Réglages → Nouveautés : ce qui a changé à chaque version.',
  ]),
];

/// Réglages → Mode d'emploi.
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    final sections = [
      for (final s in kHelp)
        if (kCourse || !s.courseOnly) s
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Mode d\'emploi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                for (final s in sections)
                  ExpansionTile(
                    leading: Icon(s.icon, color: AppTheme.primaryBlue),
                    title: Text(s.title),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final l in s.lines)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text('• $l'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.bug_report_outlined),
              title: const Text('Journal des erreurs'),
              subtitle: Text(_errorsSubtitle(ErrorLog.instance.entries.length)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const ErrorLogPage())),
            ),
          ),
        ],
      ),
    );
  }
}

String _errorsSubtitle(int n) => switch (n) {
      0 => 'Aucune erreur notée',
      1 => '1 erreur notée',
      _ => '$n erreurs notées',
    };

/// Les dernières erreurs notées par l'app, à copier pour un signalement.
class ErrorLogPage extends StatefulWidget {
  const ErrorLogPage({super.key});

  @override
  State<ErrorLogPage> createState() => _ErrorLogPageState();
}

class _ErrorLogPageState extends State<ErrorLogPage> {
  @override
  Widget build(BuildContext context) {
    final entries = ErrorLog.instance.entries;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Journal des erreurs'),
        actions: [
          IconButton(
            tooltip: 'Copier',
            icon: const Icon(Icons.copy),
            onPressed: entries.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(
                        text: 'Sysiphe $kAppVersion\n'
                            '${ErrorLog.instance.asText()}'));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Journal copié')));
                  },
          ),
          IconButton(
            tooltip: 'Effacer',
            icon: const Icon(Icons.delete_outline),
            onPressed: entries.isEmpty
                ? null
                : () async {
                    await ErrorLog.instance.clear();
                    if (mounted) setState(() {});
                  },
          ),
        ],
      ),
      body: entries.isEmpty
          ? const Center(child: Text('Aucune erreur notée.'))
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final e = entries[i];
                return ListTile(
                  dense: true,
                  title: Text(e.where),
                  subtitle: Text(
                      '${e.at.toLocal().toString().split('.').first}\n'
                      '${e.message}'),
                  isThreeLine: true,
                );
              },
            ),
    );
  }
}
