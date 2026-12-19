-- =====================================================================
-- La Wave — Wave Manager : le personnage du joueur
--
-- Chaque joueur crée son personnage (sexe, carnation, visage, cheveux, tenue…) avant son label.
-- Le jeu (Unity WebGL) envoie l'apparence en JSON ; le serveur la VALIDE contre le catalogue
-- (identifiants connus, couleurs « #rrggbb », curseurs entre -1 et 1) et n'enregistre que ce qui est valide.
--
--   wm_personnages           une ligne par compte : l'apparence (jsonb). Aucun droit direct.
--   wm_perso_valider(json)   interne : vérifie et normalise une apparence (refuse avec un message sinon).
--   wm_perso_enregistrer()   enregistre (ou remplace) l'apparence du compte, renvoie wm_etat().
--   wm_etat()                étendu : ajoute « a_perso » (booléen) et « perso » (l'apparence, ou null).
--
-- Le catalogue ci-dessous est généré depuis outils/personnages/wm/catalogue.py : à garder identique.
-- À passer APRÈS wave-manager-socle.sql. Sans danger à rejouer.
-- RETRAIT : remettre wm_etat() de wave-manager-socle.sql ;
--           drop function public.wm_perso_enregistrer(jsonb); drop function public.wm_perso_valider(jsonb);
--           drop function public.wm_perso_hex(text); drop table public.wm_personnages;
-- =====================================================================

create table if not exists public.wm_personnages (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  apparence  jsonb not null,
  maj        timestamptz not null default now()
);

alter table public.wm_personnages enable row level security;
revoke all on public.wm_personnages from anon, authenticated;

create or replace function public.wm_perso_hex(p text)
returns boolean
language sql
immutable
set search_path = public
as $$
  select coalesce(p ~ '^#[0-9a-fA-F]{6}$', false);
$$;

create or replace function public.wm_perso_valider(p jsonb)
returns jsonb
language plpgsql
immutable
set search_path = public
as $$
declare
  c_curseurs constant text[] := array['visage_ovale', 'visage_rond', 'visage_carre', 'visage_triangle', 'visage_joufflu', 'visage_age', 'front_hauteur', 'front_bombe', 'joues_pommettes', 'joues_volume', 'menton_largeur', 'menton_hauteur', 'menton_avance', 'machoire', 'menton_fossette', 'yeux_taille', 'yeux_ouverture', 'yeux_position', 'yeux_ecart', 'yeux_inclinaison', 'yeux_pli', 'yeux_cernes', 'yeux_enfonces', 'nez_largeur', 'nez_hauteur', 'nez_saillie', 'nez_pointe', 'nez_bosse', 'nez_narines', 'nez_ailes', 'nez_base', 'nez_courbe', 'bouche_largeur', 'bouche_hauteur', 'bouche_saillie', 'bouche_position', 'bouche_sourire', 'levre_haut', 'levre_bas', 'levre_volume', 'bouche_arc', 'oreilles_taille', 'oreilles_decollees', 'oreilles_lobe', 'oreilles_hauteur', 'oreilles_pointues'];
  c_sourcils constant text[] := array['eyebrow001', 'eyebrow002', 'eyebrow003', 'eyebrow004', 'eyebrow005', 'eyebrow006', 'eyebrow007', 'eyebrow008', 'eyebrow009', 'eyebrow010', 'eyebrow011', 'eyebrow012'];
  c_cils constant text[] := array['eyelashes01', 'eyelashes02', 'eyelashes03', 'eyelashes04'];
  c_yeux constant text[] := array['brown', 'brownlight', 'green', 'bluegreen', 'blue', 'lightblue', 'deepblue', 'grey', 'ice'];
  c_cheveux constant text[] := array['', 'short01', 'short02', 'short03', 'short04', 'bob01', 'bob02', 'long01', 'ponytail01', 'braid01', 'afro01'];
  c_tenues_h constant text[] := array['male_casualsuit01', 'male_casualsuit02', 'male_casualsuit03', 'male_casualsuit04', 'male_casualsuit05', 'male_casualsuit06', 'male_elegantsuit01', 'male_worksuit01'];
  c_tenues_f constant text[] := array['female_casualsuit01', 'female_casualsuit02', 'female_elegantsuit01', 'female_sportsuit01'];
  c_chaussures constant text[] := array['', 'shoes01', 'shoes02', 'shoes03', 'shoes04', 'shoes05', 'shoes06'];
  c_chapeaux constant text[] := array['', 'fedora01', 'fedora_cocked'];

  v_sexe text;
  v_tenue text;
  v_taille numeric;
  v_curs jsonb := '[]'::jsonb;
  v_vus text[] := '{}';
  v_c jsonb;
  v_id text;
  v_val numeric;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'Apparence invalide.';
  end if;

  v_sexe := p->>'sexe';
  if v_sexe is null or v_sexe not in ('h', 'f') then raise exception 'Apparence invalide : sexe.'; end if;

  v_tenue := coalesce(p->>'tenue', '');
  if v_tenue <> '' and not (v_tenue = any (case when v_sexe = 'h' then c_tenues_h else c_tenues_f end)) then
    raise exception 'Apparence invalide : tenue.';
  end if;

  if not public.wm_perso_hex(p->>'peau')              then raise exception 'Apparence invalide : carnation.'; end if;
  if not public.wm_perso_hex(p->>'sourcilsCouleur')   then raise exception 'Apparence invalide : couleur des sourcils.'; end if;
  if not public.wm_perso_hex(p->>'cheveuxCouleur')    then raise exception 'Apparence invalide : couleur des cheveux.'; end if;
  if not public.wm_perso_hex(p->>'tenueHaut')         then raise exception 'Apparence invalide : couleur du haut.'; end if;
  if not public.wm_perso_hex(p->>'tenueBas')          then raise exception 'Apparence invalide : couleur du bas.'; end if;
  if not public.wm_perso_hex(p->>'chaussuresCouleur') then raise exception 'Apparence invalide : couleur des chaussures.'; end if;
  if not public.wm_perso_hex(p->>'chapeauCouleur')    then raise exception 'Apparence invalide : couleur du chapeau.'; end if;

  if not (coalesce(p->>'yeux', '#')                = any (c_yeux))       then raise exception 'Apparence invalide : yeux.'; end if;
  if not (coalesce(p->>'sourcils', '#')            = any (c_sourcils))   then raise exception 'Apparence invalide : sourcils.'; end if;
  if not (coalesce(p->>'cils', '#')                = any (c_cils))       then raise exception 'Apparence invalide : cils.'; end if;
  if not (coalesce(p->>'cheveux', '')              = any (c_cheveux))    then raise exception 'Apparence invalide : cheveux.'; end if;
  if not (coalesce(p->>'chaussures', '')           = any (c_chaussures)) then raise exception 'Apparence invalide : chaussures.'; end if;
  if not (coalesce(p->>'chapeau', '')              = any (c_chapeaux))   then raise exception 'Apparence invalide : chapeau.'; end if;

  begin
    v_taille := coalesce((p->>'taille')::numeric, 0);
  exception when others then
    raise exception 'Apparence invalide : taille.';
  end;
  if v_taille < -1 or v_taille > 1 then raise exception 'Apparence invalide : taille.'; end if;

  if p ? 'curseurs' and jsonb_typeof(p->'curseurs') <> 'array' then
    raise exception 'Apparence invalide : curseurs.';
  end if;
  if jsonb_array_length(coalesce(p->'curseurs', '[]'::jsonb)) > 100 then
    raise exception 'Apparence invalide : trop de curseurs.';
  end if;
  for v_c in select value from jsonb_array_elements(coalesce(p->'curseurs', '[]'::jsonb)) loop
    if jsonb_typeof(v_c) <> 'object' then raise exception 'Apparence invalide : curseur.'; end if;
    v_id := v_c->>'id';
    if v_id is null or not (v_id = any (c_curseurs)) then raise exception 'Apparence invalide : curseur inconnu.'; end if;
    if v_id = any (v_vus) then raise exception 'Apparence invalide : curseur en double.'; end if;
    v_vus := v_vus || v_id;
    begin
      v_val := (v_c->>'v')::numeric;
    exception when others then
      raise exception 'Apparence invalide : valeur de curseur.';
    end;
    if v_val is null or v_val < -1 or v_val > 1 then raise exception 'Apparence invalide : valeur de curseur.'; end if;
    if round(v_val, 3) <> 0 then
      v_curs := v_curs || jsonb_build_array(jsonb_build_object('id', v_id, 'v', round(v_val, 3)));
    end if;
  end loop;

  return jsonb_build_object(
    'sexe', v_sexe,
    'peau', lower(p->>'peau'),
    'yeux', p->>'yeux',
    'sourcils', p->>'sourcils',
    'sourcilsCouleur', lower(p->>'sourcilsCouleur'),
    'cils', p->>'cils',
    'cheveux', coalesce(p->>'cheveux', ''),
    'cheveuxCouleur', lower(p->>'cheveuxCouleur'),
    'tenue', v_tenue,
    'tenueHaut', lower(p->>'tenueHaut'),
    'tenueBas', lower(p->>'tenueBas'),
    'chaussures', coalesce(p->>'chaussures', ''),
    'chaussuresCouleur', lower(p->>'chaussuresCouleur'),
    'chapeau', coalesce(p->>'chapeau', ''),
    'chapeauCouleur', lower(p->>'chapeauCouleur'),
    'taille', round(v_taille, 3),
    'curseurs', v_curs
  );
end $$;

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
  v_perso jsonb;
begin
  if v_uid is null then
    return jsonb_build_object('connecte', false, 'acces', false);
  end if;

  if not public.wm_acces() then
    return jsonb_build_object('connecte', true, 'acces', false);
  end if;

  select * into v_label from public.wm_labels where user_id = v_uid;
  select apparence into v_perso from public.wm_personnages where user_id = v_uid;

  return jsonb_build_object(
    'connecte', true,
    'acces', true,
    'pseudo', (select p.pseudo from public.profiles p where p.id = v_uid),
    'a_perso', v_perso is not null,
    'perso', v_perso,
    'label', case when v_label.user_id is null then null else jsonb_build_object(
      'nom', v_label.nom,
      'argent', v_label.argent,
      'notoriete', v_label.notoriete,
      'cree_le', v_label.cree_le
    ) end
  );
end $$;

create or replace function public.wm_perso_enregistrer(p_apparence jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_ap jsonb;
begin
  if v_uid is null then raise exception 'Connecte-toi pour créer ton personnage.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;

  v_ap := public.wm_perso_valider(p_apparence);

  insert into public.wm_personnages (user_id, apparence) values (v_uid, v_ap)
  on conflict (user_id) do update set apparence = excluded.apparence, maj = now();

  return public.wm_etat();
end $$;

revoke all on function public.wm_perso_hex(text)            from public, anon, authenticated;
revoke all on function public.wm_perso_valider(jsonb)       from public, anon, authenticated;
revoke all on function public.wm_etat()                     from public, anon;
revoke all on function public.wm_perso_enregistrer(jsonb)   from public, anon;
grant execute on function public.wm_etat()                   to authenticated;
grant execute on function public.wm_perso_enregistrer(jsonb) to authenticated;
