-- Wave Manager — objectifs, classement, contrats renouvelés et notoriété rééquilibrée.
-- À passer après wave-manager-bloc.sql. Argent de jeu uniquement. Sans danger à rejouer.
--
--  Objectifs    wm_objectifs()  wm_objectif_reclamer(code)   une suite de buts, chacun avec une récompense (argent et notoriété).
--  Classement   wm_classement()                              les labels de tous les joueurs, par notoriété.
--  Contrats     wm_auto(id, etat)                            renouvellement automatique (activé par défaut) tant que le joueur revient.
--  Absents      tâche wm-absents (toutes les 30 min)         au-delà de 48 h sans visite, les artistes échus redeviennent libres.
--  Équilibrage  revenu courant ×2 (au lieu de ×3), un quart hors ligne, staff et studio plus chers.
--  Notoriété    un point par heure (avant : toutes les 5 min) ; elle vient surtout des sorties, et pèse vraiment sur le recrutement.
-- RETRAIT : select cron.unschedule('wm-absents') ; remettre wm_regler, wm_taux, wm_etat, wm_encheres (bloc), wm_proposer_contrat,
--           wm_fiche_artiste (revue), wm_effectif, wm_projets, wm_ameliorer_studio, wm_revenu_min (temps-reel), wm_staff_prix (bloc), puis supprimer les fonctions ci-dessous et la table wm_objectifs_faits.

-- ---------- 1. Colonnes et table ----------
alter table public.wm_labels   add column if not exists vu_le timestamptz not null default now();
alter table public.wm_contrats add column if not exists auto boolean not null default true;
alter table public.wm_contrats add column if not exists duree_s integer not null default 21600 check (duree_s >= 60);

create table if not exists public.wm_objectifs_faits (
  user_id uuid not null references auth.users(id) on delete cascade,
  code    text not null,
  fait_le timestamptz not null default now(),
  primary key (user_id, code)
);
alter table public.wm_objectifs_faits enable row level security;
revoke all on public.wm_objectifs_faits from anon, authenticated;

-- La durée signée est retenue pour le renouvellement (signature et prolongation écrivent toujours la prime).
create or replace function public.wm_contrat_duree()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    new.duree_s := greatest(60, round(extract(epoch from (new.fin_le - new.debut_le))));
  elsif new.fin_le > old.fin_le then
    new.duree_s := greatest(60, round(extract(epoch from (new.fin_le - greatest(old.fin_le, now())))));
  end if;
  return new;
end $$;
drop trigger if exists wm_contrat_duree on public.wm_contrats;
create trigger wm_contrat_duree before insert or update of prime on public.wm_contrats for each row execute function public.wm_contrat_duree();

-- ---------- 2. Notoriété exigée par un artiste ----------
-- Libre jusqu'au niveau 45, puis deux points par niveau (niveau 60 : 30, niveau 80 : 70, niveau 95 : 100).
create or replace function public.wm_notoriete_requise(p_niveau integer)
returns integer language sql immutable set search_path = public
as $$ select greatest(0, 2 * (p_niveau - 45)); $$;

-- 1 = il vient à son prix ; jusqu'à 1,3 = réticent, il demande plus ; 1,6 = hors de portée.
create or replace function public.wm_exigence(p_niveau integer, p_notoriete integer)
returns numeric language sql immutable set search_path = public
as $$
  select case when p_notoriete < public.wm_notoriete_requise(p_niveau) then 1.6
              else 1 + greatest(0, 2 * (p_niveau - 45) + 15 - p_notoriete) * 0.02 end::numeric;
$$;

-- ---------- 2 bis. Équilibrage ----------
-- Revenu courant : deux fois le salaire demandé (avant : trois) ; les sorties redeviennent le meilleur moyen de gagner.
create or replace function public.wm_revenu_min(p_dem numeric, p_forme numeric, p_moral numeric)
returns numeric language sql immutable set search_path = public
as $$
  select p_dem * 2.0 * (0.55 + 0.45 * p_forme / 100.0) * case when p_moral < 40 then 0.85 else 1 end;
$$;

