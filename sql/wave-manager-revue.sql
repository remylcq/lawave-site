-- Wave Manager — grosse passe de revue (équilibrage et rythme de progression).
-- 1. Les sorties rapportent plus : ventes ×2,3 (un single standard rapporte environ 2 fois son coût, un album à haute qualité davantage).
-- 2. Rythme : un artiste dont le niveau dépasse de plus de 25 la notoriété du label + 35 est inaccessible (avant : simple surcoût).
--    Il faut donc gagner de la notoriété (temps rentable, sorties réussies) pour recruter les meilleurs.
-- À passer après wave-manager-temps-reel.sql.

create or replace function public.wm_projet_def(p_type text)
returns jsonb
language sql
immutable
set search_path = public
as $$
  select case p_type
    when 'single' then '{"nom":"Single","duree_s":300,"cout":4,"ventes":46}'
    when 'ep'     then '{"nom":"EP","duree_s":1200,"cout":12,"ventes":138}'
    else               '{"nom":"Album","duree_s":3600,"cout":30,"ventes":345}' end::jsonb;
$$;

create or replace function public.wm_proposer_contrat(p_id uuid, p_duree integer, p_salaire integer, p_prime integer, p_signer boolean default false)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_p public.wm_profils%rowtype;
  v_ct public.wm_contrats%rowtype;
  v_renouv boolean;
  v_requis numeric;
  v_f numeric;
  v_r numeric;
  v_x numeric;
  v_verdict text;
  v_msg text;
  v_contre jsonb;
  v_signe boolean := false;
  v_moral integer;
begin
  if v_uid is null then raise exception 'Connecte-toi pour négocier.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  select * into v_p from public.wm_profils where artist_id = p_id;
  if not found then raise exception 'Cet artiste n''est pas disponible dans le jeu.'; end if;
  if p_duree not in (26, 52, 104, 156) then raise exception 'Durée de contrat invalide.'; end if;
  if p_salaire is null or p_prime is null or p_salaire < 0 or p_prime < 0 or p_salaire > 2000000 or p_prime > 20000000 then
    raise exception 'Montant invalide.';
  end if;

  select * into v_ct from public.wm_contrats where artist_id = p_id and actif;
  if v_ct.id is not null and v_ct.user_id <> v_uid then raise exception 'Cet artiste est déjà sous contrat dans un autre label.'; end if;
  v_renouv := v_ct.id is not null;
  if not v_renouv and (select count(*) from public.wm_contrats where user_id = v_uid and actif) >= 8 then
    raise exception 'Ton effectif est complet (8 artistes).';
  end if;

  v_requis := 1 + greatest(0, v_p.niveau - 35 - v_label.notoriete) * 0.02;
  v_f := case p_duree when 26 then 0.92 when 52 then 1 when 104 then 1.04 else 1.07 end;
  v_r := (0.7 * p_salaire / v_p.salaire + 0.3 * p_prime / (6.0 * v_p.salaire)) * v_f;
  v_x := v_requis / v_f;
  v_contre := jsonb_build_object('duree', p_duree,
                                 'salaire', (ceil(v_p.salaire * v_x / 10) * 10)::integer,
                                 'prime', (ceil(6 * v_p.salaire * v_x / 10) * 10)::integer);

  if v_requis > 1.5 then
    v_verdict := 'refus'; v_msg := 'Il ne croit pas assez en ton label : il lui faut ' || greatest(0, v_p.niveau - 60) || ' de notoriété (tu en as ' || v_label.notoriete || ').';
  elsif v_r >= v_requis then
    v_verdict := 'accepte'; v_msg := 'Il accepte ces conditions.';
  elsif v_r >= v_requis * 0.85 then
    v_verdict := 'contre'; v_msg := 'Il veut mieux : il demande ' || (v_contre->>'salaire') || ' $ par minute et ' || (v_contre->>'prime') || ' $ de prime.';
  else
    v_verdict := 'refus';
    v_msg := case when v_requis > 1.3 then 'Il ne croit pas assez en ton label pour le moment.' else 'Cette offre est très loin de ses attentes.' end;
  end if;

  if p_signer then
    if v_verdict <> 'accepte' then raise exception '%', v_msg; end if;
    if v_label.argent < p_prime then raise exception 'Pas assez d''argent pour la prime de signature (% $).', p_prime; end if;
    update public.wm_labels set argent = argent - p_prime where user_id = v_uid returning argent into v_label.argent;
    v_moral := greatest(30, least(90, round(60 + (p_salaire::numeric / v_p.salaire - 1) * 50)));
    if v_renouv then
      update public.wm_contrats
         set fin_le = greatest(fin_le, now()) + public.wm_duree_contrat(p_duree), salaire = p_salaire, prime = p_prime,
             moral = least(100, moral + 5)
       where id = v_ct.id;
    else
      insert into public.wm_contrats (user_id, artist_id, debut_le, fin_le, salaire, prime, moral)
      values (v_uid, p_id, now(), now() + public.wm_duree_contrat(p_duree), p_salaire, p_prime, v_moral);
      delete from public.wm_suivis where user_id = v_uid and artist_id = p_id;
    end if;
    if p_prime > 0 then
      insert into public.wm_finances (user_id, categorie, libelle, montant)
      values (v_uid, 'primes', case when v_renouv then 'Prime de prolongation : ' else 'Prime de signature : ' end || v_p.nom, -p_prime);
    end if;
    v_signe := true;
    v_msg := case when v_renouv then v_p.nom || ' prolonge avec ton label.' else v_p.nom || ' signe avec ton label !' end;
  end if;

  return jsonb_build_object('verdict', v_verdict, 'message', v_msg, 'contre', v_contre, 'signe', v_signe,
                            'ratio', round(v_r, 2), 'exigence', round(v_requis, 2), 'argent', v_label.argent);
