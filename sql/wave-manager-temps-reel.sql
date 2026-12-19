-- Wave Manager — passage au temps réel (jeu de gestion « idle » multijoueur).
-- Remplace les semaines par des secondes : les artistes rapportent de l'argent en continu, hors ligne compris (12 h maximum).
-- À passer après wave-manager-fm.sql et wave-manager-projets.sql. Argent de jeu uniquement.
--
-- Principe : « l'unité » qui valait une semaine vaut maintenant UNE MINUTE (salaires, charges, revenus de base se lisent « par minute »).
-- Chaque appel commence par wm_regler(), qui fait avancer le label de sa dernière mise à jour jusqu'à maintenant, en une seule passe.

-- ---------- 1. Colonnes ----------
alter table public.wm_labels   add column if not exists maj_le timestamptz not null default now();
alter table public.wm_labels   add column if not exists notor_frac numeric not null default 0;
alter table public.wm_labels   add column if not exists gain_total bigint not null default 0;

alter table public.wm_contrats alter column debut_semaine drop not null;
alter table public.wm_contrats alter column fin_semaine   drop not null;
alter table public.wm_contrats alter column debut_semaine set default 0;
alter table public.wm_contrats alter column fin_semaine   set default 0;
alter table public.wm_contrats alter column forme type numeric(6,2);
alter table public.wm_contrats alter column moral type numeric(6,2);
alter table public.wm_contrats alter column xp    type numeric(10,2);
alter table public.wm_contrats add column if not exists debut_le timestamptz not null default now();
alter table public.wm_contrats add column if not exists fin_le timestamptz not null default now() + interval '6 hours';
alter table public.wm_contrats add column if not exists promo_fin timestamptz;
alter table public.wm_contrats add column if not exists promo_dispo timestamptz not null default now();

alter table public.wm_projets alter column debut_semaine drop not null;
alter table public.wm_projets alter column sortie_semaine drop not null;
alter table public.wm_projets alter column debut_semaine set default 0;
alter table public.wm_projets alter column sortie_semaine set default 0;
alter table public.wm_projets add column if not exists debut_le timestamptz not null default now();
alter table public.wm_projets add column if not exists sortie_le timestamptz not null default now();
alter table public.wm_projets add column if not exists duree_s integer not null default 300;

alter table public.wm_finances alter column semaine set default 0;

create table if not exists public.wm_evenements (
  id      bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  texte   text not null,
  cree_le timestamptz not null default now()
);
create index if not exists wm_evenements_idx on public.wm_evenements (user_id, id desc);
alter table public.wm_evenements enable row level security;
revoke all on public.wm_evenements from anon, authenticated;

-- ---------- 2. Outils ----------
create or replace function public.wm_duree_contrat(p_duree integer)
returns interval
language sql
immutable
set search_path = public
as $$
  select case p_duree when 26 then interval '2 hours' when 52 then interval '6 hours' when 104 then interval '24 hours' else interval '72 hours' end;
$$;

-- Revenu d'un artiste par minute : son salaire demandé × 3, selon sa forme, et moins si son moral est bas.
create or replace function public.wm_revenu_min(p_dem numeric, p_forme numeric, p_moral numeric)
returns numeric
language sql
immutable
set search_path = public
as $$
  select p_dem * 3.0 * (0.55 + 0.45 * p_forme / 100.0) * case when p_moral < 40 then 0.85 else 1 end;
$$;

create or replace function public.wm_projet_def(p_type text)
returns jsonb
language sql
immutable
set search_path = public
as $$
  select case p_type
    when 'single' then '{"nom":"Single","duree_s":300,"cout":4,"ventes":20}'
    when 'ep'     then '{"nom":"EP","duree_s":1200,"cout":12,"ventes":70}'
    else               '{"nom":"Album","duree_s":3600,"cout":30,"ventes":170}' end::jsonb;
$$;

create or replace function public.wm_poids_ventes(p_k integer)
returns numeric
language sql
immutable
set search_path = public
as $$
  select (array[0.30, 0.20, 0.15, 0.11, 0.09, 0.07, 0.05, 0.03])[p_k + 1];
$$;

