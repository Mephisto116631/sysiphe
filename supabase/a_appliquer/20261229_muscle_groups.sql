-- Groupes musculaires choisis par l'utilisateur (exercice -> liste de groupes).
-- Additif et facultatif : sans cette colonne, les choix restent sur l'appareil.
alter table public.user_settings
  add column if not exists muscle_groups jsonb default '{}'::jsonb;
