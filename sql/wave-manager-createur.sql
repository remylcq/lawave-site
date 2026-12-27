-- Wave Manager : nouveau créateur de personnage (2026-12-27)
-- Barbe, maquillage, taches de rousseur, cicatrices, lunettes, bijoux (« extras »), réglages des sourcils et du corps, dix coiffures de plus.
-- Remplace wm_perso_valider, wm_tenue_prix et wm_boutique de wave-manager-tenues.sql ; les personnages déjà enregistrés restent valables. À relancer sans risque.

create or replace function public.wm_perso_valider(p jsonb)
returns jsonb
language plpgsql
immutable
set search_path = public
as $$
declare
  c_curseurs constant text[] := array['visage_ovale', 'visage_rond', 'visage_carre', 'visage_triangle', 'visage_joufflu', 'visage_age', 'front_hauteur', 'front_bombe', 'joues_pommettes', 'joues_volume', 'menton_largeur', 'menton_hauteur', 'menton_avance', 'machoire', 'menton_fossette', 'yeux_taille', 'yeux_ouverture', 'yeux_position', 'yeux_ecart', 'yeux_inclinaison', 'yeux_pli', 'yeux_cernes', 'yeux_enfonces', 'nez_largeur', 'nez_hauteur', 'nez_saillie', 'nez_pointe', 'nez_bosse', 'nez_narines', 'nez_ailes', 'nez_base', 'nez_courbe', 'bouche_largeur', 'bouche_hauteur', 'bouche_saillie', 'bouche_position', 'bouche_sourire', 'levre_haut', 'levre_bas', 'levre_volume', 'bouche_arc', 'oreilles_taille', 'oreilles_decollees', 'oreilles_lobe', 'oreilles_hauteur', 'oreilles_pointues', 'sourcils_hauteur', 'sourcils_angle', 'sourcils_relief', 'corps_corpulence', 'corps_muscles', 'corps_cou', 'corps_epaules', 'corps_carrure', 'corps_poitrine', 'corps_taille', 'corps_ventre', 'corps_hanches', 'corps_fesses', 'corps_bras', 'corps_cuisses', 'corps_mollets'];
  c_sourcils constant text[] := array['eyebrow001', 'eyebrow002', 'eyebrow003', 'eyebrow004', 'eyebrow005', 'eyebrow006', 'eyebrow007', 'eyebrow008', 'eyebrow009', 'eyebrow010', 'eyebrow011', 'eyebrow012'];
  c_cils constant text[] := array['eyelashes01', 'eyelashes02', 'eyelashes03', 'eyelashes04'];
  c_yeux constant text[] := array['brown', 'brownlight', 'green', 'bluegreen', 'blue', 'lightblue', 'deepblue', 'grey', 'ice'];
  c_cheveux constant text[] := array['', 'ras01', 'ras02', 'ras03', 'ras04', 'short01', 'short02', 'short03', 'short04', 'piques01', 'afro01', 'puffs01', 'tresses01', 'bob01', 'bob02', 'frange01', 'long01', 'ponytail01', 'chignon01', 'braid01', 'natte01'];
  c_hauts constant text[] := array['tee_wave_surf', 'tee_wave_signature'];
  c_bas constant text[] := array['jean_baggy_brut'];
  c_chaussures constant text[] := array['runner_black'];

  -- famille:modèle, au plus un modèle par famille
  c_extras constant text[] := array['taches:legeres', 'taches:marquees', 'grains:un', 'grains:trois', 'grains:constellation', 'cicatrice:joue', 'cicatrice:arcade', 'joues:pommettes', 'joues:soleil', 'joues:sculpte', 'fard:voile', 'fard:fume', 'fard:coin', 'fard:pli', 'fard:lumiere', 'fard:grand', 'liner:fin', 'liner:aile', 'liner:chat', 'liner:khol', 'liner:fumeux', 'liner:graphique', 'levres:mat', 'levres:satin', 'levres:gloss', 'levres:contour', 'levres:coeur', 'barbe:naissante', 'barbe:pleine', 'barbe:moustache', 'barbe:bouc', 'barbe:boucmoustache', 'barbe:collier', 'barbe:favoris', 'barbe:mouche', 'lunettes:vue01', 'lunettes:rondes01', 'lunettes:soleil01', 'lunettes:aviateur01', 'lunettes:sport01', 'boucles:clous', 'boucles:creoles', 'boucles:grandes', 'boucles:epaisses', 'boucles:chaines', 'piercing:septum', 'piercing:narine', 'piercing:labret', 'piercing:arcade', 'piercing:total'];

  v_sexe text;
  v_haut text;
  v_bas text;
  v_chaussures text;
  v_taille numeric;
  v_curs jsonb := '[]'::jsonb;
  v_vus text[] := '{}';
  v_extras jsonb := '[]'::jsonb;
  v_fam text[] := '{}';
  v_c jsonb;
  v_id text;
  v_val numeric;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'Apparence invalide.';
  end if;

  v_sexe := p->>'sexe';
  if v_sexe is null or v_sexe not in ('h', 'f') then raise exception 'Apparence invalide : sexe.'; end if;

  -- un vêtement absent ou retiré du jeu est remplacé par la première pièce du même type
  v_haut := case when p->>'haut' = any (c_hauts) then p->>'haut' else c_hauts[1] end;
  v_bas := case when p->>'bas' = any (c_bas) then p->>'bas' else c_bas[1] end;
  v_chaussures := case when p->>'chaussures' = any (c_chaussures) then p->>'chaussures' else c_chaussures[1] end;

  if not public.wm_perso_hex(p->>'peau')              then raise exception 'Apparence invalide : carnation.'; end if;
  if not public.wm_perso_hex(p->>'sourcilsCouleur')   then raise exception 'Apparence invalide : couleur des sourcils.'; end if;
  if not public.wm_perso_hex(p->>'cheveuxCouleur')    then raise exception 'Apparence invalide : couleur des cheveux.'; end if;

  if not (coalesce(p->>'yeux', '#')                = any (c_yeux))       then raise exception 'Apparence invalide : yeux.'; end if;
  if not (coalesce(p->>'sourcils', '#')            = any (c_sourcils))   then raise exception 'Apparence invalide : sourcils.'; end if;
  if not (coalesce(p->>'cils', '#')                = any (c_cils))       then raise exception 'Apparence invalide : cils.'; end if;
  if not (coalesce(p->>'cheveux', '')              = any (c_cheveux))    then raise exception 'Apparence invalide : cheveux.'; end if;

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

  -- maquillage, barbe, lunettes, bijoux : {t: famille, id: modèle, c: couleur, f: intensité}
  if p ? 'extras' and jsonb_typeof(p->'extras') <> 'array' then raise exception 'Apparence invalide : accessoires.'; end if;
  if jsonb_array_length(coalesce(p->'extras', '[]'::jsonb)) > 16 then raise exception 'Apparence invalide : trop d''accessoires.'; end if;
  for v_c in select value from jsonb_array_elements(coalesce(p->'extras', '[]'::jsonb)) loop
    if jsonb_typeof(v_c) <> 'object' then raise exception 'Apparence invalide : accessoire.'; end if;
    v_id := v_c->>'t';
    if not coalesce(v_id || ':' || (v_c->>'id') = any (c_extras), false) then raise exception 'Apparence invalide : accessoire inconnu.'; end if;
    if v_id = any (v_fam) then raise exception 'Apparence invalide : accessoire en double.'; end if;
    v_fam := v_fam || v_id;
    if not coalesce(public.wm_perso_hex(v_c->>'c'), false) then raise exception 'Apparence invalide : couleur d''accessoire.'; end if;
    begin
      v_val := coalesce((v_c->>'f')::numeric, 1);
    exception when others then
      raise exception 'Apparence invalide : intensité.';
    end;
    if not (v_val between 0 and 1) then raise exception 'Apparence invalide : intensité.'; end if;
    v_extras := v_extras || jsonb_build_array(jsonb_build_object('t', v_id, 'id', v_c->>'id', 'c', lower(v_c->>'c'), 'f', round(v_val, 3)));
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
    'haut', v_haut,
    'bas', v_bas,
    'chaussures', v_chaussures,
    'taille', round(v_taille, 3),
    'curseurs', v_curs,
    'extras', v_extras
  );