-- ---------- 3. Le temps qui passe : tout se règle en une passe, du dernier passage à maintenant ----------
create or replace function public.wm_regler(p_uid uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_label public.wm_labels%rowtype;
  v_now timestamptz := now();
  v_t0 timestamptz;
  v_secs numeric;
  v_ct record;
  v_pr record;
  v_debut timestamptz;
  v_fin timestamptz;
  v_dt numeric;
  v_min numeric;
  v_tot integer;
  v_dem integer;
  v_eff jsonb;
  v_a numeric; v_b numeric;
  v_forme numeric; v_moral numeric; v_cible numeric;
  v_taux numeric;
  v_promo numeric;
  v_ps timestamptz;
  v_rev numeric; v_sal numeric; v_ent numeric;
  v_rev_tot numeric := 0; v_sal_tot numeric := 0; v_ent_tot numeric := 0; v_ventes numeric := 0; v_charges numeric;
  v_gains numeric;
  v_prog jsonb; v_xp numeric; v_entr text; v_cap integer; v_gain_xp numeric; v_pts integer; v_n integer;
  v_ev jsonb := '[]'::jsonb;
  v_def jsonb; v_q numeric; v_pay numeric; v_k integer; v_cs timestamptz; v_ce timestamptz; v_ov numeric;
  v_bonus integer := 0;
  v_frac numeric; v_notor integer;
  v_texte text;
begin
  select * into v_label from public.wm_labels where user_id = p_uid for update;
  if not found then return null; end if;
  v_t0 := greatest(v_label.maj_le, v_now - interval '12 hours');
  v_secs := extract(epoch from (v_now - v_t0));
  if v_secs < 1 then
    return jsonb_build_object('secondes', 0, 'gains', 0, 'evenements', '[]'::jsonb);
  end if;

  -- Artistes sous contrat : revenus, salaires, forme, moral, entraînement
  for v_ct in
    select c.*, p.salaire as dem, p.nom, p.attrs as pattrs, p.niveau as pniv, p.potentiel as ppot
    from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id
    where c.user_id = p_uid and c.actif
    order by c.id
  loop
    v_debut := greatest(v_t0, v_ct.debut_le);
    v_fin := least(v_now, v_ct.fin_le);
    v_dt := greatest(0, extract(epoch from (v_fin - v_debut)));
    v_min := v_dt / 60.0;
    v_tot := public.wm_progres_total(v_ct.progres);
    v_dem := round(v_ct.dem * (1 + 0.05 * v_tot));
    v_eff := public.wm_attrs_effectifs(v_ct.pattrs, v_ct.progres);
    v_a := exp(-0.16 * v_min); v_b := exp(-0.2 * v_min);
    v_forme := greatest(20, least(100, 75 + (v_ct.forme - 75) * v_a
      + (((hashtext(p_uid::text || ':' || v_ct.artist_id::text || ':' || floor(extract(epoch from v_fin) / 60)::text || ':f') & 2147483647) % 17) - 8) * (1 - v_a)));
    v_cible := greatest(10, least(100, 60 + (v_ct.salaire::numeric / v_dem - 1) * 50));
    v_moral := greatest(5, least(100, v_cible + (v_ct.moral - v_cible) * v_b
      + (((hashtext(p_uid::text || ':' || v_ct.artist_id::text || ':' || floor(extract(epoch from v_fin) / 60)::text || ':m') & 2147483647) % 7) - 3) * (1 - v_b)));

    v_taux := public.wm_revenu_min(v_dem, (v_ct.forme + v_forme) / 2, (v_ct.moral + v_moral) / 2) / 60.0;
    v_ps := coalesce(v_ct.promo_fin, v_debut) - interval '120 seconds';
    v_promo := greatest(0, extract(epoch from (least(v_fin, coalesce(v_ct.promo_fin, v_debut)) - greatest(v_debut, v_ps))));
    v_rev := v_taux * (v_dt + v_promo);
    v_sal := v_ct.salaire / 60.0 * v_dt;
    v_ent := 0;
    v_rev_tot := v_rev_tot + v_rev; v_sal_tot := v_sal_tot + v_sal;

    v_prog := v_ct.progres; v_xp := v_ct.xp; v_entr := v_ct.entrainement;
    if v_entr is not null and v_dt > 0 then
      v_cap := public.wm_plafond_points(v_ct.pniv, v_ct.ppot, v_prog);
      if v_cap <= 0 or (v_eff ->> v_entr)::int >= 20 then
        v_ev := v_ev || jsonb_build_array(v_ct.nom || ' ne peut plus progresser ici : entraînement arrêté.');
        v_entr := null; v_xp := 0;
      else
        v_ent := v_dem * 0.2 / 60.0 * v_dt;
        v_gain_xp := (14 + ((v_eff ->> 'professionnalisme')::int + (v_eff ->> 'determination')::int + (v_eff ->> 'ambition')::int) / 3.0 * 1.3)
                     * ((v_ct.forme + v_forme) / 200.0) * (1 + 0.1 * (v_label.studio - 1)) / 60.0 * v_dt;
        v_xp := v_xp + v_gain_xp;
        v_pts := floor(v_xp / 100)::int;
        if v_pts > 0 then
          v_n := least(v_pts, v_cap, 20 - (v_eff ->> v_entr)::int);
          if v_n > 0 then
            v_prog := jsonb_set(v_prog, array[v_entr], to_jsonb(coalesce((v_prog ->> v_entr)::int, 0) + v_n));
            v_ev := v_ev || jsonb_build_array(v_ct.nom || ' progresse : ' || public.wm_att_nom(v_entr) || ' +' || v_n || '.');
          end if;
          v_xp := v_xp - 100 * v_pts;
          if v_n < v_pts then v_xp := 0; end if;
        end if;
        v_ent_tot := v_ent_tot + v_ent;
      end if;
    end if;

    if v_moral < 35 and v_ct.moral >= 35 then
      v_ev := v_ev || jsonb_build_array(v_ct.nom || ' a le moral bas : augmente son salaire ou prolonge-le.');
    end if;

    update public.wm_contrats
       set forme = v_forme, moral = v_moral, progres = v_prog, xp = v_xp, entrainement = v_entr,
           revenu_derniere = round(v_taux * 60 * case when v_ct.promo_fin is not null and v_ct.promo_fin > v_now then 2 else 1 end)
     where id = v_ct.id;
  end loop;

  -- Sorties arrivées à terme
  for v_pr in
    select pr.*, p.nom, p.salaire as dem, p.attrs as pattrs, c.progres, c.forme as cforme
    from public.wm_projets pr
    join public.wm_profils p on p.artist_id = pr.artist_id
    join public.wm_contrats c on c.artist_id = pr.artist_id and c.user_id = pr.user_id and c.actif
    where pr.user_id = p_uid and pr.etat = 'production' and pr.sortie_le <= v_now
    order by pr.id
  loop
    v_def := public.wm_projet_def(v_pr.type);
    v_q := public.wm_qualite_base(public.wm_attrs_effectifs(v_pr.pattrs, v_pr.progres), v_pr.tier, v_label.studio, round(v_pr.cforme)::int)
           + ((hashtext(p_uid::text || ':' || v_pr.id::text) & 2147483647) % 13) - 6;
    v_q := greatest(5, least(99, round(v_q)));
    update public.wm_projets
       set etat = 'sorti', qualite = v_q,
           ventes_total = round(round(v_pr.dem * (1 + 0.05 * public.wm_progres_total(v_pr.progres))) * (v_def ->> 'ventes')::numeric * power(v_q / 100.0, 2))
     where id = v_pr.id;
    v_bonus := v_bonus + case when v_q >= 75 then 3 when v_q >= 55 then 1 else 0 end;
    v_ev := v_ev || jsonb_build_array(
      '« ' || v_pr.titre || ' » de ' || v_pr.nom || ' sort : qualité ' || v_q::int || '/100 ('
      || case when v_q >= 80 then 'chef-d''œuvre' when v_q >= 65 then 'très bon' when v_q >= 50 then 'correct' when v_q >= 35 then 'faible' else 'raté' end || ').');
  end loop;

  -- Ventes : huit tranches de la durée de production, de plus en plus faibles
  for v_pr in
    select * from public.wm_projets
    where user_id = p_uid and etat = 'sorti' and sortie_le < v_now
      and sortie_le + (8 * duree_s) * interval '1 second' > v_t0
    order by id
  loop
    v_pay := 0;
    for v_k in 0..7 loop
      v_cs := v_pr.sortie_le + (v_k * v_pr.duree_s) * interval '1 second';
      v_ce := v_cs + v_pr.duree_s * interval '1 second';
      v_ov := extract(epoch from (least(v_ce, v_now) - greatest(v_cs, v_t0)));
      if v_ov > 0 then v_pay := v_pay + v_pr.ventes_total * public.wm_poids_ventes(v_k) * v_ov / v_pr.duree_s; end if;
    end loop;
    v_pay := round(v_pay);
    if v_pay > 0 then
      update public.wm_projets set ventes_encaissees = ventes_encaissees + v_pay where id = v_pr.id;
      v_ventes := v_ventes + v_pay;
    end if;
  end loop;

  -- Contrats arrivés à terme (les projets en production de l'artiste sont annulés par le déclencheur)
  for v_ct in
    select c.id, p.nom from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id
    where c.user_id = p_uid and c.actif and c.fin_le <= v_now
  loop
    v_ev := v_ev || jsonb_build_array('Le contrat de ' || v_ct.nom || ' arrive à terme : il quitte ton label.');
    update public.wm_contrats set actif = false, fin_motif = 'terme' where id = v_ct.id;
  end loop;

  v_charges := 20 / 60.0 * v_secs;
  v_gains := v_rev_tot + v_ventes - v_sal_tot - v_ent_tot - v_charges;

  -- Notoriété : un point toutes les cinq minutes de bénéfice, plus les sorties réussies
  v_frac := v_label.notor_frac + case when v_gains > 0 then v_secs / 300.0 else 0 end;
  v_notor := floor(v_frac)::int;
  v_frac := v_frac - v_notor;

  update public.wm_labels
     set argent = greatest(0, argent + round(v_gains)), gain_total = gain_total + round(greatest(0, v_gains)),
         maj_le = v_now, notor_frac = v_frac, notoriete = notoriete + v_notor + v_bonus
   where user_id = p_uid
   returning * into v_label;

  for v_texte in select jsonb_array_elements_text(v_ev) loop
    insert into public.wm_evenements (user_id, texte) values (p_uid, v_texte);
  end loop;
  delete from public.wm_evenements where user_id = p_uid and id < (select coalesce(min(id), 0) from (
    select id from public.wm_evenements where user_id = p_uid order by id desc limit 40) x);

  return jsonb_build_object('secondes', round(v_secs), 'gains', round(v_gains), 'evenements', v_ev);
end $$;

-- Les cadences du moment (par seconde) : ce que le joueur voit défiler.
create or replace function public.wm_taux(p_uid uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_label public.wm_labels%rowtype;
  v_now timestamptz := now();
  v_ct record;
  v_pr record;
  v_dem integer;
  v_taux numeric;
  v_rev numeric := 0; v_sal numeric := 0; v_ent numeric := 0; v_ventes numeric := 0;
  v_k integer;
  v_arts jsonb := '[]'::jsonb;
  v_projs jsonb := '[]'::jsonb;
  v_r numeric;
begin
  select * into v_label from public.wm_labels where user_id = p_uid;
  for v_ct in
    select c.*, p.salaire as dem, p.nom from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id
    where c.user_id = p_uid and c.actif order by c.id
  loop
    v_dem := round(v_ct.dem * (1 + 0.05 * public.wm_progres_total(v_ct.progres)));
    v_taux := public.wm_revenu_min(v_dem, v_ct.forme, v_ct.moral) / 60.0
              * case when v_ct.promo_fin is not null and v_ct.promo_fin > v_now then 2 else 1 end;
    v_rev := v_rev + v_taux; v_sal := v_sal + v_ct.salaire / 60.0;
    if v_ct.entrainement is not null then v_ent := v_ent + v_dem * 0.2 / 60.0; end if;
    v_arts := v_arts || jsonb_build_array(jsonb_build_object('nom', v_ct.nom, 'revenu_s', round(v_taux, 2), 'salaire_s', round(v_ct.salaire / 60.0, 2)));
  end loop;
  for v_pr in
    select pr.* from public.wm_projets pr where pr.user_id = p_uid and pr.etat = 'sorti' and pr.sortie_le < v_now
      and pr.sortie_le + (8 * pr.duree_s) * interval '1 second' > v_now
  loop
    v_k := floor(extract(epoch from (v_now - v_pr.sortie_le)) / v_pr.duree_s)::int;
    v_r := v_pr.ventes_total * public.wm_poids_ventes(v_k) / v_pr.duree_s;
    v_ventes := v_ventes + v_r;
    v_projs := v_projs || jsonb_build_array(jsonb_build_object('titre', v_pr.titre, 'ventes_s', round(v_r, 2)));
  end loop;
  return jsonb_build_object(
    'revenu_s', round(v_rev, 2), 'ventes_s', round(v_ventes, 2), 'salaires_s', round(v_sal, 2),
    'entrainement_s', round(v_ent, 2), 'charges_s', round(20 / 60.0, 2),
    'net_s', round(v_rev + v_ventes - v_sal - v_ent - 20 / 60.0, 2),
    'artistes', v_arts, 'projets', v_projs, 'gain_total', v_label.gain_total);
end $$;

-- ---------- 4. État du joueur ----------
create or replace function public.wm_etat()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_perso jsonb;
  v_rapport jsonb;
  v_taux jsonb;
begin
  if v_uid is null then
    return jsonb_build_object('connecte', false, 'acces', false);
  end if;
  if not public.wm_acces() then
    return jsonb_build_object('connecte', true, 'acces', false);
  end if;

  v_rapport := public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid;
  select apparence into v_perso from public.wm_personnages where user_id = v_uid;
  if v_label.user_id is not null then v_taux := public.wm_taux(v_uid); end if;

  return jsonb_build_object(
    'connecte', true,
    'acces', true,
    'pseudo', (select p.pseudo from public.profiles p where p.id = v_uid),
    'a_perso', v_perso is not null,
    'perso', v_perso,
    'rapport', v_rapport,
    'label', case when v_label.user_id is null then null else jsonb_build_object(
      'nom', v_label.nom,
      'argent', v_label.argent,
      'notoriete', v_label.notoriete,
      'cree_le', v_label.cree_le,
      'places', 8,
      'studio', v_label.studio,
      'effectif', (select count(*) from public.wm_contrats c where c.user_id = v_uid and c.actif),
      'masse_salariale', coalesce((select sum(c.salaire) from public.wm_contrats c where c.user_id = v_uid and c.actif), 0),
      'projets_en_cours', (select count(*) from public.wm_projets pr where pr.user_id = v_uid and pr.etat = 'production'),
      'revenu_s', (v_taux ->> 'revenu_s')::numeric + (v_taux ->> 'ventes_s')::numeric,
      'depenses_s', (v_taux ->> 'salaires_s')::numeric + (v_taux ->> 'entrainement_s')::numeric + (v_taux ->> 'charges_s')::numeric,
      'net_s', (v_taux ->> 'net_s')::numeric,
      'gain_total', v_label.gain_total
    ) end
  );
end $$;

-- ---------- 5. Contrats ----------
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

  if v_r >= v_requis then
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

create or replace function public.wm_liberer(p_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_ct public.wm_contrats%rowtype;
  v_nom text;
  v_indemnite bigint;
begin
  if v_uid is null then raise exception 'Connecte-toi pour gérer ton effectif.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  select * into v_ct from public.wm_contrats where artist_id = p_id and user_id = v_uid and actif;
  if not found then raise exception 'Cet artiste n''est pas sous contrat chez toi.'; end if;
  select nom into v_nom from public.wm_profils where artist_id = p_id;
  v_indemnite := round(greatest(0, extract(epoch from (v_ct.fin_le - now())) / 60.0) * v_ct.salaire * 0.5);
  if v_label.argent < v_indemnite then raise exception 'Pas assez d''argent pour l''indemnité de rupture (% $).', v_indemnite; end if;
  update public.wm_labels set argent = argent - v_indemnite where user_id = v_uid returning argent into v_label.argent;
  update public.wm_contrats set actif = false, fin_motif = 'rupture' where id = v_ct.id;
  if v_indemnite > 0 then
    insert into public.wm_finances (user_id, categorie, libelle, montant)
    values (v_uid, 'indemnites', 'Rupture du contrat de ' || coalesce(v_nom, 'l''artiste'), -v_indemnite);
  end if;
  return jsonb_build_object('argent', v_label.argent, 'indemnite', v_indemnite);
end $$;

create or replace function public.wm_observer(p_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_p public.wm_profils%rowtype;
  v_cout bigint;
  v_argent bigint;
begin
  if v_uid is null then raise exception 'Connecte-toi pour observer un artiste.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_p from public.wm_profils where artist_id = p_id;
  if not found then raise exception 'Cet artiste n''est pas disponible dans le jeu.'; end if;
  if exists (select 1 from public.wm_observations where user_id = v_uid and artist_id = p_id)
     or exists (select 1 from public.wm_contrats where user_id = v_uid and artist_id = p_id and actif) then
    raise exception 'Tu connais déjà cet artiste.';
  end if;
  v_cout := greatest(100, round(v_p.salaire * 0.4, -1))::bigint;
  update public.wm_labels set argent = argent - v_cout where user_id = v_uid and argent >= v_cout returning argent into v_argent;
  if not found then
    if not exists (select 1 from public.wm_labels where user_id = v_uid) then raise exception 'Crée d''abord ton label.'; end if;
    raise exception 'Pas assez d''argent pour observer cet artiste (% $).', v_cout;
  end if;
  insert into public.wm_observations (user_id, artist_id) values (v_uid, p_id);
  insert into public.wm_finances (user_id, categorie, libelle, montant)
  values (v_uid, 'observation', 'Observation de ' || v_p.nom, -v_cout);
  return public.wm_fiche_artiste(p_id);
end $$;

-- ---------- 6. Fiche d'artiste (temps réel) ----------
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
    'attrait', case when v_ratio <= 1 then 'interesse' when v_ratio <= 1.3 then 'reticent' else 'hors_de_portee' end,
    'exigence', round(v_ratio, 2),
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

-- Coup de projecteur : les revenus de l'artiste sont doublés pendant deux minutes ; il faut ensuite attendre dix minutes.
create or replace function public.wm_promo(p_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_ct public.wm_contrats%rowtype;
begin
  if v_uid is null then raise exception 'Connecte-toi pour lancer une promo.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_ct from public.wm_contrats where user_id = v_uid and artist_id = p_id and actif for update;
  if not found then raise exception 'Cet artiste n''est pas dans ton label.'; end if;
  if v_ct.promo_dispo > now() then raise exception 'Le coup de projecteur n''est pas encore rechargé.'; end if;
  update public.wm_contrats set promo_fin = now() + interval '120 seconds', promo_dispo = now() + interval '600 seconds' where id = v_ct.id;
  return public.wm_fiche_artiste(p_id);
end $$;

-- ---------- 7. Effectif ----------
create or replace function public.wm_effectif()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir ton effectif.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  return jsonb_build_object(
    'places', 8,
    'masse_salariale', coalesce((select sum(c.salaire) from public.wm_contrats c where c.user_id = v_uid and c.actif), 0),
    'artistes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'style', p.style,
        'niveau', public.wm_niveau_effectif(p.niveau, c.progres), 'pot', p.potentiel, 'fans', p.fans,
        'forme', round(c.forme)::int, 'moral', round(c.moral)::int, 'salaire', c.salaire, 'revenu', c.revenu_derniere,
        'restant_s', greatest(0, round(extract(epoch from (c.fin_le - now())))),
        'promo', c.promo_fin is not null and c.promo_fin > now(),
        'entrainement', case when c.entrainement is null then null else public.wm_att_nom(c.entrainement) end,
        'projet', (select pr.titre from public.wm_projets pr where pr.user_id = v_uid and pr.artist_id = c.artist_id and pr.etat = 'production')
      ) order by p.niveau desc, p.nom)
      from public.wm_contrats c
      join public.wm_profils p on p.artist_id = c.artist_id
      join public.artists a on a.id = c.artist_id
      where c.user_id = v_uid and c.actif
    ), '[]'::jsonb)
  );
end $$;

-- ---------- 8. Entraînement ----------
create or replace function public.wm_entrainer(p_id uuid, p_cle text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_p public.wm_profils%rowtype;
  v_ct public.wm_contrats%rowtype;
  v_eff jsonb;
begin
  if v_uid is null then raise exception 'Connecte-toi pour entraîner un artiste.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_ct from public.wm_contrats where user_id = v_uid and artist_id = p_id and actif for update;
  if not found then raise exception 'Cet artiste n''est pas dans ton label.'; end if;
  select * into v_p from public.wm_profils where artist_id = p_id;
  if p_cle is null or p_cle = '' then
    update public.wm_contrats set entrainement = null, xp = 0 where id = v_ct.id;
    return public.wm_fiche_artiste(p_id);
  end if;
  if not (v_p.attrs ? p_cle) then raise exception 'Caractéristique inconnue.'; end if;
  v_eff := public.wm_attrs_effectifs(v_p.attrs, v_ct.progres);
  if (v_eff ->> p_cle)::int >= 20 then raise exception 'Cette caractéristique est déjà au maximum.'; end if;
  if public.wm_plafond_points(v_p.niveau, v_p.potentiel, v_ct.progres) <= 0 then
    raise exception '% a atteint son potentiel : il ne progressera plus.', v_p.nom;
  end if;
  update public.wm_contrats
     set entrainement = p_cle, xp = case when entrainement = p_cle then xp else 0 end
   where id = v_ct.id;
  return public.wm_fiche_artiste(p_id);
end $$;

-- ---------- 9. Projets ----------
create or replace function public.wm_projets()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir tes projets.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;

  return jsonb_build_object(
    'argent', v_label.argent, 'studio', v_label.studio,
    'studio_cout', case v_label.studio when 1 then 6000 when 2 then 18000 when 3 then 50000 end,
    'types', jsonb_build_array(
      public.wm_projet_def('single') || '{"type":"single","studio_min":1}'::jsonb,
      public.wm_projet_def('ep')     || '{"type":"ep","studio_min":1}'::jsonb,
      public.wm_projet_def('album')  || '{"type":"album","studio_min":2}'::jsonb),
    'artistes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.artist_id, 'nom', p.nom, 'photo', a.photo_url,
        'niveau', public.wm_niveau_effectif(p.niveau, c.progres),
        'restant_s', greatest(0, round(extract(epoch from (c.fin_le - now())))),
        'forme', round(c.forme)::int,
        'occupe', exists (select 1 from public.wm_projets pr where pr.user_id = v_uid and pr.artist_id = c.artist_id and pr.etat = 'production'),
        'salaire', round(p.salaire * (1 + 0.05 * public.wm_progres_total(c.progres))),
        'qualite', jsonb_build_object(
          'basique',  round(public.wm_qualite_base(public.wm_attrs_effectifs(p.attrs, c.progres), 'basique',  v_label.studio, round(c.forme)::int)),
          'standard', round(public.wm_qualite_base(public.wm_attrs_effectifs(p.attrs, c.progres), 'standard', v_label.studio, round(c.forme)::int)),
          'premium',  round(public.wm_qualite_base(public.wm_attrs_effectifs(p.attrs, c.progres), 'premium',  v_label.studio, round(c.forme)::int)))
      ) order by p.niveau desc, p.nom)
      from public.wm_contrats c
      join public.wm_profils p on p.artist_id = c.artist_id
      join public.artists a on a.id = c.artist_id
      where c.user_id = v_uid and c.actif
    ), '[]'::jsonb),
    'projets', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', pr.id, 'artiste_id', pr.artist_id, 'nom', p.nom, 'photo', a.photo_url,
        'type', pr.type, 'titre', pr.titre, 'tier', pr.tier, 'cout', pr.cout,
        'duree_s', pr.duree_s,
        'restant_s', greatest(0, round(extract(epoch from (pr.sortie_le - now())))),
        'etat', pr.etat, 'qualite', pr.qualite,
        'ventes_total', pr.ventes_total, 'ventes_encaissees', pr.ventes_encaissees
      ) order by (pr.etat = 'production') desc, pr.sortie_le desc)
      from (
        select * from public.wm_projets
        where user_id = v_uid and etat <> 'annule'
        order by (etat = 'production') desc, sortie_le desc limit 20
      ) pr
      join public.wm_profils p on p.artist_id = pr.artist_id
      join public.artists a on a.id = pr.artist_id
    ), '[]'::jsonb)
  );
