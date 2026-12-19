-- Wave Manager — projets à produire, progression des artistes, studio.
-- Étend sql/wave-manager-fm.sql (à passer après). Tout se joue côté serveur, en argent de jeu uniquement.

-- ---------- 1. Colonnes et tables ----------
alter table public.wm_labels   add column if not exists studio smallint not null default 1 check (studio between 1 and 4);
alter table public.wm_contrats add column if not exists progres jsonb not null default '{}'::jsonb;   -- points gagnés par caractéristique
alter table public.wm_contrats add column if not exists entrainement text;                           -- caractéristique travaillée
alter table public.wm_contrats add column if not exists xp integer not null default 0;

create table if not exists public.wm_projets (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references auth.users(id) on delete cascade,
  artist_id        uuid not null references public.artists(id) on delete cascade,
  type             text not null check (type in ('single', 'ep', 'album')),
  titre            text not null check (char_length(titre) between 1 and 40),
  tier             text not null check (tier in ('basique', 'standard', 'premium')),
  cout             integer not null,
  debut_semaine    integer not null,
  sortie_semaine   integer not null,
  etat             text not null default 'production' check (etat in ('production', 'sorti', 'annule')),
  qualite          smallint,
  ventes_total     bigint not null default 0,
  ventes_encaissees bigint not null default 0,
  cree_le          timestamptz not null default now()
);
create unique index if not exists wm_projets_artiste_prod on public.wm_projets (artist_id) where etat = 'production';
create index if not exists wm_projets_label_idx on public.wm_projets (user_id, etat, sortie_semaine desc);
alter table public.wm_projets enable row level security;
revoke all on public.wm_projets from anon, authenticated;

-- Un artiste qui quitte le label (libéré ou fin de contrat) emporte ses projets en cours : ils sont perdus.
create or replace function public.wm_contrat_fin_projets()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if old.actif and not new.actif then
    update public.wm_projets set etat = 'annule'
     where user_id = old.user_id and artist_id = old.artist_id and etat = 'production';
  end if;
  return new;
end $$;
drop trigger if exists wm_contrat_fin_projets on public.wm_contrats;
create trigger wm_contrat_fin_projets after update of actif on public.wm_contrats
  for each row execute function public.wm_contrat_fin_projets();

-- ---------- 2. Outils ----------
create or replace function public.wm_att_nom(p_cle text)
returns text
language sql
immutable
set search_path = public
as $$
  select case p_cle
    when 'flow' then 'Flow' when 'ecriture' then 'Écriture' when 'melodie' then 'Mélodie' when 'rythme' then 'Rythme'
    when 'production' then 'Production' when 'polyvalence' then 'Polyvalence' when 'creativite' then 'Créativité'
    when 'regularite' then 'Régularité' when 'sang_froid' then 'Sang-froid' when 'determination' then 'Détermination'
    when 'professionnalisme' then 'Professionnalisme' when 'ambition' then 'Ambition' when 'presence' then 'Présence'
    when 'charisme' then 'Charisme' when 'endurance' then 'Endurance' when 'energie' then 'Énergie'
    when 'image' then 'Image' when 'communication' then 'Communication' else p_cle end;
$$;

-- Caractéristiques de base + points gagnés au label, bornées de 1 à 20.
create or replace function public.wm_attrs_effectifs(p_attrs jsonb, p_progres jsonb)
returns jsonb
language sql
immutable
set search_path = public
as $$
  select coalesce(jsonb_object_agg(e.key, greatest(1, least(20, e.value::int + coalesce((p_progres ->> e.key)::int, 0)))), '{}'::jsonb)
  from jsonb_each_text(p_attrs) e;
$$;

create or replace function public.wm_progres_total(p_progres jsonb)
returns integer
language sql
immutable
set search_path = public
as $$
  select coalesce(sum(e.value::int), 0)::integer from jsonb_each_text(coalesce(p_progres, '{}'::jsonb)) e;
$$;

-- Points qu'un artiste peut encore gagner : l'écart entre son niveau et son potentiel.
create or replace function public.wm_plafond_points(p_niveau integer, p_potentiel integer, p_progres jsonb)
returns integer
language sql
immutable
set search_path = public
as $$
  select greatest(0, round((p_potentiel - p_niveau) / 1.2)::integer - public.wm_progres_total(p_progres));
