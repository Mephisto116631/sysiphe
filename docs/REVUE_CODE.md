# Revue de code — Sysiphe

> Revue réalisée le 16 décembre 2026 sur `main` @ `feaa2ad` (app v2.32.0).
> Périmètre : app Flutter (`flutter/`), site Streamlit (`*.py`), base Supabase (`supabase/`),
> sauvegardes (`backup/`), CI/CD (`.github/workflows/`). Le dossier `archive/` est hors périmètre.
>
> Chaque constat donne sa **gravité**, l'**endroit** dans le code, la **bonne pratique** concernée et une
> **recommandation**. Le [plan d'action](#plan-daction) en fin de document reprend tout, par priorité, à
> cocher comme dans `PLAN.md`.
>
> **Mise à jour du 16/12/2026** : le site web est **mis de côté** (voir [`SITE_WEB_ARRET.md`](SITE_WEB_ARRET.md)).
> Les constats qui ne concernent que lui restent décrits mais sont marqués **sans suite** ; ceux de la colonne
> « Tout de suite » qui concernent l'app, la base et les sauvegardes sont corrigés (statut sous chaque constat).
> « Ensuite » : fait en v2.33.0. « Au fil de l'eau » : fait en v2.34.0, sauf la sortie de l'état du Chrono et de la
> Saisie (M4, 2ᵉ partie), reportée.

## Sommaire

- [Méthode et mesures](#méthode-et-mesures)
- [Synthèse](#synthèse)
- [Points forts](#points-forts)
- [Constats — priorité haute 🔴](#constats--priorité-haute-)
- [Constats — priorité moyenne 🟠](#constats--priorité-moyenne-)
- [Constats — priorité basse 🟢](#constats--priorité-basse-)
- [Plan d'action](#plan-daction)
- [Annexe : commandes pour refaire les mesures](#annexe--commandes-pour-refaire-les-mesures)

---

## Méthode et mesures

Lecture du code (services, écrans principaux, migrations, workflows), complétée par les outils :

| Outil | Résultat |
|-------|----------|
| `flutter test` (Flutter 3.24.3, comme la CI) | ✅ **297 tests**, tous verts |
| `flutter analyze --no-fatal-infos` | ✅ 0 erreur, 0 avertissement, **14 remarques** (`info`) |
| `pytest test_data.py` | ✅ **28 tests**, tous verts |
| `ruff check` (règles par défaut + `BLE`, `S110`, `RUF013`, `DTZ`) | 26 `except Exception`, 7 `try/except/pass`, 10 `Optional` implicites, 7 dates sans fuseau |
| Recherche ciblée dans `flutter/lib` | 23 blocs `catch` vides (sans commentaire ou avec un simple `//`), 97 usages de `dynamic` |

Taille : ~20 000 lignes de Dart (`lib/`), ~1 600 lignes de Python, 21 migrations SQL.

## Synthèse

Le projet est **sérieux pour un projet personnel** : sécurité de la base pensée (RLS partout, RPC
`security definer` verrouillées, anti force brute), CI qui compile l'APK et vérifie la version, près de 300
tests, documentation à jour et commentaires qui expliquent le *pourquoi*.

Les problèmes importants ne viennent pas de l'app Android mais **de ce qui l'entoure** :

1. **Le site web n'affiche plus les mêmes chiffres que l'app** : historique tronqué à 1 000 séries, effort des
   exercices assistables remis à 0, coefficients du modèle lus au mauvais endroit depuis la v2.22.
2. **La sauvegarde recommandée (Google Drive) oublie des tables** (`courses`, `weight_log`, `app_config`) et
   copie les empreintes de PIN, qui se retrouvent en quelques millisecondes.
3. **Les dépendances ne sont pas figées** (`pubspec.lock` ignoré, `requirements.txt` sans versions) : un build
   d'aujourd'hui n'est pas celui d'hier.

Côté code, le principal frein à l'évolution est la **taille de quelques classes** (`SupabaseService`,
`SaisieScreen`, `Chrono`) et la **couche service non testable** (singletons), alors que c'est elle qui porte
la logique la plus délicate (file d'attente hors ligne).

## Points forts

- **Sécurité de la base** : RLS sur toutes les tables ; les 18 fonctions `security definer` fixent toutes
  `set search_path` ; `revoke … from public, anon` systématique ; hash du PIN et rôle illisibles par les apps ;
  anti force brute par appareil **et** par profil ; jetons de liaison Google à usage unique et stockés hachés.
- **Aucun secret dans le dépôt** : URL et clé publique injectées par `--dart-define` et secrets GitHub ;
  keystore ignoré par `.gitignore` et effacé après signature.
- **CI exemplaire pour la taille du projet** (`ci.yml`) : `analyze` + tests dans les **deux** variantes
  (standard / course), vrai build APK, contrôle que la version standard ne demande pas la localisation,
  refus d'une PR qui ne monte pas `version:`.
- **Hors ligne robuste** : file d'attente idempotente (`upsert … onConflict: 'client_id'`), copie locale,
  pagination des lectures (`_fetchRows`), délais d'expiration réseau (`_timeout`).
- **Logique métier isolée et testée** : `data.py` sans Streamlit, `flutter/lib/models/` sans Flutter ni réseau.
- **Migrations versionnées**, testées en transaction annulée avant application, changements en attente
  séparés dans `supabase/a_appliquer/`.
- **Documentation** : README complet, `PLAN.md` tenu à jour, commentaires qui expliquent les choix
  (« trier sur `created_at` renvoie une 400 », « Supabase plafonne à 1 000 lignes »…).

---

## Constats — priorité haute 🔴

### H1. Site : historique tronqué à 1 000 séries

> **Statut : sans suite** — site mis de côté le 16/12/2026 ([`SITE_WEB_ARRET.md`](SITE_WEB_ARRET.md)).


- **Où** : `supabase_io.py:57` (`load_data`)
- **Constat** : `select("*").eq("user_id", uid).execute()` sans `range()` ni `order()`. Supabase renvoie au
  plus 1 000 lignes : au-delà, le site affiche un historique **incomplet et arbitraire** (pas d'ordre imposé,
  donc pas forcément les plus anciennes qui manquent). Le README le signale lui-même, l'app pagine
  (`_fetchRows`), `recalculate_all_efforts` aussi, mais pas la fonction qui alimente toutes les pages du site.
- **Bonne pratique** : toute lecture d'une collection qui grandit doit être paginée avec un tri stable.
- **Recommandation** : paginer comme `recalculate_all_efforts` (`.order("id").range(...)` en boucle) et
  ajouter un test avec un faux client qui renvoie 1 000 puis 260 lignes.

### H2. Site : l'effort affiché diffère de celui de l'app

> **Statut : sans suite** — site mis de côté le 16/12/2026 ([`SITE_WEB_ARRET.md`](SITE_WEB_ARRET.md)).


- **Où** : `supabase_io.py:89-97` (`load_data`), `supabase_io.py:302-335` (`load_user_settings`)
- **Constat** : le site **recalcule** `effort_pondere` à l'affichage au lieu d'utiliser la valeur en base, et :
  1. le met à **0 pour tout exercice qui n'est pas la planche**, ce qui efface l'effort des exercices
     assistables (tractions avec élastique, écartement…) calculé par l'app (`perf.dart`, `ecartements`) ;
  2. lit les coefficients dans `user_settings` **du profil**, alors que depuis la v2.22.0 le modèle est
     **commun** et stocké dans `app_config` (migration `20261124230000_modele_partage.sql`,
     `SupabaseService` lignes 674-741). Pour tout profil non admin, le site calcule donc avec d'anciens
     coefficients ou les valeurs par défaut.

  Le README affirme pourtant « Le calcul est identique dans `data.py` et `flutter/lib/models/` ».
- **Bonne pratique** : une seule source de vérité pour une donnée calculée ; ne pas dupliquer une règle
  métier sans test qui garantit l'égalité des deux implémentations.
- **Recommandation** :
  - court terme : le site **affiche `effort_pondere` tel qu'il est en base** (l'app le recalcule déjà à chaque
    changement de modèle) et supprime son recalcul ;
  - si le recalcul reste nécessaire : lire `app_config` et porter le calcul des assistables dans `data.py` ;
  - dans tous les cas : un fichier de **cas de référence partagé** (ex. `tests/effort_cases.json` : entrées →
    effort attendu) lu par `test_data.py` **et** par un test Dart, pour que toute divergence casse la CI.

### H3. Sauvegarde Google Drive incomplète

> **Statut : corrigé** (16/12/2026) — `courses`, `weight_log` et `app_config` ajoutées à `TABLES` ; rappel dans `backup/README.md` d'ajouter toute nouvelle table. ⚠️ À recopier dans Apps Script pour prendre effet.


- **Où** : `backup/google-drive/Code.gs:16-21`
- **Constat** : la sauvegarde **recommandée** (le NAS est abandonné d'après `PLAN.md`) ne copie que `perfs`,
  `profiles`, `user_settings` et `profile_members`. Les tables ajoutées depuis ne sont **pas sauvegardées** :
  `courses` (module Course), `weight_log` (suivi du poids), `app_config` (modèle commun de l'effort, conseils
  de repos). Une perte de la base ferait perdre ces données sans recours.
- **Bonne pratique** : une sauvegarde se teste par une restauration ; la liste des tables doit suivre le
  schéma.
- **Recommandation** : ajouter `courses: 'id'`, `weight_log: 'id'`, `app_config: 'key'` à `TABLES` ; ajouter une
  case « mettre à jour `backup/` » dans la procédure de toute migration qui crée une table ; faire une
  restauration à blanc une fois par trimestre (cf. `SETUP.md`).

### H4. Empreintes de PIN faibles, et copiées dans Google Drive

> **Statut : corrigé** (16/12/2026).
> 1. `pin_hash` retiré du CSV `profiles` (`EXCLURE` dans `Code.gs`), conséquence documentée dans `backup/README.md` (PIN à redéfinir après une restauration depuis Drive). Les CSV déjà présents dans Drive contiennent encore l'ancienne empreinte : les supprimer à la main ou attendre leur purge (60 jours).
> 2. Migration `20261216111030_pin_bcrypt` appliquée en production après un test en transaction annulée : `pin_hash` = bcrypt (coût 10, salé) du SHA-256 du PIN. Les 2 empreintes existantes ont été converties tout de suite (bcrypt de l'ancien SHA-256), sans connaître les PIN : aucun PIN à ressaisir, plus aucune empreinte faible en base. `pin_digest` et la nouvelle `pin_matches` ne sont appelables que par les RPC.
> En passant, le linter de sécurité de Supabase a signalé `log_weight_change()` (fonction de déclencheur `security definer`) appelable en RPC par `anon` : droit retiré (`20261216111153_log_weight_change_sans_rpc`).


- **Où** : `supabase/migrations/20261109113027_profile_auth_step1.sql:36-38` (`pin_digest`),
  `backup/google-drive/Code.gs:18` et `:57` (`select=*` sur `profiles`)
- **Constat** : le PIN est haché en **SHA-256 sans sel**. Avec 10⁴ à 10⁶ PIN possibles, n'importe quelle
  empreinte se retrouve en quelques millisecondes. C'est acceptable tant que `pin_hash` reste inaccessible
  (RLS), mais la sauvegarde lit `profiles` avec la clé `service_role` et **écrit `pin_hash` en clair dans un
  CSV de Google Drive**, gardé 60 jours.
- **Bonne pratique** : hacher un secret à faible entropie avec un algorithme lent et salé (bcrypt, scrypt,
  Argon2) ; ne pas exporter de secrets dans des sauvegardes lisibles.
- **Recommandation** :
  1. tout de suite : exclure `pin_hash` de la sauvegarde (`select=` avec la liste explicite des colonnes) ;
  2. ensuite : passer `pin_digest` à `crypt(p_pin, gen_salt('bf'))` (extension `pgcrypto`) et comparer avec
     `crypt(p_pin, pin_hash) = pin_hash`, en migrant à la volée chaque PIN au prochain `claim_profile`
     réussi (les anciennes empreintes font 64 caractères hexadécimaux, faciles à reconnaître).

---

## Constats — priorité moyenne 🟠

### M1. Code de transition mort, dont un contrôle qui laisse passer en cas d'erreur

> **Statut : corrigé dans l'app** (v2.33.0) — replis supprimés (lecture de `pin_hash`, SHA-256 local, création et changement de PIN en direct) ainsi que la dépendance `crypto`. `isMember()` ne répond plus « oui » sans session : il lève une erreur, que l'écran d'accueil traite déjà comme « vérifier à la prochaine ouverture » (pas de PIN redemandé hors ligne). Site : sans suite.

- **Où** : `flutter/lib/services/supabase_service.dart:96-104` (`_hasSession`), `:120-131`, `:140-148`,
  `:156-162`, `:210-221` ; `supabase_io.py:133-158`, `:180-209`, `:220-226`, `:246-253`
- **Constat** : chaque fonction de profil garde un « repli de transition » utilisé quand aucune session ne
  s'ouvre : lecture directe de `pin_hash`, comparaison locale du SHA-256, création de profil en direct.
  Depuis l'étape 2 de la RLS (12/11), ces chemins **ne peuvent plus fonctionner** (`pin_hash` illisible).
  Pire, `isMember()` renvoie **`true`** quand la session échoue (« ne pas redemander le PIN ») : le contrôle
  laisse passer au lieu de bloquer.
- **Bonne pratique** : *fail closed* (en cas de doute, refuser) ; supprimer un code de migration une fois la
  migration terminée (YAGNI).
- **Recommandation** : supprimer tous les replis (et la dépendance `crypto`, commentée « repli de
  transition » dans `pubspec.yaml`) ; `isMember()` renvoie `false` sans session et l'écran affiche une erreur
  réseau.

### M2. Dépendances non figées : builds non reproductibles

> **Statut : corrigé pour l'app** (16/12/2026) — `pubspec.lock` versionné (résolu avec Flutter 3.24.3, celui de la CI), pris en compte par la vérification de version de `ci.yml` (v2.32.1) ; Dependabot activé pour les actions GitHub (`.github/dependabot.yml`). Pas de Dependabot pour les paquets Dart : bloqués sur Flutter 3.24, ses PR échoueraient presque toutes ; à revoir avec la montée de Flutter. `requirements.txt` : sans suite (site mis de côté).


- **Où** : `flutter/.gitignore:6` (`pubspec.lock`), `requirements.txt`, `ci.yml` (`pip install pandas numpy pytest`)
- **Constat** : pour une **application** (pas une bibliothèque), `pubspec.lock` doit être versionné. Sans lui,
  chaque CI résout les **dernières** versions compatibles des 144 paquets (directs et indirects) : la résolution
  du jour fait par exemple apparaître un avertissement de dépréciation (`anonKey` → `publishableKey`,
  `main.dart:30`), et deux builds du même commit à quelques semaines d'écart peuvent différer. Côté Python,
  aucune version n'est fixée alors que le code utilise `width='stretch'`, qui n'existe que dans les
  versions récentes de Streamlit.
- **Bonne pratique** : builds reproductibles ; montée de version volontaire et testée.
- **Recommandation** : retirer `pubspec.lock` du `.gitignore` et le committer ; figer `requirements.txt`
  (`pip freeze` ou `pip-tools`) et utiliser le même fichier en CI ; activer **Dependabot** (pub, pip,
  github-actions) pour proposer les mises à jour en PR.

### M3. Erreurs avalées sans trace

> **Statut : corrigé dans l'app** (v2.33.0) — `lib/services/error_log.dart` : `logError(e, s, 'où')` note l'erreur (console + 50 dernières gardées sur le téléphone), consultable et copiable dans Réglages → Mode d'emploi → Journal des erreurs. Les 23 `catch` vides l'appellent ; les erreurs non attrapées aussi (`FlutterError.onError`, `PlatformDispatcher.onError`). Les `catch` déjà commentés en `/* … */` (bip, vibration : appelés chaque seconde) sont laissés tels quels pour ne pas noyer le journal. Site : sans suite.
>
> *Correction* : la première version de cette revue comptait 50 `catch` vides ; le bon chiffre est 23 (le premier comptage, approximatif, prenait aussi des blocs non vides).

- **Où** : 23 `catch (_) {}` vides dans `flutter/lib` (ex. `update_service.dart:91,103,113,128`,
  `chrono.dart:239,245,261,301`, `settings_screen.dart:58,117`) ; 26 `except Exception` et 7
  `except …: pass` en Python (ex. `auth.py:41-50`, `supabase_io.py:324`, `app.py:108,118`)
- **Constat** : beaucoup sont justifiés (son, vibration, notification « au mieux »), mais aucun ne laisse de
  trace : quand quelque chose casse chez un utilisateur, il n'y a rien pour comprendre. Par ailleurs, le site
  affiche des exceptions brutes à l'écran (`auth.py:225`, `:327`, `supabase_io.py:111,126`…), qui peuvent
  révéler des détails internes.
- **Bonne pratique** : attraper l'exception la plus précise possible ; ne jamais avaler sans journaliser ;
  message clair pour l'utilisateur, détail technique dans les journaux.
- **Recommandation** : une petite fonction `logError(Object e, StackTrace s, {String? where})`
  (`debugPrint` + tampon des 50 dernières erreurs consultable dans Réglages → Aide) appelée dans chaque
  `catch` ; côté Python, `logging.exception(...)` et un message générique dans `st.error`.

### M4. Classes trop grosses, responsabilités mêlées

> **Statut : en partie corrigé** (v2.34.0) — `SupabaseService` découpé en dépôts (`lib/services/repositories/` :
> `ProfileRepository`, `PerfRepository`, `CourseRepository`, `SettingsRepository`), code déplacé tel quel ; le service
> (828 → 133 lignes) garde le client, la session et l'envoi de la file, et s'utilise ainsi :
> `SupabaseService.instance.perfs.savePerfs(…)`. **Reste à faire** : sortir l'état de `Chrono` puis de `SaisieScreen`
> dans des `ChangeNotifier`. Reporté volontairement : l'état du Chrono mêle minuteries, sons, voix, notifications,
> cycle de vie et vue plein écran ; le déplacer sans essai sur téléphone n'est pas sans risque. Méthode prévue :
> d'abord des tests du comportement actuel (démarrer, pause, objectif atteint, enchaînement), puis un
> `ChronoController` sans `BuildContext`, une PR par écran.


- **Où** : `saisie_screen.dart` (1 442 lignes, 33 `setState`), `widgets/chrono.dart` (1 140 lignes),
  `services/supabase_service.dart` (853 lignes), `calendar_screen.dart` (700), `model_screen.dart` (771)
- **Constat** : `SupabaseService` mélange session, profils, avatars, séries, courses, poids, réglages, modèle
  commun, export CSV, cache hors ligne et synchronisation. `SaisieScreen` porte à la fois l'affichage, la
  logique de saisie, l'enregistrement automatique et le repos. Le découpage déjà commencé
  (`widgets/saisie/`, `screens/settings/`) va dans le bon sens.
- **Bonne pratique** : principe de responsabilité unique ; séparer l'état et la logique (contrôleur) de
  l'affichage (widget).
- **Recommandation** : découper `SupabaseService` en dépôts par domaine (`ProfileRepository`,
  `PerfRepository`, `CourseRepository`, `SettingsRepository`) ; sortir l'état de la Saisie et du Chrono dans
  des `ChangeNotifier` (déjà utilisés dans `rest_timer.dart`) testables sans widget. Avancer par petites PR,
  un domaine à la fois, à comportement constant.

### M5. Couche service non testable

> **Statut : corrigé** (v2.34.0) — `SupabaseService(client)` reçoit son client (l'app passe celui de
> `Supabase.initialize`). `test/supabase_sync_test.dart` branche un vrai `SupabaseClient` sur un faux serveur
> PostgREST (`MockClient`) qui applique `on_conflict` / `resolution=ignore-duplicates` comme le vrai : envoi en ligne,
> file hors ligne puis renvoi, **réponse perdue sans doublon**, série en attente supprimée, correction et suppression
> hors ligne, refus du serveur, course hors ligne. Vérifié par mutation : remplacer l'upsert par un insert simple
> fait échouer le test du doublon.


- **Où** : `SupabaseService`, `SyncService`, `OfflineStore` (singletons `X.instance`, `final _db =
  Supabase.instance.client`)
- **Constat** : les 297 tests couvrent bien les modèles et les widgets, mais **aucun** ne couvre
  `SupabaseService` ni l'enchaînement hors ligne → file d'attente → renvoi, qui est la partie la plus risquée
  (perte ou doublon de séries).
- **Bonne pratique** : injection de dépendances ; tester la logique critique, pas seulement la plus simple.
- **Recommandation** : passer le client (ou une interface `PerfApi`) au constructeur, garder `instance` pour
  l'app ; écrire des tests avec un faux client : envoi hors ligne, retour du réseau, double envoi (le
  `client_id` doit éviter le doublon), suppression d'une série encore en attente (`id < 0`).

### M6. Valeurs par défaut divergentes entre l'app et le site

> **Statut : sans suite** — site mis de côté le 16/12/2026 ([`SITE_WEB_ARRET.md`](SITE_WEB_ARRET.md)).


- **Où** : `supabase_io.py:14`, `:319`, `:331` et `app.py:60` (`"weight": 97`)
- **Constat** : la v2.30.2 a supprimé le poids supposé de 97 kg dans l'app (« un profil sans poids se le
  voit demander »), mais le site l'utilise encore, et calcule donc des efforts avec un poids inventé.
  C'est un exemple de plus (avec H2) de règle dupliquée qui dérive.
- **Recommandation** : sans poids connu, le site n'affiche pas d'effort (ou affiche « poids à saisir dans
  l'app ») ; centraliser les constantes partagées (cf. fichier de cas de référence en H2).

### M7. Site : cache de données partagé entre les visiteurs

> **Statut : sans suite** — site mis de côté le 16/12/2026 ([`SITE_WEB_ARRET.md`](SITE_WEB_ARRET.md)).


- **Où** : `supabase_io.py:48` (`@st.cache_data(ttl=60)` sur `load_data`), `app.py:123` (`st.cache_data.clear()`)
- **Constat** : `st.cache_data` est **global au serveur**, pas propre à un navigateur. Les séries d'un profil
  restent 60 s en mémoire et sont resservies à quiconque appelle `load_data` avec le même identifiant, sans
  repasser par la RLS. Aujourd'hui, ce n'est pas exploitable (le site ne fixe `USER_ID` qu'après un contrôle
  de rattachement), mais la sécurité repose alors sur le code Python et non plus sur la base. Et la
  déconnexion d'un visiteur vide le cache de **tous**.
- **Bonne pratique** : défense en profondeur ; ne pas mettre en cache partagé des données protégées par
  utilisateur.
- **Recommandation** : mettre le cache dans `st.session_state` (comme `_profiles_cache`), ou ajouter
  l'identifiant de session Supabase à la clé ; à la déconnexion, `load_data.clear()` plutôt que
  `st.cache_data.clear()`.

### M8. Code mort côté site

> **Statut : sans suite** — site mis de côté le 16/12/2026 ([`SITE_WEB_ARRET.md`](SITE_WEB_ARRET.md)).


- **Où** : `supabase_io.py` (10 fonctions `@ecriture` : `insert_perfs`, `delete_perfs`, `set_pin`,
  `create_profile`, `rename_profile`, `delete_profile`, `update_exercise_name`, `recalculate_all_efforts`,
  `save_user_settings`, plus `verify_pin`) ; `ui_helpers.py` (entier) ; `ui_stats.py:376`
  (`render_stats_tabs`) ; `data.py` : `parse_reps`, `compute_period_comparison`, `build_ics_event`
  (appelées seulement par les tests)
- **Constat** : environ 300 lignes jamais appelées depuis le passage du site en consultation seule. Elles
  brouillent la lecture et donnent l'impression que le site écrit encore.
- **Bonne pratique** : YAGNI ; Git garde l'historique, inutile de garder le code « au cas où ».
- **Recommandation** : supprimer ces fonctions et leurs tests ; garder `LECTURE_SEULE` comme garde-fou
  documenté si une écriture revient un jour.

### M9. CI/CD : quelques durcissements

> **Statut : corrigé** (16/12/2026) — actions épinglées par SHA (commentaire `# vN`, tenues à jour par Dependabot) ; secrets passés par `env:` (dont `--ks-pass env:` pour `apksigner`) ; keystore dans `$RUNNER_TEMP`, effacé par une étape `if: always()` ; `flutter test --coverage` avec résumé dans le récapitulatif du job et `lcov.info` en artefact (30 jours). `ruff` : sans suite (site mis de côté). ⚠️ Le workflow de publication ne tourne qu'après la fusion : sa première exécution est à surveiller.

- **Où** : `.github/workflows/ci.yml`, `.github/workflows/build-flutter.yml`
- **Constats et recommandations** :
  - le job Python ne lance **aucun linter** et ne teste que `data.py` → ajouter `ruff check` (configuré dans
    un `pyproject.toml`) ;
  - actions tierces référencées par étiquette (`subosito/flutter-action@v2`,
    `softprops/action-gh-release@v2`) : une étiquette peut être déplacée → **épingler par SHA** de commit
    (Dependabot sait les mettre à jour) ;
  - secrets injectés directement dans les scripts (`${{ secrets.KEYSTORE_PASSWORD }}`,
    `build-flutter.yml:73-90`) → les passer par `env:` puis `"$KEYSTORE_PASSWORD"`, ce que recommande GitHub ;
  - le keystore écrit dans `/tmp` n'est pas effacé si la signature échoue → `$RUNNER_TEMP` et une étape de
    nettoyage `if: always()` ;
  - pas de mesure de couverture → `flutter test --coverage` (et `pytest --cov`) publiés en artefact, pour
    suivre l'évolution plutôt que viser un chiffre.

---

## Constats — priorité basse 🟢

### B1. Règles d'analyse Dart minimales

> **Statut : corrigé** (v2.34.0) — `strict-casts`, `strict-raw-types`, `unawaited_futures`, `avoid_dynamic_calls`,
> `always_declare_return_types`, `prefer_final_locals`, `prefer_const_*` ; 37 `Future` non attendus traités (`await`
> ou `unawaited(...)` explicite), conversions de types rendues explicites ; `flutter analyze` : 0 remarque. La CI
> lance l'analyse sans `--no-fatal-infos` : elle échoue à la moindre remarque.


- **Où** : `flutter/analysis_options.yaml`, 97 usages de `dynamic`
- **Constat** : seulement `flutter_lints` + 2 règles. Les 14 remarques actuelles sont mineures (constructeurs
  `const`, paramètres renommés `o` au lieu de `other`, `use_build_context_synchronously` dans
  `minuteur_screen.dart:343`).
- **Recommandation** : activer `analyzer: language: strict-casts / strict-raw-types` et les règles
  `unawaited_futures`, `avoid_dynamic_calls`, `always_declare_return_types`, `prefer_final_locals` ;
  corriger les 14 remarques puis passer `flutter analyze` sans `--no-fatal-infos`.

### B2. Python : typage et style

> **Statut : sans suite** — site mis de côté le 16/12/2026 ([`SITE_WEB_ARRET.md`](SITE_WEB_ARRET.md)).


- **Où** : `data.py:31-33`, `supabase_io.py:50-51,116,341-342` (`dict = None` → `dict | None = None`) ;
  imports dans les fonctions (`supabase_io.py:30,110,139,183,221,247,347`) ; mélange de
  `use_container_width=True` (déprécié) et `width='stretch'`
- **Recommandation** : `ruff check --fix` + `ruff format`, un `pyproject.toml` avec la configuration ;
  uniformiser sur `width='stretch'` ; ajouter `mypy` en mode souple.

### B3. Dates sans fuseau horaire côté site

> **Statut : sans suite** — site mis de côté le 16/12/2026 ([`SITE_WEB_ARRET.md`](SITE_WEB_ARRET.md)).


- **Où** : `ui_stats.py:124`, `ui_stats.py:346`, `data.py:206` (`datetime.now()`)
- **Constat** : Streamlit Cloud tourne en UTC. Entre minuit et 1 h (2 h l'été) à Paris, « aujourd'hui » est
  encore la veille : périodes « 7 derniers jours », nom du fichier exporté et « prochaine séance dans N
  jours » sont décalés d'un jour.
- **Recommandation** : `datetime.now(ZoneInfo("Europe/Paris")).date()` via une fonction `aujourdhui()` unique.

### B4. Démarrage de l'app sans contrôle de configuration

> **Statut : corrigé** (v2.34.0) — sans `SUPABASE_URL` ou `SUPABASE_ANON_KEY`, l'app affiche un écran qui nomme la
> valeur manquante au lieu de planter (`ConfigErrorApp`, testé) ; `publishableKey` remplace `anonKey`, déprécié.


- **Où** : `flutter/lib/main.dart:14-31`
- **Constat** : si l'APK est construit sans `--dart-define=SUPABASE_URL=…`, l'app plante au démarrage sans
  message clair.
- **Recommandation** : vérifier que les deux constantes ne sont pas vides et afficher un écran d'erreur
  explicite (ou `assert` en debug).

### B5. Export CSV : formules non neutralisées

> **Statut : corrigé dans l'app** (v2.34.0) — `lib/models/csv.dart` : `csvCell()` préfixe d'une apostrophe le texte
> qui commence par `=`, `+`, `-`, `@`, tabulation ou retour chariot (pas les nombres : `-5` reste un nombre), testé.
> Site : sans suite.


- **Où** : `supabase_service.dart:189-206` (`exportAllPerfsCsv`) ; `ui_stats.py:345` (`to_csv`)
- **Constat** : un nom d'exercice commençant par `=`, `+`, `-` ou `@` est interprété comme une formule
  à l'ouverture dans Excel ou Google Sheets (*CSV injection*). Risque faible ici (profils de confiance).
- **Recommandation** : préfixer ces cellules d'une apostrophe dans la fonction `q()`.

### B6. Site : API privée et attentes fixes

> **Statut : sans suite** — site mis de côté le 16/12/2026 ([`SITE_WEB_ARRET.md`](SITE_WEB_ARRET.md)).


- **Où** : `auth.py:201`, `auth.py:305` (`supabase.auth._storage`) ; `auth.py:125` (`time.sleep(1.5)` à
  chaque nouvelle session), `auth.py:226`
- **Constat** : l'attribut `_storage` est privé et peut disparaître à la prochaine version du client
  Supabase (d'autant que les versions ne sont pas figées, cf. M2). L'attente fixe de 1,5 s ralentit chaque
  ouverture du site.
- **Recommandation** : passer un `storage` personnalisé à `create_client` (option `ClientOptions`) ; remplacer
  l'attente par un test de disponibilité des cookies.

### B7. Petites incohérences

> **Statut : traité** (v2.34.0) — règle de nommage écrite dans le README (« Conventions (app) ») et appliquée aux
> nouveaux fichiers ; date de `PLAN.md` à jour. `last_login` du site : sans suite (site mis de côté). Réduction du
> code (`minifyEnabled`) : **non retenue** — gain de taille modeste, règles ProGuard à tenir pour Supabase, les
> notifications et le TTS, et un risque de plantage seulement visible en release.


- Le site « en consultation seule » écrit `last_login` (`supabase_io.py:162-170`) : à documenter comme
  exception, à côté du PIN, dans le commentaire de `LECTURE_SEULE`.
- Nommage mêlé français / anglais dans un même fichier (`getAllPerfs`, `renameExercice`, `saveCourse`,
  `exportAllPerfsCsv`) : choisir une règle (par exemple : anglais pour le code, français pour le métier et
  l'interface) et l'appliquer aux nouveaux fichiers.
- APK release sans réduction du code (`minifyEnabled false`, `android/app/build.gradle:75`) : optionnel,
  gain de taille au prix de règles ProGuard à maintenir.
- `PLAN.md` indique « Dernière mise à jour : 17 novembre 2026 » alors que des versions plus récentes y sont
  cochées.

---

## Plan d'action

Ordre conseillé : d'abord ce qui touche aux **données** (exactitude, sauvegarde), ensuite l'**outillage** qui
évite les régressions, enfin le **refactoring**. `[~]` = sans suite (comme dans `PLAN.md`).

### Tout de suite (petites PR, risque faible)

- [x] **H4.1** Sauvegarde : exclure `pin_hash` du CSV `profiles`
- [x] **H3** Sauvegarde : ajouter `courses`, `weight_log`, `app_config`
- [ ] **Toi** : recopier `backup/google-drive/Code.gs` dans Apps Script, lancer `sauvegarder()` une fois, vérifier
      les 7 fichiers dans Drive ; supprimer (ou laisser purger) les anciens `profiles-….csv` qui contiennent `pin_hash`
- [~] **H1** Site : paginer `load_data` — sans suite, site mis de côté
- [~] **H2** Site : afficher `effort_pondere` de la base au lieu de le recalculer — sans suite, site mis de côté
- [~] **M6** Site : plus de poids par défaut à 97 kg — sans suite, site mis de côté
- [x] **M2** Committer `pubspec.lock` (v2.32.1), Dependabot pour les actions GitHub ;
      `requirements.txt` sans suite (site mis de côté)

### Ensuite (outillage, sécurité)

- [x] **M1** Supprimer les replis de transition de l'app ; `isMember()` ne dit plus « oui » sans session (v2.33.0)
- [x] **H4.2** PIN en bcrypt (`pgcrypto`) — empreintes converties tout de suite, sans attendre le prochain PIN
- [x] Correctif `a_appliquer` (clé `user_settings → profiles`, catégorie `Force isométrique `) appliqué
- [x] `log_weight_change()` plus appelable en RPC (signalé par le linter Supabase)
- [~] **H2** Fichier de cas de référence de l'effort, lu par les tests Python et Dart — sans suite (plus de
      seconde implémentation à tenir alignée)
- [x] **M9** CI : actions épinglées par SHA, secrets via `env:`, couverture (`ruff` : sans suite)
- [~] **M7** Site : cache des séries par session — sans suite
- [~] **M8** Site : supprimer le code mort — sans suite (le code du site part en bloc dans `archive/` si le
      site est éteint, cf. `SITE_WEB_ARRET.md`)
- [x] **M3** Journal d'erreurs de l'app au lieu des `catch` vides (v2.33.0 ; site : sans suite)
- [~] **B3** Site : dates au fuseau `Europe/Paris` — sans suite

### Au fil de l'eau (refactoring, une PR par domaine)

- [x] **M5** Client injecté dans `SupabaseService` + tests de la file hors ligne contre un faux serveur (v2.34.0)
- [x] **M4** (1/2) Découper `SupabaseService` en dépôts par domaine (v2.34.0)
- [ ] **M4** (2/2) Sortir l'état de `Chrono` puis de `SaisieScreen` dans des `ChangeNotifier` — reporté : d'abord
      des tests du comportement actuel, puis une PR par écran
- [x] **B1** Règles d'analyse strictes, 0 remarque, CI bloquante (v2.34.0)
- [x] **B4, B5, B7** Écran de configuration manquante, CSV sans formules, conventions ; minify non retenu
      (B2, B6 : sans suite, site mis de côté)

---

## Annexe : commandes pour refaire les mesures

```bash
# App (Flutter 3.24.3, comme la CI)
cd flutter
flutter pub get
flutter analyze            # 0 remarque attendue (CI bloquante)
flutter test && flutter test --dart-define=COURSE=true

# Site
pip install -r requirements.txt pytest ruff
python -m pytest test_data.py
ruff check . --exclude archive --select E,F,W,B,BLE,S110,RUF013,DTZ --statistics

# Points précis de la revue
grep -rnE "catch \(_\) \{\}" flutter/lib | wc -l              # catch vides sur une ligne (0 depuis la v2.33.0)
grep -rnw dynamic flutter/lib | wc -l                        # usages de dynamic
```