end $$;

create or replace function public.wm_lancer_projet(p_id uuid, p_type text, p_titre text, p_tier text)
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
  v_def jsonb;
  v_titre text := btrim(coalesce(p_titre, ''));
  v_dem integer;
  v_cout integer;
  v_duree integer;
begin
  if v_uid is null then raise exception 'Connecte-toi pour lancer un projet.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  if p_type not in ('single', 'ep', 'album') then raise exception 'Type de projet inconnu.'; end if;
  if p_tier not in ('basique', 'standard', 'premium') then raise exception 'Gamme de production inconnue.'; end if;
  if char_length(v_titre) < 1 or char_length(v_titre) > 40 then raise exception 'Le titre doit faire de 1 à 40 caractères.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  select * into v_ct from public.wm_contrats where user_id = v_uid and artist_id = p_id and actif;
  if not found then raise exception 'Cet artiste n''est pas dans ton label.'; end if;
  select * into v_p from public.wm_profils where artist_id = p_id;
  if p_type = 'album' and v_label.studio < 2 then raise exception 'Il faut un studio de niveau 2 pour produire un album.'; end if;
  if exists (select 1 from public.wm_projets where user_id = v_uid and artist_id = p_id and etat = 'production') then
    raise exception '% travaille déjà sur un projet.', v_p.nom;
  end if;
  v_def := public.wm_projet_def(p_type);
  v_duree := (v_def ->> 'duree_s')::int;
  if now() + v_duree * interval '1 second' > v_ct.fin_le then
    raise exception 'Le contrat de % se termine avant la sortie : prolonge-le d''abord.', v_p.nom;
  end if;
  v_dem := round(v_p.salaire * (1 + 0.05 * public.wm_progres_total(v_ct.progres)));
  v_cout := round(v_dem * (v_def ->> 'cout')::numeric * public.wm_tier_coef(p_tier));
  if v_label.argent < v_cout then raise exception 'Pas assez d''argent : ce projet coûte % $.', v_cout; end if;

  update public.wm_labels set argent = argent - v_cout where user_id = v_uid;
  insert into public.wm_projets (user_id, artist_id, type, titre, tier, cout, debut_le, sortie_le, duree_s)
  values (v_uid, p_id, p_type, v_titre, p_tier, v_cout, now(), now() + v_duree * interval '1 second', v_duree);
  insert into public.wm_finances (user_id, categorie, libelle, montant)
  values (v_uid, 'production', (v_def ->> 'nom') || ' : ' || v_titre, -v_cout);
  return public.wm_projets();
