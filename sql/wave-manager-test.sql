-- Wave Manager : mode test (2026-12-23)
-- Réservé aux comptes inscrits dans wm_testeurs (ajoutés à la main, jamais depuis le jeu) :
-- argent illimité, choix du niveau du label, recommencer à zéro. À relancer sans risque.
-- Autoriser un compte : insert into public.wm_testeurs (user_id) values ('<id du compte>');
-- RETRAIT : drop trigger wm_argent_illimite on public.wm_labels; drop function public.wm_argent_illimite();
--           drop function public.wm_test(text, integer); drop table public.wm_testeurs;

create table if not exists public.wm_testeurs (
  user_id      uuid primary key references auth.users(id) on delete cascade,
  illimite     boolean not null default false,
  argent_avant bigint                                -- rendu quand l'argent illimité est coupé
);
alter table public.wm_testeurs enable row level security;
revoke all on public.wm_testeurs from anon, authenticated;

-- tant que l'option est active, chaque dépense est aussitôt compensée
create or replace function public.wm_argent_illimite()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from public.wm_testeurs t where t.user_id = new.user_id and t.illimite) then
    new.argent := 999999999;
  end if;
  return new;
end $$;
drop trigger if exists wm_argent_illimite on public.wm_labels;
create trigger wm_argent_illimite before insert or update on public.wm_labels for each row execute function public.wm_argent_illimite();

create or replace function public.wm_test(p_action text, p_valeur integer default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_t public.wm_testeurs%rowtype;
  v_label public.wm_labels%rowtype;
begin
  if v_uid is null then raise exception 'Connecte-toi pour jouer.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  select * into v_t from public.wm_testeurs where user_id = v_uid for update;
  if not found then
    if p_action = 'etat' then return jsonb_build_object('autorise', false); end if;
    raise exception 'Le mode test n''est pas ouvert à ton compte.';
  end if;
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;

  if p_action = 'argent' then
    if coalesce(p_valeur, 0) = 1 then
      if not v_t.illimite then
        update public.wm_testeurs set illimite = true, argent_avant = v_label.argent where user_id = v_uid;
      end if;
      update public.wm_labels set argent = argent where user_id = v_uid;
    elsif v_t.illimite then
      update public.wm_testeurs set illimite = false, argent_avant = null where user_id = v_uid;
      update public.wm_labels set argent = coalesce(v_t.argent_avant, 10000) where user_id = v_uid;
    end if;

  elsif p_action = 'niveau' then
    if p_valeur is null or p_valeur < 1 or p_valeur > 6 then raise exception 'Niveau inconnu.'; end if;
    update public.wm_labels set studio = p_valeur where user_id = v_uid;

  elsif p_action = 'recommencer' then            -- le nom du label, le personnage et les tenues restent
    update public.wm_encheres set meneur = null, nb_mises = 0 where meneur = v_uid;
    delete from public.wm_projets where user_id = v_uid;
    delete from public.wm_contrats where user_id = v_uid;
    delete from public.wm_observations where user_id = v_uid;
    delete from public.wm_suivis where user_id = v_uid;
    delete from public.wm_staff where user_id = v_uid;
    delete from public.wm_finances where user_id = v_uid;
    delete from public.wm_messages where user_id = v_uid;
    delete from public.wm_evenements where user_id = v_uid;
    delete from public.wm_objectifs_faits where user_id = v_uid;
    update public.wm_testeurs set argent_avant = case when illimite then 10000 end where user_id = v_uid;
    update public.wm_labels set argent = 10000, notoriete = 0, notor_frac = 0, gain_total = 0, studio = 1, maj_le = now(), vu_le = now(), cree_le = now() where user_id = v_uid;

  elsif p_action is distinct from 'etat' then
    raise exception 'Action inconnue.';
  end if;

  select * into v_t from public.wm_testeurs where user_id = v_uid;
  select * into v_label from public.wm_labels where user_id = v_uid;
  return jsonb_build_object('autorise', true, 'illimite', v_t.illimite, 'argent', v_label.argent, 'studio', v_label.studio);
end $$;

revoke all on function public.wm_argent_illimite() from public, anon, authenticated;
revoke all on function public.wm_test(text, integer) from public, anon;
grant execute on function public.wm_test(text, integer) to authenticated;