create or replace function public.wm_staff_prix(p_niveau integer)
returns integer language sql immutable set search_path = public
as $$ select (array[3000, 12000, 60000, 300000, 1500000])[p_niveau]; $$;

-- ---------- 3. Objectifs ----------
create or replace function public.wm_objectifs_def()
returns table (ord integer, code text, titre text, descr text, mesure text, but bigint, argent integer, notoriete integer, ecran text)
language sql immutable set search_path = public
as $$
  select * from (values
    (1, 'signer1', 'Premier contrat', 'Signe un artiste.', 'contrats', 1::bigint, 2000, 1, 'Recrutement'),
    (2, 'single1', 'Premier single', 'Sors un titre avec un de tes artistes.', 'sorties', 1::bigint, 3000, 2, 'Projets'),
    (3, 'effectif3', 'Une vraie équipe', 'Aie trois artistes sous contrat en même temps.', 'effectif', 3::bigint, 4000, 2, 'Recrutement'),
    (4, 'entrainer1', 'Au travail', 'Fais gagner un point à un artiste à l''entraînement.', 'points', 1::bigint, 3000, 1, 'Effectif'),
    (5, 'staff1', 'Bien entouré', 'Recrute un membre du staff.', 'staff', 1::bigint, 4000, 2, 'Staff'),
    (6, 'studio2', 'Meilleur son', 'Passe ton studio au niveau 2.', 'studio', 2::bigint, 6000, 3, 'Projets'),
    (7, 'sorties5', 'Cadence de sortie', 'Sors cinq projets.', 'sorties', 5::bigint, 8000, 3, 'Projets'),
    (8, 'qualite60', 'Bonne critique', 'Sors un projet noté 60 ou plus.', 'qualite', 60::bigint, 8000, 3, 'Projets'),
    (9, 'album1', 'Premier album', 'Sors un album.', 'albums', 1::bigint, 12000, 4, 'Projets'),
    (10, 'gain100k', 'Rentable', 'Gagne 100 000 $ au total.', 'gains', 100000::bigint, 15000, 4, 'Finances'),
    (11, 'effectif6', 'Écurie', 'Aie six artistes sous contrat en même temps.', 'effectif', 6::bigint, 15000, 4, 'Recrutement'),
    (12, 'enchere1', 'Adjugé !', 'Remporte une enchère.', 'encheres', 1::bigint, 12000, 4, 'Enchères'),
    (13, 'qualite75', 'Coup de cœur', 'Sors un projet noté 75 ou plus.', 'qualite', 75::bigint, 25000, 6, 'Projets'),
    (14, 'studio3', 'Studio pro', 'Passe ton studio au niveau 3.', 'studio', 3::bigint, 25000, 5, 'Projets'),
    (15, 'sorties25', 'Catalogue', 'Sors vingt-cinq projets.', 'sorties', 25::bigint, 40000, 6, 'Projets'),
    (16, 'artiste70', 'Tête d''affiche', 'Signe un artiste de niveau 70 ou plus.', 'niveau', 70::bigint, 50000, 6, 'Recrutement'),
    (17, 'gain1m', 'Premier million', 'Gagne 1 000 000 $ au total.', 'gains', 1000000::bigint, 100000, 8, 'Finances'),
    (18, 'staff10', 'Bureau complet', 'Cumule dix niveaux de staff.', 'staff', 10::bigint, 80000, 8, 'Staff'),
    (19, 'studio4', 'Studio de légende', 'Passe ton studio au niveau 4.', 'studio', 4::bigint, 100000, 10, 'Projets'),
    (20, 'qualite85', 'Chef-d''œuvre', 'Sors un projet noté 85 ou plus.', 'qualite', 85::bigint, 120000, 10, 'Projets'),
    (21, 'sorties100', 'Cent sorties', 'Sors cent projets.', 'sorties', 100::bigint, 250000, 12, 'Projets'),
    (22, 'gain10m', 'Major', 'Gagne 10 000 000 $ au total.', 'gains', 10000000::bigint, 500000, 15, 'Finances'),
    (23, 'artiste90', 'Superstar', 'Signe un artiste de niveau 90 ou plus.', 'niveau', 90::bigint, 1000000, 20, 'Recrutement')
  ) t(ord, code, titre, descr, mesure, but, argent, notoriete, ecran);