$$;

create or replace function public.wm_niveau_effectif(p_niveau integer, p_progres jsonb)
returns integer
language sql
immutable
set search_path = public
as $$
  select least(99, p_niveau + round(1.2 * public.wm_progres_total(p_progres))::integer);
$$;

-- Qualité attendue d'un projet (sans le hasard, qui joue de -6 à +6) : cinq caractéristiques, le niveau de gamme, le studio, la forme.
create or replace function public.wm_qualite_base(p_attrs_eff jsonb, p_tier text, p_studio integer, p_forme integer)
returns numeric
language sql
immutable
set search_path = public
as $$
  select 22
    + 2.3 * ((p_attrs_eff ->> 'ecriture')::numeric + (p_attrs_eff ->> 'melodie')::numeric + (p_attrs_eff ->> 'production')::numeric
           + (p_attrs_eff ->> 'creativite')::numeric + (p_attrs_eff ->> 'flow')::numeric) / 5
    + case p_tier when 'premium' then 13 when 'standard' then 6 else 0 end
    + (p_studio - 1) * 3
    + (p_forme - 75) * 0.08;
$$;

create or replace function public.wm_projet_def(p_type text)
returns jsonb
language sql
immutable
set search_path = public
as $$
  select case p_type
    when 'single' then '{"nom":"Single","duree":3,"cout":4,"ventes":20}'
    when 'ep'     then '{"nom":"EP","duree":6,"cout":12,"ventes":70}'
    else               '{"nom":"Album","duree":10,"cout":30,"ventes":170}' end::jsonb;
$$;

create or replace function public.wm_tier_coef(p_tier text)
returns numeric
language sql
immutable
set search_path = public
as $$
  select case p_tier when 'premium' then 2.5 when 'standard' then 1.6 else 1 end;
$$;

-- ---------- 3. Fiche d'artiste : points gagnés au label, entraînement, projet en cours ----------
create or replace function public.wm_fiche_artiste(p_id uuid)
returns jsonb
language plpgsql
stable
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
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir cette fiche.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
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
  end if;

  return jsonb_build_object(
    'id', p_id, 'nom', v_p.nom, 'photo', v_a.photo_url, 'ville', v_a.ville,
    'bio', left(coalesce(v_a.bio, ''), 260),
    'style', v_p.style, 'niveau', v_niv, 'fans', v_p.fans,
    'nb_sorties', v_p.nb_sorties, 'sorties_12m', v_p.sorties_12m, 'concerts', v_p.concerts, 'anciennete', v_p.anciennete,
    'valeur', v_p.valeur, 'salaire', v_p.salaire, 'prime', v_p.salaire * 6,
    'revenu_estime', round(v_p.salaire * 1.5 * 0.86),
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
        'salaire', v_ct.salaire, 'prime', v_ct.prime, 'debut', v_ct.debut_semaine, 'fin', v_ct.fin_semaine,
        'restant', greatest(0, v_ct.fin_semaine - v_label.semaine + 1),
        'forme', v_ct.forme, 'moral', v_ct.moral, 'revenu', v_ct.revenu_derniere,
        'indemnite', round(greatest(0, v_ct.fin_semaine - v_label.semaine + 1) * v_ct.salaire * 0.5)
      ) end,
    'progression', case when v_mien then jsonb_build_object(
        'entrainement', v_ct.entrainement,
        'entrainement_nom', case when v_ct.entrainement is null then null else public.wm_att_nom(v_ct.entrainement) end,
        'xp', v_ct.xp,
        'gagnes', public.wm_progres_total(v_ct.progres),
        'restants', public.wm_plafond_points(v_p.niveau, v_p.potentiel, v_ct.progres),
        'cout_semaine', round(v_p.salaire * (1 + 0.05 * public.wm_progres_total(v_ct.progres)) * 0.2),
        'progres', v_ct.progres
      ) end,
    'projet', case when v_pr.id is not null then jsonb_build_object(
        'titre', v_pr.titre, 'type', v_pr.type, 'sortie', v_pr.sortie_semaine,
        'restant', greatest(0, v_pr.sortie_semaine - v_label.semaine)) end,
    'argent', v_label.argent, 'notoriete', v_label.notoriete
  );
