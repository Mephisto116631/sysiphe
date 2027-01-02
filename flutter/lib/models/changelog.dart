/// Nouveautés de chaque version, écrites pour les utilisateurs (pas pour les
/// développeurs). Affichées une fois après une mise à jour, et à tout moment
/// dans Réglages → Nouveautés. La plus récente en premier.
class ChangelogEntry {
  final String version; // « 2.21.0 »
  final String date; // « 24 nov. 2026 »
  final String title;
  final List<String> items;

  /// Visible seulement dans la version avec le module Course.
  final bool courseOnly;

  const ChangelogEntry(this.version, this.date, this.title, this.items,
      {this.courseOnly = false});
}

const kChangelog = <ChangelogEntry>[
  ChangelogEntry('2.45.0', '1 janv. 2027', 'Stats simplifiées', [
    '📊 Stats en 3 onglets : Résumé, Détail, Poids. Le Résumé réunit ta '
        'progression par exercice, le volume par groupe musculaire et tes '
        'records récents.',
    '🔎 Détail : choix « Par exercice » ou « Par groupe », et une recherche '
        'd\'exercice (les plus récents d\'abord) à la place de la liste.',
    '🏆 « Tous les records » s\'ouvre depuis le Résumé.',
  ]),
  ChangelogEntry('2.44.1', '1 janv. 2027', 'Stats par groupe musculaire', [
    '📊 Stats → Exercice → « Par groupe musculaire » : on reste au niveau '
        'du groupe (volume en reps et en secondes, courbe par semaine), sans '
        'retomber sur un exercice. La catégorie choisie filtre les exercices '
        'pris en compte.',
  ]),
  ChangelogEntry('2.44.0', '31 déc. 2026', 'Stats filtrées et catégories', [
    '🔎 Stats → Exercice : filtre par catégorie (Musculation, Force Iso, '
        'Cardio…), puis option « Par groupe musculaire » pour ne voir que '
        'les exercices d\'un groupe.',
    '🏷️ Réglages → Exercices : classe tes exercices par groupe musculaire '
        '(un par un, ou en cochant plusieurs).',
    '✏️ Réglages → Exercices : renomme ou fusionne tes catégories.',
  ]),
  ChangelogEntry('2.43.0', '31 déc. 2026', 'Chaleur et fiche exercice', [
    '🔥 Groupes musculaires → « Chaleur » : les zones se colorent du jaune '
        'au rouge selon le nombre de séries sur 7, 30 ou 90 jours.',
    '🏷️ La fiche « Nouvel exercice » propose les groupes musculaires '
        '(d\'après le nom, modifiables).',
    '⚙️ Réglages → Exercices : nouvelle action « Groupes musculaires » '
        'pour chaque exercice.',
  ]),
  ChangelogEntry('2.42.1', '30 déc. 2026', 'Vocabulaire', [
    '🏷️ « Muscles » devient « Groupes musculaires » dans toute l\'app.',
  ]),
  ChangelogEntry('2.42.0', '30 déc. 2026', 'Progrès par groupe musculaire', [
    '📈 Stats → Groupes musculaires : le volume de chaque groupe (répétitions et '
        'secondes séparées) par semaine, avec la variation par rapport à la '
        'période précédente.',
    '🧍 Dans Groupes musculaires, la fiche d\'un groupe montre ses progrès des 3 '
        'derniers mois.',
  ]),
  ChangelogEntry('2.41.0', '30 déc. 2026', 'Classer mes exercices', [
    '✅ Groupes musculaires → icône liste : coche plusieurs exercices et assigne-leur '
        'un ou plusieurs groupes, en plus ou à la place des groupes actuels.',
    '🔍 Filtre « Sans groupe » pour repérer les exercices à classer.',
  ]),
  ChangelogEntry('2.40.1', '30 déc. 2026', 'Illustrations des groupes musculaires', [
    '🧍 L\'onglet Groupes musculaires utilise maintenant de vraies illustrations '
        'anatomiques (face et dos) ; touche un groupe musculaire pour le colorer et '
        'voir ses exercices.',
  ]),
  ChangelogEntry('2.40.0', '29 déc. 2026', 'Groupes musculaires', [
    '🧍 Nouvel onglet Groupes musculaires : un bonhomme de face et de dos ; touche un '
        'groupe pour voir ses exercices (les tiens, puis des exercices '
        'proposés).',
    '🏷️ Chaque exercice est rangé automatiquement dans ses groupes ; '
        'touche ⚙ à côté d\'un exercice pour les modifier.',
    '➕ « Ajouter un exercice » se filtre par groupe musculaire.',
    '🏆 Les Records passent dans Stats (dernier onglet).',
  ]),
  ChangelogEntry('2.39.2', '29 déc. 2026', 'Séries mieux regroupées', [
    '📋 Une série sans repos enregistré (la première, par exemple) rejoint '
        'maintenant son groupe : « 10 × 20s » au lieu de 1 + 9.',
    '⏭️ La carte groupée indique le nombre de pauses passées.',
  ]),
  ChangelogEntry('2.39.1', '28 déc. 2026', 'Dates des graphiques', [
    '📅 Stats : les dates sous les courbes sont régulières et ne se '
        'chevauchent plus.',
  ]),
  ChangelogEntry('2.39.0', '17 déc. 2026', 'Des séries et des courbes plus lisibles', [
    '📋 Les séries identiques qui se suivent tiennent sur une seule carte : '
        '« 16 × 20s » au lieu de 16 lignes. Touche-la pour la déplier.',
    '🔁 Séance précédente : « 16 × 20s · 10s · 10 × 20s » au lieu de la '
        'liste complète.',
    '📈 Stats : la bulle des courbes est lisible (texte blanc, pastille de '
        'couleur), et les graduations ne se chevauchent plus.',
  ]),
  ChangelogEntry('2.38.0', '16 déc. 2026', 'Répétitions et charge pour la salle', [
    '🏋️ Exercices en kg (salle) : tu notes maintenant les répétitions ET la '
        'charge soulevée, dans le formulaire comme sur les cartes. La charge '
        'de la dernière fois est reprise, modifiable.',
    '🏆 Record en série = ta charge la plus lourde ; moyenne et total du '
        'jour en kg (reps × kg). Stats : tonnage, reps ou charge max.',
    '✏️ Corriger une série permet aussi de changer sa charge (ou son lest).',
  ]),
  ChangelogEntry('2.37.0', '16 déc. 2026', 'Le volume partout dans les Stats', [
    '📊 Stats : le volume (total du jour) est proposé pour tous les '
        'exercices. Planche : effort, temps ou volume (secondes tenues dans '
        'la journée). Exercices lestés : tonnage, volume en reps ou meilleure '
        'série. Exercices en kg : volume en kg.',
  ]),
  ChangelogEntry('2.36.0', '16 déc. 2026', 'Séries supplémentaires au minuteur', [
    '➕ Minuteur : bouton « Série supplémentaire ». Choisis combien de '
        'séries et avec quels réglages (les tiens, Tabata, HIIT…) : elles '
        's\'ajoutent à la suite de l\'exercice, sans rien ressaisir.',
    '⏱ Le minuteur retient tes réglages pour chaque exercice, et la carte '
        'd\'un exercice en secondes l\'ouvre directement avec eux : fini les '
        'temps de préparation qui ne correspondent pas.',
  ]),
  ChangelogEntry('2.35.0', '16 déc. 2026', 'Minuteur libre et exercices reconnus', [
    '⏱ Minuteur : exercice « Libre ». Le temps monte, tu appuies sur '
        '« Fini » à la fin de la série, puis le repos est minuté.',
    '🏷 Nomme ton minuteur avec un exercice que tu fais déjà (ex. Planche) : '
        'les cycles s\'ajoutent à tes séries du jour, dans sa catégorie. Pour '
        'la planche, la variante de la dernière fois et l\'effort sont repris.',
  ]),
  ChangelogEntry('2.34.0', '16 déc. 2026', 'Plus solide en coulisses', [
    '📶 Les séries enregistrées sans réseau sont mieux vérifiées : même si '
        'la connexion coupe pendant l\'envoi, elles ne sont jamais comptées '
        'deux fois.',
    '📄 Export CSV (admin) : un nom d\'exercice qui commence par = + - ou @ '
        's\'affiche tel quel dans Excel ou Google Sheets, sans être pris pour '
        'une formule.',
  ]),
  ChangelogEntry('2.33.0', '16 déc. 2026', 'PIN mieux protégé, journal des erreurs', [
    '🔐 Ton PIN est gardé sur le serveur sous une forme bien plus difficile '
        'à retrouver. Rien à refaire : ton PIN reste le même.',
    '🐞 Réglages → Mode d\'emploi → Journal des erreurs : les derniers '
        'petits soucis de l\'app (son, réseau…), à copier si quelque chose '
        'ne marche pas.',
  ]),
  ChangelogEntry('2.32.0', '15 déc. 2026', 'Un repos Auto qui suit tes progrès', [
    '⏱ Tu atteins souvent ton record sur un exercice ? Le repos Auto '
        'raccourcit : −15 % dès 4 de tes 10 dernières séances au record, '
        '−25 % dès 6, −35 % dès 8. Battre ton record le rallonge à nouveau.',
    '📅 Ton record se compte sur les 3 derniers mois : un vieux record '
        '(avant une pause) ne fait plus paraître tes séries trop légères.',
    '💬 Le bandeau de repos indique la réduction, ex. « record atteint 7 '
        'séances sur 10 → repos −25 % ».',
  ]),
  ChangelogEntry('2.31.1', '10 déc. 2026', 'Enchaînement sans attente', [
    '⏱ Entre deux séries enchaînées, plus de temps de préparation après le '
        'repos : la série suivante démarre dès la fin du repos.',
  ]),
  ChangelogEntry('2.31.0', '9 déc. 2026', 'Le chrono comme le minuteur', [
    '⏸ Le chrono de la carte d\'exercice se met en pause aussi pendant la '
        'préparation et le repos entre deux séries.',
    '⏭ En plein écran, les mêmes gros boutons que le minuteur : Pause, '
        'Passer (ou Couper pendant la série) et ✕.',
  ]),
  ChangelogEntry('2.30.2', '4 déc. 2026', 'Ton vrai poids', [
    '⚖️ Plus de poids supposé à 97 kg : un profil sans poids se le voit '
        'demander à l\'ouverture de la Saisie (« Plus tard » possible).',
    '🧹 Les premiers points de 97 kg du suivi du poids, jamais saisis, sont '
        'supprimés.',
  ]),
  ChangelogEntry('2.30.1', '4 déc. 2026', 'Calendrier épuré', [
    '📅 Toucher un jour de repos n\'affiche plus rien : le détail apparaît '
        'seulement pour un jour d\'entraînement.',
  ]),
  ChangelogEntry('2.30.0', '4 déc. 2026', 'Un calendrier qui parle de tes records', [
    '📅 La couleur d\'un jour montre à quel point tu étais proche de tes '
        'records ce jour-là : meilleure série du jour ÷ record à cette date. '
        'Un record battu plus tard ne change pas les jours passés.',
    '🟠 Un point orange marque les jours où tu as battu un record.',
    '👆 Touche un jour pour voir son détail : séries, % de tes records et '
        'records battus.',
  ]),
  ChangelogEntry('2.29.0', '3 déc. 2026', 'Des stats plus claires', [
    '📋 Stats → Bilan : tes séances, séries et exercices de la période, et '
        'ce qui progresse ou recule pour chaque exercice. Touche un exercice '
        'pour voir sa courbe.',
    '⚖️ L\'onglet Corps devient « Suivi du poids ».',
    '🧹 Comparer et Catégories disparaissent. Les variantes de planche se '
        'comparent toujours dans Exercice → Par variante.',
  ]),
  ChangelogEntry('2.28.2', '3 déc. 2026', 'Minuteur plus pratique', [
    '⏹️ Minuteur (HIIT, Tabata…) : le bouton Arrêter est en bas, à côté de '
        'Pause et Passer.',
  ]),
  ChangelogEntry('2.28.1', '3 déc. 2026', 'Le streak à sa place, et plus rapide', [
    '🔥 Le streak s\'affiche en pop-up après ta première série du jour, et '
        'dans Réglages sous « Changer de profil ». La barre de la Saisie est '
        'de nouveau dégagée.',
    '⚡ Une valeur tapée s\'enregistre au bout d\'1 seconde (au lieu de 3).',
    '✕ Arrêter tout l\'enchaînement du chrono arrête aussi le repos.',
  ]),
  ChangelogEntry('2.28.0', '3 déc. 2026', 'Ton streak, à ton rythme', [
    '🔥 En haut de la Saisie : tes séances d\'affilée. Le streak suit ton '
        'rythme : il continue tant que ton repos ne dépasse pas ta moyenne + '
        '1 jour. Touche-le pour le détail et ton record.',
    '🔔 Un rappel le dernier jour pour le garder (Réglages → Rappels).',
    '🙅 Pas pour toi ? Réglages → Streak pour le désactiver.',
  ]),
  ChangelogEntry('2.27.0', '3 déc. 2026', 'Ton suivi corporel', [
    '⚖️ Chaque changement de poids est gardé (Réglages, modèle de la planche, '
        'nouvelle pesée…) : Stats → Corps montre ta courbe.',
    '📏 Renseigne taille, année de naissance et sexe : IMC, masse grasse '
        'estimée, calories par jour et poids conseillé.',
    '⏱️ Minuteur (HIIT, Tabata…) : les boutons Pause et Passer s\'affichent '
        'à nouveau, et le numéro du cycle avance bien.',
  ]),
  ChangelogEntry('2.26.0', '3 déc. 2026', 'Le repos qui s\'adapte', [
    '✨ Repos « Auto » : après chaque série, le repos se règle selon son '
        'intensité (la série comparée à ton record) : plus elle est dure, plus '
        'le repos est long.',
    '📈 Avec le temps, il apprend de tes séries : le repos le plus court qui '
        'te permet de refaire au moins 90 % de la série précédente.',
  ]),
  ChangelogEntry('2.25.1', '3 déc. 2026', 'Le repos toujours visible', [
    '⏳ Si tu fais défiler la Saisie, le temps de repos reste affiché dans la '
        'barre du haut. Touche-le pour revenir au bandeau, ⏭ pour le passer.',
  ]),
  ChangelogEntry('2.25.0', '2 déc. 2026', 'Un chrono plus souple', [
    '⏸️ Pause pendant une série en secondes : le temps s\'arrête, tu '
        'reprends quand tu veux.',
    '✂️ Plusieurs séries : « Couper » termine la série en cours (objectif '
        'pas atteint) et la suite continue ; ✕ arrête tout.',
    '🎯 Le chrono s\'arrête tout seul à l\'objectif. Pour continuer au-delà, '
        'active-le dans Réglages → Entraînement.',
  ]),
  ChangelogEntry('2.24.0', '28 nov. 2026', 'Ton repos idéal', [
    '⚡ Calendrier → Récupération : le nombre de jours de repos qui précède '
        'tes meilleures séances, et l\'écart pour chaque repos.',
    '🔔 Réglages → Rappels : la « séance conseillée » peut suivre ton repos '
        'habituel, ton repos optimal, ou un nombre de jours que tu choisis.',
  ]),
  ChangelogEntry('2.23.2', '27 nov. 2026', 'Corriger une planche', [
    '✏️ En touchant une série de planche du jour, tu peux maintenant changer '
        'la variante, la forme, l\'élastique et la tension, pas seulement le '
        'temps. L\'effort est recalculé.',
  ]),
  ChangelogEntry('2.23.0', '27 nov. 2026', 'Tes séances cardio enregistrées', [
    '⏱️ Minuteur (HIIT, Tabata…) : à la fin, enregistre ta séance en un '
        'appui. Chaque cycle devient une série, avec le repos choisi et le '
        'repos vraiment pris.',
    '🔔 La notification « Repos terminé » reste affichée jusqu\'à ce que tu '
        'reviennes dans l\'app.',
  ]),
  ChangelogEntry('2.22.1', '25 nov. 2026', 'Stats en volume', [
    '📊 Dans Stats, chaque exercice s\'affiche en volume du jour (total des '
        'répétitions ou des secondes). Le bouton « Meilleure série » montre '
        'ta meilleure série à la place.',
  ]),
  ChangelogEntry('2.22.0', '24 nov. 2026', 'Une planche pour tous', [
    '⚖️ Le calcul de l\'effort de la planche est le même pour tout le monde. '
        'Toi, tu règles seulement ton poids (Réglages → Entraînement).',
    '🙈 Planche désactivée ? Elle n\'apparaît plus dans tes cartes '
        'd\'exercices ni dans la liste.',
  ]),
  ChangelogEntry('2.21.0', '24 nov. 2026', 'Nouveautés et mode d\'emploi', [
    '📰 Cette fenêtre ! Après chaque mise à jour, un résumé de ce qui change. '
        'Tout l\'historique dans Réglages → Nouveautés.',
    '📖 Un mode d\'emploi complet dans Réglages → Mode d\'emploi.',
    '🏃 Le module Course s\'active (ou se retire) directement depuis les '
        'Réglages, en un appui. Tes données restent.',
  ]),
  ChangelogEntry('2.20.0', '24 nov. 2026', 'Ta photo de profil', [
    '🖼️ Touche le rond de ton profil (Réglages) : choisis une couleur, une '
        'image (animaux, sports…) ou ta propre photo.',
  ]),
  ChangelogEntry('2.19.0', '24 nov. 2026', 'Tes réglages en un fichier', [
    '💾 Exporte tous tes réglages dans un fichier, et réimporte-les sur un '
        'autre téléphone (Réglages → Application).',
    '🏷️ Change la catégorie de plusieurs exercices d\'un coup : appui long sur '
        'un exercice dans Réglages → Exercices.',
    '📨 L\'admin peut t\'envoyer des réglages tout prêts et un message.',
  ]),
  ChangelogEntry('2.18.0', '24 nov. 2026', 'Le module Course', [
    '🏃 Suivi GPS de tes courses : distance, allure, carte du parcours.',
    '🔊 Une annonce vocale à chaque kilomètre, pause automatique aux feux '
        'rouges, objectif en distance ou en durée.',
    '🏆 Tes records (1 km, 5 km, 10 km) et ta distance par semaine.',
  ], courseOnly: true),
  ChangelogEntry('2.17.0', '23 nov. 2026', 'Sans réseau, ça marche', [
    '📶 Pas de réseau à la salle ? Enregistre normalement : tes séries partent '
        'toutes seules dès que le réseau revient.',
  ]),
  ChangelogEntry('2.16.0', '23 nov. 2026', 'Le repos, en mieux', [
    '⏳ Un son et « Repos terminé » à la fin de la pause, et un bandeau plus '
        'discret au-dessus de la saisie.',
    '📝 Le vrai temps de repos est noté sur chaque série (en orange si tu as '
        'écourté la pause).',
    '🎨 La planche s\'active ou se désactive pour chaque profil, avec tes '
        'propres couleurs d\'intensité.',
  ]),
  ChangelogEntry('2.15.0', '19 nov. 2026', 'Le chrono qui enchaîne', [
    '🔁 Plusieurs séries de suite : le repos puis la série suivante se lancent '
        'tout seuls.',
    '🗣️ Le chrono parle : « Partez », « 10 secondes », « Objectif atteint ».',
    '👆 Touche l\'écran n\'importe où pour arrêter la série.',
  ]),
];

(int, int, int)? _parse(String v) {
  final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(v);
  if (m == null) return null;
  return (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// a < b (versions « 2.20.0 »), false si l'une est illisible.
bool versionLess(String a, String b) {
  final x = _parse(a), y = _parse(b);
  if (x == null || y == null) return false;
  if (x.$1 != y.$1) return x.$1 < y.$1;
  if (x.$2 != y.$2) return x.$2 < y.$2;
  return x.$3 < y.$3;
}

/// Nouveautés à montrer après une mise à jour : celles entre la dernière
/// version vue (exclue) et la version installée (incluse). Jamais vue
/// (première fois) : la dernière seulement.
List<ChangelogEntry> unseenChangelog({
  required String? lastSeen,
  required String current,
  required bool course,
  List<ChangelogEntry> log = kChangelog,
}) {
  final visible = [
    for (final e in log)
      if ((course || !e.courseOnly) && !versionLess(current, e.version)) e
  ];
  if (lastSeen == null) return visible.take(1).toList();
  return [
    for (final e in visible)
      if (versionLess(lastSeen, e.version)) e
  ];
}