$$;

create or replace function public.wm_mesures(p_uid uuid)
returns jsonb language sql stable security definer set search_path = public
as $$
  select jsonb_build_object(
    'contrats', (select count(*) from public.wm_contrats where user_id = p_uid),
    'effectif', (select count(*) from public.wm_contrats where user_id = p_uid and actif),
    'points',   (select coalesce(max(public.wm_progres_total(progres)), 0) from public.wm_contrats where user_id = p_uid),
    'niveau',   (select coalesce(max(p.niveau), 0) from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id where c.user_id = p_uid),
    'sorties',  (select count(*) from public.wm_projets where user_id = p_uid and etat = 'sorti'),
    'albums',   (select count(*) from public.wm_projets where user_id = p_uid and etat = 'sorti' and type = 'album'),
    'qualite',  (select coalesce(max(qualite), 0) from public.wm_projets where user_id = p_uid and etat = 'sorti'),
    'staff',    (select coalesce(sum(niveau), 0) from public.wm_staff where user_id = p_uid),
    'encheres', (select count(*) from public.wm_encheres where meneur = p_uid and etat = 'conclue'),
    'studio',   (select studio from public.wm_labels where user_id = p_uid),
    'gains',    (select gain_total from public.wm_labels where user_id = p_uid));
$$;

create or replace function public.wm_objectifs_prets(p_uid uuid)
returns integer language sql stable security definer set search_path = public
as $$
  with m as (select public.wm_mesures(p_uid) j)
  select count(*)::int from public.wm_objectifs_def() d, m
  where (m.j ->> d.mesure)::bigint >= d.but
    and not exists (select 1 from public.wm_objectifs_faits f where f.user_id = p_uid and f.code = d.code);
$$;

create or replace function public.wm_objectifs()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_m jsonb;
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir tes objectifs.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  v_m := public.wm_mesures(v_uid);
  return jsonb_build_object(
    'argent', v_label.argent, 'notoriete', v_label.notoriete,
    'faits', (select count(*) from public.wm_objectifs_faits where user_id = v_uid),
    'total', (select count(*) from public.wm_objectifs_def()),
    'objectifs', coalesce((
      select jsonb_agg(jsonb_build_object('code', d.code, 'titre', d.titre, 'description', d.descr, 'but', d.but,
        'valeur', least(d.but, (v_m ->> d.mesure)::bigint), 'pret', (v_m ->> d.mesure)::bigint >= d.but,
        'argent', d.argent, 'notoriete', d.notoriete, 'ecran', d.ecran)
        order by ((v_m ->> d.mesure)::bigint >= d.but) desc, d.ord)
      from public.wm_objectifs_def() d
      where not exists (select 1 from public.wm_objectifs_faits f where f.user_id = v_uid and f.code = d.code)), '[]'::jsonb));
end $$;