end $$;

-- ---------- 4. Effectif : niveau réel, entraînement, projet ----------
create or replace function public.wm_effectif()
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
  if v_uid is null then raise exception 'Connecte-toi pour voir ton effectif.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  return jsonb_build_object(
    'places', 8,
    'masse_salariale', coalesce((select sum(c.salaire) from public.wm_contrats c where c.user_id = v_uid and c.actif), 0),
    'artistes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'style', p.style,
        'niveau', public.wm_niveau_effectif(p.niveau, c.progres), 'pot', p.potentiel, 'fans', p.fans,
        'forme', c.forme, 'moral', c.moral, 'salaire', c.salaire, 'revenu', c.revenu_derniere,
        'fin', c.fin_semaine, 'restant', greatest(0, c.fin_semaine - v_label.semaine + 1),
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

-- ---------- 5. Entraînement ----------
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

-- ---------- 6. Projets ----------
create or replace function public.wm_projets()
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
  if v_uid is null then raise exception 'Connecte-toi pour voir tes projets.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;

  return jsonb_build_object(
    'argent', v_label.argent, 'semaine', v_label.semaine, 'studio', v_label.studio,
    'studio_cout', case v_label.studio when 1 then 6000 when 2 then 18000 when 3 then 50000 end,
    'types', jsonb_build_array(
      public.wm_projet_def('single') || '{"type":"single","studio_min":1}'::jsonb,
      public.wm_projet_def('ep')     || '{"type":"ep","studio_min":1}'::jsonb,
      public.wm_projet_def('album')  || '{"type":"album","studio_min":2}'::jsonb),
    'artistes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.artist_id, 'nom', p.nom, 'photo', a.photo_url,
        'niveau', public.wm_niveau_effectif(p.niveau, c.progres),
        'restant', greatest(0, c.fin_semaine - v_label.semaine + 1), 'fin', c.fin_semaine,
        'forme', c.forme,
        'occupe', exists (select 1 from public.wm_projets pr where pr.user_id = v_uid and pr.artist_id = c.artist_id and pr.etat = 'production'),
        'salaire', round(p.salaire * (1 + 0.05 * public.wm_progres_total(c.progres))),
        'qualite', jsonb_build_object(
          'basique',  round(public.wm_qualite_base(public.wm_attrs_effectifs(p.attrs, c.progres), 'basique',  v_label.studio, c.forme)),
          'standard', round(public.wm_qualite_base(public.wm_attrs_effectifs(p.attrs, c.progres), 'standard', v_label.studio, c.forme)),
          'premium',  round(public.wm_qualite_base(public.wm_attrs_effectifs(p.attrs, c.progres), 'premium',  v_label.studio, c.forme)))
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
        'debut', pr.debut_semaine, 'sortie', pr.sortie_semaine,
        'restant', greatest(0, pr.sortie_semaine - v_label.semaine),
        'etat', pr.etat, 'qualite', pr.qualite,
        'ventes_total', pr.ventes_total, 'ventes_encaissees', pr.ventes_encaissees
      ) order by (pr.etat = 'production') desc, pr.sortie_semaine desc)
      from (
        select * from public.wm_projets
        where user_id = v_uid and etat <> 'annule'
        order by (etat = 'production') desc, sortie_semaine desc limit 20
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
  v_sortie integer;
begin
  if v_uid is null then raise exception 'Connecte-toi pour lancer un projet.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  if p_type not in ('single', 'ep', 'album') then raise exception 'Type de projet inconnu.'; end if;
  if p_tier not in ('basique', 'standard', 'premium') then raise exception 'Gamme de production inconnue.'; end if;
  if char_length(v_titre) < 1 or char_length(v_titre) > 40 then raise exception 'Le titre doit faire de 1 à 40 caractères.'; end if;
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
  v_sortie := v_label.semaine + (v_def ->> 'duree')::int;
  if v_sortie > v_ct.fin_semaine then
    raise exception 'Le contrat de % se termine avant la sortie : prolonge-le d''abord.', v_p.nom;
  end if;
  v_dem := round(v_p.salaire * (1 + 0.05 * public.wm_progres_total(v_ct.progres)));
  v_cout := round(v_dem * (v_def ->> 'cout')::numeric * public.wm_tier_coef(p_tier));
  if v_label.argent < v_cout then raise exception 'Pas assez d''argent : ce projet coûte % $.', v_cout; end if;

  update public.wm_labels set argent = argent - v_cout where user_id = v_uid;
  insert into public.wm_projets (user_id, artist_id, type, titre, tier, cout, debut_semaine, sortie_semaine)
  values (v_uid, p_id, p_type, v_titre, p_tier, v_cout, v_label.semaine, v_sortie);
  insert into public.wm_finances (user_id, semaine, categorie, libelle, montant)
  values (v_uid, v_label.semaine, 'production', (v_def ->> 'nom') || ' : ' || v_titre, -v_cout);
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
  v_sem integer;
begin
  if v_uid is null then raise exception 'Connecte-toi pour annuler un projet.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  select * into v_pr from public.wm_projets where id = p_id and user_id = v_uid and etat = 'production' for update;
  if not found then raise exception 'Projet introuvable.'; end if;
  v_rembours := round(v_pr.cout * 0.5);
  update public.wm_projets set etat = 'annule' where id = v_pr.id;
  update public.wm_labels set argent = argent + v_rembours where user_id = v_uid returning semaine into v_sem;
  insert into public.wm_finances (user_id, semaine, categorie, libelle, montant)
  values (v_uid, v_sem, 'production', 'Projet annulé : ' || v_pr.titre || ' (50 % remboursés)', v_rembours);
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
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  if v_label.studio >= 4 then raise exception 'Ton studio est déjà au niveau maximum.'; end if;
  v_cout := case v_label.studio when 1 then 6000 when 2 then 18000 else 50000 end;
  if v_label.argent < v_cout then raise exception 'Pas assez d''argent : l''amélioration coûte % $.', v_cout; end if;
  update public.wm_labels set argent = argent - v_cout, studio = studio + 1 where user_id = v_uid;
  insert into public.wm_finances (user_id, semaine, categorie, libelle, montant)
  values (v_uid, v_label.semaine, 'studio', 'Studio niveau ' || (v_label.studio + 1), -v_cout);
  return public.wm_projets();
end $$;

-- ---------- 7. Le temps qui passe (étendu : sorties, ventes, entraînement) ----------
create or replace function public.wm_continuer(p_nb integer default 1)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_courante integer;
  v_i integer;
  v_sem integer;
  v_ct record;
  v_pr record;
  v_rev integer;
  v_alea numeric;
  v_forme integer;
  v_moral integer;
  v_cible numeric;
  v_rev_tot bigint;
  v_sal_tot bigint;
  v_ent_tot bigint;
  v_ventes bigint;
  v_charges integer := 100;
  v_solde bigint;
  v_ev jsonb;
  v_rapports jsonb := '[]'::jsonb;
  v_date date;
  v_depart date;
  v_bonus_notor integer;
  v_poids numeric[] := array[0.30, 0.20, 0.15, 0.11, 0.09, 0.07, 0.05, 0.03];
  v_eff jsonb;
  v_tot integer;
  v_dem integer;
  v_prog jsonb;
  v_xp integer;
  v_entr text;
  v_cap integer;
  v_q numeric;
  v_def jsonb;
  v_pay bigint;
  v_idx integer;
begin
  if v_uid is null then raise exception 'Connecte-toi pour jouer.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  v_courante := public.wm_semaine_courante();
  p_nb := greatest(1, least(coalesce(p_nb, 1), 20));
  if v_label.semaine >= v_courante then raise exception 'La semaine n''est pas encore terminée.'; end if;
  select date_depart into v_depart from public.wm_reglages where id;

  for v_i in 1..p_nb loop
    exit when v_label.semaine >= v_courante;
    v_sem := v_label.semaine;
    v_rev_tot := 0; v_sal_tot := 0; v_ent_tot := 0; v_ventes := 0; v_bonus_notor := 0; v_ev := '[]'::jsonb;

    -- Sorties de la semaine (avant la fin des contrats : un projet qui sort le dernier jour du contrat sort bien).
    for v_pr in
      select pr.*, p.nom, p.salaire as dem, p.attrs as pattrs, c.progres, c.forme as cforme
      from public.wm_projets pr
      join public.wm_profils p on p.artist_id = pr.artist_id
      join public.wm_contrats c on c.artist_id = pr.artist_id and c.user_id = pr.user_id and c.actif
      where pr.user_id = v_uid and pr.etat = 'production' and pr.sortie_semaine <= v_sem
      order by pr.id
    loop
      v_def := public.wm_projet_def(v_pr.type);
      v_eff := public.wm_attrs_effectifs(v_pr.pattrs, v_pr.progres);
      v_q := public.wm_qualite_base(v_eff, v_pr.tier, v_label.studio, v_pr.cforme)
             + ((hashtext(v_uid::text || ':' || v_pr.id::text) & 2147483647) % 13) - 6;
      v_q := greatest(5, least(99, round(v_q)));
      v_dem := round(v_pr.dem * (1 + 0.05 * public.wm_progres_total(v_pr.progres)));
      update public.wm_projets
         set etat = 'sorti', qualite = v_q,
             ventes_total = round(v_dem * (v_def ->> 'ventes')::numeric * power(v_q / 100.0, 2))
       where id = v_pr.id;
      v_bonus_notor := v_bonus_notor + case when v_q >= 75 then 3 when v_q >= 55 then 1 else 0 end;
      v_ev := v_ev || jsonb_build_array(
        '« ' || v_pr.titre || ' » de ' || v_pr.nom || ' sort : qualité ' || v_q::int || '/100 ('
        || case when v_q >= 80 then 'chef-d''œuvre' when v_q >= 65 then 'très bon' when v_q >= 50 then 'correct' when v_q >= 35 then 'faible' else 'raté' end || ').');
    end loop;

    -- Ventes des sorties des huit dernières semaines.
    for v_pr in
      select * from public.wm_projets
      where user_id = v_uid and etat = 'sorti' and sortie_semaine <= v_sem and sortie_semaine > v_sem - 8
      order by id
    loop
      v_idx := v_sem - v_pr.sortie_semaine + 1;
      v_pay := round(v_pr.ventes_total * v_poids[v_idx]);
      if v_pay > 0 then
        update public.wm_projets set ventes_encaissees = ventes_encaissees + v_pay where id = v_pr.id;
        v_ventes := v_ventes + v_pay;
        insert into public.wm_finances (user_id, semaine, categorie, libelle, montant)
        values (v_uid, v_sem, 'revenus', 'Ventes : ' || v_pr.titre, v_pay);
      end if;
    end loop;

    for v_ct in
      select c.*, p.salaire as dem, p.nom, p.attrs as pattrs, p.niveau as pniv, p.potentiel as ppot
      from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id
      where c.user_id = v_uid and c.actif
      order by c.id
    loop
      v_tot := public.wm_progres_total(v_ct.progres);
      v_dem := round(v_ct.dem * (1 + 0.05 * v_tot));
      v_eff := public.wm_attrs_effectifs(v_ct.pattrs, v_ct.progres);
      v_prog := v_ct.progres; v_xp := v_ct.xp; v_entr := v_ct.entrainement;

      v_alea := ((hashtext(v_uid::text || ':' || v_ct.artist_id::text || ':' || v_sem) & 2147483647) % 1000) / 1000.0;
      v_rev := round(v_dem * 1.5 * (0.55 + 0.45 * v_ct.forme / 100.0) * (0.8 + 0.4 * v_alea)
                     * case when v_ct.moral < 40 then 0.85 else 1 end);
      v_rev_tot := v_rev_tot + v_rev;
      v_sal_tot := v_sal_tot + v_ct.salaire;

      v_forme := greatest(20, least(100, round(
        v_ct.forme + (75 - v_ct.forme) * 0.15
        + ((hashtext(v_uid::text || ':' || v_ct.artist_id::text || ':' || v_sem || ':f') & 2147483647) % 17) - 8)));
      v_cible := greatest(10, least(100, 60 + (v_ct.salaire::numeric / v_dem - 1) * 50));
      v_moral := greatest(5, least(100, round(
        v_ct.moral + (v_cible - v_ct.moral) * 0.2
        + ((hashtext(v_uid::text || ':' || v_ct.artist_id::text || ':' || v_sem || ':m') & 2147483647) % 7) - 3)));

      -- Entraînement : de l'expérience chaque semaine, un point de caractéristique tous les 100.
      if v_entr is not null then
        v_cap := public.wm_plafond_points(v_ct.pniv, v_ct.ppot, v_prog);
        if v_cap <= 0 or (v_eff ->> v_entr)::int >= 20 then
          v_ev := v_ev || jsonb_build_array(v_ct.nom || ' ne peut plus progresser ici : entraînement arrêté.');
          v_entr := null; v_xp := 0;
        else
          v_ent_tot := v_ent_tot + round(v_dem * 0.2);
          v_xp := v_xp + round((14 + ((v_eff ->> 'professionnalisme')::int + (v_eff ->> 'determination')::int + (v_eff ->> 'ambition')::int) / 3.0 * 1.3)
                               * v_ct.forme / 100.0 * (1 + 0.1 * (v_label.studio - 1)));
          if v_xp >= 100 then
            v_prog := jsonb_set(v_prog, array[v_entr], to_jsonb(coalesce((v_prog ->> v_entr)::int, 0) + 1));
            v_xp := v_xp - 100;
            v_ev := v_ev || jsonb_build_array(v_ct.nom || ' progresse : ' || public.wm_att_nom(v_entr) || ' +1.');
          end if;
        end if;
      end if;

      if v_moral < 35 and v_ct.moral >= 35 then
        v_ev := v_ev || jsonb_build_array(v_ct.nom || ' a le moral bas : augmente son salaire ou prolonge-le.');
      end if;
      if v_ct.fin_semaine - v_sem = 0 then
        v_ev := v_ev || jsonb_build_array('Le contrat de ' || v_ct.nom || ' arrive à terme : il quitte ton label.');
        update public.wm_contrats set actif = false, fin_motif = 'terme', forme = v_forme, moral = v_moral, revenu_derniere = v_rev,
               progres = v_prog, xp = v_xp, entrainement = v_entr where id = v_ct.id;
      else
        if v_ct.fin_semaine - v_sem in (4, 12) then
          v_ev := v_ev || jsonb_build_array('Le contrat de ' || v_ct.nom || ' se termine dans ' || (v_ct.fin_semaine - v_sem) || ' semaines.');
        end if;
        update public.wm_contrats set forme = v_forme, moral = v_moral, revenu_derniere = v_rev,
               progres = v_prog, xp = v_xp, entrainement = v_entr where id = v_ct.id;
      end if;
    end loop;

    v_rev_tot := v_rev_tot + v_ventes;
    v_solde := v_rev_tot - v_sal_tot - v_charges - v_ent_tot;
    update public.wm_labels
       set argent = argent + v_solde, semaine = v_sem + 1,
           notoriete = greatest(0, notoriete + case when v_solde > 0 then 1 else -1 end + v_bonus_notor)
     where user_id = v_uid
     returning * into v_label;

    if v_rev_tot - v_ventes > 0 then
      insert into public.wm_finances (user_id, semaine, categorie, libelle, montant) values (v_uid, v_sem, 'revenus', 'Revenus des artistes', v_rev_tot - v_ventes);
    end if;
    if v_sal_tot > 0 then
      insert into public.wm_finances (user_id, semaine, categorie, libelle, montant) values (v_uid, v_sem, 'salaires', 'Salaires des artistes', -v_sal_tot);
    end if;
    if v_ent_tot > 0 then
      insert into public.wm_finances (user_id, semaine, categorie, libelle, montant) values (v_uid, v_sem, 'entrainement', 'Entraînement des artistes', -v_ent_tot);
    end if;
    insert into public.wm_finances (user_id, semaine, categorie, libelle, montant) values (v_uid, v_sem, 'charges', 'Loyer et frais du bureau', -v_charges);

    v_date := v_depart + (v_sem - 1) * 7;
    v_rapports := v_rapports || jsonb_build_array(jsonb_build_object(
      'semaine', v_sem, 'date', v_date, 'revenus', v_rev_tot, 'salaires', v_sal_tot + v_ent_tot, 'charges', v_charges,
      'solde', v_solde, 'evenements', v_ev));
  end loop;

  return jsonb_build_object('semaine', v_label.semaine, 'argent', v_label.argent, 'notoriete', v_label.notoriete, 'rapports', v_rapports);
end $$;

-- ---------- 8. État du joueur : le niveau du studio en plus ----------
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
  v_reg public.wm_reglages%rowtype;
begin
  if v_uid is null then
    return jsonb_build_object('connecte', false, 'acces', false);
  end if;

  if not public.wm_acces() then
    return jsonb_build_object('connecte', true, 'acces', false);
  end if;

  select * into v_label from public.wm_labels where user_id = v_uid;
  select apparence into v_perso from public.wm_personnages where user_id = v_uid;
  select * into v_reg from public.wm_reglages where id;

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
      'cree_le', v_label.cree_le,
      'semaine', v_label.semaine,
      'date', (v_reg.date_depart + (v_label.semaine - 1) * 7)::text,
      'semaine_max', public.wm_semaine_courante(),
      'secondes_restantes', ceil(v_reg.semaine_secondes - mod(extract(epoch from (now() - v_reg.depart))::numeric, v_reg.semaine_secondes))::integer,
      'places', 8,
      'studio', v_label.studio,
      'effectif', (select count(*) from public.wm_contrats c where c.user_id = v_uid and c.actif),
      'masse_salariale', coalesce((select sum(c.salaire) from public.wm_contrats c where c.user_id = v_uid and c.actif), 0),
      'projets_en_cours', (select count(*) from public.wm_projets pr where pr.user_id = v_uid and pr.etat = 'production')
    ) end
  );
