-- ═══════════════════════════════════════════════════════════════════════════
-- Poids sans valeur par défaut (v2.30.2).
--
-- user_settings.weight valait 97 par défaut : chaque nouveau profil
-- recevait ce poids sans l'avoir saisi, et le suivi du poids en a fait son
-- premier point (ex. −22 kg fictifs). Désormais vide : l'app le demande.
-- ═══════════════════════════════════════════════════════════════════════════

alter table public.user_settings alter column weight drop default;

-- Premiers points de 97 kg créés au lancement du suivi (3/12) : valeur par
-- défaut, jamais saisie. Le poids actuel de Medhi (91) n'est pas concerné.
delete from public.weight_log w
where w.weight = 97
  and w.at < '2026-12-03 14:00+00'
  and w.user_id <> '9250e548-1d5a-48d1-98c0-5c97089a77d8';

-- Profils restés à 97 sans autre pesée : poids à saisir.
update public.user_settings s set weight = null
where s.weight = 97
  and s.user_id <> '9250e548-1d5a-48d1-98c0-5c97089a77d8'
  and not exists (select 1 from public.weight_log w where w.user_id = s.user_id);
