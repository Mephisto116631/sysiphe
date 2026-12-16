-- ═══════════════════════════════════════════════════════════════════════════
-- Ancien « a_appliquer/20261117_reglages_profils_categories.sql », appliqué le
-- 16/12/2026 après un test en transaction annulée.
--
-- 1) user_settings.user_id : la clé vers auth.users avait été retirée le 24/11
--    (20261124120000_user_settings_sans_auth). Elle pointe maintenant sur
--    profiles(id), avec suppression en cascade. La seule ligne orpheline
--    (ancien compte de connexion de juillet 2026, valeurs par défaut
--    uniquement, inaccessible depuis la RLS) est supprimée.
-- 2) La série 4812 (« Force isométrique  », espace final) passe en « Force Iso ».
--
-- Résultat : FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE ;
-- Cardio 161 · Force Iso 822 · Gainage 143 · Musculation 557.
-- ═══════════════════════════════════════════════════════════════════════════

delete from public.user_settings s
where not exists (select 1 from public.profiles p where p.id = s.user_id);

alter table public.user_settings drop constraint if exists user_settings_user_id_fkey;
alter table public.user_settings
  add constraint user_settings_user_id_fkey
  foreign key (user_id) references public.profiles(id) on delete cascade;

update public.perfs set categorie = 'Force Iso' where categorie = 'Force isométrique ';