create or replace function public.wm_objectif_reclamer(p_code text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_d record;
begin
  if v_uid is null then raise exception 'Connecte-toi pour réclamer ta récompense.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  select * into v_d from public.wm_objectifs_def() d where d.code = p_code;
  if not found then raise exception 'Objectif inconnu.'; end if;
  perform public.wm_regler(v_uid);
  perform 1 from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  if (public.wm_mesures(v_uid) ->> v_d.mesure)::bigint < v_d.but then raise exception 'Cet objectif n''est pas encore atteint.'; end if;
  insert into public.wm_objectifs_faits (user_id, code) values (v_uid, p_code) on conflict do nothing;
  if not found then raise exception 'Récompense déjà reçue.'; end if;
  update public.wm_labels set argent = argent + v_d.argent, notoriete = notoriete + v_d.notoriete where user_id = v_uid;
  insert into public.wm_finances (user_id, categorie, libelle, montant) values (v_uid, 'objectifs', 'Objectif : ' || v_d.titre, v_d.argent);
  return public.wm_objectifs();
end $$;

-- ---------- 4. Classement des labels ----------
create or replace function public.wm_classement()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir le classement.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  return (
    with r as (
      select l.user_id, l.nom, l.notoriete, l.gain_total, l.studio, rank() over (order by l.notoriete desc, l.gain_total desc) rang
      from public.wm_labels l)
    select jsonb_build_object('total', (select count(*) from r), 'mon_rang', (select rang from r where user_id = v_uid),
      'labels', coalesce(jsonb_agg(jsonb_build_object(
        'rang', r.rang, 'nom', r.nom, 'directeur', p.pseudo, 'notoriete', r.notoriete, 'gains', r.gain_total, 'studio', r.studio, 'moi', r.user_id = v_uid,
        'effectif', (select count(*) from public.wm_contrats c where c.user_id = r.user_id and c.actif),
        'sorties', (select count(*) from public.wm_projets pr where pr.user_id = r.user_id and pr.etat = 'sorti'),
        'vedette', v.nom, 'vedette_photo', v.photo) order by r.rang), '[]'::jsonb))
    from r
    left join public.profiles p on p.id = r.user_id
    left join lateral (
      select pf.nom, a.photo_url photo from public.wm_contrats c join public.wm_profils pf on pf.artist_id = c.artist_id join public.artists a on a.id = c.artist_id
      where c.user_id = r.user_id and c.actif order by pf.niveau desc limit 1) v on true
    where r.rang <= 50 or r.user_id = v_uid);
end $$;

-- ---------- 5. Renouvellement automatique, artistes des joueurs absents ----------
create or replace function public.wm_auto(p_id uuid, p_etat boolean)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Connecte-toi pour gérer ce contrat.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  update public.wm_contrats set auto = coalesce(p_etat, true) where user_id = v_uid and artist_id = p_id and actif;
  if not found then raise exception 'Cet artiste n''est pas dans ton label.'; end if;
  return public.wm_fiche_artiste(p_id);
end $$;

create or replace function public.wm_absents()
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_l record;
begin
  for v_l in
    select l.user_id from public.wm_labels l
    where l.vu_le < now() - interval '48 hours'
      and exists (select 1 from public.wm_contrats c where c.user_id = l.user_id and c.actif and c.fin_le <= now())
    limit 200
  loop
    perform public.wm_regler(v_l.user_id);
  end loop;
end $$;

-- ---------- 6. Fonctions redéfinies ----------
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
  v_primes numeric := 0; v_bonus_type integer;
begin
  perform public.wm_encheres_cloturer();
  select * into v_label from public.wm_labels where user_id = p_uid for update;
  if not found then return null; end if;
  v_t0 := greatest(v_label.maj_le, v_now - interval '12 hours');
  v_secs := extract(epoch from (v_now - v_t0));
  if v_secs < 1 then
    return jsonb_build_object('secondes', 0, 'gains', 0, 'evenements', '[]'::jsonb);
  end if;

  -- Renouvellement automatique : un contrat échu repart pour la même durée contre la prime habituelle (six minutes de salaire).
  -- Au-delà de 48 h sans visite, plus rien n'est renouvelé : les artistes redeviennent libres pour les autres labels.
  if v_label.vu_le > v_now - interval '48 hours' then
    for v_ct in
      select c.id, c.salaire, c.fin_le, c.duree_s, p.nom from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id
      where c.user_id = p_uid and c.actif and c.auto and c.fin_le <= v_now order by c.id
    loop
      v_n := floor(extract(epoch from (v_now - v_ct.fin_le)) / v_ct.duree_s)::int + 1;
      v_k := least(v_n, ceil(43200.0 / v_ct.duree_s)::int);          -- on ne paie que ce qui a pu rapporter (12 h au plus)
      update public.wm_contrats set fin_le = fin_le + v_n * v_ct.duree_s * interval '1 second' where id = v_ct.id;
      v_primes := v_primes + 6.0 * v_ct.salaire * v_k;
      insert into public.wm_finances (user_id, categorie, libelle, montant)
      values (p_uid, 'primes', 'Contrat renouvelé : ' || v_ct.nom, -6 * v_ct.salaire * v_k);
      v_ev := v_ev || jsonb_build_array('Le contrat de ' || v_ct.nom || ' est renouvelé automatiquement.');
    end loop;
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
    v_rev := v_taux * (v_dt + v_promo) * (1 + 0.06 * public.wm_staff_niv(p_uid, 'manager'));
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
                     * ((v_ct.forme + v_forme) / 200.0) * (1 + 0.1 * (v_label.studio - 1)) * (1 + 0.12 * public.wm_staff_niv(p_uid, 'coach')) / 60.0 * v_dt;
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
    v_q := greatest(5, least(99, round(v_q + 2 * public.wm_staff_niv(p_uid, 'ingenieur'))));
    update public.wm_projets
       set etat = 'sorti', qualite = v_q,
           ventes_total = round(round(v_pr.dem * (1 + 0.05 * public.wm_progres_total(v_pr.progres))) * (v_def ->> 'ventes')::numeric * power(v_q / 100.0, 2))
     where id = v_pr.id;
    v_bonus_type := case v_pr.type when 'album' then 4 when 'ep' then 2 else 1 end;
    v_bonus := v_bonus + v_bonus_type * case when v_q >= 75 then 3 when v_q >= 60 then 2 when v_q >= 45 then 1 else 0 end;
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
    v_pay := round(v_pay * (1 + 0.08 * public.wm_staff_niv(p_uid, 'presse')));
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

  v_charges := (20 + public.wm_staff_cout_min(p_uid)) / 60.0 * v_secs;
  v_gains := v_rev_tot - v_sal_tot - v_ent_tot - v_charges;
  if v_secs > 600 and v_gains > 0 then v_gains := v_gains * 0.25; end if;      -- hors ligne : un quart du bénéfice courant
  v_gains := v_gains + v_ventes;                                              -- les ventes des sorties sont dues en entier

  -- Notoriété : un point par heure de bénéfice ; l'essentiel vient des sorties réussies et des objectifs
  v_frac := v_label.notor_frac + case when v_gains > 0 then v_secs / 3600.0 else 0 end;
  v_notor := floor(v_frac)::int;
  v_frac := v_frac - v_notor;

  update public.wm_labels
     set argent = greatest(0, argent + round(v_gains - v_primes)), gain_total = gain_total + round(greatest(0, v_gains)),
         maj_le = v_now, notor_frac = v_frac, notoriete = notoriete + v_notor + v_bonus
   where user_id = p_uid
   returning * into v_label;

  for v_texte in select jsonb_array_elements_text(v_ev) loop
    insert into public.wm_evenements (user_id, texte) values (p_uid, v_texte);
    perform public.wm_message_ajouter(p_uid, 'Ton label',
      case when v_texte like '%sort : qualit%' then 'Nouvelle sortie' when v_texte like '%contrat%' then 'Contrat'
           when v_texte like '%progresse%' or v_texte like '%progresser%' then 'Progression' when v_texte like '%moral%' then 'Moral' else 'Info' end,
      v_texte);
  end loop;
  delete from public.wm_evenements where user_id = p_uid and id < (select coalesce(min(id), 0) from (
    select id from public.wm_evenements where user_id = p_uid order by id desc limit 40) x);

  return jsonb_build_object('secondes', round(v_secs), 'gains', round(v_gains - v_primes), 'evenements', v_ev);
end $$;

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
    v_rev := v_rev + v_taux * (1 + 0.06 * public.wm_staff_niv(p_uid, 'manager')); v_sal := v_sal + v_ct.salaire / 60.0;
    if v_ct.entrainement is not null then v_ent := v_ent + v_dem * 0.2 / 60.0; end if;
    v_arts := v_arts || jsonb_build_array(jsonb_build_object('nom', v_ct.nom, 'revenu_s', round(v_taux * (1 + 0.06 * public.wm_staff_niv(p_uid, 'manager')), 2), 'salaire_s', round(v_ct.salaire / 60.0, 2)));
  end loop;
  for v_pr in
    select pr.* from public.wm_projets pr where pr.user_id = p_uid and pr.etat = 'sorti' and pr.sortie_le < v_now
      and pr.sortie_le + (8 * pr.duree_s) * interval '1 second' > v_now
  loop
    v_k := floor(extract(epoch from (v_now - v_pr.sortie_le)) / v_pr.duree_s)::int;
    v_r := v_pr.ventes_total * public.wm_poids_ventes(v_k) / v_pr.duree_s * (1 + 0.08 * public.wm_staff_niv(p_uid, 'presse'));
    v_ventes := v_ventes + v_r;
    v_projs := v_projs || jsonb_build_array(jsonb_build_object('titre', v_pr.titre, 'ventes_s', round(v_r, 2)));
  end loop;
  return jsonb_build_object(
    'revenu_s', round(v_rev, 2), 'ventes_s', round(v_ventes, 2), 'salaires_s', round(v_sal, 2),
    'entrainement_s', round(v_ent, 2), 'charges_s', round((20 + public.wm_staff_cout_min(p_uid)) / 60.0, 2),
    'net_s', round(v_rev + v_ventes - v_sal - v_ent - (20 + public.wm_staff_cout_min(p_uid)) / 60.0, 2),
    'artistes', v_arts, 'projets', v_projs, 'gain_total', v_label.gain_total);
end $$;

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
  update public.wm_labels set vu_le = now() where user_id = v_uid;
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
      'gain_total', v_label.gain_total,
      'objectifs_prets', public.wm_objectifs_prets(v_uid),
      'non_lus', (select count(*) from public.wm_messages m where m.user_id = v_uid and not m.lu)
    ) end
  );
