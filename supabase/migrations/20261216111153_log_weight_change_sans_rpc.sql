-- ═══════════════════════════════════════════════════════════════════════════
-- Signalé par le linter de sécurité Supabase (16/12/2026) : log_weight_change()
-- (security definer) était appelable par anon et authenticated via
-- /rest/v1/rpc/log_weight_change. C'est la fonction du déclencheur
-- user_settings_weight_log : elle n'a pas à être appelable en RPC.
-- Testé en transaction annulée : le déclencheur continue d'écrire dans
-- weight_log après le retrait du droit (Postgres ne vérifie pas EXECUTE au
-- déclenchement).
-- ═══════════════════════════════════════════════════════════════════════════

revoke all on function public.log_weight_change() from public, anon, authenticated;
