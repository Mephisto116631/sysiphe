# Sysiphe — Plan d'actions

> Cocher une case : remplacer `[ ]` par `[x]` (sur GitHub : bouton ✏️ du fichier).
> Ce fichier est la référence du suivi : chaque session Claude le lit et le met à jour.
>
> Dernière mise à jour : 16 décembre 2026

**Cap** : l'app mobile est l'APK **Flutter** (saisie, réglages, consultation), sur la base **Supabase**. Le site
**Streamlit** est **mis de côté** depuis le 16/12 (consultation seule depuis le 17/11) : plus maintenu, voir
[`docs/SITE_WEB_ARRET.md`](docs/SITE_WEB_ARRET.md).
Le NAS est abandonné. Le nom reste **Sysiphe** (bref passage à « Thésée » en v2.8.0, annulé le 17/11).

---

## Phase 0 — Déjà fait ✅

- [x] Diagnostic du projet et README réécrit en UTF-8, aligné sur le code
- [x] Flutter : colonne `performance` (valeur) distincte de `charge` (lest kg), comme l'app web
- [x] Flutter : réglages lus/écrits dans `user_settings` (au lieu de `settings`, inexistante)
- [x] Flutter : effort calculé seulement pour « Planche », avec la calibration de l'utilisateur
- [x] Web : bouton « recalcul des efforts » réparé (recherche insensible à la casse, puis upsert qui échouait toujours sur les colonnes NOT NULL)
- [x] NAS, APK WebView et Capacitor archivés dans `archive/` (rien de supprimé)

## Phase 1 — Rendre les données visibles dans Flutter 🔴 (bloquant)

Constaté dans les logs Supabase : toutes les requêtes Flutter qui chargent les séries
répondent **400**, et l'app reste bloquée sur un chargement infini.

- [x] Ne plus trier sur `perfs.created_at` (la colonne n'existe pas, d'où les erreurs 400) → tri sur `id`
- [x] `perfs.id` est un entier (`bigint`) et non un texte : lecture et suppression corrigées
- [x] Charger **tout** l'historique : Supabase ne renvoie que 1 000 lignes par requête (tu en as 1 260) → pagination
- [x] Stats / Records / Calendrier : afficher un message d'erreur et un bouton « Réessayer » au lieu d'un chargement infini
- [x] Ordre des profils identique au web
- [x] Build Flutter vert après la fusion de la PR #4 (vérifié par Claude)
- [x] **Toi** : installer le nouvel APK et vérifier Saisie, Stats, Calendrier et Records sur tes vraies données

## Phase 2 — Mise en production