end $$;

create or replace function public.wm_encheres()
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
  if v_uid is null then raise exception 'Connecte-toi pour voir les enchères.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  perform public.wm_encheres_renouveler();
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  return jsonb_build_object(
    'argent', v_label.argent,
    'places_libres', 8 - (select count(*) from public.wm_contrats c where c.user_id = v_uid and c.actif),
    'encheres', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', e.id, 'artist_id', e.artist_id, 'nom', p.nom, 'photo', (select a.photo_url from public.artists a where a.id = e.artist_id), 'style', p.style, 'niveau', p.niveau,
        'salaire', p.salaire, 'mise', e.mise, 'nb_mises', e.nb_mises,
        'restant_s', greatest(0, round(extract(epoch from (e.fin_le - now())))),
        'meneur', e.meneur = v_uid,
        'prochaine', case when e.meneur is null then e.mise else e.mise + greatest(100, ceil(e.mise * 0.05)::int) end
      ) order by e.fin_le)
      from public.wm_encheres e join public.wm_profils p on p.artist_id = e.artist_id
      where e.etat = 'ouverte'), '[]'::jsonb),
    'resultats', coalesce((
      select jsonb_agg(jsonb_build_object('nom', p.nom, 'mise', e.mise, 'etat', e.etat, 'gagne', e.meneur = v_uid, 'il_y_a_s', round(extract(epoch from (now() - e.fin_le)))) order by e.fin_le desc)
      from (select * from public.wm_encheres where etat <> 'ouverte' and meneur is not null order by fin_le desc limit 6) e
      join public.wm_profils p on p.artist_id = e.artist_id), '[]'::jsonb)
  );
