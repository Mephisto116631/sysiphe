-- ═══════════════════════════════════════════════════════════════════════════
-- PIN haché en bcrypt (revue de code H4, 16/12/2026), appliqué après un test en
-- transaction annulée : ancienne empreinte convertie → bon PIN accepté, faux
-- refusé ; nouveau PIN → idem ; sel différent à chaque appel ; anon sans droit.
--
-- Avant : SHA-256 sans sel d'un PIN de 4 à 6 chiffres, retrouvé en quelques
-- millisecondes à partir de l'empreinte.
-- Après : bcrypt(sha256_hex(btrim(pin))), coût 10, salé. Le SHA-256
-- intermédiaire permet de convertir tout de suite les empreintes existantes
-- (qui sont ce SHA-256) sans connaître les PIN : plus aucune empreinte faible.
-- pin_digest (création, changement de PIN) et pin_matches (vérification dans
-- claim_profile) ne sont appelables que par les RPC security definer.
-- create_profile et set_profile_pin, inchangées, utilisent le nouveau pin_digest.
-- ═══════════════════════════════════════════════════════════════════════════


create or replace function public.pin_digest(p_pin text)
returns text
language sql
volatile
set search_path = ''
as $$
    select extensions.crypt(
        encode(sha256(convert_to(btrim(p_pin), 'UTF8')), 'hex'),
        extensions.gen_salt('bf', 10))
$$;

-- true si [p_pin] correspond à [p_hash] ; true aussi pour un profil sans PIN.
create or replace function public.pin_matches(p_pin text, p_hash text)
returns boolean
language sql
stable
set search_path = ''
as $$
    select p_hash is null
        or extensions.crypt(
               encode(sha256(convert_to(btrim(coalesce(p_pin, '')), 'UTF8')), 'hex'),
               p_hash) = p_hash
$$;

-- Utilisées seulement par les RPC security definer (propriétaire postgres).
revoke all on function public.pin_digest(text) from public, anon, authenticated;
revoke all on function public.pin_matches(text, text) from public, anon, authenticated;

create or replace function public.claim_profile(p_profile uuid, p_pin text default null)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
    v_uid  uuid := auth.uid();
    v_hash text;
    v_att  public.pin_attempts;
    v_lock public.profile_pin_lock;
begin
    if v_uid is null then return 'no_session'; end if;
    select pin_hash into v_hash from public.profiles where id = p_profile;
    if not found then return 'bad_pin'; end if;
    select * into v_lock from public.profile_pin_lock where profile_id = p_profile;
    if v_lock.locked_until is not null and v_lock.locked_until > now() then return 'locked'; end if;
    select * into v_att from public.pin_attempts where auth_uid = v_uid and profile_id = p_profile;
    if v_att.locked_until is not null and v_att.locked_until > now() then return 'locked'; end if;
    if not public.pin_matches(p_pin, v_hash) then
        insert into public.pin_attempts (auth_uid, profile_id, failures, locked_until)
        values (v_uid, p_profile, 1, null)
        on conflict (auth_uid, profile_id) do update
           set failures = public.pin_attempts.failures + 1,
               locked_until = case when public.pin_attempts.failures + 1 >= 5 then now() + interval '15 minutes' end;
        insert into public.profile_pin_lock (profile_id, failures)
        values (p_profile, 1)
        on conflict (profile_id) do update
           set failures = case when public.profile_pin_lock.failures + 1 >= 10 then 0
                               else public.profile_pin_lock.failures + 1 end,
               lock_level = case when public.profile_pin_lock.failures + 1 >= 10
                                 then least(public.profile_pin_lock.lock_level + 1, 8)
                                 else public.profile_pin_lock.lock_level end,
               locked_until = case when public.profile_pin_lock.failures + 1 >= 10
                                   then now() + interval '1 hour' * power(2, least(public.profile_pin_lock.lock_level, 7))
                                   else public.profile_pin_lock.locked_until end;
        return 'bad_pin';
    end if;
    delete from public.pin_attempts where auth_uid = v_uid and profile_id = p_profile;
    delete from public.profile_pin_lock where profile_id = p_profile;
    insert into public.profile_members (auth_uid, profile_id) values (v_uid, p_profile) on conflict do nothing;
    update public.profiles set last_login = now() where id = p_profile;
    return 'ok';
end $function$;

-- Empreintes existantes (SHA-256 hexadécimal) → bcrypt de ce SHA-256.
update public.profiles
   set pin_hash = extensions.crypt(pin_hash, extensions.gen_salt('bf', 10))
 where pin_hash is not null
   and pin_hash !~ '^\$2[abxy]\$';
