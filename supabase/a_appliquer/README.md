# Changements de base à appliquer à la main

En attente (facultatif) : `20261229_muscle_groups.sql` — colonne `muscle_groups` de `user_settings`.
Sans elle, l'onglet Muscles garde les groupes choisis sur chaque appareil ; avec elle, ils suivent le profil.
À coller dans le SQL Editor de Supabase, puis vérifier : `select muscle_groups from user_settings limit 1;`.

Quand un changement de base est préparé sans être appliqué tout de suite, son script `.sql` est déposé ici avec
sa marche à suivre (sauvegarde, SQL Editor, vérification). Une fois appliqué, il est déplacé dans
`supabase/migrations/` avec la version donnée par Supabase.

Historique : `20261117_reglages_profils_categories.sql` a été appliqué le 16/12/2026 →
[`../migrations/20261216110552_reglages_profils_categories.sql`](../migrations/20261216110552_reglages_profils_categories.sql).