end $$;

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

  v_requis := public.wm_exigence(v_p.niveau, v_label.notoriete);
  v_f := case p_duree when 26 then 0.92 when 52 then 1 when 104 then 1.04 else 1.07 end;
  v_r := (0.7 * p_salaire / v_p.salaire + 0.3 * p_prime / (6.0 * v_p.salaire)) * v_f;
  v_x := v_requis / v_f;
  v_contre := jsonb_build_object('duree', p_duree,
                                 'salaire', (ceil(v_p.salaire * v_x / 10) * 10)::integer,
                                 'prime', (ceil(6 * v_p.salaire * v_x / 10) * 10)::integer);

  if v_requis > 1.5 then
    v_verdict := 'refus'; v_msg := 'Il ne croit pas assez en ton label : il lui faut ' || public.wm_notoriete_requise(v_p.niveau) || ' de notoriété (tu en as ' || v_label.notoriete || ').';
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
  v_ratio := public.wm_exigence(v_p.niveau, v_label.notoriete);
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
    'revenu_estime', round(v_p.salaire * 2.0 * 0.86),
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
    'exigence', round(v_ratio, 2), 'notoriete_requise', public.wm_notoriete_requise(v_p.niveau),
    'contrat', case when v_mien then jsonb_build_object(
        'salaire', v_ct.salaire, 'prime', v_ct.prime,
        'restant_s', round(v_reste), 'auto', v_ct.auto,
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
        'auto', c.auto, 'promo_s', greatest(0, coalesce(round(extract(epoch from (c.promo_fin - now()))), 0)), 'promo_recharge_s', greatest(0, round(extract(epoch from (c.promo_dispo - now())))), 'promo', c.promo_fin is not null and c.promo_fin > now(),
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
    'studio_cout', case v_label.studio when 1 then 6000 when 2 then 40000 when 3 then 250000 end,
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
  v_cout := case v_label.studio when 1 then 6000 when 2 then 40000 else 250000 end;
  if v_label.argent < v_cout then raise exception 'Pas assez d''argent : l''amélioration coûte % $.', v_cout; end if;
  update public.wm_labels set argent = argent - v_cout, studio = studio + 1 where user_id = v_uid;
  insert into public.wm_finances (user_id, categorie, libelle, montant)
  values (v_uid, 'studio', 'Studio niveau ' || (v_label.studio + 1), -v_cout);
  return public.wm_projets();
end $$;

-- ---------- 7. Droits et tâche ----------
revoke all on function public.wm_contrat_duree() from public, anon, authenticated;
revoke all on function public.wm_notoriete_requise(integer) from public, anon, authenticated;
revoke all on function public.wm_exigence(integer, integer) from public, anon, authenticated;
revoke all on function public.wm_objectifs_def() from public, anon, authenticated;
revoke all on function public.wm_mesures(uuid) from public, anon, authenticated;
revoke all on function public.wm_objectifs_prets(uuid) from public, anon, authenticated;
revoke all on function public.wm_absents() from public, anon, authenticated;
revoke all on function public.wm_revenu_min(numeric, numeric, numeric) from public, anon, authenticated;
revoke all on function public.wm_staff_prix(integer) from public, anon, authenticated;
revoke all on function public.wm_regler(uuid) from public, anon, authenticated;
revoke all on function public.wm_taux(uuid) from public, anon, authenticated;
revoke all on function public.wm_objectifs() from public, anon;
grant execute on function public.wm_objectifs() to authenticated;
revoke all on function public.wm_objectif_reclamer(text) from public, anon;
grant execute on function public.wm_objectif_reclamer(text) to authenticated;
revoke all on function public.wm_classement() from public, anon;
grant execute on function public.wm_classement() to authenticated;
revoke all on function public.wm_auto(uuid, boolean) from public, anon;
grant execute on function public.wm_auto(uuid, boolean) to authenticated;
revoke all on function public.wm_etat() from public, anon;
grant execute on function public.wm_etat() to authenticated;
revoke all on function public.wm_encheres() from public, anon;
grant execute on function public.wm_encheres() to authenticated;
revoke all on function public.wm_effectif() from public, anon;
grant execute on function public.wm_effectif() to authenticated;
revoke all on function public.wm_projets() from public, anon;
grant execute on function public.wm_projets() to authenticated;
revoke all on function public.wm_ameliorer_studio() from public, anon;
grant execute on function public.wm_ameliorer_studio() to authenticated;
revoke all on function public.wm_fiche_artiste(uuid) from public, anon;
grant execute on function public.wm_fiche_artiste(uuid) to authenticated;
revoke all on function public.wm_proposer_contrat(uuid, integer, integer, integer, boolean) from public, anon;
grant execute on function public.wm_proposer_contrat(uuid, integer, integer, integer, boolean) to authenticated;
select cron.schedule('wm-absents', '*/30 * * * *', 'select public.wm_absents()');