end $$;

create or replace function public.wm_annuler_projet(p_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_pr public.wm_projets%rowtype;
  v_rembours integer;
begin
  if v_uid is null then raise exception 'Connecte-toi pour annuler un projet.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_pr from public.wm_projets where id = p_id and user_id = v_uid and etat = 'production' for update;
  if not found then raise exception 'Projet introuvable.'; end if;
  v_rembours := round(v_pr.cout * 0.5);
  update public.wm_projets set etat = 'annule' where id = v_pr.id;
  update public.wm_labels set argent = argent + v_rembours where user_id = v_uid;
  insert into public.wm_finances (user_id, categorie, libelle, montant)
  values (v_uid, 'production', 'Projet annulé : ' || v_pr.titre || ' (50 % remboursés)', v_rembours);
  return public.wm_projets();
end $$;

create or replace function public.wm_ameliorer_studio()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_cout integer;
begin
  if v_uid is null then raise exception 'Connecte-toi pour améliorer ton studio.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  if v_label.studio >= 4 then raise exception 'Ton studio est déjà au niveau maximum.'; end if;
  v_cout := case v_label.studio when 1 then 6000 when 2 then 18000 else 50000 end;
  if v_label.argent < v_cout then raise exception 'Pas assez d''argent : l''amélioration coûte % $.', v_cout; end if;
  update public.wm_labels set argent = argent - v_cout, studio = studio + 1 where user_id = v_uid;
  insert into public.wm_finances (user_id, categorie, libelle, montant)
  values (v_uid, 'studio', 'Studio niveau ' || (v_label.studio + 1), -v_cout);
  return public.wm_projets();
end $$;

-- ---------- 10. Finances : cadences en direct et journal ----------
create or replace function public.wm_finances()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir tes finances.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  return public.wm_taux(v_uid) || jsonb_build_object(
    'argent', v_label.argent,
    'journal', coalesce((
      select jsonb_agg(jsonb_build_object('il_y_a_s', round(extract(epoch from (now() - j.cree_le))), 'libelle', j.libelle, 'montant', j.montant) order by j.id desc)
      from (select * from public.wm_finances where user_id = v_uid order by id desc limit 30) j
    ), '[]'::jsonb),
    'evenements', coalesce((
      select jsonb_agg(jsonb_build_object('il_y_a_s', round(extract(epoch from (now() - e.cree_le))), 'texte', e.texte) order by e.id desc)
      from (select * from public.wm_evenements where user_id = v_uid order by id desc limit 12) e
    ), '[]'::jsonb)
  );
end $$;

-- ---------- 11. Fin des semaines ----------
drop function if exists public.wm_continuer(integer);

-- ---------- 12. Droits ----------
revoke all on function public.wm_duree_contrat(integer)                                  from public, anon, authenticated;
revoke all on function public.wm_revenu_min(numeric, numeric, numeric)                   from public, anon, authenticated;
revoke all on function public.wm_poids_ventes(integer)                                   from public, anon, authenticated;
revoke all on function public.wm_regler(uuid)                                            from public, anon, authenticated;
revoke all on function public.wm_taux(uuid)                                              from public, anon, authenticated;
revoke all on function public.wm_etat()                                                  from public, anon;
revoke all on function public.wm_proposer_contrat(uuid, integer, integer, integer, boolean) from public, anon;
revoke all on function public.wm_liberer(uuid)                                           from public, anon;
revoke all on function public.wm_observer(uuid)                                          from public, anon;
revoke all on function public.wm_fiche_artiste(uuid)                                     from public, anon;
revoke all on function public.wm_promo(uuid)                                             from public, anon;
revoke all on function public.wm_effectif()                                              from public, anon;
revoke all on function public.wm_entrainer(uuid, text)                                   from public, anon;
revoke all on function public.wm_projets()                                               from public, anon;
revoke all on function public.wm_lancer_projet(uuid, text, text, text)                   from public, anon;
revoke all on function public.wm_annuler_projet(uuid)                                    from public, anon;
revoke all on function public.wm_ameliorer_studio()                                      from public, anon;
revoke all on function public.wm_finances()                                              from public, anon;
grant execute on function public.wm_etat()                                               to authenticated;
grant execute on function public.wm_proposer_contrat(uuid, integer, integer, integer, boolean) to authenticated;
grant execute on function public.wm_liberer(uuid)                                        to authenticated;
grant execute on function public.wm_observer(uuid)                                       to authenticated;
grant execute on function public.wm_fiche_artiste(uuid)                                  to authenticated;
grant execute on function public.wm_promo(uuid)                                          to authenticated;
grant execute on function public.wm_effectif()                                           to authenticated;
grant execute on function public.wm_entrainer(uuid, text)                                to authenticated;
grant execute on function public.wm_projets()                                            to authenticated;
grant execute on function public.wm_lancer_projet(uuid, text, text, text)                to authenticated;
grant execute on function public.wm_annuler_projet(uuid)                                 to authenticated;
grant execute on function public.wm_ameliorer_studio()                                   to authenticated;
grant execute on function public.wm_finances()                                           to authenticated;
