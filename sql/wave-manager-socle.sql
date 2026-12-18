-- =====================================================================
-- La Wave — Wave Manager (jeu de gestion de label), socle
--
-- Un label par membre. Tout se joue côté serveur : le navigateur (le jeu Unity WebGL) ne fait que demander.
--
--   wm_labels              un label par compte : nom, argent du jeu, notoriété. Aucun droit direct :
--                          tout passe par les fonctions ci-dessous (security definer).
--   wm_acces()             vrai si le compte a le droit d'ouvrir le jeu. Pour l'instant : l'équipe seulement.
--                          Pour ouvrir à tous plus tard : remplacer le corps par « select auth.uid() is not null ».
--   wm_etat()              l'état du compte : accès, pseudo, label (ou null s'il n'en a pas encore).
--   wm_creer_label(nom)    crée le label du compte (une seule fois) avec l'argent de départ.
--
-- L'argent du jeu n'a aucun lien avec de l'argent réel, ni avec les WC du site.
-- Sans danger à rejouer.
-- RETRAIT : drop function public.wm_creer_label(text); drop function public.wm_etat(); drop function public.wm_acces();
--           drop table public.wm_labels;
-- =====================================================================

create table if not exists public.wm_labels (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  nom        text not null check (char_length(nom) between 2 and 30),
  argent     bigint not null default 10000 check (argent >= 0),
  notoriete  integer not null default 0 check (notoriete >= 0),
  cree_le    timestamptz not null default now()
);

alter table public.wm_labels enable row level security;
revoke all on public.wm_labels from anon, authenticated;

create or replace function public.wm_acces()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.est_equipe(), false);
$$;

create or replace function public.wm_etat()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
begin
  if v_uid is null then
    return jsonb_build_object('connecte', false, 'acces', false);
  end if;

  if not public.wm_acces() then
    return jsonb_build_object('connecte', true, 'acces', false);
  end if;

  select * into v_label from public.wm_labels where user_id = v_uid;

  return jsonb_build_object(
    'connecte', true,
    'acces', true,
    'pseudo', (select p.pseudo from public.profiles p where p.id = v_uid),
    'label', case when v_label.user_id is null then null else jsonb_build_object(
      'nom', v_label.nom,
      'argent', v_label.argent,
      'notoriete', v_label.notoriete,
      'cree_le', v_label.cree_le
    ) end
  );
end $$;

create or replace function public.wm_creer_label(p_nom text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_nom text := regexp_replace(trim(coalesce(p_nom, '')), '\s+', ' ', 'g');
begin
  if v_uid is null then raise exception 'Connecte-toi pour créer ton label.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  if char_length(v_nom) < 2 or char_length(v_nom) > 30 then
    raise exception 'Le nom du label doit faire entre 2 et 30 caractères.';
  end if;
  if exists (select 1 from public.wm_labels where user_id = v_uid) then
    raise exception 'Tu as déjà un label.';
  end if;
  if exists (select 1 from public.wm_labels where lower(nom) = lower(v_nom)) then
    raise exception 'Ce nom de label est déjà pris.';
  end if;

  insert into public.wm_labels (user_id, nom) values (v_uid, v_nom);
  return public.wm_etat();
end $$;

revoke all on function public.wm_acces()            from public, anon;
revoke all on function public.wm_etat()             from public, anon;
revoke all on function public.wm_creer_label(text)  from public, anon;
grant execute on function public.wm_acces()           to authenticated;
grant execute on function public.wm_etat()            to authenticated;
grant execute on function public.wm_creer_label(text) to authenticated;