- [x] Ouvrir la PR `ccr-6aa55910-p46qv7` → `main`
- [x] Relire et fusionner la PR [#4](https://github.com/Mephisto116631/sysiphe/pull/4) (CI verte, fusionnée le 9 novembre)
- [ ] Vérifier que Streamlit Cloud a redéployé l'app web sans erreur
- [ ] Désinstaller l'ancienne app WebView du téléphone
- [ ] Supprimer les secrets GitHub inutiles : `KEYSTORE_BASE64`, `KEY_ALIAS`
- [ ] Éteindre les conteneurs Sysiphe sur le NAS

## Phase 3 — Base de données et sécurité 🔐

- [x] **Protéger les données (RLS)** — solution retenue le 9 novembre : session Supabase anonyme et
      persistante par appareil, PIN vérifié **par le serveur** une seule fois, puis la base ne sert que les
      profils rattachés à cette session. Aucune reconnexion, aucune latence ajoutée.
  - [x] Réglages Supabase : connexions anonymes, association manuelle d'identités, URL de retour de l'app (toi)
  - [x] Étape 1 (base, additive) : `profile_members`, anti force brute (5 essais → 15 min), RPC
        `list_profiles` / `claim_profile` / `create_profile` / `set_profile_pin` — testée en transaction
        annulée puis appliquée
  - [x] Étape 1 (app Flutter v2.2.0) : session anonyme, PIN vérifié par le serveur, hash du PIN plus jamais
        envoyé au téléphone
  - [x] Étape 1 (site web) : même principe, session gardée dans le cookie d'un an ; une session anonyme n'est jamais prise pour un compte Google
  - [x] **Toi** : installer la v2.2.0 et confirmer ton PIN une dernière fois
  - [x] Étape 2 (base, 12/11/2026) : RLS activée sur `perfs`, `profiles`, `user_settings` (accès seulement aux profils
        rattachés à l'appareil), `pin_hash` et `role` illisibles/non modifiables en direct, plus aucun accès sans session ;
        testée en transaction annulée (accès, refus, admin) puis appliquée
        ⚠ les anciennes versions de l'app (sans session anonyme, < v2.2.0) ne fonctionnent plus : mettre à jour
  - [x] Étape 3 (v2.11.0, 18/11) : « Associer mon compte Google » (Réglages → Sécurité). Jeton à usage unique
        (`create_link_token` / `redeem_link_token`, table `link_tokens`, migration testée en transaction annulée puis
        appliquée) : le compte Google reçoit les profils du téléphone, existant ou non. Ailleurs : « Se connecter avec
        Google » (écran des profils, site web) → profils associés sans PIN
  - [ ] **Toi** : associer ton compte Google sur le téléphone, puis tester « Se connecter avec Google » sur le site
- [x] `user_settings.user_id` pointe sur `auth.users` : les profils « Dilbert 🐶 » et « Profil 3 » ne peuvent pas
      enregistrer de réglages (violation de clé étrangère). → Faire pointer la clé sur `profiles(id)`
      → clé retirée le 24/11, puis pointée sur `profiles(id)` le 16/12 (`20261216110552_reglages_profils_categories`)
- [x] Harmoniser les catégories en base (`Force isométrique `, `Gainage`, `Force Iso`) : migration SQL
      → même fichier que ci-dessus : `Force isométrique ` (1 série) → `Force Iso` ; `Gainage` gardé (abdos tenus
      en secondes, distincts des abdos en reps) — appliqué le 16/12
- [x] Hachage du PIN : `strip()` aussi à la vérification côté web, comme à l'enregistrement et dans Flutter
- [x] `SETUP.md` réécrit avec le schéma réel de production (3 tables, toutes les colonnes)

## Phase 4 — Parité fonctionnelle Flutter ↔ web

Pages et fonctions présentes sur le web, absentes ou simplifiées dans Flutter :

- [~] **Saisie planche** multi-séries (S1 à S5) avec variante, forme, élastique et tension par série — **abandonné (20/11)** : la saisie série par série (chrono, enchaînement) convient mieux
- [x] **Saisie lestée** : champ « Lest (kg) » pour les séries en reps (enregistré dans `charge`)
- [x] **Saisie** : options planche ouvertes automatiquement pour « Planche » ; bug du champ Exercice corrigé (curseur qui sautait)
- [x] **Saisie** : carte « Séance précédente » — un appui pré-remplit l'exercice avec la série suivante telle que faite la dernière fois (valeur, lest, options planche) ; après chaque enregistrement, la série suivante s'enchaîne
- [x] **Connexion** : profil mémorisé sur le téléphone (comme le cookie d'un an du web) — plus de liste ni de PIN à chaque ouverture ; PIN redemandé seulement après « Changer de profil »
- [x] **Stats planche** : sélecteur Effort (par défaut) / Temps
- [ ] **Saisie** : panneau « stats du jour et prochaine séance » (KPI)
- [x] **Stats** : une valeur par séance, choix de période (30 j / 3 mois / 6 mois / tout), badge progression / plateau / régression (port testé de `detect_plateau`)
- [x] **Stats** : effort pondéré pour la planche, tonnage (`performance × charge`) ou volume pour les reps
- [x] **Repos** : analyse de la récupération dans l'écran Calendrier (repos moyen / habituel / plus long, prochaine séance conseillée, dernières reprises) — port testé de `suggest_next_session`
- [x] **Records** : record planche basé sur l'effort pondéré, puis le temps ; autres exercices départagés par le lest
- [x] **Paramètres** : écran « Calibration planche » (variantes, formes, élastiques, tensions), partagé avec le web, + recalcul des efforts
- [x] **Paramètres** : gestion des profils (créer, renommer, supprimer sauf le profil actif)
- [x] **Paramètres** : renommer un exercice dans tout l'historique (avec confirmation si fusion)
- [x] Initiales des profils : l'emoji de « Dilbert 🐶 » n'est plus coupé en deux, un double espace ne fait plus planter
- [x] **Calendrier** : tout l'historique est chargé (avant : 6 derniers mois seulement, les mois plus anciens paraissaient vides)
- [~] **Paramètres** : export CSV — version admin (toute la base, PR #23) ; pas d'export par profil
- [x] Rappel d'inactivité (`inactivity_days`) en notification locale (v2.10.0)

## Phase 4 bis — Fonctions perdues (audit du 9 novembre) 🔎

Comparaison ligne à ligne du web (Streamlit) avec Flutter, plus les colonnes de `user_settings`
qui ne sont plus lues par aucun code : elles trahissent des fonctions d'**avant l'historique git**
(le dépôt commence le 14 octobre, déjà en v17/v18). Rien n'a été perdu côté web depuis.

**Demandé**
- [x] Créer un compte (nouveau profil, avec PIN facultatif) depuis l'écran de connexion
- [x] Créer un exercice (nom, unité, catégorie) depuis Saisie (bouton ⊕ à côté du champ Exercice)

**Saisie** (web → absent de Flutter)
- [x] Saisie rapide de plusieurs séries d'un coup : « 12 10 8 », « 12/10/8 » ou « 12+10+8 » (port testé de `parse_reps`)
- [x] Navigation ◀ jour précédent / retour à aujourd'hui (pas de saisie dans le futur)
- [x] Supprimer toute la séance du jour (avec confirmation)
- [x] Par exercice : record en série, moyenne des N dernières séances, écart du jour en % et alerte « Nouveau record » à l'enregistrement
- [x] Catégorie libre par exercice (choisie à la création, reprise de la séance précédente)
- [~] Planche : bloc S1 à S5 avec forme par série et couleur d'intensité — **abandonné (20/11)** : la saisie série par série (chrono, enchaînement) convient mieux
- [~] « Tout sauvegarder » en un appui — remplacé par l'enregistrement carte par carte (v2.6.0)
- [x] Panneau du jour : séries ou effort du jour, séances du mois, reps de la semaine vs semaine précédente (port testé de `compute_period_comparison`)
- [ ] Rappel de prochaine séance dans l'agenda (`.ics`)

**Stats / Records**
- [x] Graphe « séries par catégorie » (v2.12.0 : barres empilées par semaine, par mois sur « Tout »)
- [x] Planche : une courbe par variante (v2.12.0 : option « Par variante », légende masquable)
- [x] Comparer plusieurs exercices sur un même graphe (v2.12.0 : jusqu'à 5, en % du record ou valeurs brutes)
- [x] Records planche par combinaison variante / élastique / tension (couleur d'intensité) ; records muscu = meilleure séance (volume ou tonnage) + meilleure série

**Paramètres**
- [ ] « Inclure la planche » et taille de la moyenne glissante (`include_planche`, `nb_days_avg`)
- [x] Afficher / masquer le champ lest (`enable_charges`) — Réglages, v2.5.2
- [~] Export CSV de l'historique — version admin seulement (PR #23)

**Traces d'avant git (colonnes orphelines de `user_settings`)**
- [ ] Thèmes (`app_theme`, défaut « Abysse ») — **reporté** (décision du 9 novembre : pas prioritaire)
- [x] Rappel après N jours sans séance (`inactivity_days`, défaut 2) — v2.10.0
- [ ] Période de graphe mémorisée (`graph_period`)

**Connexion web à trancher** (lié à la RLS, phase 3)
- [x] Comptes Google : **option d'association** à un profil existant (v2.11.0) (retrouver son profil sur un autre appareil ou sur le web, sans reconnexion à chaque ouverture) — à faire avec la RLS, en attente de validation

## Demandes du 9 novembre (v2.3.0)

- [x] Stats : « Planche » sélectionnée par défaut dans le menu
- [x] Records : filtre Tout / Planche / Musculation + recherche (exercice, ou variante / élastique / tension)
- [x] Saisie : la séance précédente est remise directement (formulaire pré-rempli avec le premier exercice pas
      encore fait), enchaînement automatique sur l'exercice suivant quand ses séries sont faites
- [x] Saisie : liste « Récents » des anciens exercices, du plus récent au plus ancien ; un appui reprend la dernière
      fois où l'exercice a été fait (aussi pour l'autocomplétion)
- [x] **Toi** : v2.3.0 installée et validée sur le téléphone (« ça marche »)
- [x] Mise à jour intégrée (v2.4.0) : Paramètres → « Mises à jour » vérifie la dernière Release GitHub, télécharge
      l'APK et ouvre l'installeur Android ; nouvelle version signalée au démarrage
- [x] CI : build d'APK de test sur chaque PR (le code Android natif est validé avant fusion)
- [x] Récupération (Calendrier) : filtre de période 30 j / 3 mois / 6 mois / Tout (v2.4.1)
- [x] **Toi** : mise à jour intégrée testée sur le téléphone (v2.4.0 → v2.4.1) : ça marche
- [x] Onglet **Modèle** (v2.5.0) — la « vision d'ensemble » de l'ancien Excel : coefficients modifiables, grille
      variante × forme recalculée en direct, détail du calcul d'une case, impact sur l'historique (meilleur effort par
      variante avant / après) ; « Appliquer partout » enregistre et recalcule toutes les séries, les autres onglets se
      rafraîchissent
- [x] Générateur des formes (v2.5.1) : base × multiplicateur^rang, comme l'ancien Excel (34 × 1,4 → 34 · 47,6 ·
      66,64 · 93,296, retrouvé automatiquement à partir des valeurs actuelles)
- [x] Contraste des puces « Récents » : texte blanc sur gris clair (1,1:1) → texte foncé (≥ 4,5:1), testé
- [x] Onglet Modèle : la section ouverte se repliait (et le clavier se fermait) au premier chiffre tapé ; champs
      arrondis à l'affichage (66,6 au lieu de 66,64)
- [x] Autres générateurs de l'ancien Excel : aucun — variantes construites pas à pas depuis Fibonacci, élastiques =
      kg des élastiques du commerce (repères affichés dans l'onglet Modèle)
- [x] Champ « Lest (kg) » désactivable dans les Réglages (colonne `enable_charges`, respectée aussi par le web) (v2.5.2)
- [x] Petites cartes d'exercices sous la carte de saisie principale (v2.6.0) : une par exercice de la séance reprise
      (hors planche), champ vide avec la dernière fois en gris dedans, date et record en gris dessous, « 12/10/8 »,
      réenregistrer remplace les séries du jour ; « + Ajouter un exercice » (récents ou nouveau)
- [x] Réglages : section « Mises à jour » remontée avant « Entraînement » (v2.6.1)

## Phase 5 — Qualité et robustesse

- [x] Tests Flutter : `calculerEffort` donne les mêmes résultats que `data.py`, et `Perf.fromJson` est testé sur des lignes réelles (`flutter/test/`, 53 tests)
- [x] CI : `flutter analyze` + `flutter test` sur chaque PR, et pas seulement à la publication (`ci.yml`)
- [x] CI : `pytest test_data.py` sur chaque PR (28 tests)
- [x] Script de sauvegarde quotidienne vers le NAS (`backup/`) : copie complète restaurable + CSV des perfs, 60 jours
      (testé sur une base locale : mot de passe à caractères spéciaux, rotation, restauration, échec)
- [x] Script Google Apps Script : CSV quotidiens dans Drive « Sysiphe sauvegardes », 60 jours (`backup/google-drive`)
- [ ] Installer la sauvegarde Drive (toi, sur ordi : clé `service_role` + script, `backup/README.md` option A)
- [ ] (facultatif) Installer la sauvegarde NAS (`backup/README.md` option B)
- [ ] Vérifier la 1re sauvegarde réelle (fichiers du jour dans Drive)
- [x] Mode hors ligne Flutter : cache local et saisie différée, synchronisée au retour du réseau (v2.17.0)
- [x] Numéro de version affiché dans l'app (bas de l'écran Paramètres, ex. `2.1.0+7`)
- [x] Version incrémentée à chaque build (`versionCode` = numéro du run CI) et notes de version générées depuis les PR → passage en **v2.1.0**

## Phase 6 — Plus tard / à décider

- [x] Garder Streamlit à long terme, ou tout migrer dans Flutter ? → gardé en consultation seule (17/11),
      puis **mis de côté** (16/12, `docs/SITE_WEB_ARRET.md`)
- [ ] **Toi** : laisser le site en ligne tel quel ou l'éteindre (`docs/SITE_WEB_ARRET.md`)
- [ ] Icône définitive de l'app Flutter

## Audit du 17 novembre 2026

- [x] PR #32 et #33 (même correctif « existe déjà ») : #33 fusionnée, #32 fermée ; comparaison sans accents reprise
- [x] Version bloquée à 2.6.1 depuis le 10/11 (13 PR publiées sous le même tag) → **v2.7.0** ; la CI refuse
      désormais une PR qui modifie l'app sans augmenter `version:`
- [x] Migrations : fichiers renommés à la version de production, 5 migrations absentes du dépôt ajoutées
      (dont `profile_pin_lock` et la création de `profiles.role`)
- [x] README et SETUP à jour (RLS, rôles, assistables, minuteur, sauvegardes, CI)
- [ ] **Toi** (Claude n'a pas le droit de supprimer des branches) : GitHub → Settings → General → cocher
      « Automatically delete head branches », puis supprimer les 15 branches de la page Branches sauf `main`.
      Rien n'est perdu : tout est fusionné ou repris (vérifié le 17/11 ; seul le message de blocage PIN de
      `feat/saisie-pct` manquait, repris dans la v2.7.0)
- [x] Appliquer `supabase/a_appliquer/20261117_reglages_profils_categories.sql` — appliqué par Claude le 16/12
- [x] Site web en **consultation seule** (décision du 17/11) : page Saisie retirée, réglages en lecture,
      création de profil / de compte retirée, toute écriture refusée dans `supabase_io.py` (`LECTURE_SEULE`)
- [x] Renommage en **Thésée** : noms affichés (app, site, Release, export, sauvegardes) et README réécrit en page
      de présentation. Identifiants techniques gardés (`com.sysiphe.app`, alias de signature, paquet Dart)
      pour que les mises à jour s'installent par-dessus l'app existante
- [x] **Annulé** (v2.9.0, 17/11) : le nom redevient **Sysiphe** partout (app, site, Release `sysiphe.apk`, export,
      sauvegardes, README). Les mises à jour depuis la v2.8.0 « Thésée » s'installent normalement (mêmes identifiants
      techniques) ; les anciens exports `thesee-export-*` sont toujours nettoyés
- [x] Découper `saisie_screen.dart` (v2.9.1) : 1 884 → 1 115 lignes ; composants dans `lib/widgets/saisie/`,
      repos dans `RestTimer`, calculs d'effort dans `EffortSettings`, dialogues partagés ; aucun changement visible

## Phase 7 — Retours de saisie (novembre 2026)

- [x] % de progression vs moyenne des 5 dernières séances, **à série égale** (planche : en points d'effort)
- [x] Plus de changement d'exercice automatique ; séries ajoutées à la suite depuis les cartes
- [x] Séries enregistrées corrigeables d'un appui ; autosave 3 s ; exercices faits en bleu dans le slider
- [x] Cartes : une par exercice, exercice ouvert non répété, terminés en bas ; options planche masquées hors planche
- [x] Exercices **assistables** (réglage dans « Profils et exercices ») : élastique, tension, écartement des mains
      (catégories : serré / standard / large / très large). Effort = `reps × (poids effectif / 100)² × coef_écartement^1,2`
      avec `poids effectif = poids + lest − force élastique × ratio de tension` (même logique que la planche).
      Colonnes ajoutées : `perfs.ecartement`, `user_settings.assistable_exercises`, `user_settings.ecartements_config`.
- [x] Rôles admin / user, validation avant modification de l'algo, export de la base, pop-up de mise à jour + maj auto (PR #21)
- [ ] Passkey ; ~~module course GPS~~ (fait en v2.18.0)

### Idée gardée pour plus tard — formule « reps équivalentes » (non retenue)

Alternative étudiée pour les exercices assistables, plus simple à comparer aux reps brutes :
`effort = reps × (poids effectif / poids du corps)^k × coef_écartement`, avec k = 1 par défaut (réglable).
Sans élastique ni lest, l'effort vaut exactement les reps → l'historique reste directement comparable.
Choix actuel : la formule type planche (ci-dessus), jugée plus cohérente avec le reste de l'app.

## Demande du 17 novembre — chrono des exercices en secondes (v2.9.0)

- [x] Mode **objectif** : décompte jusqu'à zéro (30 s, 45 s, 1:00, 1:30, 2:00 ou temps personnalisé), barre de
      progression, tics sur les 3 dernières secondes, triple vibration à zéro, puis dépassement affiché en « +0:05 » ;
      Arrêter renvoie toujours le temps total
- [x] Objectif mémorisé **par exercice** (la planche et le gainage gardent chacun le leur) ; « Libre » = chrono classique
- [x] « Départ dans » : temps personnalisé en plus de Sans / 5 / 10 / 15 s (saisie « 20 », « 1:30 » ou « 2m »)
- [x] Écran éteint ou autre app avant l'objectif : notification programmée à l'heure de fin
- [x] **Bips** sur les 3 dernières secondes de la préparation et de l'objectif, au départ et à l'objectif atteint
      (la musique est juste baissée le temps du bip) ; bouton 🔊 pour les couper, choix mémorisé
- [x] **Écran toujours allumé** pendant la préparation et la série
- [x] **Plein écran** (bouton ⛶ pendant la série) : temps en très gros chiffres, barre d'objectif, gros bouton
      Arrêter ; le dernier choix est repris à la série suivante, « réduire » ou retour pour revenir en petit
- [ ] **Toi** : tester la v2.9.0 sur le téléphone (son, écran allumé, plein écran)

## Prochains axes (décidés le 17/11)

- [x] Découpage de la saisie (v2.9.1)
- [x] Rappels (v2.10.0) : « Séance conseillée aujourd'hui » le jour donné par le repos habituel, et « Ça fait N jours
      sans séance » après `inactivity_days` jours (défaut 2, partagé avec le web), à l'heure choisie (défaut 18 h).
      Reprogrammés à chaque chargement de l'historique (ouverture, série enregistrée / supprimée), gardés après un
      redémarrage. Réglages → Rappels. Le minuteur, le repos et le chrono n'effacent plus que leurs propres notifications
- [ ] **Toi** : Réglages → Rappels, régler l'heure juste après l'heure actuelle pour voir arriver un rappel
- [x] Associer un compte Google : profils retrouvés sur un autre téléphone ou sur le web sans PIN (v2.11.0)

## Session de rattrapage — site web (mis de côté le 18/11, priorité à l'app)

> **Abandonnée le 16/12** : site mis de côté officiellement (`docs/SITE_WEB_ARRET.md`).

- [~] « Se connecter avec Google » sur le site demande encore le PIN. Piste : à l'ouverture, le site présélectionne le
      profil le plus récent et affiche directement l'écran PIN, qui masque le bouton Google (`auth.py`, repli « b »
      avant l'étape « a bis »)
- [~] Rouvrir la **saisie** sur le site (en consultation seule depuis le 17/11, ce qui le rend peu utile pour toi)

## Revue de code (16/12, v2.32.1)

Détail et suite du plan : [`docs/REVUE_CODE.md`](docs/REVUE_CODE.md).

- [x] Revue de code documentée : constats par priorité, plan d'action
- [x] Sauvegarde Drive : `courses`, `weight_log`, `app_config` ajoutées ; empreintes de PIN plus copiées dans Drive
- [x] `flutter/pubspec.lock` versionné (builds reproductibles), contrôlé par la vérification de version de la CI
- [x] Dependabot : mises à jour mensuelles des actions GitHub
- [x] Site web mis de côté : défauts connus documentés, non corrigés (`docs/SITE_WEB_ARRET.md`)
- [ ] **Toi** : recopier `backup/google-drive/Code.gs` dans Apps Script, lancer `sauvegarder()`, vérifier les 7
      fichiers dans Drive ; supprimer (ou laisser purger sous 60 jours) les anciens `profiles-….csv`, qui
      contiennent encore les empreintes de PIN
- [x] Base Supabase (appliqué par Claude, testé avant en transaction annulée) : clé `user_settings → profiles`,
      catégorie `Force isométrique ` → `Force Iso`, PIN en **bcrypt** (empreintes converties, aucun PIN à
      ressaisir), `log_weight_change()` plus appelable en RPC
- [x] App v2.33.0 : replis de transition supprimés (dépendance `crypto` retirée), journal des erreurs
      (Réglages → Mode d'emploi), plus aucun `catch` vide
- [x] CI : actions épinglées par SHA, secrets par `env:`, keystore effacé même en cas d'échec, couverture des tests
- [ ] **Toi** : après la fusion, vérifier que la publication de la v2.33.0 passe (workflow modifié), installer la
      mise à jour et confirmer qu'un PIN est toujours accepté (changer de profil puis revenir)
- [x] App v2.34.0 (« Au fil de l'eau ») : analyse stricte sans remarque (CI bloquante), `SupabaseService` découpé en
      dépôts, tests de la file hors ligne contre un faux serveur (dont « réponse perdue → pas de doublon »), écran
      clair si la configuration manque, export CSV sans formules
- [ ] Sortir l'état du Chrono puis de la Saisie dans des contrôleurs testables (M4, 2ᵉ partie, reporté)

## Module Course GPS (24/11, v2.18.0)

- [x] **Deux APK** dans chaque Release : `sysiphe.apk` (sans course ni localisation) et `sysiphe-course.apk` (module
      Course). Même app (même identifiant, même signature) : Réglages → Application → « Activer le module Course »
      installe l'autre version, les données restent ; les mises à jour gardent la version installée. Variantes Android
      `standard` / `course` ; la CI vérifie que la version standard ne demande jamais la localisation
- [x] Onglet **Course** (version course) : objectif libre / distance / durée, pause automatique (feu rouge), suivi GPS
      écran éteint (notification « Course en cours »), carte OpenStreetMap avec le tracé, annonce vocale à chaque km
      (réglage son du chrono), « Objectif atteint », Terminer par appui long, résumé puis Enregistrer / Supprimer
- [x] Historique des courses (carte, temps par km) ; **Records** → Course (1 km, 5 km, 10 km, plus longue) ;
      **Stats** → Course (distance par semaine, allure) ; **Calendrier** : jours de course marqués 🏃
- [x] Hors ligne : une course faite sans réseau part toute seule plus tard (même file d'attente que les séries)
- [ ] **Toi** : appliquer `supabase/migrations/20261124090000_courses.sql`, puis Réglages → Application → « Activer
      le module Course », et faire une petite course écran éteint

## Correctifs (24/11, v2.18.1)

- [x] Réglages d'un profil autre que le premier refusés (« violates foreign key constraint user_settings_user_id_fkey ») :
      la clé vers `auth.users` (ancien fonctionnement) est retirée — migration `20261124120000_user_settings_sans_auth.sql`
- [x] Saisie : champ « Lest (kg) » des cartes d'exercice aligné sur le champ de valeur
- [x] **Modèle** de la planche réservé à l'admin (onglet et lien) ; les autres profils règlent seulement leur poids
      (Réglages → Entraînement), qui recalcule maintenant leurs efforts de planche
- [ ] **Toi** : appliquer la migration (SQL Editor)

## Paramètres en fichier, envoi par l'admin (24/11, v2.19.0)

- [x] Réglages → Application → **Exporter mes paramètres** : un fichier texte `.json` lisible (poids, planche, lest,
      intensité, coefficients, assistables, repos, chrono, rappels, minuteur, course), partagé ; **Importer des
      paramètres** : coller le texte, résumé de ce qui change, confirmation (efforts recalculés si besoin)
- [x] Admin → **Envoyer à un profil** : paramètres (fichier collé ou « Mes paramètres ») et/ou **message de
      présentation**. Réglages du profil appliqués tout de suite (RPC `admin_push_settings`, admin vérifié par le
      serveur), ceux du téléphone et le recalcul à sa prochaine ouverture ; message affiché une fois
- [x] Release : GitHub liste les APK par ordre alphabétique, et les versions ≤ 2.17 prennent le premier
      (« sysiphe-course.apk » !). Une copie standard « sysiphe-basique.apk » est publiée en tête
- [x] Migration `20261124180000_admin_push_reglages.sql` appliquée (vérifiée)
- [x] Réglages → Exercices : **plusieurs catégories d'un coup** (☑ en haut ou appui long, « Tout », puis « Changer la
      catégorie »)
- [x] **Modèle** de la planche retiré de la barre du bas : Réglages → « Modèle de la planche » (admin, planche activée)
- [x] Photos de profil : voir v2.20.0

## Avatars des profils (24/11, v2.20.0)

- [x] Réglages → appui sur le rond du profil : **lettres** (8 couleurs, défaut = bleu d'avant), **images prédéfinies**
      (32 emoji : animaux, sports, symboles) ou **photo** (galerie ou appareil photo, réduite à 256 px, ~15 Ko)
- [x] Affiché sur l'écran de choix du profil, dans Réglages et Compte et sécurité ; gardé sur le téléphone (hors ligne)
- [x] Base : `profiles.avatar` (jsonb, taille limitée), modifiable par les appareils du profil ; `list_profiles` le renvoie
- [ ] **Toi** : migration `20261124210000_profiles_avatar.sql`

## Nouveautés, mode d'emploi, module Course en un appui (24/11, v2.21.0)

- [x] **Quoi de neuf ?** : après chaque mise à jour, une fenêtre résume en langage simple ce qui a changé depuis la
      dernière version vue (une fois) ; tout l'historique dans Réglages → **Nouveautés** (`models/changelog.dart`, à
      compléter à chaque version)
- [x] Réglages → **Mode d'emploi** : saisie, chrono et repos, planche, stats, course, exercices, hors ligne, profil,
      mises à jour (rubriques dépliables)
- [x] Réglages → interrupteur **Module Course (GPS)** : l'activer ou le retirer installe l'autre version (données
      gardées)

## Modèle de la planche commun, planche masquée (24/11, v2.22.0)

- [x] **Modèle unique** : les coefficients (variantes, formes, élastiques, tensions) sont dans `app_config`, réglés par
      l'admin (Réglages → Modèle de la planche → « Appliquer à tous », RPC `admin_set_config`). Chaque profil garde
      seulement son **poids** ; à l'ouverture, si le modèle a changé, l'app recalcule les efforts du profil. Un fichier
      de paramètres n'emporte plus de coefficients. Modèle de départ = coefficients actuels de l'admin
- [x] Planche **désactivée** : retirée des cartes d'exercices, de la liste « + Ajouter » et de l'autocomplétion
- [ ] **Toi** : migration `20261124230000_modele_partage.sql`

## Minuteur enregistré, notification de repos (27/11, v2.23.0)

- [x] Minuteur (HIIT, Tabata, intervalles) : à la fin ou à l'arrêt, « Enregistrer la séance ? » (nom modifiable) ;
      un cycle = une série en secondes, catégorie Cardio, avec le **repos choisi** (`repos_prevu_s`) et le **repos
      réellement pris** (`repos_s`, phase passée comprise). Hors ligne : même file d'attente que les séries
- [x] Repos / minuteur écran éteint : la notification de fin reste affichée jusqu'au retour dans l'app (elle était
      effacée par l'app elle-même à la fin du décompte)

## Repos le plus efficace (28/11, v2.24.0)

- [x] Calendrier → Récupération : **repos le plus efficace** = jours de repos qui précèdent tes meilleures séances.
      Chaque exercice est comparé à sa propre moyenne (même mesure que les Stats) ; une séance = moyenne de ses
      exercices ; regroupement par repos (0, 1, 2, 3, 4 j et +), au moins 2 séances par repos (`optimalRest`)
- [x] Réglages → Rappels : la « séance conseillée » suit le repos **habituel** (défaut), **optimal** (repli sur
      l'habituel s'il n'est pas calculable) ou **choisi** (0 à 14 jours)

## Chrono : pause, couper une série, dépassement au choix (2/12, v2.25.0)

- [x] **Pause / Reprendre** pendant une série en secondes (petit et plein écran ; la pause ne compte pas)
- [x] Enchaînement : **Couper** termine la série en cours (objectif non atteint), l'enregistre et la suite continue ;
      **✕ Tout arrêter** enregistre la série en cours et arrête l'enchaînement
- [x] **Dépassement de l'objectif** désormais au choix (Réglages → Entraînement, désactivé par défaut) : sinon le chrono
      s'arrête tout seul à l'objectif et enregistre ce temps

## Séries regroupées, infobulle lisible (17/12, v2.39.0)

- [x] Liste du jour : séries identiques consécutives (exercice, valeur, options, effort, repos) sur une carte
      « S1–16 · 16 × 20s », dépliable pour corriger ou supprimer une série
- [x] Séance précédente : résumé compressé « 16 × 20s · 10s · 10 × 20s » (`runLength`)
- [x] Stats : infobulle des courbes en texte blanc avec pastille de couleur ; étiquettes min/max de l'axe Y masquées
      (chevauchement) ; dates des bords gardées dans le graphique

## Repos Auto : fréquence au record (15/12, v2.32.0)

- [x] Record de référence = meilleur des 90 derniers jours (intensité, données, fréquence) — réglable (0 = tout)
- [x] Fréquence : sur les 10 dernières séances de l'exercice (hors aujourd'hui, min. 5), séance « au record » si sa
      meilleure série ≥ 95 % du record à cette date (pas rétroactif) ; part ≥ 40 / 60 / 80 % → repos −15 / −25 / −35 %
      (arrondi à 5 s, jamais sous le minimum) ; pas de réduction après une série coupée
- [x] Raison affichée sous le repos ; réglages dans Admin → Repos conseillé (app_config.rest_advice, sans migration)

## Chrono de la carte = boutons du minuteur (9/12, v2.31.0)

- [x] v2.31.1 : en enchaînement, pas de préparation après le repos (le repos en tient lieu) ; elle reste si aucun repos
      n'a eu lieu

- [x] Pause aussi pendant la préparation et le repos de l'enchaînement (`RestTimer.togglePause`, la pause ne compte
      pas dans le repos mesuré)
- [x] Plein écran : rangée Pause · Passer/Couper/Arrêter · ✕ (Annuler / Tout arrêter / Arrêter l'enchaînement), comme
      le minuteur ; toucher l'écran reprend après une pause

## Poids sans valeur par défaut (4/12, v2.30.2)

- [x] `user_settings.weight` n'a plus de défaut (97) ; points fictifs de 97 kg supprimés du suivi (migration)
- [x] Profil sans poids : la Saisie le demande (« Plus tard » → redemandé après 7 jours) ; Réglages affiche « Poids
      à renseigner » ; l'effort utilise 70 kg en secours tant que rien n'est saisi

## Calendrier : proximité des records (4/12, v2.30.0)

- [x] Couleur d'un jour = moyenne, sur ses exercices, de « meilleure série du jour ÷ record à cette date » (pas
      rétroactif) : < 70 %, 70–85 %, 85–95 %, 95 %+ (bleu nuit)
- [x] Point orange = record battu ce jour-là (record égalé et première séance d'un exercice non comptés)
- [x] Toucher un jour affiche son détail : séries, % des records, records battus
- [x] Jours de course : icône conservée, fond orange clair s'il n'y a pas de série
- [x] v2.30.1 : rien sous le calendrier pour un jour de repos

## Stats : Exercice · Bilan · Suivi du poids (3/12, v2.29.0)

- [x] Comparer et Catégories retirés (catégories rarement renseignées ; variantes de planche déjà dans Exercice → Par
      variante). `CategoryBars`, `setsByCategory`, `normalizeToBest` supprimés
- [x] **Bilan** : séances, séries, exercices de la période (écart avec la période précédente) ; progression par
      exercice (moyenne des ≤ 3 premières séances contre les ≤ 3 dernières, ±3 % = stable), triée ; toucher → Exercice
- [x] « Corps » renommé **Suivi du poids**

## Streak personnalisé (3/12, v2.28.0)

- [x] `computeStreak` : repos moyen (8 dernières semaines, sinon 10 derniers repos ; coupures > 30 j exclues),
      repos permis = moyenne arrondie au-dessus + 1 jour ; streak = séances d'affilée, record, dernier jour
- [x] ~~Saisie : 🔥 N dans la barre~~ → v2.28.1 : pop-up une fois par jour après la première série, et ligne 🔥 dans
      Réglages sous « Changer de profil » (détail au toucher). À partir de 4 jours de séance
- [x] Réglages → Streak : activé par défaut, désactivable **par profil** (UiPrefs `streak_on_<profil>`)
- [x] Réglages → Rappels : « Dernier jour pour ton streak » sous la séance conseillée (remplace celle-ci le même jour)

## Suivi du poids et du corps (3/12, v2.27.0)

- [x] Table `weight_log` remplie par un déclencheur sur `user_settings.weight` : tous les chemins (Réglages, modèle
      de la planche, import, envoi admin, nouvelle pesée) sont couverts. Lecture seule pour les membres
- [x] `user_settings` : `height_cm`, `birth_year`, `sex` (H/F), `activity_level` (null = auto)
- [x] Stats → **Corps** : courbe du poids sur la période, IMC, masse grasse (Deurenberg), calories (Mifflin-St Jeor ×
      activité : auto d'après les jours de séance des 4 dernières semaines, modifiable), poids conseillé (Lorentz
      ramené dans la fourchette IMC 18,5–25, fourchette affichée). Simple note pour les profils musclés

## Repos conseillé « Auto » (3/12, v2.26.0)

- [x] Bandeau de repos : puce **Auto**. Après chaque série : intensité = série ÷ record de l'exercice (planche : effort ;
      série coupée au chrono : ≥ 90 % ; exercice sans record : 75 %) → table 90 %+ 3 min · 75 % 2 min · 60 % 90 s ·
      sinon 1 min ; puis **tes données** (≥ 10 paires de séries avec repos enregistré sur l'exercice, ≥ 3 par tranche de
      30 s) : le plus court repos qui garde ≥ 90 % de la série précédente. Bornes 45 s – 5 min. Raison affichée sous le
      décompte (« série à 92 % de ton record (tes données) »)
- [x] Admin → **Repos conseillé (Auto)** : paliers, part à garder, paires minimales, bornes — `app_config.rest_advice`,
      **communs à tous les profils**

## Catégories des exercices (18/11, v2.13.0)

- [x] Réglages → **Catégories des exercices** : ranger chaque exercice avec ses propres catégories (Planche,
      Handstand…), appliqué à tout son historique ; exercices « mélangés » signalés (ex. Abdos : Gainage / Musculation)
- [x] Création d'un exercice : catégorie **proposée pendant la frappe**, apprise du rangement de l'utilisateur (pas de
      dictionnaire imposé) : le mot le plus caractéristique l'emporte (« Pompe de handstand » → Handstand), à égalité
      le premier du nom (« Planche to handstand » → Planche) ; rien de connu → catégorie par défaut ; toujours modifiable
- [ ] **Toi** : ranger tes exercices actuels (Réglages → Exercices) ; les propositions s'appuient dessus

## Réglages simplifiés (18/11, v2.14.0)

- [x] Écran principal court : en-tête du profil (poids, « Changer de profil ») + 5 entrées avec leur résumé —
      Entraînement, Exercices, Rappels, Compte et sécurité, Application (+ Admin pour un admin). Aucun réglage retiré
- [x] **Exercices** : une seule page (remplace « Profils et exercices », « Catégories » et « Assistables ») ; un appui
      sur un exercice → renommer, catégorie (proposition apprise), assistable
- [x] Correctif : les boîtes « Renommer » et « corriger une série » libéraient leur champ pendant leur fermeture
      (erreur possible) — révélé par les tests
- [ ] **Toi** : parcourir les Réglages ; chaque réglage d'avant doit se retrouver en 2 appuis au plus

## Chrono : enchaînement, annonces vocales, arrêt au toucher (19/11, v2.15.0)

- [x] **Enchaînement** : « Séries : 2 à 5 » (mémorisé par exercice). À chaque arrêt, la série est enregistrée tout de
      suite, le repos démarre, puis la série suivante se relance seule (avec la préparation). « Passer » saute le
      repos, ✕ arrête l'enchaînement. Dans la carte principale et les petites cartes
- [x] **Annonces vocales** (`flutter_tts`) : « Série 2 sur 3 », « Partez », « 10 secondes », « Objectif atteint »,
      chaque minute, « Repos », « Terminé, bravo ». Bouton son à 3 états : voix + bips (défaut) → bips → muet
- [x] **Plein écran** : toucher n'importe où arrête la série (ou passe le repos) ; le repos s'affiche en plein écran
- [x] Correctif (20/11) : deux planches enregistrées en S1 le même jour. Le numéro de série est maintenant relu sur le
      serveur juste avant chaque enregistrement (numéro déjà pris → suivant libre) ; les petites cartes gardent leur
      état (chrono en cours, saisie en attente) quand elles changent d'ordre
- [x] Correctif (20/11) : avec − / +, revenir sur une série déjà faite n'affichait pas sa valeur et permettait d'en
      enregistrer une deuxième. Maintenant sa valeur réapparaît (« S1 déjà faite · modifier la corrige », bouton
      « Corriger S1 ») et l'enregistrement corrige la série au lieu d'en ajouter une ; carte principale et petites cartes
- [x] Supprimer un profil réservé aux admins (20/11) : bouton caché hors admin ; côté base, suppression directe
      retirée, RPC `admin_delete_profile` (admin requis, profil admin non supprimable, séries conservées)
- [ ] **Toi** : appliquer `supabase/migrations/20261120120000_admin_delete_profile.sql` (après le test annulé)
- [ ] **Toi** : essayer une planche en 3 séries, téléphone posé au sol

## Repos, planche par profil, intensité (23/11, v2.16.0)

- [x] **Son de fin de pause** : bips sur les 3 dernières secondes, bip long et « Repos terminé » (réglage son du chrono)
- [x] **Bandeau de repos compact** (une ligne : temps, −15, +15, Passer), juste au-dessus de la carte de saisie
- [x] **Durée de repos réelle** enregistrée avec chaque série (`perfs.repos_s`, `repos_prevu_s`) ; affichée sur la série,
      « repos passé (0:20 / 1:30) » en orange quand il a été raccourci de plus de 10 s
- [ ] Stats « à repos égal » (comparer les séries selon le repos pris), une fois des données collectées
- [x] **Planche activable par profil** (Réglages → Exercices → Planche, `include_planche`) : désactivée = exercice
      ordinaire (ni options, ni effort, ni stats planche, ni onglet Modèle)
- [x] **Modèle de la planche propre à chaque profil** : onglet Modèle ouvert à tout profil dont la planche est activée
      (avant : admins seulement) ; « Appliquer à mes séries »
- [x] **Couleurs d'intensité par profil** (`user_settings.intensity_config`) : automatique ou seuils orange / rouge en
      points ; appliquées aux Records, au Modèle et aux séries du jour
- [ ] **Toi** : appliquer le script SQL (migrations `20261120120000_admin_delete_profile` et
      `20261123120000_repos_intensite`) **avant** d'installer la v2.16

## Mode hors ligne (23/11, v2.17.0)

- [x] Copie locale (séries, réglages) relue sans réseau : Saisie, Stats, Calendrier, Records affichent les dernières
      données connues
- [x] Séries saisies sans réseau gardées sur le téléphone (« Enregistré hors ligne ✓ », icône ☁︎↑), corrigeables et
      supprimables ; envoi automatique au démarrage, au retour dans l'app et toutes les 60 s ; « Réessayer »
- [x] Pas de doublon au renvoi : `perfs.client_id` unique (migration `20261123180000_perfs_client_id`)
- [x] Actions en ligne seulement (profils, Google, réglages, Modèle, renommer…) : « Connexion nécessaire »
- [ ] **Toi** : appliquer la migration `client_id` avant d'installer la v2.17, puis tester en mode avion