end $$;

-- ---------- 9. Droits ----------
revoke all on function public.wm_att_nom(text)                                 from public, anon, authenticated;
revoke all on function public.wm_attrs_effectifs(jsonb, jsonb)                 from public, anon, authenticated;
revoke all on function public.wm_progres_total(jsonb)                          from public, anon, authenticated;
revoke all on function public.wm_plafond_points(integer, integer, jsonb)       from public, anon, authenticated;
revoke all on function public.wm_niveau_effectif(integer, jsonb)               from public, anon, authenticated;
revoke all on function public.wm_qualite_base(jsonb, text, integer, integer)   from public, anon, authenticated;
revoke all on function public.wm_projet_def(text)                              from public, anon, authenticated;
revoke all on function public.wm_tier_coef(text)                               from public, anon, authenticated;
revoke all on function public.wm_contrat_fin_projets()                         from public, anon, authenticated;
revoke all on function public.wm_fiche_artiste(uuid)                           from public, anon;
revoke all on function public.wm_effectif()                                    from public, anon;
revoke all on function public.wm_entrainer(uuid, text)                         from public, anon;
revoke all on function public.wm_projets()                                     from public, anon;
revoke all on function public.wm_lancer_projet(uuid, text, text, text)         from public, anon;
revoke all on function public.wm_annuler_projet(uuid)                          from public, anon;
revoke all on function public.wm_ameliorer_studio()                            from public, anon;
revoke all on function public.wm_continuer(integer)                            from public, anon;
revoke all on function public.wm_etat()                                        from public, anon;
grant execute on function public.wm_fiche_artiste(uuid)                        to authenticated;
grant execute on function public.wm_effectif()                                 to authenticated;
grant execute on function public.wm_entrainer(uuid, text)                      to authenticated;
grant execute on function public.wm_projets()                                  to authenticated;
grant execute on function public.wm_lancer_projet(uuid, text, text, text)      to authenticated;
grant execute on function public.wm_annuler_projet(uuid)                       to authenticated;
grant execute on function public.wm_ameliorer_studio()                         to authenticated;
grant execute on function public.wm_continuer(integer)                         to authenticated;
grant execute on function public.wm_etat()                                     to authenticated;
