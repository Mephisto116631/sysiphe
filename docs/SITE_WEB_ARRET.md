# Site web Streamlit — mis de côté (16 décembre 2026)

> **Décision du 16/12/2026** : le site web (Streamlit) est **officiellement mis de côté**. Plus aucun
> développement ni correctif n'y est prévu. L'app Android est la seule interface maintenue.
>
> Cette note clôt les travaux sur le site : où il en est, ce qui est connu et volontairement **non corrigé**,
> et comment l'éteindre ou le reprendre.

## Contexte

| Date | Étape |
|------|-------|
| 17/11/2026 | Le site passe en **consultation seule** : saisie, réglages et profils seulement dans l'app |
| 18/11/2026 | Session de rattrapage du site reportée, « priorité à l'app » (`PLAN.md`) |
| 16/12/2026 | La [revue de code](REVUE_CODE.md) relève plusieurs écarts entre le site et l'app ; plutôt que de les corriger, le site est mis de côté |

## État au moment de l'arrêt

- **Code** : `app.py`, `auth.py`, `supabase_io.py`, `data.py`, `ui_stats.py`, `ui_helpers.py`,
  `test_data.py`, `requirements.txt`, `run`. Laissés en place à la racine du dépôt : Streamlit Cloud déploie
  `app.py` depuis la racine, les déplacer casserait le site s'il est encore en ligne.
- **Déploiement** : Streamlit Cloud,
  [sysiphe-voseesdgwwcstfepbdepkh.streamlit.app](https://sysiphe-voseesdgwwcstfepbdepkh.streamlit.app),
  secrets `SUPABASE_URL` / `SUPABASE_KEY` dans Streamlit Cloud.
- **Accès aux données** : lecture seule (`LECTURE_SEULE = True` dans `supabase_io.py`), sauf deux écritures
  techniques : rattachement par PIN (`claim_profile`) et `last_login`. La RLS de la base s'applique : le site
  ne voit que les profils rattachés au navigateur.
- **CI** : le job « Python — tests data.py » de `ci.yml` tourne toujours (28 tests, quelques secondes). Il peut
  être retiré en même temps que le code.

## Défauts connus, non corrigés

Si le site reste en ligne, **ses chiffres ne sont pas fiables**. L'app fait foi.

| Réf. revue | Défaut | Effet visible |
|------------|--------|---------------|
| H1 | Pas de pagination dans `load_data` | Au-delà de 1 000 séries, historique incomplet (lignes manquantes arbitraires) |
| H2 | Effort recalculé à l'affichage, à 0 hors planche, coefficients lus dans `user_settings` au lieu de `app_config` | Efforts différents de l'app ; effort des exercices assistables à 0 |
| M6 | Poids par défaut de 97 kg (supprimé de l'app en v2.30.2) | Efforts calculés avec un poids inventé pour un profil sans poids |
| M7 | Cache `st.cache_data` partagé entre les visiteurs | Pas de fuite constatée ; la déconnexion vide le cache de tous |
| M8 | ~300 lignes de code d'écriture inutilisées | Aucun (code mort) |
| B2, B3, B6 | Typage, dates en UTC, API privée `_storage`, attente fixe de 1,5 s | « Aujourd'hui » décalé entre minuit et 1-2 h ; ouverture lente |
| M2 (partie site) | `requirements.txt` sans versions | Un redéploiement peut casser le site (nouvelle version de Streamlit ou du client Supabase) |
| `PLAN.md` | « Se connecter avec Google » redemande le PIN | Connexion Google peu utile |

Le détail de chaque point (fichier, ligne, correction proposée) est dans [`REVUE_CODE.md`](REVUE_CODE.md), si le
site devait reprendre un jour.

## Ce qui reste à décider (toi)

- [ ] **Laisser le site en ligne tel quel** (avec les défauts ci-dessus) **ou l'éteindre** : Streamlit Cloud →
      l'app → ⋮ → *Delete app*. Rien à changer dans la base.
- [ ] Une fois le site éteint : supprimer de Supabase l'URL de redirection du site
      (*Authentication → URL Configuration*) ; puis, dans le dépôt, déplacer le code du site dans `archive/web/`
      et retirer le job Python de `ci.yml` (une PR, à demander à Claude).

## Reprendre le site

Dans l'ordre : figer `requirements.txt` (M2), paginer `load_data` (H1), afficher `effort_pondere` de la base au
lieu de le recalculer (H2), supprimer le poids par défaut (M6). Ensuite seulement, le reste de la revue.