end $$;

create or replace function public.wm_fiche_artiste(p_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_p public.wm_profils%rowtype;
  v_a public.artists%rowtype;
  v_ct public.wm_contrats%rowtype;
  v_pr public.wm_projets%rowtype;
  v_autre text;
  v_obs boolean;
  v_exact boolean;
  v_ratio numeric;
  v_pot integer;
  v_cout bigint;
  v_mien boolean;
  v_attrs jsonb;
  v_niv integer;
  v_reste numeric;
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir cette fiche.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  select * into v_p from public.wm_profils where artist_id = p_id;
  if not found then raise exception 'Cet artiste n''est pas disponible dans le jeu.'; end if;
  select * into v_a from public.artists where id = p_id;
  select * into v_ct from public.wm_contrats where artist_id = p_id and actif;
  if v_ct.id is not null and v_ct.user_id <> v_uid then
    select nom into v_autre from public.wm_labels where user_id = v_ct.user_id;
  end if;
  v_mien := v_ct.id is not null and v_ct.user_id = v_uid;
  v_obs := exists (select 1 from public.wm_observations where user_id = v_uid and artist_id = p_id);
  v_exact := v_obs or v_mien;
  v_pot := v_p.potentiel + public.wm_bruit(v_uid, p_id, 'pot', 13) - 6;
  v_ratio := 1 + greatest(0, v_p.niveau - 35 - v_label.notoriete) * 0.02;
  v_cout := greatest(100, round(v_p.salaire * 0.4, -1))::bigint;
  v_attrs := case when v_mien then public.wm_attrs_effectifs(v_p.attrs, v_ct.progres) else v_p.attrs end;
  v_niv := case when v_mien then public.wm_niveau_effectif(v_p.niveau, v_ct.progres) else v_p.niveau end;
  if v_mien then
    select * into v_pr from public.wm_projets where user_id = v_uid and artist_id = p_id and etat = 'production';
    v_reste := greatest(0, extract(epoch from (v_ct.fin_le - now())));
  end if;

  return jsonb_build_object(
    'id', p_id, 'nom', v_p.nom, 'photo', v_a.photo_url, 'ville', v_a.ville,
    'bio', left(coalesce(v_a.bio, ''), 260),
    'style', v_p.style, 'niveau', v_niv, 'fans', v_p.fans,
    'nb_sorties', v_p.nb_sorties, 'sorties_12m', v_p.sorties_12m, 'concerts', v_p.concerts, 'anciennete', v_p.anciennete,
    'valeur', v_p.valeur, 'salaire', v_p.salaire, 'prime', v_p.salaire * 6,
    'revenu_estime', round(v_p.salaire * 3.0 * 0.86),
    'pot', case when v_exact then v_p.potentiel else greatest(1, least(99, v_pot)) end,
    'pot_lo', case when v_exact then v_p.potentiel else greatest(1, v_pot - 6) end,
    'pot_hi', case when v_exact then v_p.potentiel else least(99, v_pot + 6) end,
    'observe', v_exact, 'cout_observation', v_cout,
    'loyaute', case when v_exact then v_p.loyaute end,
    'attrs', public.wm_attrs_vue(v_uid, p_id, v_attrs, v_exact),
    'statut', case when v_ct.id is null then 'libre' when v_mien then 'a_moi' else 'pris' end,
    'label', v_autre,
    'suivi', exists (select 1 from public.wm_suivis where user_id = v_uid and artist_id = p_id),
    'attrait', case when v_ratio <= 1 then 'interesse' when v_ratio <= 1.5 then 'reticent' else 'hors_de_portee' end,
    'exigence', round(v_ratio, 2), 'notoriete_requise', greatest(0, v_p.niveau - 60),
    'contrat', case when v_mien then jsonb_build_object(
        'salaire', v_ct.salaire, 'prime', v_ct.prime,
        'restant_s', round(v_reste),
        'forme', round(v_ct.forme)::int, 'moral', round(v_ct.moral)::int, 'revenu', v_ct.revenu_derniere,
        'indemnite', round(v_reste / 60.0 * v_ct.salaire * 0.5),
        'promo_s', case when v_ct.promo_fin is not null and v_ct.promo_fin > now() then round(extract(epoch from (v_ct.promo_fin - now()))) else 0 end,
        'promo_recharge_s', case when v_ct.promo_dispo > now() then round(extract(epoch from (v_ct.promo_dispo - now()))) else 0 end
      ) end,
    'progression', case when v_mien then jsonb_build_object(
        'entrainement', v_ct.entrainement,
        'entrainement_nom', case when v_ct.entrainement is null then null else public.wm_att_nom(v_ct.entrainement) end,
        'xp', floor(v_ct.xp)::int,
        'gagnes', public.wm_progres_total(v_ct.progres),
        'restants', public.wm_plafond_points(v_p.niveau, v_p.potentiel, v_ct.progres),
        'cout_semaine', round(v_p.salaire * (1 + 0.05 * public.wm_progres_total(v_ct.progres)) * 0.2),
        'progres', v_ct.progres
      ) end,
    'projet', case when v_pr.id is not null then jsonb_build_object(
        'titre', v_pr.titre, 'type', v_pr.type,
        'restant_s', greatest(0, round(extract(epoch from (v_pr.sortie_le - now()))))) end,
    'argent', v_label.argent, 'notoriete', v_label.notoriete
  );
end $$;


revoke all on function public.wm_projet_def(text) from public, anon, authenticated;
revoke all on function public.wm_proposer_contrat(uuid, integer, integer, integer, boolean) from public, anon;
revoke all on function public.wm_fiche_artiste(uuid) from public, anon;
grant execute on function public.wm_proposer_contrat(uuid, integer, integer, integer, boolean) to authenticated;
grant execute on function public.wm_fiche_artiste(uuid) to authenticated;