end $$;

create or replace function public.wm_tenue_prix(p_type text, p_code text)
returns integer
language sql
immutable
set search_path = public
as $$
  select case p_type
    when 'cheveux' then case p_code
      when '' then 0 when 'ras01' then 0 when 'ras02' then 0 when 'ras03' then 0 when 'short01' then 0 when 'short02' then 0 when 'bob01' then 0 when 'long01' then 0
      when 'short03' then 400 when 'short04' then 400 when 'bob02' then 600 when 'ponytail01' then 800 when 'afro01' then 1000 when 'braid01' then 1200
      when 'piques01' then 600 when 'frange01' then 600 when 'puffs01' then 800 when 'ras04' then 1000 when 'chignon01' then 1000 when 'natte01' then 1200 when 'tresses01' then 1200 end
    when 'haut' then case p_code when 'tee_wave_surf' then 0 when 'tee_wave_signature' then 0 end
    when 'bas' then case p_code when 'jean_baggy_brut' then 0 end
    when 'chaussures' then case p_code when 'runner_black' then 0 end
  end;
$$;

create or replace function public.wm_boutique()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_ap jsonb;
  v_sexe text;
  v_out jsonb := '[]'::jsonb;
  v_t text; v_c text; v_prix integer;
  v_liste text[];
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir la boutique.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  select apparence into v_ap from public.wm_personnages where user_id = v_uid;
  if v_ap is null then raise exception 'Crée d''abord ton personnage.'; end if;
  v_sexe := v_ap ->> 'sexe';
  foreach v_t in array array['haut', 'bas', 'chaussures', 'cheveux'] loop
    v_liste := case v_t
      when 'cheveux' then array['ras01', 'ras02', 'ras03', 'ras04', 'short01', 'short02', 'short03', 'short04', 'piques01', 'afro01', 'puffs01', 'tresses01', 'bob01', 'bob02', 'frange01', 'long01', 'ponytail01', 'chignon01', 'braid01', 'natte01']
      when 'haut' then array['tee_wave_surf', 'tee_wave_signature']
      when 'bas' then array['jean_baggy_brut']
      when 'chaussures' then array['runner_black']
    end;
    foreach v_c in array v_liste loop
      v_prix := public.wm_tenue_prix(v_t, v_c);
      v_out := v_out || jsonb_build_array(jsonb_build_object(
        'type', v_t, 'code', v_c, 'prix', v_prix,
        'possede', public.wm_tenue_permis(v_uid, v_t, v_c, v_ap),
        'porte', coalesce(v_ap ->> v_t, '') = v_c));
    end loop;
  end loop;
  return jsonb_build_object('argent', v_label.argent, 'sexe', v_sexe, 'articles', v_out);
end $$;

revoke all on function public.wm_perso_valider(jsonb), public.wm_tenue_prix(text, text) from public, anon, authenticated;
revoke all on function public.wm_boutique() from public, anon;
grant execute on function public.wm_boutique() to authenticated;
