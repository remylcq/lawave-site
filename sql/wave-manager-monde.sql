-- ═══════════════════════════════════════════════════════════════════════════════════════════════════
-- WAVE MANAGER — LE MONDE (27/12/2026)
-- Labels rivaux, championnat, classements, sorties approfondies, concerts, dossiers, transferts,
-- missions de recrutement, installations, défis du jour, trophées, fil d'actualité.
-- Fichier rejouable. À passer après tous les autres « wave-manager-*.sql ».
-- ═══════════════════════════════════════════════════════════════════════════════════════════════════

-- Certaines fonctions en appellent d'autres écrites plus bas : la vérification se fait à la fin, d'un bloc.
set check_function_bodies = off;

-- 1. Tables ─────────────────────────────────────────────────────────────────────────────────────────
alter table public.wm_labels add column if not exists division smallint not null default 5;
alter table public.wm_labels add column if not exists logo jsonb not null default '{}'::jsonb;
alter table public.wm_labels add column if not exists dossier_le timestamptz not null default now();
alter table public.wm_labels add column if not exists offre_le timestamptz not null default now();
alter table public.wm_labels add column if not exists installations jsonb not null default '{}'::jsonb;
alter table public.wm_labels add column if not exists absence jsonb;
alter table public.wm_contrats add column if not exists hype numeric(6,2) not null default 15;
alter table public.wm_contrats add column if not exists scene_dispo timestamptz not null default now();
alter table public.wm_contrats add column if not exists hype_le timestamptz not null default now();
alter table public.wm_projets add column if not exists theme text not null default 'vecu';
alter table public.wm_projets add column if not exists feat_id uuid references public.artists(id) on delete set null;
alter table public.wm_projets add column if not exists promo text not null default 'aucune';
alter table public.wm_projets add column if not exists tendance numeric not null default 1;
alter table public.wm_projets add column if not exists demande numeric not null default 1;
alter table public.wm_projets add column if not exists critiques jsonb not null default '[]'::jsonb;
alter table public.wm_projets add column if not exists hype_gain integer not null default 0;
alter table public.wm_projets add column if not exists meilleur_rang integer;
alter table public.wm_projets add column if not exists certif text;
alter table public.wm_projets add column if not exists vu boolean not null default true;
alter table public.wm_staff drop constraint if exists wm_staff_poste_check;
alter table public.wm_staff add constraint wm_staff_poste_check check (poste in ('manager', 'presse', 'coach', 'ingenieur', 'recruteur', 'tourneur'));

create table if not exists public.wm_monde (
  id boolean primary key default true check (id),
  saison integer not null default 1,
  journee integer not null default 1,
  debut_le timestamptz not null default now(),
  cloture_le timestamptz not null default ((((now() at time zone 'Europe/Paris')::date + case when (now() at time zone 'Europe/Paris')::time >= time '20:00' then 1 else 0 end) + time '20:00') at time zone 'Europe/Paris'),
  tick_le timestamptz not null default now() - interval '1 day'
);
create table if not exists public.wm_rivaux (
  id integer primary key, nom text not null unique, ville text not null, style text not null, division smallint not null, force numeric not null,
  couleur text not null, fonde integer not null default 2010, titres integer not null default 0
);
create table if not exists public.wm_rivaux_artistes (
  artist_id uuid primary key references public.artists(id) on delete cascade,
  rival_id integer not null references public.wm_rivaux(id) on delete cascade, depuis timestamptz not null default now()
);
create index if not exists wm_rivaux_artistes_idx on public.wm_rivaux_artistes(rival_id);
create table if not exists public.wm_rivaux_sorties (
  id uuid primary key default gen_random_uuid(), rival_id integer not null references public.wm_rivaux(id) on delete cascade,
  artist_id uuid not null references public.artists(id) on delete cascade, type text not null, titre text not null, theme text not null,
  qualite smallint not null, ventes_total bigint not null, sortie_le timestamptz not null default now()
);
create index if not exists wm_rivaux_sorties_idx on public.wm_rivaux_sorties(sortie_le desc);
create table if not exists public.wm_ligue (
  id bigint generated always as identity primary key, saison integer not null, division smallint not null, groupe integer not null,
  user_id uuid references auth.users(id) on delete cascade, rival_id integer references public.wm_rivaux(id) on delete cascade,
  points integer not null default 0, total bigint not null default 0, jours jsonb not null default '[]'::jsonb, rang_final integer
);
create unique index if not exists wm_ligue_joueur on public.wm_ligue(saison, user_id) where user_id is not null;
create index if not exists wm_ligue_groupe on public.wm_ligue(saison, division, groupe);
create table if not exists public.wm_trophees (
  id bigint generated always as identity primary key, user_id uuid not null references auth.users(id) on delete cascade,
  code text not null, titre text not null, detail text not null default '', saison integer, le timestamptz not null default now()
);
create index if not exists wm_trophees_idx on public.wm_trophees(user_id, id desc);
create table if not exists public.wm_actus (
  id bigint generated always as identity primary key, type text not null, texte text not null, user_id uuid references auth.users(id) on delete cascade,
  rival_id integer, artist_id uuid references public.artists(id) on delete cascade, le timestamptz not null default now()
);
create table if not exists public.wm_concerts (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  artist_id uuid not null references public.artists(id) on delete cascade, salle text not null, prix integer not null, places integer not null, public integer not null,
  cout integer not null, billetterie integer not null, merch integer not null default 0, etat text not null default 'scene' check (etat in ('scene', 'fini')),
  acte integer not null default 1, energie numeric not null default 40, souffle numeric not null default 100, situation text not null, choix jsonb not null default '[]'::jsonb,
  note numeric, hype_gain integer not null default 0, notoriete integer not null default 0, rappel boolean not null default false,
  cree_le timestamptz not null default now(), fin_le timestamptz
);
create index if not exists wm_concerts_idx on public.wm_concerts(user_id, cree_le desc);
create unique index if not exists wm_concerts_un on public.wm_concerts(user_id) where etat = 'scene';
create table if not exists public.wm_dossiers (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, code text not null,
  artist_id uuid references public.artists(id) on delete cascade, cree_le timestamptz not null default now(), expire_le timestamptz not null default now() + interval '12 hours',
  choix integer, resultat text, clos_le timestamptz
);
create index if not exists wm_dossiers_idx on public.wm_dossiers(user_id, cree_le desc);
create table if not exists public.wm_offres (
  id uuid primary key default gen_random_uuid(), artist_id uuid not null references public.artists(id) on delete cascade,
  vendeur uuid references auth.users(id) on delete cascade, acheteur uuid references auth.users(id) on delete cascade, rival_id integer references public.wm_rivaux(id) on delete cascade,
  montant bigint not null check (montant > 0), etat text not null default 'attente' check (etat in ('attente', 'acceptee', 'refusee', 'expiree', 'retiree')),
  cree_le timestamptz not null default now(), expire_le timestamptz not null default now() + interval '24 hours', clos_le timestamptz
);
create index if not exists wm_offres_vendeur on public.wm_offres(vendeur, etat);
create index if not exists wm_offres_acheteur on public.wm_offres(acheteur, etat);
create table if not exists public.wm_pourparlers (                          -- patience d'un label rival pendant une négociation
  user_id uuid not null references auth.users(id) on delete cascade, artist_id uuid not null references public.artists(id) on delete cascade,
  essais integer not null default 0, le timestamptz not null default now(), primary key (user_id, artist_id)
);
create table if not exists public.wm_missions (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  zone text not null, style text, debut_le timestamptz not null default now(), fin_le timestamptz not null, cout integer not null,
  etat text not null default 'cours' check (etat in ('cours', 'finie', 'lue')), trouves jsonb not null default '[]'::jsonb
);
create index if not exists wm_missions_idx on public.wm_missions(user_id, etat);
create table if not exists public.wm_defis_faits (
  user_id uuid not null references auth.users(id) on delete cascade, jour date not null, code text not null, primary key (user_id, jour, code)
);
create table if not exists public.wm_historique (
  id bigint generated always as identity primary key, user_id uuid not null references auth.users(id) on delete cascade,
  le timestamptz not null default now(), argent bigint not null, notoriete integer not null, gain bigint not null
);
create index if not exists wm_historique_idx on public.wm_historique(user_id, id desc);
alter table public.wm_encheres add column if not exists rival_id integer references public.wm_rivaux(id) on delete set null;

do $$ declare t text; begin
  foreach t in array array['wm_monde','wm_rivaux','wm_rivaux_artistes','wm_rivaux_sorties','wm_ligue','wm_trophees','wm_actus','wm_concerts','wm_dossiers','wm_offres','wm_pourparlers','wm_missions','wm_defis_faits','wm_historique'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;
insert into public.wm_monde (id) values (true) on conflict do nothing;

-- 2. Labels rivaux (inventés) ──────────────────────────────────────────────────────────────────────
insert into public.wm_rivaux (id, nom, ville, style, division, force, couleur, fonde) values
 (1,'Monument Musique','Paris','Rap',1,99,'C9A24B',1994),(2,'Astérion Records','Paris','Pop',1,97,'5B6CFF',1988),(3,'Grand Large','Marseille','Rap',1,95,'1FA8C9',2001),(4,'Maison Solstice','Paris','R&B',1,93,'E0654F',1999),
 (5,'Nova Capitale','Paris','Rap',1,92,'8E5BE8',2006),(6,'Empire du Son','Lyon','Rap',1,90,'D94F6B',1997),(7,'Octave Majeure','Bruxelles','Pop',1,89,'3DBE8B',1991),(8,'Horizon Noir','Paris','Rap',1,87,'9AA3B2',2009),
 (9,'Les Éditions Vermeil','Paris','Variété',1,86,'E23D57',1979),(10,'Titan Music','Lille','Rap',1,85,'F08A3C',2003),
 (11,'Rive Gauche Sound','Paris','Pop',2,80,'4C8DFF',2004),(12,'Label Boréal','Montréal','Pop',2,78,'55C2E8',2008),(13,'Soleil Cou Coupé','Fort-de-France','Afro',2,76,'F2B134',2005),(14,'Cité Lumière','Lyon','Rap',2,75,'7F6BFF',2010),
 (15,'Fréquence Sud','Marseille','Rap',2,74,'E8743B',2007),(16,'Béton Bleu','Saint-Denis','Rap',2,72,'3E7BFA',2011),(17,'Atlas Prod','Toulouse','Rap',2,71,'39B27A',2009),(18,'Minuit Pile','Paris','Électro',2,70,'B45BE0',2012),
 (19,'Couronne Records','Genève','R&B',2,68,'D9B24A',2006),(20,'Haute Tension','Strasbourg','Rap',2,66,'F25F5C',2013),
 (21,'Le Quai','Bordeaux','Rap',3,62,'2FA3A0',2012),(22,'Mistral Gagnant Musique','Avignon','Pop',3,60,'76A9F5',2014),(23,'Terminus Est','Metz','Rap',3,58,'8A93A6',2013),(24,'Canopée','Cayenne','Afro',3,57,'3FA65A',2015),
 (25,'Studio Rosace','Reims','R&B',3,55,'E86A92',2014),(26,'Kilomètre Zéro','Lille','Rap',3,54,'F0A13A',2016),(27,'Pavillon Rouge','Nantes','Rap',3,52,'D84545',2015),(28,'Onze Heures','Genève','Pop',3,51,'5F8CE8',2016),
 (29,'Archipel Sonore','Pointe-à-Pitre','Reggae',3,50,'35B5B0',2011),(30,'La Fabrique Lente','Rennes','Alternatif',3,48,'A67C52',2017),
 (31,'Balcon Nord','Amiens','Rap',4,44,'6F9BFF',2017),(32,'Papier Carbone','Dijon','Rap',4,42,'7C8494',2018),(33,'Marée Haute','Brest','Pop',4,41,'2F9FD0',2018),(34,'Ligne 13','Saint-Ouen','Rap',4,40,'4FBF9F',2017),
 (35,'Vinyle Volé','Grenoble','Alternatif',4,38,'C76BD9',2019),(36,'Cobalt','Liège','Rap',4,37,'2D6BDE',2018),(37,'Sirocco Beats','Montpellier','Afro',4,36,'EBA84C',2019),(38,'Petit Bain Musique','Tours','Pop',4,34,'63C5DA',2020),
 (39,'Lampadaire','Rouen','Rap',4,33,'E3C34F',2019),(40,'Les Voisins du Dessus','Nancy','Rap',4,32,'B0705A',2020),
 (41,'Garage 42','Saint-Étienne','Rap',5,28,'D96C3F',2021),(42,'Chambre d''Écho','Angers','R&B',5,26,'8B7CF0',2021),(43,'Sous-Sol Club','Le Havre','Rap',5,25,'5B6675',2022),(44,'Troisième Étage','Orléans','Rap',5,24,'46A0E0',2021),
 (45,'Radio Cagibi','Limoges','Alternatif',5,22,'E0739A',2022),(46,'Deux Micros','Le Mans','Rap',5,21,'43B581',2022),(47,'Bande Passante','Caen','Électro',5,20,'4AC1D6',2023),(48,'Tournevis Prod','Clermont-Ferrand','Rap',5,18,'C98F3D',2023),
 (49,'Carton Plein','Perpignan','Rap',5,17,'E25555',2023),(50,'Dimanche Soir','Namur','Pop',5,15,'9A86E8',2024)
on conflict (id) do nothing;

-- 3. Règles communes ───────────────────────────────────────────────────────────────────────────────
create or replace function public.wm_joueur() returns uuid language plpgsql stable security definer set search_path to 'public' as $$
declare v uuid := auth.uid();
begin
  if v is null then raise exception 'Connecte-toi pour jouer.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  if not exists (select 1 from public.wm_labels where user_id = v) then raise exception 'Crée d''abord ton label.'; end if;
  return v;
end $$;
create or replace function public.wm_alea(p_cle text) returns numeric language sql immutable set search_path to 'public' as $$
  select ((hashtextextended(p_cle, 7) & 1073741823)::numeric / 1073741824.0) $$;
create or replace function public.wm_places(p_studio integer) returns integer language sql immutable set search_path to 'public' as $$
  select (array[4, 5, 6, 8, 10, 12])[greatest(1, least(6, p_studio))] $$;
create or replace function public.wm_inst(p_uid uuid, p_code text) returns integer language sql stable security definer set search_path to 'public' as $$
  select coalesce((select (installations ->> p_code)::int from public.wm_labels where user_id = p_uid), 0) $$;

create or replace function public.wm_themes() returns table(code text, nom text, a1 text, a2 text, descr text) language sql immutable set search_path to 'public' as $$
  values ('fete','Fête','energie','rythme','Fait danser, porté par l''énergie et le rythme.'),
         ('amour','Amour','melodie','charisme','Une mélodie qui reste et une voix qui touche.'),
         ('vecu','Vécu','ecriture','flow','Raconter sa vie, sans détour.'),
         ('egotrip','Egotrip','flow','presence','Technique et assurance, au premier plan.'),
         ('ete','Été','rythme','image','Léger, solaire, taillé pour les vacances.'),
         ('introspection','Introspection','ecriture','creativite','Des textes intimes et une vraie couleur.'),
         ('engage','Engagé','ecriture','communication','Un message clair, dit avec conviction.'),
         ('experimental','Expérimental','creativite','production','Un son neuf, qui prend des risques.') $$;

-- Notoriété demandée par un artiste, exigence salariale et prime de signature.
create or replace function public.wm_notoriete_requise(p_niveau integer) returns integer language sql immutable set search_path to 'public' as $$ select round(0.117 * power(greatest(0, p_niveau - 28), 2))::integer $$;
create or replace function public.wm_exigence(p_niveau integer, p_notoriete integer) returns numeric language sql immutable set search_path to 'public' as $$
  select case when p_notoriete < public.wm_notoriete_requise(p_niveau) then 1.6 else 1 + least(0.4, greatest(0, 1.25 * public.wm_notoriete_requise(p_niveau) + 4 - p_notoriete) * 0.012) end::numeric $$;
create or replace function public.wm_revenu_min(p_dem numeric, p_forme numeric, p_moral numeric) returns numeric language sql immutable set search_path to 'public' as $$
  select p_dem * 1.42 * (0.55 + 0.45 * p_forme / 100.0) * case when p_moral < 40 then 0.85 else 1 end $$;
-- La réputation d'un label est bornée par sa division : pour attirer de plus grands noms, il faut monter.
create or replace function public.wm_notoriete_max(p_division integer) returns integer language sql immutable set search_path to 'public' as $$ select (array[9999, 340, 220, 130, 60])[greatest(1, least(5, coalesce(p_division, 5)))] $$;
create or replace function public.wm_labels_plafond() returns trigger language plpgsql set search_path to 'public' as $$ begin
  if new.notoriete > old.notoriete then new.notoriete := greatest(old.notoriete, least(new.notoriete, public.wm_notoriete_max(new.division))); end if; return new; end $$;
drop trigger if exists wm_labels_plafond on public.wm_labels;
create trigger wm_labels_plafond before update of notoriete on public.wm_labels for each row execute function public.wm_labels_plafond();
create or replace function public.wm_projet_def(p_type text) returns jsonb language sql immutable set search_path to 'public' as $$
  select case p_type when 'single' then '{"nom":"Single","duree_s":300,"cout":4,"ventes":27}' when 'ep' then '{"nom":"EP","duree_s":1200,"cout":12,"ventes":84}' else '{"nom":"Album","duree_s":3600,"cout":30,"ventes":228}' end::jsonb $$;
create or replace function public.wm_studio_cout(p_studio integer) returns bigint language sql immutable set search_path to 'public' as $$ select (array[5000, 90000, 2500000, 25000000, 250000000])[p_studio]::bigint $$;
-- La réputation se gagne vite au début, puis de moins en moins : un grand nom se construit dans la durée.
create or replace function public.wm_notoriete_gagner(p_uid uuid, p_points numeric) returns numeric language plpgsql security definer set search_path to 'public' as $$
declare v numeric; begin
  update public.wm_labels set notor_frac = notor_frac + p_points / (1 + power(notoriete / 30.0, 2)) where user_id = p_uid returning notor_frac into v;
  update public.wm_labels set notoriete = notoriete + floor(notor_frac)::int, notor_frac = notor_frac - floor(notor_frac) where user_id = p_uid and notor_frac >= 1;
  return p_points; end $$;

-- Tendances : tous les joueurs ont les mêmes, elles changent toutes les six heures.
create or replace function public.wm_tendances(p_bloc bigint) returns jsonb language sql stable set search_path to 'public' as $$
  with t as (select code, nom, row_number() over (order by public.wm_alea('tend:' || p_bloc || ':' || code)) n from public.wm_themes())
  select jsonb_object_agg(code, case n when 1 then 1.35 when 2 then 1.2 when 8 then 0.8 else 1 end) from t $$;
create or replace function public.wm_bloc() returns bigint language sql stable set search_path to 'public' as $$ select floor(extract(epoch from now()) / 21600)::bigint $$;

create or replace function public.wm_promos() returns table(ord integer, code text, nom text, descr text, cout numeric, base numeric, hype integer, att text, studio integer) language sql immutable set search_path to 'public' as $$
  values (0,'aucune','Aucune','Le bouche-à-oreille fera le travail.',0::numeric,0::numeric,0,null::text,1),
         (1,'reseaux','Réseaux sociaux','Extraits et coulisses, tous les jours.',1.5,0.14,4,'communication',1),
         (2,'radio','Radios','Une tournée des stations.',4,0.28,6,'melodie',2),
         (3,'playlists','Playlists','Des places dans les sélections qui comptent.',7,0.42,8,'production',3),
         (4,'clip','Clip événement','Un vrai film, une vraie sortie.',14,0.70,15,'image',4) $$;

-- Qualité attendue d'une sortie, hors part de chance (± 6).
create or replace function public.wm_qualite_projet(p_att jsonb, p_tier text, p_studio integer, p_forme numeric, p_theme text, p_feat_niv integer, p_niv integer, p_lassitude integer, p_inst integer, p_inge integer)
returns numeric language sql stable set search_path to 'public' as $$
  with m as (select ((p_att ->> 'ecriture')::numeric + (p_att ->> 'melodie')::numeric + (p_att ->> 'production')::numeric + (p_att ->> 'creativite')::numeric + (p_att ->> 'flow')::numeric) / 5 as moy),
       t as (select ((p_att ->> a1)::numeric + (p_att ->> a2)::numeric) / 2 as th from public.wm_themes() where code = p_theme)
  select 20 + 2.1 * m.moy + case p_tier when 'premium' then 10 when 'standard' then 5 else 0 end + (p_studio - 1) * 2 + (p_forme - 75) * 0.08
       + greatest(-5, least(5, (coalesce(t.th, m.moy) - m.moy) * 0.9)) - 2.5 * least(3, p_lassitude)
       + case when p_feat_niv is null then 0 else greatest(-2, least(5, 1 + (p_feat_niv - p_niv) * 0.12)) end
       + 0.6 * p_inst + 1.2 * p_inge
  from m left join t on true $$;
create or replace function public.wm_lassitude(p_uid uuid, p_artiste uuid, p_theme text) returns integer language sql stable security definer set search_path to 'public' as $$
  select count(*)::int from (select theme from public.wm_projets where user_id = p_uid and artist_id = p_artiste and etat <> 'annule' order by cree_le desc limit 3) x where theme = p_theme $$;
create or replace function public.wm_coef_promo(p_promo text, p_att jsonb) returns numeric language sql immutable set search_path to 'public' as $$
  select coalesce((select 1 + base * (0.4 + (p_att ->> att)::numeric / 16.0) from public.wm_promos() where code = p_promo and att is not null), 1) $$;
create or replace function public.wm_coef_feat(p_fans bigint) returns numeric language sql immutable set search_path to 'public' as $$
  select case when p_fans is null then 1 else 1.05 + 0.2 * least(1, greatest(0, (ln(greatest(p_fans, 1000)::numeric) - 6.9) / 9.0)) end $$;
create or replace function public.wm_streams(p_ventes numeric) returns bigint language sql immutable set search_path to 'public' as $$ select round(p_ventes * 300)::bigint $$;
create or replace function public.wm_certif(p_streams numeric) returns text language sql immutable set search_path to 'public' as $$
  select case when p_streams >= 200000000 then 'diamant' when p_streams >= 60000000 then 'platine' when p_streams >= 20000000 then 'or' end $$;

create or replace function public.wm_actu(p_type text, p_texte text, p_uid uuid default null, p_rival integer default null, p_artiste uuid default null) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  insert into public.wm_actus (type, texte, user_id, rival_id, artist_id) values (p_type, left(p_texte, 220), p_uid, p_rival, p_artiste);
  delete from public.wm_actus where id < (select max(id) - 400 from public.wm_actus);
end $$;
create or replace function public.wm_trophee(p_uid uuid, p_code text, p_titre text, p_detail text, p_saison integer default null) returns void language sql security definer set search_path to 'public' as $$
  insert into public.wm_trophees (user_id, code, titre, detail, saison) values (p_uid, p_code, p_titre, p_detail, p_saison) $$;
create or replace function public.wm_payer(p_uid uuid, p_cat text, p_lib text, p_montant bigint) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if p_montant < 0 and (select argent from public.wm_labels where user_id = p_uid for update) < -p_montant then raise exception 'Pas assez d''argent : il faut % €.', -p_montant; end if;
  update public.wm_labels set argent = argent + p_montant where user_id = p_uid;
  insert into public.wm_finances (user_id, categorie, libelle, montant) values (p_uid, p_cat, p_lib, p_montant);
end $$;

-- Critiques de presse (médias inventés), tirées selon la qualité et le point fort de la sortie.
create or replace function public.wm_critiques(p_cle text, p_q numeric, p_theme text, p_artiste text) returns jsonb language plpgsql stable set search_path to 'public' as $$
declare v jsonb := '[]'; m text[] := array['Décibel','Onde Courte','Nuits Blanches','La Gazette du Son','Face B','Tempo']; i integer; n numeric; t text[]; dep integer := floor(public.wm_alea(p_cle || 'm') * 6)::int; th text;
begin
  select lower(nom) into th from public.wm_themes() where code = p_theme;
  for i in 1..3 loop
    n := greatest(1, least(10, round((p_q / 10.0 + (public.wm_alea(p_cle || i) - 0.5) * 2.2) * 2) / 2));
    t := case when n >= 8.5 then array['Une sortie dont on parlera encore dans dix ans.','Tout est à sa place : l''écriture, le son, l''émotion.','On cherche encore un défaut.','Le genre de disque qui déplace les lignes.']
              when n >= 7 then array['Solide de bout en bout, avec deux ou trois vrais sommets.','On y revient sans se forcer, et c''est bon signe.','Une belle maîtrise du thème « ' || th || ' ».','Très bien produit, et généreux.']
              when n >= 5.5 then array['De bonnes idées, qui méritaient un peu plus de temps.','Agréable, sans vraiment surprendre.','On attend la suite avec curiosité.','Efficace, mais un peu sage.']
              when n >= 4 then array['L''ensemble manque de relief.','Quelques éclairs, puis on décroche.','Le thème « ' || th || ' » ne lui va pas encore.','Trop vite sorti, sans doute.']
              else array['Rendez-vous manqué, on espère mieux la prochaine fois.','Rien n''accroche vraiment.','Il faudra retourner en studio.','Une étape à oublier vite.'] end;
    v := v || jsonb_build_array(jsonb_build_object('media', m[1 + (dep + i) % 6], 'note', n, 'texte', t[1 + (floor(public.wm_alea(p_cle || 't') * 4)::int + i) % 4]));
  end loop;
  return v;
end $$;

-- Titres inventés pour les labels rivaux.
create or replace function public.wm_titre_auto(p_cle text) returns text language sql immutable set search_path to 'public' as $$
  select case floor(public.wm_alea(p_cle || 'f') * 4)::int
    when 0 then a.x[1 + floor(public.wm_alea(p_cle || 'a') * 24)::int]
    when 1 then a.x[1 + floor(public.wm_alea(p_cle || 'a') * 24)::int] || ' ' || b.x[1 + floor(public.wm_alea(p_cle || 'b') * 20)::int]
    when 2 then b.y[1 + floor(public.wm_alea(p_cle || 'b') * 16)::int]
    else a.x[1 + floor(public.wm_alea(p_cle || 'a') * 24)::int] || ' (' || c.x[1 + floor(public.wm_alea(p_cle || 'c') * 6)::int] || ')' end
  from (select array['Minuit','Horizon','Bitume','Mirage','Soleil','Corail','Vertige','Balcon','Néons','Tempête','Lagon','Terminus','Orage','Satin','Métro','Boussole','Brume','Cobalt','Phares','Mirador','Velours','Quartier','Cendres','Lumière'] x) a,
       (select array['d''été','bleu','sans fin','de nuit','rouge','sur mer','d''or','perdu','au loin','fragile','du Nord','en fuite','intérieur','de verre','du matin','à deux','sauvage','électrique','fantôme','en vrai'] x,
               array['Loin d''ici','Encore une nuit','Personne d''autre','Tout recommencer','Dernier étage','Ne raccroche pas','Rien ne presse','Dis-moi demain','Trop tard','Sous la pluie','Juste avant l''aube','Même heure','On verra bien','Plus jamais seuls','Avant le jour','Fenêtre ouverte'] y) b,
       (select array['version longue','partie 2','acoustique','nuit','interlude','remise'] x) c $$;

-- 5. Mesures partagées ─────────────────────────────────────────────────────────────────────────────
create or replace function public.wm_valeur(p_salaire integer, p_progres jsonb, p_hype numeric) returns bigint language sql immutable set search_path to 'public' as $$
  select (round(p_salaire * 78 * (1 + 0.05 * public.wm_progres_total(p_progres)) * (0.85 + coalesce(p_hype, 15) / 100.0) / 100) * 100)::bigint $$;
-- Ventes d'un joueur entre deux instants : se déduit des sorties, rien à stocker.
create or replace function public.wm_ventes_entre(p_uid uuid, p_t0 timestamptz, p_t1 timestamptz) returns numeric language sql stable security definer set search_path to 'public' as $$
  select coalesce(sum(pr.ventes_total * public.wm_poids_ventes(k) * greatest(0, extract(epoch from (least(pr.sortie_le + (k + 1) * pr.duree_s * interval '1 second', p_t1) - greatest(pr.sortie_le + k * pr.duree_s * interval '1 second', p_t0)))) / pr.duree_s), 0)
  from public.wm_projets pr cross join generate_series(0, 7) k
  where pr.user_id = p_uid and pr.etat = 'sorti' and pr.sortie_le < p_t1 and pr.sortie_le + 8 * pr.duree_s * interval '1 second' > p_t0 $$;
create or replace function public.wm_score_joueur(p_uid uuid, p_t0 timestamptz, p_t1 timestamptz) returns bigint language sql stable security definer set search_path to 'public' as $$
  select round(public.wm_ventes_entre(p_uid, p_t0, p_t1) + coalesce((select sum(billetterie + merch) from public.wm_concerts where user_id = p_uid and etat = 'fini' and fin_le > p_t0 and fin_le <= p_t1), 0))::bigint $$;
create or replace function public.wm_carriere(p_uid uuid, p_artiste uuid) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object(
    'sorties', (select count(*) from public.wm_projets where user_id = p_uid and artist_id = p_artiste and etat = 'sorti'),
    'ventes', (select coalesce(sum(ventes_encaissees), 0) from public.wm_projets where user_id = p_uid and artist_id = p_artiste),
    'meilleure', (select coalesce(max(qualite), 0) from public.wm_projets where user_id = p_uid and artist_id = p_artiste and etat = 'sorti'),
    'concerts', (select count(*) from public.wm_concerts where user_id = p_uid and artist_id = p_artiste and etat = 'fini'),
    'note', (select coalesce(round(avg(note), 1), 0) from public.wm_concerts where user_id = p_uid and artist_id = p_artiste and etat = 'fini'),
    'spectateurs', (select coalesce(sum(public), 0) from public.wm_concerts where user_id = p_uid and artist_id = p_artiste and etat = 'fini'),
    'derniers', coalesce((select jsonb_agg(jsonb_build_object('titre', x.titre, 'type', x.type, 'qualite', x.qualite, 'ventes', x.ventes_encaissees, 'certif', x.certif, 'rang', x.meilleur_rang, 'il_y_a_s', round(extract(epoch from (now() - x.sortie_le)))) order by x.sortie_le desc)
      from (select * from public.wm_projets where user_id = p_uid and artist_id = p_artiste and etat = 'sorti' order by sortie_le desc limit 6) x), '[]'::jsonb),
    'complice', (select jsonb_build_object('nom', p.nom, 'n', least(5, count(*))) from (select case when artist_id = p_artiste then feat_id else artist_id end autre from public.wm_projets where user_id = p_uid and etat = 'sorti' and feat_id is not null and p_artiste in (artist_id, feat_id)) d join public.wm_profils p on p.artist_id = d.autre group by p.artist_id, p.nom order by count(*) desc, p.nom limit 1)) $$;

-- 6. Labels rivaux ─────────────────────────────────────────────────────────────────────────────────
create or replace function public.wm_rivaux_recruter(p_max integer) returns integer language plpgsql security definer set search_path to 'public' as $$
declare r record; a record; n integer := 0;
begin
  for r in select v.*, (select count(*) from public.wm_rivaux_artistes x where x.rival_id = v.id) nb from public.wm_rivaux v order by random() loop
    exit when n >= p_max;
    continue when r.nb >= (case r.division when 1 then 4 when 2 then 3 else 3 end);
    select p.artist_id, p.nom into a from public.wm_profils p
     where abs(p.niveau - (12 + r.force * 0.72)) < 12
       and not exists (select 1 from public.wm_contrats c where c.artist_id = p.artist_id and c.actif)
       and not exists (select 1 from public.wm_rivaux_artistes x where x.artist_id = p.artist_id)
       and not exists (select 1 from public.wm_encheres e where e.artist_id = p.artist_id and e.etat = 'ouverte')
     order by abs(p.niveau - (12 + r.force * 0.72)) + random() * 9 + case when p.style = r.style then 0 else 4 end limit 1;
    if found then insert into public.wm_rivaux_artistes (artist_id, rival_id) values (a.artist_id, r.id) on conflict do nothing; n := n + 1; end if;
  end loop;
  return n;
end $$;
create or replace function public.wm_rival_sortir(p_le timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare a record; v_type text; v_q numeric; v_theme text; v_id uuid := gen_random_uuid(); v_titre text; v_def jsonb; v_v numeric;
begin
  select x.rival_id, p.*, r.nom as label, r.force into a from public.wm_rivaux_artistes x join public.wm_profils p on p.artist_id = x.artist_id join public.wm_rivaux r on r.id = x.rival_id
   where not exists (select 1 from public.wm_rivaux_sorties s where s.artist_id = x.artist_id and s.sortie_le > p_le - interval '14 hours') order by random() limit 1;
  if not found then return; end if;
  v_type := case when random() < 0.68 then 'single' when random() < 0.6 then 'ep' else 'album' end;
  select code into v_theme from public.wm_themes() order by random() limit 1;
  v_titre := public.wm_titre_auto(v_id::text); v_def := public.wm_projet_def(v_type);
  v_q := greatest(12, least(97, 20 + 2.1 * a.niveau / 5.0 + a.force * 0.24 + (random() - 0.5) * 20));
  v_v := a.salaire * (v_def ->> 'ventes')::numeric * power(v_q / 100.0, 2) * (1 + power(a.force / 60.0, 3)) * (0.8 + random() * 0.6);
  insert into public.wm_rivaux_sorties (id, rival_id, artist_id, type, titre, theme, qualite, ventes_total, sortie_le) values (v_id, a.rival_id, a.artist_id, v_type, v_titre, v_theme, round(v_q), round(v_v), p_le);
  if a.niveau >= 62 or random() < 0.15 then
    insert into public.wm_actus (type, texte, rival_id, artist_id, le) values ('sortie', left(a.label || ' sort « ' || v_titre || ' » de ' || a.nom || ' : ' || round(v_q) || '/100.', 220), a.rival_id, a.artist_id, p_le);
  end if;
end $$;
create or replace function public.wm_rivaux_encherir() returns void language plpgsql security definer set search_path to 'public' as $$
declare e record; r record; v_max numeric; v_new integer;
begin
  for e in select x.*, p.niveau, p.valeur, p.nom from public.wm_encheres x join public.wm_profils p on p.artist_id = x.artist_id
            where x.etat = 'ouverte' and x.fin_le > now() + interval '6 seconds' and x.mise_le < now() - interval '25 seconds' and (x.meneur is not null or x.rival_id is null) order by x.id for update of x skip locked loop
    v_max := e.valeur * (0.5 + 0.6 * public.wm_alea(e.id::text || 'max'));
    v_new := case when e.meneur is null and e.rival_id is null then e.mise else e.mise + greatest(100, ceil(e.mise * (0.05 + 0.08 * random()))::int) end;
    continue when v_new > v_max or random() > (case when e.meneur is null then 0.08 else 0.35 end);
    select id, nom into r from public.wm_rivaux where force between e.niveau * 1.15 - 35 and e.niveau * 1.15 + 25 order by random() limit 1;
    continue when not found;
    if e.meneur is not null then
      update public.wm_labels set argent = argent + e.mise where user_id = e.meneur;
      perform public.wm_message_ajouter(e.meneur, 'Enchères', 'Surenchéri sur ' || e.nom, r.nom || ' a misé ' || v_new || ' € sur ' || e.nom || ' : tes ' || e.mise || ' € te sont rendus. Tu peux surenchérir.');
    end if;
    update public.wm_encheres set mise = v_new, meneur = null, rival_id = r.id, nb_mises = nb_mises + 1, mise_le = now(), fin_le = greatest(fin_le, now() + interval '45 seconds') where id = e.id;
  end loop;
end $$;

-- 7. Classement des sorties (Top 50) ───────────────────────────────────────────────────────────────
create or replace function public.wm_top_a(p_titres boolean, p_t timestamptz) returns table(rang bigint, id uuid, joueur uuid, rival integer, artist_id uuid, titre text, type text, qualite integer, streams bigint, sortie_le timestamptz, feat_id uuid) language sql stable security definer set search_path to 'public' as $$
  with s as (
    select pr.id, pr.user_id, null::integer rival, pr.artist_id, pr.titre, pr.type, pr.qualite::int q, pr.ventes_total v, pr.sortie_le le, pr.feat_id from public.wm_projets pr where pr.etat = 'sorti' and pr.sortie_le <= p_t and pr.sortie_le > p_t - interval '4 days' and (pr.type = 'single') = p_titres
    union all
    select r.id, null, r.rival_id, r.artist_id, r.titre, r.type, r.qualite::int, r.ventes_total, r.sortie_le, null from public.wm_rivaux_sorties r where r.sortie_le <= p_t and r.sortie_le > p_t - interval '4 days' and (r.type = 'single') = p_titres),
  c as (select s.*, round(s.v * 300 * 0.62 * exp(-extract(epoch from (p_t - s.le)) / 72000.0))::bigint st from s)
  select row_number() over (order by c.st desc, c.id), c.id, c.user_id, c.rival, c.artist_id, c.titre, c.type, c.q, c.st, c.le, c.feat_id from c order by c.st desc, c.id limit 200 $$;
create or replace function public.wm_top(p_titres boolean default true) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur();
begin
  return jsonb_build_object('titres', p_titres, 'lignes', coalesce((select jsonb_agg(jsonb_build_object('rang', t.rang, 'id', t.id, 'avant', coalesce(b.rang, 0), 'moi', coalesce(t.joueur = v_uid, false), 'joueur', t.joueur, 'rival', t.rival,
      'label', coalesce(l.nom, r.nom), 'artiste', p.nom, 'photo', a.photo_url, 'artiste_id', t.artist_id, 'feat', f.nom, 'titre', t.titre, 'type', t.type, 'qualite', t.qualite, 'streams', t.streams, 'age_s', round(extract(epoch from (now() - t.sortie_le)))) order by t.rang)
    from public.wm_top_a(p_titres, now()) t left join public.wm_top_a(p_titres, now() - interval '6 hours') b on b.id = t.id
    join public.wm_profils p on p.artist_id = t.artist_id join public.artists a on a.id = t.artist_id left join public.wm_profils f on f.artist_id = t.feat_id
    left join public.wm_labels l on l.user_id = t.joueur left join public.wm_rivaux r on r.id = t.rival
    where t.rang <= 50 or t.joueur = v_uid), '[]'::jsonb));
end $$;

-- 8. Championnat (en Garage, le bas du tableau est à la portée d'un joueur de passage) ───────────────────────────────────────────────────────────────────────────────────
create or replace function public.wm_division_nom(p integer) returns text language sql immutable set search_path to 'public' as $$ select (array['Division Élite','Division Major','Division Nationale','Division Indé','Division Garage'])[p] $$;
create or replace function public.wm_rival_score(p_rival integer, p_division integer, p_rn integer, p_cle text, p_frac numeric) returns bigint language sql immutable set search_path to 'public' as $$
  select round((array[60000000, 13000000, 2800000, 450000, 60000])[p_division] * exp(case when p_division = 5 and p_rn > 5 then 2.0 else 0.75 end * (5.5 - p_rn) / 4.5 + (public.wm_alea(p_cle || ':' || p_rival) - 0.5) * 1.7)
    * power(greatest(0, least(1, p_frac)), 0.7 + 0.7 * public.wm_alea(p_cle || 'c' || p_rival)))::bigint $$;
create or replace function public.wm_ligue_vue(p_saison integer, p_division integer, p_groupe integer, p_t timestamptz) returns table(id bigint, user_id uuid, rival_id integer, points integer, total bigint, jour bigint, jours jsonb, rang bigint) language sql stable security definer set search_path to 'public' as $$
  with m as (select cloture_le, journee from public.wm_monde),
  g as (select l.*, row_number() over (partition by (l.user_id is null) order by r.force desc nulls last, l.id)::int rn, count(*) over (partition by (l.user_id is null))::int nb from public.wm_ligue l left join public.wm_rivaux r on r.id = l.rival_id where l.saison = p_saison and l.division = p_division and l.groupe = p_groupe),
  s as (select g.*, case when g.user_id is not null then public.wm_score_joueur(g.user_id, m.cloture_le - interval '1 day', least(p_t, m.cloture_le))
         else public.wm_rival_score(g.rival_id, p_division, case when p_division = 5 and g.nb - g.rn < 3 then 9 - (g.nb - g.rn) else g.rn end, p_saison || ':' || m.journee || ':' || p_groupe, (extract(epoch from (least(p_t, m.cloture_le) - m.cloture_le + interval '1 day')) / 86400.0)::numeric) end jour from g, m)
  select s.id, s.user_id, s.rival_id, s.points, s.total, s.jour, s.jours, row_number() over (order by s.points desc, s.total + s.jour desc, s.id) from s $$;
create or replace function public.wm_ligue_groupe_creer(p_saison integer, p_division integer, p_groupe integer) returns void language sql security definer set search_path to 'public' as $$
  insert into public.wm_ligue (saison, division, groupe, rival_id) select p_saison, p_division, p_groupe, r.id from public.wm_rivaux r where r.division = p_division
  and not exists (select 1 from public.wm_ligue l where l.saison = p_saison and l.division = p_division and l.groupe = p_groupe) order by r.force desc $$;
-- Un joueur prend la place du label rival le moins bien classé du groupe le moins rempli (six joueurs au plus par groupe).
create or replace function public.wm_ligue_inscrire(p_uid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare v_s integer; v_d integer; v_g integer; v_id bigint;
begin
  select saison into v_s from public.wm_monde;
  if exists (select 1 from public.wm_ligue where saison = v_s and user_id = p_uid) then return; end if;
  select division into v_d from public.wm_labels where user_id = p_uid;
  if v_d is null then return; end if;
  select groupe into v_g from public.wm_ligue where saison = v_s and division = v_d group by groupe having count(user_id) < 6 order by count(user_id) desc, groupe limit 1;
  if v_g is null then
    select coalesce(max(groupe), 0) + 1 into v_g from public.wm_ligue where saison = v_s and division = v_d;
    perform public.wm_ligue_groupe_creer(v_s, v_d, v_g);
  end if;
  select l.id into v_id from public.wm_ligue l join public.wm_rivaux r on r.id = l.rival_id where l.saison = v_s and l.division = v_d and l.groupe = v_g order by l.points, l.total, r.force limit 1;
  update public.wm_ligue set user_id = p_uid, rival_id = null, points = 0, total = 0, jours = '[]' where id = v_id;
  perform public.wm_coupe_inscrire(p_uid);
end $$;
create or replace function public.wm_mon_rang(p_uid uuid) returns integer language plpgsql stable security definer set search_path to 'public' as $$
declare l record; v integer;
begin
  select * into l from public.wm_ligue where user_id = p_uid and saison = (select saison from public.wm_monde);
  if not found then return 0; end if;
  select rang into v from public.wm_ligue_vue(l.saison, l.division, l.groupe, now()) x where x.user_id = p_uid;
  return v;
end $$;
create or replace function public.wm_recompense(p_division integer, p_rang integer) returns bigint language sql immutable set search_path to 'public' as $$
  select ((array[8000000, 1800000, 400000, 90000, 20000])[p_division] * (array[1, 0.6, 0.4, 0.25, 0.18, 0.14, 0.1, 0.08, 0.06, 0.05])[least(10, p_rang)])::bigint $$;
-- Le duel du jour : un calendrier où chaque label du groupe en rencontre un autre à chaque journée, jamais deux fois le même dans la saison.
create or replace function public.wm_duel_adv(p_ids bigint[], p_id bigint, p_journee integer) returns bigint language plpgsql immutable set search_path to 'public' as $$
declare n integer := coalesce(array_length(p_ids, 1), 0); m integer := n - 1; i integer := array_position(p_ids, p_id) - 1; k integer;
begin
  if n < 2 or n % 2 = 1 or i is null then return null; end if;
  if i = m then k := p_journee % m; else k := ((2 * p_journee - i) % m + m) % m; if k = i then k := m; end if; end if;
  return p_ids[k + 1];
end $$;
create or replace function public.wm_duel_ids(p_saison integer, p_division integer, p_groupe integer) returns bigint[] language sql stable security definer set search_path to 'public' as $$
  select array_agg(id order by id) from public.wm_ligue where saison = p_saison and division = p_division and groupe = p_groupe $$;
create or replace function public.wm_ligue_nom(p_id bigint) returns text language sql stable security definer set search_path to 'public' as $$
  select coalesce(b.nom, r.nom) from public.wm_ligue l left join public.wm_labels b on b.user_id = l.user_id left join public.wm_rivaux r on r.id = l.rival_id where l.id = p_id $$;
create or replace function public.wm_duel_vue(p_uid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare m record; g record; v_adv bigint; j jsonb;
begin
  select * into m from public.wm_monde; select * into g from public.wm_ligue where saison = m.saison and user_id = p_uid; if not found then return null; end if;
  v_adv := public.wm_duel_adv(public.wm_duel_ids(g.saison, g.division, g.groupe), g.id, m.journee); if v_adv is null then return null; end if;
  select jsonb_build_object('nom', coalesce(b.nom, r.nom), 'logo', b.logo, 'couleur', r.couleur, 'rival', r.id, 'joueur', x.user_id, 'rang', x.rang, 'adv', x.jour, 'moi', (select y.jour from public.wm_ligue_vue(g.saison, g.division, g.groupe, now()) y where y.id = g.id),
      'gagnes', (select count(*) from jsonb_array_elements(g.jours) e where (e ->> 'd')::int = 1), 'joues', (select count(*) from jsonb_array_elements(g.jours) e where (e ->> 'd')::int >= 0))
    into j from public.wm_ligue_vue(g.saison, g.division, g.groupe, now()) x left join public.wm_labels b on b.user_id = x.user_id left join public.wm_rivaux r on r.id = x.rival_id where x.id = v_adv;
  return j;
end $$;
create or replace function public.wm_calendrier() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); m record; g record; v_ids bigint[];
begin
  select * into m from public.wm_monde; select * into g from public.wm_ligue where saison = m.saison and user_id = v_uid; if not found then return jsonb_build_object('duels', '[]'::jsonb); end if; v_ids := public.wm_duel_ids(g.saison, g.division, g.groupe);
  return jsonb_build_object('saison', m.saison, 'journee', m.journee, 'cloture_s', greatest(0, round(extract(epoch from (m.cloture_le - now())))), 'jour', public.wm_duel_vue(v_uid), 'duels', (select jsonb_agg(jsonb_build_object('journee', j, 'nom', coalesce(b.nom, r.nom), 'logo', b.logo, 'couleur', r.couleur, 'rival', r.id, 'joueur', l.user_id,
      'moi', case when j < m.journee then (g.jours -> (j - m.journee) ->> 's')::bigint end, 'adv', case when j < m.journee then (l.jours -> (j - m.journee) ->> 's')::bigint end, 'res', coalesce(case when j < m.journee then (g.jours -> (j - m.journee) ->> 'd')::int end, -1)) order by j)
    from generate_series(1, 7) j join public.wm_ligue l on l.id = public.wm_duel_adv(v_ids, g.id, j) left join public.wm_labels b on b.user_id = l.user_id left join public.wm_rivaux r on r.id = l.rival_id));
end $$;
create or replace function public.wm_journee_clore() returns void language plpgsql security definer set search_path to 'public' as $$
declare m record; g record; x record; v_pts integer; v_rec bigint; v_nom text; v_ids bigint[]; v_sc jsonb; v_adv bigint; v_sa bigint; v_d integer;
begin
  select * into m from public.wm_monde for update;
  for g in select distinct division, groupe from public.wm_ligue where saison = m.saison loop
    v_ids := public.wm_duel_ids(m.saison, g.division, g.groupe); select jsonb_object_agg(v.id::text, v.jour) into v_sc from public.wm_ligue_vue(m.saison, g.division, g.groupe, m.cloture_le) v;
    for x in select v.*, row_number() over (order by v.jour desc, v.id) r from public.wm_ligue_vue(m.saison, g.division, g.groupe, m.cloture_le) v loop
      v_pts := case when x.jour <= 0 then 0 else (array[25, 18, 15, 12, 10, 8, 6, 4, 2, 1])[least(10, x.r)] end;
      v_adv := public.wm_duel_adv(v_ids, x.id, m.journee); v_sa := (v_sc ->> v_adv::text)::bigint; v_d := case when v_sa is null or x.jour = v_sa then null when x.jour > v_sa then 1 else 0 end; if v_d = 1 then v_pts := v_pts + 5; end if;
      update public.wm_ligue set points = points + v_pts, total = total + x.jour, jours = jours || jsonb_build_array(jsonb_build_object('r', x.r, 'p', v_pts, 's', x.jour, 'd', coalesce(v_d, -1))) where id = x.id;
      if x.user_id is not null then
        v_rec := case when x.r <= 3 and x.jour > 0 then public.wm_recompense(g.division, x.r::int) / 6 else 0 end;
        if v_rec > 0 then perform public.wm_payer(x.user_id, 'championnat', 'Prime de journée : ' || x.r || case when x.r = 1 then 'er' else 'e' end, v_rec); end if;
        perform public.wm_message_ajouter(x.user_id, 'Championnat', 'Journée ' || m.journee || ' : ' || x.r || case when x.r = 1 then 'er' else 'e' end || ' sur 10',
          case when x.jour <= 0 then 'Aucune vente ni concert aujourd''hui : aucun point marqué. Sors un titre ou monte sur scène avant 20 h.' || case when v_d = 0 then ' Duel perdu contre ' || public.wm_ligue_nom(v_adv) || '.' else '' end else 'Ton label a rapporté ' || x.jour || ' € en ventes et concerts : +' || v_pts || ' points.' || case v_d when 1 then ' Duel gagné contre ' || public.wm_ligue_nom(v_adv) || ' (5 points compris).' when 0 then ' Duel perdu contre ' || public.wm_ligue_nom(v_adv) || '.' else '' end || case when v_rec > 0 then ' Prime : ' || v_rec || ' €.' else '' end end);
      end if;
      if v_d = 1 and x.user_id is not null and exists (select 1 from public.wm_ligue q where q.id = v_adv and q.user_id is not null) then
        perform public.wm_actu('championnat', public.wm_ligue_nom(x.id) || ' remporte le duel du jour contre ' || public.wm_ligue_nom(v_adv) || '.', x.user_id);
      end if;
      if x.r = 1 and g.division <= 2 or (x.r = 1 and x.user_id is not null) then
        v_nom := coalesce((select nom from public.wm_labels where user_id = x.user_id), (select nom from public.wm_rivaux where id = x.rival_id));
        perform public.wm_actu('championnat', v_nom || ' gagne la journée ' || m.journee || ' en ' || public.wm_division_nom(g.division) || '.', x.user_id, x.rival_id);
      end if;
    end loop;
  end loop;
  perform public.wm_coupe_jouer(m.saison, m.journee);
  perform public.wm_menage();
  if m.journee >= 7 then perform public.wm_saison_clore();
  else update public.wm_monde set journee = journee + 1, cloture_le = ((cloture_le at time zone 'Europe/Paris') + interval '1 day') at time zone 'Europe/Paris'; end if;
end $$;
create or replace function public.wm_saison_clore() returns void language plpgsql security definer set search_path to 'public' as $$
declare m record; g record; x record; v_rec bigint; v_nom text; v_div integer; u record;
begin
  select * into m from public.wm_monde for update;
  perform public.wm_ceremonie(m.saison, m.debut_le, m.cloture_le); perform public.wm_collectifs_clore(m.saison, m.debut_le, m.cloture_le);
  for g in select distinct division, groupe from public.wm_ligue where saison = m.saison loop
    for x in select l.*, row_number() over (order by l.points desc, l.total desc, l.id) r from public.wm_ligue l where l.saison = m.saison and l.division = g.division and l.groupe = g.groupe loop
      update public.wm_ligue set rang_final = x.r where id = x.id;
      if x.r = 1 then
        v_nom := coalesce((select nom from public.wm_labels where user_id = x.user_id), (select nom from public.wm_rivaux where id = x.rival_id));
        perform public.wm_actu('champion', v_nom || ' est champion de ' || public.wm_division_nom(g.division) || ' (saison ' || m.saison || ').', x.user_id, x.rival_id);
        if x.rival_id is not null and g.groupe = 1 then update public.wm_rivaux set titres = titres + 1 where id = x.rival_id; end if;
      end if;
      if x.user_id is not null then
        v_rec := case when x.points > 0 then public.wm_recompense(g.division, x.r::int) else 0 end;
        if v_rec > 0 then perform public.wm_payer(x.user_id, 'championnat', 'Saison ' || m.saison || ' : ' || x.r || case when x.r = 1 then 'er' else 'e' end || ' de ' || public.wm_division_nom(g.division), v_rec); end if;
        v_div := case when x.r <= 3 and x.points > 0 then greatest(1, case when g.division >= 3 and x.r = 1 and x.total / 7 > (array[24000000, 5000000, 1100000, 260000, 60000])[g.division - 2] * 0.6 then g.division - 2 else g.division - 1 end) when x.r >= 8 then least(5, g.division + 1) else g.division end;
        update public.wm_labels set division = v_div, notoriete = notoriete + case when x.points = 0 then 0 when x.r = 1 then 10 when x.r <= 3 then 6 when x.r <= 6 then 3 else 1 end where user_id = x.user_id;
        if x.r <= 3 and x.points > 0 then perform public.wm_trophee(x.user_id, case x.r when 1 then 'champion' when 2 then 'second' else 'troisieme' end, case x.r when 1 then 'Champion' when 2 then 'Deuxième place' else 'Troisième place' end, public.wm_division_nom(g.division), m.saison); end if;
        perform public.wm_message_ajouter(x.user_id, 'Championnat', 'Saison ' || m.saison || ' terminée : ' || x.r || case when x.r = 1 then 'er' else 'e' end,
          'Tu termines ' || x.r || case when x.r = 1 then 'er' else 'e' end || ' de ' || public.wm_division_nom(g.division) || ' avec ' || x.points || ' points.' || case when v_rec > 0 then ' Récompense : ' || v_rec || ' €.' else '' end
          || case when v_div < g.division then ' Promotion en ' || public.wm_division_nom(v_div) || ' !' when v_div > g.division then ' Tu descends en ' || public.wm_division_nom(v_div) || '.' else '' end);
      end if;
    end loop;
  end loop;
  perform public.wm_partenaires_clore(m.saison, m.cloture_le); perform public.wm_ambitions_clore(m.saison);
  -- Les rivaux évoluent d'une saison à l'autre, puis se répartissent de nouveau selon leur force.
  update public.wm_rivaux set force = greatest(12, least(100, force + (random() - 0.5) * 7));
  update public.wm_rivaux r set division = d.d from (select id, 1 + ((row_number() over (order by force desc, id) - 1) / 10)::int d from public.wm_rivaux) d where d.id = r.id;
  update public.wm_monde set saison = saison + 1, journee = 1, debut_le = cloture_le, cloture_le = ((cloture_le at time zone 'Europe/Paris') + interval '1 day') at time zone 'Europe/Paris' returning * into m;
  delete from public.wm_ligue where saison < m.saison - 3 and user_id is null and rang_final > 3;
  for v_div in 1..5 loop perform public.wm_ligue_groupe_creer(m.saison, v_div, 1); end loop;
  for u in select user_id from public.wm_labels where vu_le > now() - interval '10 days' order by notoriete desc loop perform public.wm_ligue_inscrire(u.user_id); end loop;
  perform public.wm_coupe_tirer(m.saison, 1);
end $$;

create or replace function public.wm_monde_tick(p_force boolean default true) returns void language plpgsql security definer set search_path to 'public' as $$
declare m record; v_h numeric; i integer; v_n integer; x record; r record;
begin
  select * into m from public.wm_monde;
  if m.tick_le > now() - interval '4 minutes' and m.cloture_le > now() then return; end if;
  if not pg_try_advisory_xact_lock(727272) then return; end if;
  select * into m from public.wm_monde for update;
  if m.tick_le > now() - interval '4 minutes' and m.cloture_le > now() then return; end if;
  if not exists (select 1 from public.wm_rivaux_artistes) then                      -- premier passage : les rivaux signent et ont déjà sorti des titres
    for i in 1..4 loop perform public.wm_rivaux_recruter(200); end loop;                -- chaque passage donne au plus un artiste par label
    for i in 1..90 loop perform public.wm_rival_sortir(now() - random() * interval '80 hours'); end loop;
    for i in 1..5 loop perform public.wm_ligue_groupe_creer(m.saison, i, 1); end loop;
    for x in select user_id from public.wm_labels loop perform public.wm_ligue_inscrire(x.user_id); end loop;
  else
    v_h := least(24, extract(epoch from (now() - m.tick_le)) / 3600.0);
    v_n := floor(v_h * 5 + random())::int;
    for i in 1..v_n loop perform public.wm_rival_sortir(now() - random() * v_h * interval '1 hour'); end loop;
    if random() < v_h * 0.5 then                                                     -- un contrat de rival prend fin de temps en temps
      delete from public.wm_rivaux_artistes where artist_id = (select artist_id from public.wm_rivaux_artistes order by random() limit 1) returning * into r;
      if found then perform public.wm_actu('transfert', (select nom from public.wm_profils where artist_id = r.artist_id) || ' quitte ' || (select nom from public.wm_rivaux where id = r.rival_id) || ' : contrat libre.', null, r.rival_id, r.artist_id); end if;
    end if;
    if random() < v_h * 1.2 then perform public.wm_rivaux_recruter(1 + floor(v_h / 4)::int); end if;
  end if;
  perform public.wm_coupe_tirer(m.saison, m.journee);
  delete from public.wm_rivaux_sorties where sortie_le < now() - interval '9 days';
  update public.wm_monde set tick_le = now();
  perform public.wm_parcours_noter(); perform public.wm_encheres_cloturer(); perform public.wm_encheres_renouveler(); perform public.wm_rivaux_encherir(); perform public.wm_offres_expirer();
  perform public.wm_absents_regler((select cloture_le from public.wm_monde) <= now());
  -- Meilleures places des sorties des joueurs
  for x in select t.*, l.nom as label from (select * from public.wm_top_a(true, now()) union all select * from public.wm_top_a(false, now())) t join public.wm_labels l on l.user_id = t.joueur where t.rang <= 50 loop
    select meilleur_rang into i from public.wm_projets where id = x.id;
    if i is null or x.rang < i then
      update public.wm_projets set meilleur_rang = x.rang where id = x.id;
      if x.rang = 1 then
        perform public.wm_trophee(x.joueur, 'numero1', 'Numéro 1', x.titre); perform public.wm_actu('top', '« ' || x.titre || ' » (' || x.label || ') prend la tête du Top 50.', x.joueur, null, x.artist_id);
        perform public.wm_message_ajouter(x.joueur, 'Top 50', 'Numéro 1 !', '« ' || x.titre || ' » prend la tête du classement.');
      elsif x.rang <= 10 and coalesce(i, 99) > 10 then
        perform public.wm_actu('top', '« ' || x.titre || ' » (' || x.label || ') entre dans le Top 10.', x.joueur, null, x.artist_id);
        perform public.wm_message_ajouter(x.joueur, 'Top 50', 'Dans le Top 10', '« ' || x.titre || ' » est ' || x.rang || 'e du classement.');
      elsif i is null then perform public.wm_message_ajouter(x.joueur, 'Top 50', 'Entrée dans le Top 50', '« ' || x.titre || ' » entre à la ' || x.rang || 'e place.'); end if;
    end if;
  end loop;
  for x in select distinct user_id from public.wm_tournees where etat = 'cours' loop perform public.wm_tournees_regler(x.user_id); end loop;      -- les dates jouées hors ligne comptent pour la journée
  i := 0;
  while (select cloture_le from public.wm_monde) <= now() and i < 21 loop perform public.wm_journee_clore(); i := i + 1; end loop;
end $$;

create or replace function public.wm_championnat(p_division integer default null) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); m record; v_d integer; v_g integer; v_moi record;
begin
  select * into m from public.wm_monde;
  select * into v_moi from public.wm_ligue where saison = m.saison and user_id = v_uid;
  v_d := coalesce(p_division, v_moi.division, 5); v_g := case when v_d = v_moi.division then v_moi.groupe else 1 end;
  return jsonb_build_object('saison', m.saison, 'journee', m.journee, 'journees', 7, 'cloture_s', greatest(0, round(extract(epoch from (m.cloture_le - now())))), 'fin_s', round(extract(epoch from (m.cloture_le - now())) + (7 - m.journee) * 86400),
    'ambition', public.wm_ambition_vue(v_uid), 'duel', public.wm_duel_vue(v_uid), 'division', v_d, 'ma_division', v_moi.division, 'groupe', v_g, 'nom', public.wm_division_nom(v_d),
    'primes', (select jsonb_agg(public.wm_recompense(v_d, i) order by i) from generate_series(1, 10) i),
    'lignes', (select jsonb_agg(jsonb_build_object('rang', x.rang, 'nom', coalesce(l.nom, r.nom), 'moi', coalesce(x.user_id = v_uid, false), 'joueur', x.user_id, 'rival', x.rival_id, 'directeur', p.pseudo, 'ville', r.ville, 'couleur', r.couleur, 'logo', l.logo,
        'points', x.points, 'jour', x.jour, 'total', x.total + x.jour, 'jours', x.jours, 'rang_jour', x.rj) order by x.rang)
      from (select v.*, row_number() over (order by v.jour desc, v.id) rj from public.wm_ligue_vue(m.saison, v_d, v_g, now()) v) x left join public.wm_labels l on l.user_id = x.user_id left join public.profiles p on p.id = x.user_id left join public.wm_rivaux r on r.id = x.rival_id));
end $$;
create or replace function public.wm_palmares() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur();
begin
  return jsonb_build_object('prix', public.wm_ceremonie_vue(v_uid, (select max(saison) from public.wm_prix)),
    'trophees', coalesce((select jsonb_agg(jsonb_build_object('code', t.code, 'titre', t.titre, 'detail', t.detail, 'saison', t.saison, 'il_y_a_s', round(extract(epoch from (now() - t.le)))) order by t.id desc) from (select * from public.wm_trophees where user_id = v_uid order by id desc limit 60) t), '[]'::jsonb),
    'compte', coalesce((select jsonb_object_agg(code, n) from (select code, count(*) n from public.wm_trophees where user_id = v_uid group by code) c), '{}'::jsonb),
    'saisons', coalesce((select jsonb_agg(jsonb_build_object('saison', l.saison, 'division', l.division, 'nom', public.wm_division_nom(l.division), 'rang', l.rang_final, 'points', l.points, 'total', l.total) order by l.saison desc) from public.wm_ligue l where l.user_id = v_uid and l.rang_final is not null), '[]'::jsonb),
    'champions', coalesce((select jsonb_agg(jsonb_build_object('saison', l.saison, 'division', l.division, 'nom', coalesce(b.nom, r.nom), 'points', l.points, 'total', l.total, 'rival', l.rival_id, 'couleur', r.couleur, 'logo', b.logo, 'moi', coalesce(l.user_id = v_uid, false)) order by l.saison desc, l.division) from public.wm_ligue l left join public.wm_labels b on b.user_id = l.user_id left join public.wm_rivaux r on r.id = l.rival_id where l.rang_final = 1 and l.groupe = 1 and l.saison >= (select saison - 4 from public.wm_monde)), '[]'::jsonb));
end $$;
-- La réputation d'un rival, sur la même échelle que la réputation des joueurs (25 pour un garage, environ 600 pour une major).
create or replace function public.wm_rival_notoriete(p_force numeric) returns integer language sql immutable set search_path to 'public' as $$ select greatest(8, round(620 * power(p_force / 100.0, 3)))::int $$;
create or replace function public.wm_labels_liste() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur();
begin
  return jsonb_build_object('labels', (select jsonb_agg(x order by (x ->> 'humain')::boolean desc, (x ->> 'division')::int, (x ->> 'force')::numeric desc) from (
    select jsonb_build_object('nom', l.nom, 'joueur', l.user_id, 'rival', null, 'humain', true, 'moi', l.user_id = v_uid, 'division', l.division, 'force', l.notoriete, 'ville', p.pseudo, 'logo', l.logo, 'studio', l.studio, 'en_ligne', l.vu_le > now() - interval '3 minutes',
      'effectif', (select count(*) from public.wm_contrats c where c.user_id = l.user_id and c.actif), 'vedette', v.nom, 'photo', v.photo, 'titres', (select count(*) from public.wm_ligue g where g.user_id = l.user_id and g.rang_final = 1)) x
    from public.wm_labels l left join public.profiles p on p.id = l.user_id
    left join lateral (select pf.nom, a.photo_url photo from public.wm_contrats c join public.wm_profils pf on pf.artist_id = c.artist_id join public.artists a on a.id = c.artist_id where c.user_id = l.user_id and c.actif order by pf.niveau desc limit 1) v on true
    union all
    select jsonb_build_object('nom', r.nom, 'joueur', null, 'rival', r.id, 'humain', false, 'moi', false, 'division', r.division, 'force', public.wm_rival_notoriete(r.force), 'ville', r.ville, 'couleur', r.couleur, 'en_ligne', false,
      'effectif', (select count(*) from public.wm_rivaux_artistes c where c.rival_id = r.id), 'vedette', v.nom, 'photo', v.photo, 'titres', r.titres)
    from public.wm_rivaux r left join lateral (select pf.nom, a.photo_url photo from public.wm_rivaux_artistes c join public.wm_profils pf on pf.artist_id = c.artist_id join public.artists a on a.id = c.artist_id where c.rival_id = r.id order by pf.niveau desc limit 1) v on true) q));
end $$;
create or replace function public.wm_label_public(p_joueur uuid default null, p_rival integer default null) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; r record;
begin
  if p_rival is not null then
    select * into r from public.wm_rivaux where id = p_rival;
    if not found then raise exception 'Label introuvable.'; end if;
    return jsonb_build_object('nom', r.nom, 'humain', false, 'moi', false, 'ville', r.ville, 'style', r.style, 'fonde', r.fonde, 'division', r.division, 'division_nom', public.wm_division_nom(r.division), 'couleur', r.couleur, 'titres', r.titres, 'force', public.wm_rival_notoriete(r.force),
      'artistes', coalesce((select jsonb_agg(jsonb_build_object('id', p.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'style', p.style, 'niveau', p.niveau, 'fans', p.fans, 'valeur', p.valeur) order by p.niveau desc) from public.wm_rivaux_artistes x join public.wm_profils p on p.artist_id = x.artist_id join public.artists a on a.id = x.artist_id where x.rival_id = r.id), '[]'::jsonb),
      'sorties', coalesce((select jsonb_agg(jsonb_build_object('titre', s.titre, 'type', s.type, 'artiste', p.nom, 'qualite', s.qualite, 'streams', public.wm_streams(s.ventes_total), 'age_s', round(extract(epoch from (now() - s.sortie_le)))) order by s.sortie_le desc) from (select * from public.wm_rivaux_sorties where rival_id = r.id order by sortie_le desc limit 8) s join public.wm_profils p on p.artist_id = s.artist_id), '[]'::jsonb));
  end if;
  select * into l from public.wm_labels where user_id = p_joueur;
  if not found then raise exception 'Label introuvable.'; end if;
  return jsonb_build_object('nom', l.nom, 'humain', true, 'moi', l.user_id = v_uid, 'joueur', l.user_id, 'directeur', (select pseudo from public.profiles where id = l.user_id), 'fonde', extract(year from l.cree_le), 'division', l.division, 'division_nom', public.wm_division_nom(l.division), 'logo', l.logo, 'studio', l.studio,
    'notoriete', l.notoriete, 'force', l.notoriete, 'titres', (select count(*) from public.wm_ligue g where g.user_id = l.user_id and g.rang_final = 1), 'en_ligne', l.vu_le > now() - interval '3 minutes', 'perso', (select apparence from public.wm_personnages where user_id = l.user_id),
    'trophees', coalesce((select jsonb_agg(jsonb_build_object('code', t.code, 'titre', t.titre, 'detail', t.detail) order by t.id desc) from (select * from public.wm_trophees where user_id = l.user_id order by id desc limit 8) t), '[]'::jsonb),
    'artistes', coalesce((select jsonb_agg(jsonb_build_object('id', p.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'style', p.style, 'niveau', public.wm_niveau_effectif(p.niveau, c.progres), 'fans', p.fans, 'valeur', public.wm_valeur(p.salaire, c.progres, c.hype)) order by p.niveau desc) from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id join public.artists a on a.id = c.artist_id where c.user_id = l.user_id and c.actif), '[]'::jsonb),
    'sorties', coalesce((select jsonb_agg(jsonb_build_object('titre', s.titre, 'type', s.type, 'artiste', p.nom, 'qualite', s.qualite, 'streams', public.wm_streams(s.ventes_total), 'age_s', round(extract(epoch from (now() - s.sortie_le)))) order by s.sortie_le desc) from (select * from public.wm_projets where user_id = l.user_id and etat = 'sorti' order by sortie_le desc limit 8) s join public.wm_profils p on p.artist_id = s.artist_id), '[]'::jsonb));
end $$;
create or replace function public.wm_logo_valider(p jsonb) returns jsonb language sql immutable set search_path to 'public' as $$
  select jsonb_build_object('c1', case when p ->> 'c1' ~ '^[0-9A-Fa-f]{6}$' then upper(p ->> 'c1') else '528CF5' end, 'c2', case when p ->> 'c2' ~ '^[0-9A-Fa-f]{6}$' then upper(p ->> 'c2') else 'FFFFFF' end,
    'forme', case when p ->> 'forme' ~ '^[0-7]$' then (p ->> 'forme')::int else 0 end, 'motif', case when p ->> 'motif' ~ '^[0-9]{1,2}$' then least(15, (p ->> 'motif')::int) else 0 end) $$;
create or replace function public.wm_logo_enregistrer(p_logo jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); v jsonb := public.wm_logo_valider(p_logo);
begin update public.wm_labels set logo = v where user_id = v_uid; return v; end $$;

-- 9. Sorties ───────────────────────────────────────────────────────────────────────────────────────
create or replace function public.wm_feat_cout(p_uid uuid, p_feat uuid, p_type text) returns bigint language sql stable security definer set search_path to 'public' as $$
  select case when exists (select 1 from public.wm_contrats where user_id = p_uid and artist_id = p_feat and actif) then 0
    else (select round(salaire * 5 * case p_type when 'album' then 2 when 'ep' then 1.5 else 1 end) from public.wm_profils where artist_id = p_feat) end::bigint $$;
-- Le public se lasse des sorties trop rapprochées : un artiste qui publie sans arrêt vend de moins en moins.
create or replace function public.wm_demande(p_uid uuid, p_artiste uuid) returns numeric language sql stable security definer set search_path to 'public' as $$
  -- Le tout premier titre d'un label profite de la curiosité : 1,6.
  select case when not exists (select 1 from public.wm_projets where user_id = p_uid) then 1.6 else greatest(0.3, round(1 / (1 + 0.24 * coalesce(sum(case type when 'album' then 4 when 'ep' then 2 else 1 end), 0)), 2)) end from public.wm_projets where user_id = p_uid and artist_id = p_artiste and debut_le > now() - interval '8 hours' $$;
-- La complicité : chaque titre enregistré ensemble rapproche deux artistes (5 au plus) et leurs prochains titres communs y gagnent.
create or replace function public.wm_complicite(p_uid uuid, p_a uuid, p_b uuid) returns integer language sql stable security definer set search_path to 'public' as $$
  select least(5, count(*))::int from public.wm_projets where user_id = p_uid and etat = 'sorti' and ((artist_id = p_a and feat_id = p_b) or (artist_id = p_b and feat_id = p_a)) $$;
create or replace function public.wm_projet_apercu(p_id uuid, p_type text, p_tier text, p_theme text, p_feat uuid default null, p_promo text default 'aucune') returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; c record; f record; v_def jsonb; v_dem numeric; v_att jsonb; v_q numeric; v_prod bigint; v_promo bigint; v_feat bigint; v_t numeric; v_mult numeric; v_las integer; v_dmd numeric := public.wm_demande(v_uid, p_id);
begin
  select * into l from public.wm_labels where user_id = v_uid;
  select ct.*, p.salaire dem, p.attrs, p.niveau, p.nom into c from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.artist_id = p_id and ct.actif;
  if not found then raise exception 'Cet artiste n''est pas dans ton label.'; end if;
  if p_feat is not null then select artist_id, nom, niveau, fans into f from public.wm_profils where artist_id = p_feat; else select null::uuid artist_id, null::text nom, null::smallint niveau, null::bigint fans into f; end if;
  v_def := public.wm_projet_def(p_type); v_dem := round(c.dem * (1 + 0.05 * public.wm_progres_total(c.progres))); v_att := public.wm_attrs_effectifs(c.attrs, c.progres);
  v_prod := round(v_dem * (v_def ->> 'cout')::numeric * public.wm_tier_coef(p_tier)); v_promo := round(v_dem * coalesce((select cout from public.wm_promos() where code = p_promo), 0) * case p_type when 'album' then 3 when 'ep' then 1.8 else 1 end);
  v_feat := case when p_feat is null then 0 else public.wm_feat_cout(v_uid, p_feat, p_type) end; v_las := public.wm_lassitude(v_uid, p_id, p_theme);
  v_q := public.wm_qualite_projet(v_att, p_tier, l.studio, c.forme, p_theme, f.niveau, public.wm_niveau_effectif(c.niveau, c.progres), v_las, public.wm_inst(v_uid, 'enregistrement'), public.wm_staff_niv(v_uid, 'ingenieur')) + 2 * public.wm_complicite(v_uid, p_id, p_feat);
  v_t := coalesce((public.wm_tendances(public.wm_bloc()) ->> p_theme)::numeric, 1);
  v_mult := v_dmd * v_dem * (v_def ->> 'ventes')::numeric * (0.85 + c.hype / 100.0) * v_t * public.wm_coef_promo(p_promo, v_att) * public.wm_coef_feat(f.fans) * (1 + 0.08 * public.wm_staff_niv(v_uid, 'presse'));
  return jsonb_build_object('production', v_prod, 'promo', v_promo, 'feat', v_feat, 'cout', v_prod + v_promo + v_feat, 'argent', l.argent, 'qualite_min', greatest(5, least(99, round(v_q - 6))), 'qualite_max', greatest(5, least(99, round(v_q + 6))),
    'ventes_min', round(v_mult * power(greatest(5, least(99, v_q - 6)) / 100, 2)), 'ventes_max', round(v_mult * power(greatest(5, least(99, v_q + 6)) / 100, 2)), 'tendance', v_t, 'lassitude', v_las, 'complicite', public.wm_complicite(v_uid, p_id, p_feat), 'demande', v_dmd, 'duree_s', (v_def ->> 'duree_s')::int);
end $$;
drop function if exists public.wm_lancer_projet(uuid, text, text, text);
create or replace function public.wm_lancer_projet(p_id uuid, p_type text, p_titre text, p_tier text, p_theme text default 'vecu', p_feat uuid default null, p_promo text default 'aucune') returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; c record; v_titre text := btrim(coalesce(p_titre, '')); a jsonb; v_du integer; v_f record; v_prop uuid; v_pr record;
begin
  if p_type is null or p_type not in ('single', 'ep', 'album') then raise exception 'Type de projet inconnu.'; end if;
  if p_tier is null or p_tier not in ('basique', 'standard', 'premium') then raise exception 'Gamme de production inconnue.'; end if;
  if char_length(v_titre) < 1 or char_length(v_titre) > 40 then raise exception 'Le titre doit faire de 1 à 40 caractères.'; end if;
  if not exists (select 1 from public.wm_themes() where code = p_theme) then raise exception 'Thème inconnu.'; end if;
  select * into v_pr from public.wm_promos() where code = coalesce(p_promo, 'aucune');
  if not found then raise exception 'Campagne inconnue.'; end if;
  perform public.wm_regler(v_uid);
  select * into l from public.wm_labels where user_id = v_uid for update;
  select ct.*, p.nom into c from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.artist_id = p_id and ct.actif;
  if not found then raise exception 'Cet artiste n''est pas dans ton label.'; end if;
  if p_type = 'album' and l.studio < 3 then raise exception 'Il faut un label de niveau 3 pour produire un album.'; end if;
  if l.studio < v_pr.studio then raise exception 'Cette campagne demande un label de niveau %.', v_pr.studio; end if;
  if p_feat = p_id then raise exception 'Choisis un autre artiste pour le featuring.'; end if;
  if p_feat is not null then
    select * into v_f from public.wm_profils where artist_id = p_feat;
    if not found then raise exception 'Cet invité n''est pas disponible.'; end if;
    select user_id into v_prop from public.wm_contrats where artist_id = p_feat and actif;
    if v_prop is distinct from v_uid and public.wm_notoriete_requise(v_f.niveau) > l.notoriete + 30 then raise exception '% décline : ton label doit atteindre % de réputation.', v_f.nom, public.wm_notoriete_requise(v_f.niveau) - 30; end if;
  end if;
  if exists (select 1 from public.wm_projets where user_id = v_uid and artist_id = p_id and etat = 'production') then raise exception '% travaille déjà sur un projet.', c.nom; end if;
  a := public.wm_projet_apercu(p_id, p_type, p_tier, p_theme, p_feat, v_pr.code); v_du := (a ->> 'duree_s')::int;
  if now() + v_du * interval '1 second' > c.fin_le and not c.auto then raise exception 'Le contrat de % se termine avant la sortie : prolonge-le d''abord.', c.nom; end if;
  if l.argent < (a ->> 'cout')::bigint then raise exception 'Pas assez d''argent : ce projet coûte % €.', a ->> 'cout'; end if;
  perform public.wm_payer(v_uid, 'production', (public.wm_projet_def(p_type) ->> 'nom') || ' : ' || v_titre, -(a ->> 'production')::bigint);
  if (a ->> 'promo')::bigint > 0 then perform public.wm_payer(v_uid, 'promotion', v_pr.nom || ' : ' || v_titre, -(a ->> 'promo')::bigint); end if;
  if (a ->> 'feat')::bigint > 0 then
    perform public.wm_payer(v_uid, 'featuring', 'Featuring de ' || v_f.nom, -(a ->> 'feat')::bigint);
    if v_prop is not null and v_prop <> v_uid then
      perform public.wm_payer(v_prop, 'featuring', v_f.nom || ' invité par ' || l.nom, (a ->> 'feat')::bigint);
      perform public.wm_message_ajouter(v_prop, l.nom, 'Featuring : ' || v_f.nom, l.nom || ' invite ' || v_f.nom || ' sur « ' || v_titre || ' » de ' || c.nom || '. Ton label touche ' || (a ->> 'feat') || ' €.');
    end if;
  end if;
  insert into public.wm_projets (user_id, artist_id, type, titre, tier, cout, debut_le, sortie_le, duree_s, theme, feat_id, promo, tendance, demande)
  values (v_uid, p_id, p_type, v_titre, p_tier, (a ->> 'cout')::int, now(), now() + v_du * interval '1 second', v_du, p_theme, p_feat, v_pr.code, (a ->> 'tendance')::numeric, (a ->> 'demande')::numeric);
  return public.wm_projets();
end $$;
create or replace function public.wm_sorties_vues() returns void language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); begin update public.wm_projets set vu = true where user_id = v_uid and not vu; end $$;
create or replace function public.wm_invites(p_q text default '', p_artiste uuid default null) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); v_not integer; v_q text := translate(lower(trim(coalesce(p_q, ''))), 'àâäéèêëîïôöùûüç', 'aaaeeeeiioouuuc');
begin
  select notoriete into v_not from public.wm_labels where user_id = v_uid;
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.artist_id, 'nom', x.nom, 'photo', x.photo_url, 'niveau', x.niveau, 'fans', x.fans, 'mien', x.mien, 'cout', x.cout, 'complicite', public.wm_complicite(v_uid, p_artiste, x.artist_id)) order by x.mien desc, x.niveau desc) from (
    select p.artist_id, p.nom, a.photo_url, p.niveau, p.fans, (c.user_id is not null) mien, case when c.user_id is not null then 0 else p.salaire * 5 end cout
    from public.wm_profils p join public.artists a on a.id = p.artist_id left join public.wm_contrats c on c.artist_id = p.artist_id and c.actif and c.user_id = v_uid
    where p.artist_id is distinct from p_artiste and (c.user_id is not null or public.wm_notoriete_requise(p.niveau) <= v_not + 30) and (v_q = '' or translate(lower(p.nom), 'àâäéèêëîïôöùûüç', 'aaaeeeeiioouuuc') like '%' || v_q || '%')
    order by (c.user_id is not null) desc, p.niveau desc limit 40) x), '[]'::jsonb);
end $$;

-- 10. Concerts ─────────────────────────────────────────────────────────────────────────────────────
create or replace function public.wm_salles() returns table(ord integer, code text, nom text, places integer, notoriete integer, cout integer, prix integer, ambiance text) language sql immutable set search_path to 'public' as $$
  values (1,'caveau','Le Caveau',120,0,400,12,'Cave voûtée, public à un mètre de la scène.'),(2,'petite','La Petite Scène',350,10,1900,15,'Le club où tout commence.'),(3,'hangar','Le Hangar',900,30,7500,20,'Ancien entrepôt, son énorme.'),(4,'halle','La Halle',2200,70,25000,26,'La salle que toutes les tournées visent.'),
         (5,'dome','Le Dôme',5500,130,85000,32,'Gradins pleins, écrans géants.'),(6,'nef','La Nef',9000,220,175000,38,'La grande salle de la capitale.'),(7,'arena','Arena Atlantique',18000,340,460000,48,'Dix-huit mille voix en même temps.'),(8,'stade','Stade Horizon',50000,500,1600000,60,'Le rêve de toute une carrière.') $$;
create or replace function public.wm_affluence(p_fans bigint, p_hype numeric, p_prix integer, p_conseil integer, p_tourneur integer, p_notor integer) returns numeric language sql immutable set search_path to 'public' as $$
  select (45 + power(greatest(p_fans, 100)::numeric, 0.62) * 0.95 + least(p_notor, 400) * 2) * (0.5 + p_hype / 70.0) * power(p_conseil::numeric / greatest(1, p_prix), 1.35) * (1 + 0.08 * p_tourneur) $$;
create or replace function public.wm_situation(p_cle text, p_energie numeric) returns text language sql immutable set search_path to 'public' as $$
  select case when p_energie < 35 then (array['froid','distrait','froid','impatient'])[1 + floor(public.wm_alea(p_cle) * 4)::int]
              when p_energie < 65 then (array['distrait','emu','impatient','chaud','froid'])[1 + floor(public.wm_alea(p_cle) * 5)::int]
              else (array['chaud','emu','impatient','chaud'])[1 + floor(public.wm_alea(p_cle) * 4)::int] end $$;
create or replace function public.wm_affinite(p_sit text, p_app text) returns numeric language sql immutable set search_path to 'public' as $$
  select coalesce((('{"froid":{"enflammer":1.0,"emouvoir":0.6,"dialoguer":1.45,"souffler":0.2,"final":0.8},"chaud":{"enflammer":1.5,"emouvoir":0.7,"dialoguer":0.9,"souffler":0.6,"final":1.5},"emu":{"enflammer":0.5,"emouvoir":1.6,"dialoguer":1.0,"souffler":0.7,"final":1.1},"distrait":{"enflammer":0.7,"emouvoir":0.8,"dialoguer":1.5,"souffler":0.3,"final":0.9},"impatient":{"enflammer":1.35,"emouvoir":0.8,"dialoguer":0.6,"souffler":0.1,"final":1.5}}'::jsonb -> p_sit) ->> p_app)::numeric, 1) $$;
create or replace function public.wm_concert_vue(p_id uuid) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('id', c.id, 'artiste_id', c.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'salle', c.salle, 'salle_nom', s.nom, 'places', c.places, 'public', c.public, 'prix', c.prix, 'billetterie', c.billetterie, 'merch', c.merch, 'cout', c.cout,
    'etat', c.etat, 'acte', c.acte, 'energie', round(c.energie), 'souffle', round(c.souffle), 'situation', c.situation, 'note', c.note, 'hype_gain', c.hype_gain, 'notoriete', c.notoriete, 'rappel', c.rappel, 'choix', c.choix, 'il_y_a_s', round(extract(epoch from (now() - c.cree_le))),
    'atouts', jsonb_build_object('enflammer', ((x.t ->> 'energie')::int + (x.t ->> 'presence')::int) / 2, 'emouvoir', ((x.t ->> 'melodie')::int + (x.t ->> 'charisme')::int) / 2, 'dialoguer', ((x.t ->> 'communication')::int + (x.t ->> 'charisme')::int) / 2, 'souffler', (x.t ->> 'endurance')::int, 'final', ((x.t ->> 'presence')::int + (x.t ->> 'energie')::int) / 2))
  from public.wm_concerts c join public.wm_salles() s on s.code = c.salle join public.wm_profils p on p.artist_id = c.artist_id join public.artists a on a.id = c.artist_id
  left join lateral (select public.wm_attrs_effectifs(p.attrs, coalesce((select k.progres from public.wm_contrats k where k.artist_id = c.artist_id and k.user_id = c.user_id order by k.actif desc, k.cree_le desc limit 1), '{}'::jsonb)) t) x on true where c.id = p_id $$;
create or replace function public.wm_concerts() returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; v_t integer;
begin
  perform public.wm_regler(v_uid);
  select * into l from public.wm_labels where user_id = v_uid; v_t := public.wm_staff_niv(v_uid, 'tourneur');
  return jsonb_build_object('argent', l.argent, 'notoriete', l.notoriete, 'tourneur', v_t,
    'en_cours', (select public.wm_concert_vue(c.id) from public.wm_concerts c where c.user_id = v_uid and c.etat = 'scene' limit 1),
    'salles', (select jsonb_agg(jsonb_build_object('code', s.code, 'nom', s.nom, 'places', s.places, 'notoriete', s.notoriete, 'cout', round(s.cout * (1 - 0.04 * v_t)), 'prix', s.prix, 'ambiance', s.ambiance, 'ouverte', l.notoriete >= s.notoriete) order by s.ord) from public.wm_salles() s),
    'artistes', coalesce((select jsonb_agg(jsonb_build_object('id', p.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'niveau', public.wm_niveau_effectif(p.niveau, c.progres), 'fans', p.fans, 'forme', round(c.forme)::int, 'hype', round(c.hype)::int, 'dispo_s', greatest(0, round(extract(epoch from (c.scene_dispo - now())))),
        'base', round(public.wm_affluence(p.fans, c.hype, 1, 1, v_t, l.notoriete)), 'attrs', public.wm_attrs_effectifs(p.attrs, c.progres)) order by p.niveau desc) from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id join public.artists a on a.id = c.artist_id where c.user_id = v_uid and c.actif), '[]'::jsonb),
    'passes', coalesce((select jsonb_agg(public.wm_concert_vue(x.id) order by x.cree_le desc) from (select id, cree_le from public.wm_concerts where user_id = v_uid and etat = 'fini' order by cree_le desc limit 20) x), '[]'::jsonb));
end $$;
create or replace function public.wm_concert_lancer(p_id uuid, p_salle text, p_prix integer) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; c record; s record; v_pub integer; v_cout integer; v_id uuid := gen_random_uuid(); v_t integer; v_e numeric;
begin
  perform public.wm_regler(v_uid);
  select * into l from public.wm_labels where user_id = v_uid for update;
  if exists (select 1 from public.wm_concerts where user_id = v_uid and etat = 'scene') then raise exception 'Un concert est déjà en cours.'; end if;
  select ct.*, p.nom, p.fans into c from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.artist_id = p_id and ct.actif for update of ct;
  if not found then raise exception 'Cet artiste n''est pas dans ton label.'; end if;
  if c.scene_dispo > now() then raise exception '% se repose encore % min.', c.nom, ceil(extract(epoch from (c.scene_dispo - now())) / 60); end if;
  if c.forme < 35 then raise exception '% est trop fatigué pour monter sur scène.', c.nom; end if;
  select * into s from public.wm_salles() where code = p_salle;
  if not found then raise exception 'Salle inconnue.'; end if;
  if l.notoriete < s.notoriete then raise exception '% demande % de réputation.', s.nom, s.notoriete; end if;
  if p_prix is null or p_prix < 1 or p_prix > s.prix * 4 then raise exception 'Prix du billet invalide.'; end if;
  v_t := public.wm_staff_niv(v_uid, 'tourneur'); v_cout := round(s.cout * (1 - 0.04 * v_t));
  v_pub := greatest(5, least(s.places, round(public.wm_affluence(c.fans, c.hype, p_prix, s.prix, v_t, l.notoriete) * (0.88 + 0.24 * public.wm_alea(v_id::text || 'p')))))::int;
  perform public.wm_payer(v_uid, 'concerts', 'Location : ' || s.nom, -v_cout);
  v_e := 24 + c.hype * 0.15 + c.forme * 0.1 + 12.0 * v_pub / s.places;
  insert into public.wm_concerts (id, user_id, artist_id, salle, prix, places, public, cout, billetterie, energie, souffle, situation) values (v_id, v_uid, p_id, s.code, p_prix, s.places, v_pub, v_cout, v_pub * p_prix, v_e, 70 + c.forme * 0.3, public.wm_situation(v_id::text || '1', v_e));
  return public.wm_concert_vue(v_id);
end $$;
create or replace function public.wm_concert_pas(p_uid uuid, p_id uuid, p_app text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare k record; v jsonb; v_val numeric; v_aff numeric; v_d numeric; v_cout numeric; v_e numeric; v_s numeric; v_note numeric; v_merch integer; v_ord integer; v_hg integer; v_n integer := 0; v_rap boolean := false; v_txt text; l record; v_net bigint;
begin
  select * into k from public.wm_concerts where id = p_id and user_id = p_uid and etat = 'scene' for update;
  if not found then raise exception 'Ce concert est terminé.'; end if;
  if p_app not in ('enflammer', 'emouvoir', 'dialoguer', 'souffler', 'final') then raise exception 'Choix inconnu.'; end if;
  if p_app = 'final' and k.acte < 5 then raise exception 'Le grand final se garde pour le dernier morceau.'; end if;
  v := public.wm_concert_vue(p_id); v_val := (v -> 'atouts' ->> p_app)::numeric / 20.0; v_aff := public.wm_affinite(k.situation, p_app);
  v_cout := (case p_app when 'enflammer' then 25 when 'emouvoir' then 12 when 'dialoguer' then 9 when 'final' then 30 else -30 end) * case when p_app = 'souffler' then 1 else 1.3 - (v -> 'atouts' ->> 'souffler')::numeric / 40.0 end;
  v_s := greatest(0, least(100, k.souffle - v_cout));
  v_d := case when p_app = 'souffler' then -4 + 6 * v_aff else (case when p_app = 'final' then 20 else 15.6 end) * (0.35 + 0.8 * v_val) * v_aff * (case when k.souffle >= v_cout then 0.65 + 0.35 * k.souffle / 100.0 else 0.35 end) * (0.8 + 0.4 * public.wm_alea(k.id::text || k.acte || 'd')) - 8 end;
  v_e := greatest(0, least(100, k.energie + v_d));
  v_txt := case when p_app = 'souffler' then 'Un moment plus calme : tout le monde reprend son souffle.' when k.souffle < v_cout then 'Le souffle manque, la voix se perd un peu.'
    when v_d >= 18 then case p_app when 'enflammer' then 'La salle explose, toute la fosse saute en même temps !' when 'emouvoir' then 'Plus un bruit, puis une ovation. Moment suspendu.' when 'dialoguer' then 'Un mot juste, et la salle entière répond en chœur.' else 'Final monumental : les lumières, les voix, tout y est !' end
    when v_d >= 6 then case p_app when 'enflammer' then 'Ça bouge, les bras se lèvent.' when 'emouvoir' then 'Le public écoute, sincèrement touché.' when 'dialoguer' then 'L''échange passe bien, les sourires se voient.' else 'Beau final, bien mené.' end
    when v_d >= 0 then 'Accueil poli, sans plus.' else case p_app when 'enflammer' then 'L''élan ne prend pas, le public reste en retrait.' when 'emouvoir' then 'Le morceau tombe à plat à ce moment du concert.' when 'dialoguer' then 'La prise de parole s''étire, on regarde ailleurs.' else 'Le final arrive trop tôt pour une salle encore tiède.' end end;
  k.choix := k.choix || jsonb_build_array(jsonb_build_object('acte', k.acte, 'approche', p_app, 'situation', k.situation, 'delta', round(v_d), 'energie', round(v_e), 'texte', v_txt));
  if k.acte < 5 then
    update public.wm_concerts set acte = k.acte + 1, energie = v_e, souffle = v_s, choix = k.choix, situation = public.wm_situation(k.id::text || (k.acte + 1), v_e) where id = k.id;
  else
    v_rap := v_e >= 82; v_note := round(greatest(1, least(10, 1 + 8.7 * power(v_e / 100.0, 1.35) + case when k.public >= k.places then 0.2 else 0 end)), 1);
    select ord into v_ord from public.wm_salles() where code = k.salle;
    v_merch := round(k.public * 2.4 * v_note / 6.0 * (1 + 0.08 * public.wm_inst(p_uid, 'merch')) * case when v_rap then 1.15 else 1 end);
    v_hg := round((v_note - 4.2) * (2.2 + 0.35 * v_ord)); v_n := case when v_note >= 8.5 then 2 when v_note >= 7 then 1 else 0 end + case when k.public >= k.places and v_note >= 6 then 1 else 0 end;
    update public.wm_concerts set etat = 'fini', fin_le = now(), energie = v_e, souffle = v_s, choix = k.choix, note = v_note, merch = v_merch, hype_gain = v_hg, notoriete = v_n, rappel = v_rap where id = k.id;
    v_net := k.billetterie + v_merch;
    perform public.wm_payer(p_uid, 'concerts', 'Concert : ' || (v ->> 'nom') || ' — ' || (v ->> 'salle_nom'), v_net);
    perform public.wm_notoriete_gagner(p_uid, v_n);
    update public.wm_labels set gain_total = gain_total + greatest(0, v_net - k.cout) where user_id = p_uid returning * into l;
    update public.wm_contrats set hype = greatest(0, least(100, hype + v_hg)), moral = greatest(5, least(100, moral + (v_note - 5) * 1.5)), forme = greatest(20, forme - 14 - (100 - v_s) * 0.12), scene_dispo = now() + interval '40 minutes' where user_id = p_uid and artist_id = k.artist_id and actif;
    if v_note >= 9 then perform public.wm_trophee(p_uid, 'concert9', 'Soirée légendaire', (v ->> 'nom') || ' — ' || (v ->> 'salle_nom')); end if;
    if v_note >= 7.5 or v_ord >= 5 then perform public.wm_actu('concert', (v ->> 'nom') || ' (' || l.nom || ') réunit ' || k.public || ' personnes à ' || (v ->> 'salle_nom') || ' : ' || replace(v_note::text, '.', ',') || '/10.', p_uid, null, k.artist_id); end if;
    perform public.wm_message_ajouter(p_uid, v ->> 'salle_nom', 'Bilan du concert', (v ->> 'nom') || ' : ' || k.public || ' spectateurs sur ' || k.places || ', note ' || replace(v_note::text, '.', ',') || '/10. Billetterie ' || k.billetterie || ' €, boutique ' || v_merch || ' €, location ' || k.cout || ' €.');
    update public.wm_messages set lu = true where id = (select max(id) from public.wm_messages where user_id = p_uid) and not lu;     -- le joueur vient d'y assister
  end if;
  return public.wm_concert_vue(p_id);
end $$;
create or replace function public.wm_concert_jouer(p_id uuid, p_approche text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin return public.wm_concert_pas(public.wm_joueur(), p_id, p_approche); end $$;
create or replace function public.wm_concert_finir(p_uid uuid, p_id uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare k record; v_app text; v jsonb;
begin
  loop
    select * into k from public.wm_concerts where id = p_id and user_id = p_uid; exit when not found or k.etat = 'fini';
    v := public.wm_concert_vue(p_id);
    select a into v_app from unnest(array['enflammer','emouvoir','dialoguer','final']) a where a <> 'final' or k.acte = 5 order by public.wm_affinite(k.situation, a) * (0.4 + (v -> 'atouts' ->> a)::numeric / 20.0) * (0.6 + 0.7 * public.wm_alea(k.id::text || k.acte || a)) desc limit 1;
    if k.souffle < 28 and k.acte < 5 then v_app := 'souffler'; end if;
    v := public.wm_concert_pas(p_uid, p_id, v_app);
  end loop;
  return public.wm_concert_vue(p_id);
end $$;
create or replace function public.wm_concert_auto(p_id uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); begin
  if not exists (select 1 from public.wm_concerts where id = p_id and user_id = v_uid) then raise exception 'Concert introuvable.'; end if;
  return public.wm_concert_finir(v_uid, p_id); end $$;

-- 11. Transferts ───────────────────────────────────────────────────────────────────────────────────
create or replace function public.wm_transferer(p_artiste uuid, p_vendeur uuid, p_acheteur uuid, p_rival integer, p_montant bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c record; p record; l record; v_sal integer; v_n1 text; v_n2 text;
begin
  select * into p from public.wm_profils where artist_id = p_artiste;
  select * into c from public.wm_contrats where artist_id = p_artiste and actif;
  if p_vendeur is not null then
    if c.id is null or c.user_id <> p_vendeur then raise exception 'Cet artiste n''est plus dans ce label.'; end if;
    update public.wm_contrats set actif = false, fin_motif = 'transfert' where id = c.id;
    perform public.wm_payer(p_vendeur, 'transferts', 'Vente de ' || p.nom, p_montant);
    select nom into v_n1 from public.wm_labels where user_id = p_vendeur;
  else
    select r.nom into v_n1 from public.wm_rivaux_artistes x join public.wm_rivaux r on r.id = x.rival_id where x.artist_id = p_artiste;
    delete from public.wm_rivaux_artistes where artist_id = p_artiste;
  end if;
  if p_acheteur is not null then
    select * into l from public.wm_labels where user_id = p_acheteur; v_n2 := l.nom;
    if (select count(*) from public.wm_contrats where user_id = p_acheteur and actif) >= public.wm_places(l.studio) then raise exception 'L''effectif de % est complet.', l.nom; end if;
    v_sal := (ceil(p.salaire * (1 + 0.05 * public.wm_progres_total(coalesce(c.progres, '{}'::jsonb))) * least(1.4, public.wm_exigence(p.niveau, l.notoriete)) / 10) * 10)::int;
    insert into public.wm_contrats (user_id, artist_id, debut_le, fin_le, salaire, prime, moral, progres, hype, forme) values (p_acheteur, p_artiste, now(), now() + interval '24 hours', v_sal, 0, 72, coalesce(c.progres, '{}'::jsonb), coalesce(c.hype, 25), coalesce(c.forme, 80));
    delete from public.wm_suivis where user_id = p_acheteur and artist_id = p_artiste;
  else insert into public.wm_rivaux_artistes (artist_id, rival_id) values (p_artiste, p_rival); select nom into v_n2 from public.wm_rivaux where id = p_rival; end if;
  update public.wm_offres set etat = 'refusee', clos_le = now() where artist_id = p_artiste and etat = 'attente' and rival_id is not null;
  perform public.wm_actu('transfert', p.nom || ' passe de ' || v_n1 || ' à ' || v_n2 || ' pour ' || p_montant || ' €.', coalesce(p_acheteur, p_vendeur), p_rival, p_artiste);
end $$;
create or replace function public.wm_offre_faire(p_id uuid, p_montant bigint) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; p record; r record; c record; v_val numeric; v_seuil numeric; v_ess integer; v_contre bigint;
begin
  perform public.wm_regler(v_uid);
  select * into l from public.wm_labels where user_id = v_uid for update; select * into p from public.wm_profils where artist_id = p_id;
  if p.artist_id is null then raise exception 'Artiste introuvable.'; end if;
  if p_montant is null or p_montant < 100 or p_montant > 100000000000 then raise exception 'Montant invalide.'; end if;
  if l.argent < p_montant then raise exception 'Pas assez d''argent : il te manque % €.', p_montant - l.argent; end if;
  if (select count(*) from public.wm_contrats where user_id = v_uid and actif) >= public.wm_places(l.studio) then raise exception 'Ton effectif est complet.'; end if;
  if public.wm_exigence(p.niveau, l.notoriete) > 1.5 then raise exception '% ne souhaite pas rejoindre ton label : il faut % de réputation.', p.nom, public.wm_notoriete_requise(p.niveau); end if;
  select x.rival_id, v.nom into r from public.wm_rivaux_artistes x join public.wm_rivaux v on v.id = x.rival_id where x.artist_id = p_id;
  if found then
    insert into public.wm_pourparlers (user_id, artist_id) values (v_uid, p_id) on conflict (user_id, artist_id) do update set essais = case when wm_pourparlers.le < now() - interval '2 hours' then 0 else wm_pourparlers.essais end, le = case when wm_pourparlers.le < now() - interval '2 hours' then now() else wm_pourparlers.le end returning essais into v_ess;
    if v_ess >= 4 then raise exception '% ne veut plus discuter pour le moment. Reviens dans deux heures.', r.nom; end if;
    update public.wm_pourparlers set essais = essais + 1 where user_id = v_uid and artist_id = p_id;
    v_seuil := p.valeur * (1.1 + 0.8 * public.wm_alea(p_id::text || v_uid::text || to_char(now(), 'IYYYIW'))) * (1 + 0.05 * v_ess);
    if p_montant >= v_seuil then
      perform public.wm_payer(v_uid, 'transferts', 'Achat de ' || p.nom || ' à ' || r.nom, -p_montant);
      perform public.wm_transferer(p_id, null, v_uid, null, p_montant);
      insert into public.wm_offres (artist_id, acheteur, rival_id, montant, etat, clos_le) values (p_id, v_uid, r.rival_id, p_montant, 'acceptee', now());
      return jsonb_build_object('verdict', 'accepte', 'message', r.nom || ' accepte : ' || p.nom || ' rejoint ton label !', 'essais', 3 - v_ess);
    elsif p_montant >= v_seuil * 0.7 then v_contre := (ceil(v_seuil * (1 + 0.08 * random()) / 500) * 500)::bigint;
      return jsonb_build_object('verdict', 'contre', 'message', r.nom || ' demande ' || v_contre || ' €.', 'contre', v_contre, 'essais', 3 - v_ess);
    else return jsonb_build_object('verdict', 'refus', 'message', r.nom || ' refuse : l''offre est trop loin du compte.', 'essais', 3 - v_ess); end if;
  end if;
  select ct.*, b.nom label into c from public.wm_contrats ct join public.wm_labels b on b.user_id = ct.user_id where ct.artist_id = p_id and ct.actif;
  if not found then raise exception '% est libre : propose directement un contrat.', p.nom; end if;
  if c.user_id = v_uid then raise exception 'Cet artiste est déjà chez toi.'; end if;
  if exists (select 1 from public.wm_offres where artist_id = p_id and acheteur = v_uid and etat = 'attente' and rival_id is null) then raise exception 'Tu as déjà une offre en attente pour cet artiste.'; end if;
  -- Entre joueurs, un prix reste proche de la valeur : sinon deux comptes pourraient se passer de l'argent ou des artistes.
  v_val := public.wm_valeur(p.salaire, c.progres, c.hype);
  if p_montant > v_val * 4 then raise exception 'Offre trop élevée : au plus % €.', round(v_val * 4); end if;
  if p_montant < v_val * 0.4 then raise exception 'Offre trop basse : au moins % €.', ceil(v_val * 0.4); end if;
  perform public.wm_payer(v_uid, 'transferts', 'Offre pour ' || p.nom || ' (somme bloquée)', -p_montant);
  insert into public.wm_offres (artist_id, vendeur, acheteur, montant) values (p_id, c.user_id, v_uid, p_montant);
  perform public.wm_message_ajouter(c.user_id, l.nom, 'Offre pour ' || p.nom, l.nom || ' propose ' || p_montant || ' € pour ' || p.nom || '. Réponds dans Recrutement, onglet Offres : tu as 24 h.');
  return jsonb_build_object('verdict', 'envoyee', 'message', 'Offre envoyée à ' || c.label || '. La somme est bloquée jusqu''à la réponse (24 h au plus).');
end $$;
create or replace function public.wm_offres() returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur();
begin
  perform public.wm_offres_expirer();
  return jsonb_build_object('recues', coalesce((select jsonb_agg(x) from (select jsonb_build_object('id', o.id, 'artiste_id', o.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'niveau', public.wm_niveau_effectif(p.niveau, c.progres), 'de', coalesce(l.nom, r.nom), 'montant', o.montant, 'valeur', public.wm_valeur(p.salaire, c.progres, c.hype), 'restant_s', round(extract(epoch from (o.expire_le - now()))), 'joueur', o.acheteur is not null) x
      from public.wm_offres o join public.wm_profils p on p.artist_id = o.artist_id join public.artists a on a.id = o.artist_id join public.wm_contrats c on c.artist_id = o.artist_id and c.actif and c.user_id = v_uid left join public.wm_labels l on l.user_id = o.acheteur left join public.wm_rivaux r on r.id = o.rival_id where o.vendeur = v_uid and o.etat = 'attente' order by o.cree_le desc) q), '[]'::jsonb),
    'envoyees', coalesce((select jsonb_agg(x) from (select jsonb_build_object('id', o.id, 'artiste_id', o.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'niveau', p.niveau, 'de', l.nom, 'montant', o.montant, 'valeur', p.valeur, 'restant_s', round(extract(epoch from (o.expire_le - now())))) x from public.wm_offres o join public.wm_profils p on p.artist_id = o.artist_id join public.artists a on a.id = o.artist_id join public.wm_labels l on l.user_id = o.vendeur where o.acheteur = v_uid and o.etat = 'attente' order by o.cree_le desc) q), '[]'::jsonb),
    'passees', coalesce((select jsonb_agg(x) from (select jsonb_build_object('nom', p.nom, 'achat', o.acheteur = v_uid and o.acheteur is not null, 'avec', case when o.acheteur = v_uid then coalesce(v.nom, r.nom) else coalesce(l.nom, r.nom) end, 'montant', o.montant, 'etat', o.etat, 'il_y_a_s', round(extract(epoch from (now() - o.clos_le)))) x
      from public.wm_offres o join public.wm_profils p on p.artist_id = o.artist_id left join public.wm_labels l on l.user_id = o.acheteur left join public.wm_labels v on v.user_id = o.vendeur left join public.wm_rivaux r on r.id = o.rival_id where v_uid in (o.vendeur, o.acheteur) and o.etat <> 'attente' and o.clos_le is not null order by o.clos_le desc limit 12) q), '[]'::jsonb));
end $$;
create or replace function public.wm_offre_repondre(p_id uuid, p_accepte boolean) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); o record; v_nom text; v_moi text;
begin
  perform public.wm_regler(v_uid);
  select * into o from public.wm_offres where id = p_id and vendeur = v_uid and etat = 'attente' and expire_le > now() for update;
  if not found then raise exception 'Cette offre n''est plus valable.'; end if;
  select nom into v_nom from public.wm_profils where artist_id = o.artist_id; select nom into v_moi from public.wm_labels where user_id = v_uid;
  if p_accepte then
    update public.wm_offres set etat = 'acceptee', clos_le = now() where id = o.id;
    perform public.wm_transferer(o.artist_id, v_uid, o.acheteur, o.rival_id, o.montant);
    if o.acheteur is not null then perform public.wm_message_ajouter(o.acheteur, v_moi, v_nom || ' est à toi', v_moi || ' accepte ton offre : ' || v_nom || ' rejoint ton label pour 24 h, renouvelables.'); end if;
  else
    update public.wm_offres set etat = 'refusee', clos_le = now() where id = o.id;
    if o.acheteur is not null then perform public.wm_payer(o.acheteur, 'transferts', 'Offre refusée : ' || v_nom || ' (somme rendue)', o.montant); perform public.wm_message_ajouter(o.acheteur, v_moi, 'Offre refusée : ' || v_nom, v_moi || ' refuse ton offre. Tes ' || o.montant || ' € te sont rendus.'); end if;
    update public.wm_contrats set moral = least(100, moral + 3) where artist_id = o.artist_id and actif;
  end if;
  return public.wm_offres();
end $$;
create or replace function public.wm_offre_retirer(p_id uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); o record;
begin
  update public.wm_offres set etat = 'retiree', clos_le = now() where id = p_id and acheteur = v_uid and etat = 'attente' and rival_id is null returning * into o;
  if not found then raise exception 'Cette offre n''est plus en attente.'; end if;
  perform public.wm_payer(v_uid, 'transferts', 'Offre retirée (somme rendue)', o.montant); return public.wm_offres();
end $$;
create or replace function public.wm_offres_expirer() returns void language plpgsql security definer set search_path to 'public' as $$
declare o record; v_nom text;
begin
  for o in select x.* from public.wm_offres x where x.etat = 'attente' and (x.expire_le <= now() or not exists (select 1 from public.wm_contrats c where c.artist_id = x.artist_id and c.actif and c.user_id = x.vendeur)) for update skip locked loop
    update public.wm_offres set etat = 'expiree', clos_le = now() where id = o.id;
    if o.acheteur is not null then select nom into v_nom from public.wm_profils where artist_id = o.artist_id;
      perform public.wm_payer(o.acheteur, 'transferts', 'Offre expirée : ' || v_nom || ' (somme rendue)', o.montant); perform public.wm_message_ajouter(o.acheteur, 'Transferts', 'Offre expirée : ' || v_nom, 'Pas de réponse à temps : tes ' || o.montant || ' € te sont rendus.'); end if;
  end loop;
end $$;

-- 12. Missions de recrutement ──────────────────────────────────────────────────────────────────────
create or replace function public.wm_missions_def() returns table(ord integer, code text, nom text, descr text, duree_s integer, trouve integer, cout integer, nmin integer, nmax integer, studio integer) language sql immutable set search_path to 'public' as $$
  values (1,'scenes','Scènes ouvertes','Un soir dans les petites salles : des débutants à fort potentiel.',480,3,400,1,38,1),(2,'reseaux','Veille en ligne','Éplucher les plateformes pour repérer ce qui monte.',1500,4,2500,25,52,1),
         (3,'festivals','Tournée des festivals','Trois jours sur la route, des artistes déjà rodés.',5400,5,15000,42,68,3),(4,'reperages','Repérages d''élite','Rencontrer celles et ceux que tout le monde veut.',14400,6,120000,60,99,5) $$;
create or replace function public.wm_missions_regler(p_uid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare m record; d record; v jsonb; v_n integer;
begin
  for m in select * from public.wm_missions where user_id = p_uid and etat = 'cours' and fin_le <= now() for update loop
    select * into d from public.wm_missions_def() where code = m.zone; v_n := d.trouve + public.wm_staff_niv(p_uid, 'recruteur') / 2;
    select coalesce(jsonb_agg(x.artist_id), '[]'::jsonb) into v from (select p.artist_id from public.wm_profils p where p.niveau between d.nmin and d.nmax and (m.style is null or p.style = m.style)
      and not exists (select 1 from public.wm_contrats c where c.artist_id = p.artist_id and c.actif) and not exists (select 1 from public.wm_rivaux_artistes r where r.artist_id = p.artist_id) and not exists (select 1 from public.wm_observations o where o.user_id = p_uid and o.artist_id = p.artist_id)
      order by (p.potentiel - p.niveau) * 1.2 + p.niveau * 0.25 + random() * (22 - 3 * public.wm_staff_niv(p_uid, 'recruteur')) desc limit v_n) x;
    insert into public.wm_observations (user_id, artist_id) select p_uid, (e)::uuid from jsonb_array_elements_text(v) e on conflict do nothing;
    update public.wm_missions set etat = 'finie', trouves = v where id = m.id;
    perform public.wm_message_ajouter(p_uid, 'Recrutement', 'Mission terminée : ' || d.nom, jsonb_array_length(v) || case when jsonb_array_length(v) > 1 then ' artistes repérés' else ' artiste repéré' end || ', avec un accord de principe : leurs demandes baissent pendant 24 h. Retrouve-les dans Recrutement, onglet Missions.');
  end loop;
end $$;
create or replace function public.wm_decouvert(p_uid uuid, p_artiste uuid) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.wm_missions where user_id = p_uid and etat <> 'cours' and fin_le > now() - interval '24 hours' and trouves ? p_artiste::text) $$;
create or replace function public.wm_missions() returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; v_r integer;
begin
  perform public.wm_missions_regler(v_uid); select * into l from public.wm_labels where user_id = v_uid; v_r := public.wm_staff_niv(v_uid, 'recruteur');
  update public.wm_missions set etat = 'lue' where user_id = v_uid and etat = 'finie';
  return jsonb_build_object('argent', l.argent, 'max', 1 + v_r / 2, 'recruteur', v_r,
    'types', (select jsonb_agg(jsonb_build_object('code', d.code, 'nom', d.nom, 'descr', d.descr, 'duree_s', round(d.duree_s * (1 - 0.1 * v_r)), 'trouve', d.trouve + v_r / 2, 'cout', d.cout, 'nmin', d.nmin, 'nmax', d.nmax, 'studio', d.studio, 'ouverte', l.studio >= d.studio) order by d.ord) from public.wm_missions_def() d),
    'styles', (select jsonb_agg(style order by n desc) from (select style, count(*) n from public.wm_profils group by style having count(*) >= 6) s),
    'cours', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'nom', d.nom, 'style', m.style, 'restant_s', greatest(0, round(extract(epoch from (m.fin_le - now())))), 'duree_s', round(extract(epoch from (m.fin_le - m.debut_le)))) order by m.fin_le) from public.wm_missions m join public.wm_missions_def() d on d.code = m.zone where m.user_id = v_uid and m.etat = 'cours'), '[]'::jsonb),
    'rapports', coalesce((select jsonb_agg(jsonb_build_object('nom', q.nom, 'style', q.style, 'il_y_a_s', round(extract(epoch from (now() - q.fin_le))), 'artistes', (select coalesce(jsonb_agg(jsonb_build_object('id', p.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'style', p.style, 'niveau', p.niveau, 'pot', p.potentiel, 'fans', p.fans, 'salaire', p.salaire, 'statut', case when c.user_id = v_uid then 'a_moi' when c.id is not null or r.rival_id is not null then 'pris' else 'libre' end, 'accord', q.fin_le > now() - interval '24 hours') order by p.potentiel desc), '[]'::jsonb)
        from jsonb_array_elements_text(q.trouves) e join public.wm_profils p on p.artist_id = e::uuid join public.artists a on a.id = p.artist_id left join public.wm_contrats c on c.artist_id = p.artist_id and c.actif left join public.wm_rivaux_artistes r on r.artist_id = p.artist_id)) order by q.fin_le desc)
      from (select m.*, d.nom from public.wm_missions m join public.wm_missions_def() d on d.code = m.zone where m.user_id = v_uid and m.etat = 'lue' order by m.fin_le desc limit 4) q), '[]'::jsonb));
end $$;
create or replace function public.wm_mission_lancer(p_type text, p_style text default null) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); d record; v_r integer; l record;
begin
  perform public.wm_regler(v_uid); select * into l from public.wm_labels where user_id = v_uid for update; select * into d from public.wm_missions_def() where code = p_type;
  if not found then raise exception 'Mission inconnue.'; end if;
  if l.studio < d.studio then raise exception 'Cette mission demande un label de niveau %.', d.studio; end if;
  v_r := public.wm_staff_niv(v_uid, 'recruteur');
  if (select count(*) from public.wm_missions where user_id = v_uid and etat = 'cours') >= 1 + v_r / 2 then raise exception 'Tes équipes sont déjà en mission.'; end if;
  perform public.wm_payer(v_uid, 'recrutement', 'Mission : ' || d.nom, -d.cout);
  insert into public.wm_missions (user_id, zone, style, fin_le, cout) values (v_uid, d.code, nullif(left(p_style, 30), ''), now() + d.duree_s * (1 - 0.1 * v_r) * interval '1 second', d.cout);
  return public.wm_missions();
end $$;

-- 13. Installations ────────────────────────────────────────────────────────────────────────────────
create or replace function public.wm_inst_def() returns table(ord integer, code text, nom text, descr text, effet text) language sql immutable set search_path to 'public' as $$
  values (1,'enregistrement','Cabine et console','Du matériel qui s''entend à la première écoute.','+0,6 de qualité des sorties'),(2,'repetition','Salle de répétition','Un lieu pour travailler vraiment.','+6 % d''XP d''entraînement'),(3,'detente','Espace détente','On y reste, on y revient.','+1,2 de moral visé'),
         (4,'merch','Boutique du label','Vêtements, vinyles, affiches.','+4 % de revenus, +8 % de merch'),(5,'communication','Pôle communication','Photos, vidéos, relations médias.','+0,6 de hype à chaque sortie'),(6,'formation','Centre de formation','Des coachs et du temps pour aller plus loin.','+1 de potentiel pour tout l''effectif') $$;
create or replace function public.wm_inst_prix(p_niveau integer) returns bigint language sql immutable set search_path to 'public' as $$ select (round(3000 * power(3.1, p_niveau - 1) / 500) * 500)::bigint $$;
create or replace function public.wm_locaux() returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record;
begin
  perform public.wm_regler(v_uid); select * into l from public.wm_labels where user_id = v_uid;
  return jsonb_build_object('argent', l.argent, 'studio', l.studio, 'cout', public.wm_studio_cout(l.studio), 'places', public.wm_places(l.studio), 'places_suivant', case when l.studio < 6 then public.wm_places(l.studio + 1) end, 'max', least(10, l.studio * 2),
    'installations', (select jsonb_agg(jsonb_build_object('code', d.code, 'nom', d.nom, 'descr', d.descr, 'effet', d.effet, 'niveau', coalesce((l.installations ->> d.code)::int, 0), 'max', 10, 'prix', case when coalesce((l.installations ->> d.code)::int, 0) < 10 then public.wm_inst_prix(coalesce((l.installations ->> d.code)::int, 0) + 1) end) order by d.ord) from public.wm_inst_def() d));
end $$;
create or replace function public.wm_installer(p_code text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; d record; n integer;
begin
  perform public.wm_regler(v_uid); select * into l from public.wm_labels where user_id = v_uid for update; select * into d from public.wm_inst_def() where code = p_code;
  if not found then raise exception 'Installation inconnue.'; end if;
  n := coalesce((l.installations ->> p_code)::int, 0) + 1;
  if n > 10 then raise exception 'Cette installation est déjà au maximum.'; end if;
  if n > l.studio * 2 then raise exception 'Agrandis d''abord tes locaux : niveau % requis.', ceil(n / 2.0); end if;
  perform public.wm_payer(v_uid, 'installations', d.nom || ' niveau ' || n, -public.wm_inst_prix(n));
  update public.wm_labels set installations = installations || jsonb_build_object(p_code, n) where user_id = v_uid;
  return public.wm_locaux();
end $$;

-- 14. Défis du jour ────────────────────────────────────────────────────────────────────────────────
-- Le loyer ne court qu'à partir du premier artiste : un débutant ne se vide pas les poches en réfléchissant.
create or replace function public.wm_loyer_min(p_uid uuid) returns integer language sql stable security definer set search_path to 'public' as $$ select case when exists (select 1 from public.wm_contrats where user_id = p_uid and actif) then 20 else 0 end $$;
create or replace function public.wm_defis_def() returns table(code text, titre text, mesure text, but integer, ecran text) language sql immutable set search_path to 'public' as $$
  values ('s1','Sors un projet','sorties',1,'Studio'),('s3','Sors trois projets','sorties',3,'Studio'),('q50','Sors un projet noté 50 ou plus','q50',1,'Studio'),('tend','Sors un projet sur un thème en vogue','tendance',1,'Studio'),('feat','Sors un projet avec un featuring','feat',1,'Studio'),
         ('c1','Donne un concert','concerts',1,'Concerts'),('c3','Donne trois concerts','concerts',3,'Concerts'),('c7','Obtiens 7 ou plus à un concert','c7',1,'Concerts'),('d2','Règle deux dossiers','dossiers',2,'Messages'),('b1','Gagne une battle','battles',1,'Compétition'),('b3','Dispute trois battles','battles_j',3,'Compétition'),('m1','Lance une mission de recrutement','missions',1,'Recrutement'),('sig','Signe ou prolonge un artiste','signatures',1,'Recrutement') $$;
create or replace function public.wm_defis_mesure(p_uid uuid, p_m text, p_t timestamptz) returns integer language sql stable security definer set search_path to 'public' as $$
  select case p_m when 'sorties' then (select count(*) from public.wm_projets where user_id = p_uid and etat = 'sorti' and sortie_le >= p_t) when 'q50' then (select count(*) from public.wm_projets where user_id = p_uid and etat = 'sorti' and sortie_le >= p_t and qualite >= 50)
    when 'tendance' then (select count(*) from public.wm_projets where user_id = p_uid and etat = 'sorti' and sortie_le >= p_t and tendance > 1) when 'feat' then (select count(*) from public.wm_projets where user_id = p_uid and etat = 'sorti' and sortie_le >= p_t and feat_id is not null)
    when 'concerts' then (select count(*) from public.wm_concerts where user_id = p_uid and etat = 'fini' and fin_le >= p_t) when 'c7' then (select count(*) from public.wm_concerts where user_id = p_uid and etat = 'fini' and fin_le >= p_t and note >= 7)
    when 'dossiers' then (select count(*) from public.wm_dossiers where user_id = p_uid and clos_le >= p_t and choix is not null) when 'missions' then (select count(*) from public.wm_missions where user_id = p_uid and debut_le >= p_t)
    when 'battles' then (select count(*) from public.wm_battles where a_user = p_uid and le >= p_t and gagne) when 'battles_j' then (select count(*) from public.wm_battles where a_user = p_uid and le >= p_t)
    when 'signatures' then (select count(*) from public.wm_finances where user_id = p_uid and cree_le >= p_t and (libelle like 'Prime de signature%' or libelle like 'Prime de prolongation%')) else 0 end::int $$;
create or replace function public.wm_minuit() returns timestamptz language sql stable set search_path to 'public' as $$ select ((now() at time zone 'Europe/Paris')::date)::timestamp at time zone 'Europe/Paris' $$;
create or replace function public.wm_defis_vue(p_uid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_t timestamptz := public.wm_minuit(); v_j date := (now() at time zone 'Europe/Paris')::date; v_s integer; v jsonb;
begin
  select studio into v_s from public.wm_labels where user_id = p_uid;
  select jsonb_agg(jsonb_build_object('code', d.code, 'titre', d.titre, 'but', d.but, 'valeur', least(d.but, public.wm_defis_mesure(p_uid, d.mesure, v_t)), 'ecran', d.ecran, 'argent', 1500 * v_s * v_s * v_s, 'fait', exists (select 1 from public.wm_defis_faits f where f.user_id = p_uid and f.jour = v_j and f.code = d.code)) order by d.code) into v
  from (select * from public.wm_defis_def() x where v_s > 2 or v_s = 2 and x.code not in ('s3', 'c7') or x.code in ('s1', 'c1', 'sig', 'tend', 'm1') order by public.wm_alea(p_uid::text || v_j::text || code) limit 3) d;
  return jsonb_build_object('defis', v, 'fin_s', round(extract(epoch from (v_t + interval '1 day' - now()))));
end $$;
create or replace function public.wm_defi_reclamer(p_code text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); v_j date := (now() at time zone 'Europe/Paris')::date; d jsonb; v_n integer;
begin
  select e into d from jsonb_array_elements(public.wm_defis_vue(v_uid) -> 'defis') e where e ->> 'code' = p_code;
  if d is null then raise exception 'Défi inconnu.'; end if;
  if (d ->> 'fait')::boolean then raise exception 'Défi déjà validé.'; end if;
  if (d ->> 'valeur')::int < (d ->> 'but')::int then raise exception 'Ce défi n''est pas encore rempli.'; end if;
  insert into public.wm_defis_faits (user_id, jour, code) values (v_uid, v_j, p_code);
  select count(*) into v_n from public.wm_defis_faits where user_id = v_uid and jour = v_j;
  perform public.wm_payer(v_uid, 'defis', 'Défi du jour : ' || (d ->> 'titre'), (d ->> 'argent')::bigint * case when v_n = 3 then 3 else 1 end);
  update public.wm_labels set notoriete = notoriete + case when v_n = 3 then 3 else 1 end where user_id = v_uid;
  return public.wm_defis_vue(v_uid);
end $$;

-- 15. Dossiers à trancher (toujours bienveillants : ce sont de vrais artistes) ─────────────────────
create or replace function public.wm_dossiers_def() returns table(code text, qui text, titre text, texte text, choix jsonb) language sql immutable set search_path to 'public' as $$
  values
  ('repos','a','{a} veut souffler','« Les dernières semaines ont été chargées. J’aimerais lever le pied quelques jours. »','[{"l":"Accorder du repos","r":"{a} revient avec le sourire.","e":{"f":22,"m":6,"h":-3}},{"l":"Un compromis : deux jours","r":"Le rythme ralentit un peu, tout le monde s’y retrouve.","e":{"f":10,"m":1}},{"l":"Demander de tenir","r":"Le planning tient, mais l’ambiance se tend.","e":{"f":-6,"m":-10,"h":3}}]'::jsonb),
  ('podcast','a','Invitation dans un podcast','Le podcast « Face B » propose une longue discussion à {a}, sans filtre.','[{"l":"Accepter","r":"Un échange sincère, très partagé.","e":{"h":9,"m":2},"p":0.75,"r2":"La conversation s’étire et passe inaperçue.","e2":{"h":1,"f":-3}},{"l":"Accepter avec une préparation média","r":"Tout est carré, les bons messages passent.","e":{"h":6,"a":-2}},{"l":"Décliner poliment","r":"{a} garde du temps pour la musique.","e":{"f":4}}]'::jsonb),
  ('clip_ville','a','Une idée de clip','{a} imagine un clip tourné la nuit, sur les toits de la ville.','[{"l":"Financer le projet complet","r":"Les images sont superbes, tout le monde en parle.","e":{"h":14,"a":-9,"m":5}},{"l":"Version à petit budget","r":"L’idée passe, avec les moyens du bord.","e":{"h":6,"a":-3}},{"l":"Repousser à plus tard","r":"{a} comprend, un peu à contrecœur.","e":{"m":-4}}]'::jsonb),
  ('collab','a','Une collaboration inattendue','Un producteur étranger a flashé sur la voix de {a} et propose une session.','[{"l":"Payer le voyage","r":"La session ouvre de nouvelles pistes.","e":{"x":60,"a":-5,"m":4}},{"l":"Travailler à distance","r":"Quelques bonnes idées, par écrans interposés.","e":{"x":25}},{"l":"Refuser","r":"L’occasion passe.","e":{"m":-3}}]'::jsonb),
  ('fan_club','a','Les fans s’organisent','Un groupe de fans de {a} propose d’animer une communauté officielle.','[{"l":"Les accompagner","r":"Une communauté soudée, qui relaie chaque sortie.","e":{"h":8,"a":-2,"n":1}},{"l":"Laisser faire","r":"Le groupe vit sa vie, tranquillement.","e":{"h":3}},{"l":"Refuser tout cadre","r":"Quelques fans déçus.","e":{"h":-4}}]'::jsonb),
  ('mode','a','Une marque de vêtements appelle','Une jeune marque veut habiller {a} pour sa prochaine collection.','[{"l":"Signer le partenariat","r":"La campagne est belle et bien payée.","e":{"a":12,"h":4},"p":0.8,"r2":"La campagne tombe à côté du style de {a}.","e2":{"a":8,"h":-6}},{"l":"Négocier plus cher","r":"La marque accepte ton prix.","e":{"a":20,"h":4},"p":0.45,"r2":"La marque se retire.","e2":{"m":-2}},{"l":"Refuser","r":"{a} préfère rester sur la musique.","e":{"m":2}}]'::jsonb),
  ('maquette','a','Une maquette sort trop tôt','Un extrait non terminé de {a} circule en ligne. L’accueil est plutôt bon.','[{"l":"Surfer dessus","r":"L’attente monte autour du morceau.","e":{"h":11},"p":0.7,"r2":"Le public juge le morceau sur sa version brute.","e2":{"h":-5}},{"l":"Annoncer une vraie date","r":"Le calendrier est repris en main.","e":{"h":5,"m":2}},{"l":"Faire retirer l’extrait","r":"L’extrait disparaît, l’élan aussi.","e":{"h":-2,"m":1}}]'::jsonb),
  ('augmentation','a','{a} parle salaire','« J’ai progressé depuis la signature. J’aimerais que ça se voie. »','[{"l":"Verser une prime","r":"{a} se sent à sa juste place.","e":{"a":-10,"m":14}},{"l":"Promettre d’en reparler","r":"La promesse est notée.","e":{"m":2}},{"l":"Refuser","r":"La réponse passe mal.","e":{"m":-12}}]'::jsonb),
  ('coach_voix','a','Une coach vocale disponible','Une coach vocale réputée a un créneau cette semaine.','[{"l":"Réserver la semaine","r":"Des progrès nets, audibles tout de suite.","e":{"x":90,"a":-7,"f":-5}},{"l":"Une seule séance","r":"Un bon coup de pouce.","e":{"x":35,"a":-2}},{"l":"Passer","r":"Pas cette fois.","e":{}}]'::jsonb),
  ('blocage','a','La page blanche','{a} n’arrive plus à écrire depuis plusieurs jours.','[{"l":"Organiser une résidence au calme","r":"Loin du bruit, les mots reviennent.","e":{"m":9,"a":-6,"x":30}},{"l":"Inviter un co-auteur","r":"À deux, ça repart.","e":{"m":5,"a":-3}},{"l":"Laisser le temps faire","r":"Ça finit par passer.","e":{"m":-3,"f":5}}]'::jsonb),
  ('premiere_partie','a','Une première partie','Une tête d’affiche cherche une première partie pour ce soir. {a} est libre.','[{"l":"Foncer","r":"Une salle conquise en vingt minutes.","e":{"h":12,"f":-10,"n":1},"p":0.7,"r2":"Le public attendait surtout la suite de la soirée.","e2":{"h":2,"f":-10}},{"l":"Décliner","r":"Une soirée tranquille.","e":{"f":5}}]'::jsonb),
  ('radio_live','a','Session live à la radio','Une station propose à {a} trois titres en direct.','[{"l":"Jouer sans filet","r":"Une prestation dont on reparle le lendemain.","e":{"h":10,"m":3},"p":0.65,"r2":"Le trac s’entend un peu.","e2":{"h":-3,"m":-2}},{"l":"Répéter d’abord","r":"Une session propre et solide.","e":{"h":6,"f":-4}},{"l":"Refuser","r":"Ce sera pour une autre fois.","e":{}}]'::jsonb),
  ('documentaire','a','Un documentaire','Une équipe veut suivre {a} pendant un mois en studio.','[{"l":"Ouvrir les portes","r":"Le film touche bien au-delà du public habituel.","e":{"h":13,"n":2,"f":-6}},{"l":"Accepter une journée","r":"Un joli portrait, court et juste.","e":{"h":5}},{"l":"Protéger le studio","r":"La création reste au calme.","e":{"m":4}}]'::jsonb),
  ('association','a','Un concert solidaire','Une association demande à {a} de jouer gratuitement pour une collecte.','[{"l":"Accepter et prendre les frais","r":"Une belle soirée, utile à tous.","e":{"n":3,"m":6,"a":-4,"f":-6}},{"l":"Faire un don","r":"Le geste est apprécié.","e":{"n":1,"a":-5}},{"l":"Décliner","r":"L’association cherchera ailleurs.","e":{}}]'::jsonb),
  ('duo_public','a','Le public réclame un duo','Les commentaires réclament un duo entre {a} et une autre voix du label.','[{"l":"Lancer un teasing","r":"L’attente est réelle.","e":{"h":9}},{"l":"Dire que rien n’est prévu","r":"La rumeur retombe.","e":{"h":-2}},{"l":"Entretenir le mystère","r":"Tout le monde y va de sa théorie.","e":{"h":6,"m":2}}]'::jsonb),
  ('danse','a','Un défi de danse','Un pas inventé sur un titre de {a} commence à tourner en ligne.','[{"l":"Le reprendre en vidéo","r":"La vidéo fait le tour des téléphones.","e":{"h":15},"p":0.6,"r2":"L’élan retombe avant la vidéo.","e2":{"h":2}},{"l":"Remercier les fans","r":"Un mot simple, très bien reçu.","e":{"h":6,"m":2}},{"l":"Ne rien faire","r":"La mode passe.","e":{}}]'::jsonb),
  ('materiel','a','Un micro de légende','{a} a repéré un micro d’époque chez un collectionneur.','[{"l":"L’acheter","r":"Le grain est unique, l’envie revient.","e":{"a":-12,"m":10,"x":30}},{"l":"Le louer une semaine","r":"Parfait pour quelques prises.","e":{"a":-3,"m":4}},{"l":"Refuser","r":"{a} garde son micro habituel.","e":{"m":-3}}]'::jsonb),
  ('ecole','a','Rencontre dans un lycée','Une professeure invite {a} à parler de son métier devant sa classe.','[{"l":"Y aller","r":"Deux heures de questions, et de vraies vocations.","e":{"n":2,"m":7,"f":-3}},{"l":"Envoyer un message vidéo","r":"La classe apprécie.","e":{"n":1}},{"l":"Décliner","r":"Le planning est trop serré.","e":{}}]'::jsonb),
  ('repetition','a','Répétitions jusqu’à la nuit','{a} veut répéter très tard pour être irréprochable sur scène.','[{"l":"Encourager","r":"La technique progresse vite.","e":{"x":55,"f":-14}},{"l":"Fixer une limite","r":"Un bon équilibre.","e":{"x":25,"f":-4,"m":2}},{"l":"Imposer une pause","r":"{a} râle, puis dort douze heures.","e":{"f":14,"m":-3}}]'::jsonb),
  ('anniversaire','a','L’anniversaire de {a}','L’équipe hésite sur la manière de le fêter.','[{"l":"Une vraie fête","r":"Une soirée mémorable.","e":{"m":14,"a":-5,"f":-6}},{"l":"Un dîner en équipe","r":"Simple et chaleureux.","e":{"m":8,"a":-1}},{"l":"Un message","r":"C’est noté.","e":{"m":1}}]'::jsonb),
  ('sample','a','Un sample à déclarer','Le prochain titre de {a} repose sur un vieux disque. Il faut l’accord des ayants droit.','[{"l":"Payer les droits","r":"Tout est en règle, le morceau garde sa magie.","e":{"a":-8,"m":4,"h":3}},{"l":"Rejouer la partie","r":"Les musiciens s’en sortent très bien.","e":{"a":-3,"x":20}},{"l":"Changer d’instru","r":"{a} perd un peu l’étincelle.","e":{"m":-6}}]'::jsonb),
  ('langue','a','Une version étrangère','Un distributeur suggère une version de son titre phare dans une autre langue.','[{"l":"Tenter","r":"Un nouveau public découvre {a}.","e":{"h":10,"a":-4},"p":0.6,"r2":"L’accent amuse plus qu’il ne séduit.","e2":{"h":-2,"a":-4}},{"l":"Sous-titrer le clip","r":"Discret mais efficace.","e":{"h":4,"a":-1}},{"l":"Rester en français","r":"C’est une identité.","e":{"m":3}}]'::jsonb),
  ('journaliste','a','Un grand portrait','« La Gazette du Son » prépare un portrait de {a} sur quatre pages.','[{"l":"Donner accès à tout","r":"Un texte magnifique.","e":{"h":8,"n":2},"p":0.8,"r2":"Le portrait est juste, mais froid.","e2":{"h":2}},{"l":"Relire avant parution","r":"Le journal accepte à moitié.","e":{"h":4}},{"l":"Refuser","r":"Le journal choisit quelqu’un d’autre.","e":{}}]'::jsonb),
  ('jeu_video','a','Une musique pour un jeu','Un studio de jeu vidéo indépendant veut un titre original de {a}.','[{"l":"Composer le titre","r":"Le jeu sort, la musique marque les joueurs.","e":{"a":9,"h":6,"f":-5}},{"l":"Céder un titre existant","r":"Un accord simple.","e":{"a":5,"h":2}},{"l":"Refuser","r":"Ce n’est pas l’univers de {a}.","e":{}}]'::jsonb),
  ('voix_fatiguee','a','La voix fatigue','Après plusieurs prises, la voix de {a} donne des signes de fatigue.','[{"l":"Arrêter immédiatement","r":"Quelques jours de silence, et tout revient.","e":{"f":18,"h":-2}},{"l":"Consulter un spécialiste","r":"Des exercices simples, et une voix plus solide.","e":{"f":12,"a":-3,"x":15}},{"l":"Finir la session","r":"La prise est là, mais à quel prix.","e":{"f":-15,"x":20}}]'::jsonb),
  ('covers','a','Une reprise fait parler','{a} a chanté une reprise en fin de répétition. Quelqu’un a filmé.','[{"l":"La publier proprement","r":"Une version que tout le monde s’envoie.","e":{"h":10}},{"l":"La garder pour la scène","r":"Une surprise pour plus tard.","e":{"m":4,"h":2}},{"l":"Faire supprimer la vidéo","r":"Dommage.","e":{"h":-3}}]'::jsonb),
  ('vacances','a','Un départ en famille','{a} aimerait partir quelques jours en famille.','[{"l":"Bon voyage !","r":"Retour en pleine forme.","e":{"f":25,"m":10,"h":-5}},{"l":"Après la prochaine sortie","r":"{a} accepte d’attendre.","e":{"m":-3}},{"l":"Impossible en ce moment","r":"Le ton monte un peu.","e":{"m":-11}}]'::jsonb),
  ('mentor','a','Une figure du milieu','Une ancienne gloire du rap propose de conseiller {a}.','[{"l":"Organiser des rencontres","r":"Des conseils qui valent des années.","e":{"x":70,"m":5,"a":-4}},{"l":"Un simple café","r":"Une bonne discussion.","e":{"x":20,"m":3}},{"l":"Décliner","r":"{a} préfère tracer sa route.","e":{"m":2}}]'::jsonb),
  ('sponsor','l','Un sponsor pour le label','Une marque de boissons sans alcool propose d’associer son nom à ton label.','[{"l":"Signer pour un an","r":"Un revenu bienvenu.","e":{"a":30,"n":-1}},{"l":"Négocier une clause artistique","r":"L’accord respecte ton image.","e":{"a":18}},{"l":"Garder ton indépendance","r":"Le milieu apprécie.","e":{"n":2}}]'::jsonb),
  ('stagiaires','l','Des stagiaires motivés','Trois étudiants en production demandent à rejoindre l’équipe quelques semaines.','[{"l":"Les former","r":"Ils apprennent vite et parlent de toi partout.","e":{"a":-4,"n":2}},{"l":"En prendre un","r":"Un vrai coup de main.","e":{"n":1}},{"l":"Pas maintenant","r":"Les candidatures partent ailleurs.","e":{}}]'::jsonb),
  ('panne','l','Panne au studio','La console tombe en panne en pleine session.','[{"l":"Réparer dans la journée","r":"Tout repart le soir même.","e":{"a":-10}},{"l":"Louer du matériel","r":"On fait avec, le temps de la réparation.","e":{"a":-5}},{"l":"Attendre la garantie","r":"Le planning glisse, l’équipe s’impatiente.","e":{"m":-5}}]'::jsonb),
  ('compil','l','Une compilation maison','L’équipe propose une compilation gratuite avec tout le label.','[{"l":"La sortir","r":"Chaque artiste gagne un nouveau public.","e":{"h":5,"a":-6,"n":2}},{"l":"Une version numérique seulement","r":"Simple et efficace.","e":{"h":3,"a":-2}},{"l":"Garder les titres","r":"On verra plus tard.","e":{}}]'::jsonb),
  ('interview_dir','l','On veut te rencontrer','« Tempo » prépare un dossier sur les labels qui montent et veut ton portrait.','[{"l":"Parler de ta vision","r":"Un entretien inspirant.","e":{"n":3}},{"l":"Mettre tes artistes en avant","r":"Le label d’abord : l’équipe est touchée.","e":{"n":1,"m":5,"h":2}},{"l":"Refuser","r":"Le dossier se fera sans toi.","e":{}}]'::jsonb),
  ('quartier','l','Un atelier d’écriture','La mairie propose d’ouvrir ton studio aux jeunes du quartier une fois par mois.','[{"l":"Ouvrir les portes","r":"De belles rencontres, et de futurs talents.","e":{"n":4,"a":-5}},{"l":"Une journée test","r":"Un bon début.","e":{"n":2,"a":-1}},{"l":"Refuser","r":"La mairie se tourne vers un autre lieu.","e":{}}]'::jsonb),
  ('vinyle','l','Retour au vinyle','Un fabricant offre un tarif sur une série limitée.','[{"l":"Presser mille exemplaires","r":"Les collectionneurs s’arrachent la série.","e":{"a":16},"p":0.65,"r2":"Il reste quelques cartons à la cave.","e2":{"a":-8}},{"l":"Deux cents, pour commencer","r":"Vendus en un week-end.","e":{"a":4,"n":1}},{"l":"Rester au numérique","r":"Pas de stock à gérer.","e":{}}]'::jsonb),
  ('cohesion','l','Une journée tous ensemble','L’équipe propose une journée loin du studio.','[{"l":"Un week-end à la mer","r":"Tout le monde revient soudé.","e":{"m":9,"f":8,"a":-9}},{"l":"Un repas","r":"Un bon moment.","e":{"m":4,"a":-2}},{"l":"Pas le temps","r":"Tant pis.","e":{"m":-3}}]'::jsonb),
  ('playlist_ed','l','Une grande playlist','Un programmateur cherche des titres pour une sélection très suivie.','[{"l":"Pousser ton titre fort","r":"La sélection le garde deux semaines.","e":{"h":8},"p":0.7,"r2":"Le titre n’est pas retenu.","e2":{}},{"l":"Proposer plusieurs artistes","r":"Deux noms retenus.","e":{"h":4}},{"l":"Passer ton tour","r":"Rien ne change.","e":{}}]'::jsonb),
  ('archives','l','Des bandes oubliées','En rangeant, l’équipe retrouve de vieilles bandes jamais écoutées.','[{"l":"Les restaurer","r":"Quelques perles, que la presse salue.","e":{"n":3,"a":-6}},{"l":"Les écouter","r":"Un bon moment, et des idées.","e":{"m":3}},{"l":"Les ranger","r":"Pour un autre jour.","e":{}}]'::jsonb),
  ('nuit_studio','a','Une nuit d’inspiration','Trois heures du matin : {a} appelle, une mélodie en tête, et demande les clés du studio.','[{"l":"Ouvrir le studio","r":"Au lever du jour, un refrain est né.","e":{"x":45,"f":-8,"m":6}},{"l":"Enregistrer une note vocale","r":"L’idée est gardée au chaud.","e":{"x":15,"m":1}},{"l":"Attendre demain","r":"Au réveil, la mélodie s’est envolée.","e":{"m":-3}}]'::jsonb),
  ('acoustique','a','Une session acoustique','Une chaîne vidéo propose à {a} une prise unique, sans effets.','[{"l":"Tenter la prise unique","r":"Un moment suspendu, partagé partout.","e":{"h":11,"m":3},"p":0.7,"r2":"La prise est honnête, sans plus.","e2":{"h":2,"f":-3}},{"l":"Demander deux jours de répétition","r":"Une version soignée et touchante.","e":{"h":7,"f":-4,"x":15}},{"l":"Passer","r":"La chaîne invite quelqu’un d’autre.","e":{}}]'::jsonb),
  ('pochette','a','Deux pochettes, un choix','Pour son prochain visuel, {a} hésite entre un portrait et une illustration.','[{"l":"Le portrait","r":"Un regard qui accroche.","e":{"h":5,"a":-2}},{"l":"L’illustration","r":"Une image forte, que les fans encadrent.","e":{"h":8,"a":-5},"p":0.65,"r2":"Jolie, mais on ne reconnaît pas {a}.","e2":{"h":1,"a":-5}},{"l":"Laisser {a} décider","r":"La confiance fait plaisir.","e":{"m":7,"h":2}}]'::jsonb),
  ('festival_ete','a','Une place dans un festival','Un festival a un créneau en début d’après-midi pour {a}.','[{"l":"Jouer à 14 heures","r":"Le public arrive tôt, et reste.","e":{"h":9,"f":-7,"n":1}},{"l":"Négocier la soirée","r":"Le créneau du soir, un vrai cap.","e":{"h":14,"f":-7,"n":2},"p":0.45,"r2":"Le festival a donné la place.","e2":{"m":-3}},{"l":"Garder des forces","r":"{a} prépare la suite.","e":{"f":6}}]'::jsonb),
  ('livre','a','Un carnet de textes','Un éditeur aimerait publier les textes de {a}.','[{"l":"Accepter","r":"Un petit livre qui trouve ses lecteurs.","e":{"a":8,"n":1,"h":2}},{"l":"Y ajouter des inédits","r":"Un bel objet, salué par la critique.","e":{"a":5,"h":6,"f":-5,"x":20}},{"l":"Refuser","r":"Les textes restent dans les chansons.","e":{}}]'::jsonb),
  ('choregraphe','a','Travailler la scène','Un metteur en scène propose à {a} trois jours sur sa présence.','[{"l":"Réserver les trois jours","r":"Tout devient plus précis.","e":{"x":55,"a":-6,"f":-4}},{"l":"Une séance pour voir","r":"Quelques bons réflexes.","e":{"x":20,"a":-2}},{"l":"Garder du naturel","r":"{a} fait confiance à son instinct.","e":{"m":2}}]'::jsonb),
  ('serie','a','Un titre dans une série','Une série cherche une chanson pour son générique et pense à {a}.','[{"l":"Céder un titre existant","r":"Le générique tourne chaque semaine.","e":{"a":14,"h":5}},{"l":"Composer sur mesure","r":"Une chanson qui colle à la série.","e":{"a":9,"h":11,"f":-6},"p":0.7,"r2":"La production choisit une autre piste.","e2":{"f":-6,"x":15}},{"l":"Décliner","r":"La série trouvera.","e":{}}]'::jsonb),
  ('langue_signes','a','Un concert pour tous','Une association propose de traduire le prochain concert de {a} en langue des signes.','[{"l":"Le faire en grand","r":"Un moment fort, qui fait des émules.","e":{"n":3,"m":5,"a":-4}},{"l":"Essayer sur trois titres","r":"Un beau début.","e":{"n":1,"m":2}},{"l":"Une autre fois","r":"L’association reste disponible.","e":{}}]'::jsonb),
  ('sport','a','Au bord du terrain','Un club invite {a} à chanter avant un grand match.','[{"l":"Chanter sur la pelouse","r":"Le stade reprend le refrain.","e":{"h":12,"f":-3},"p":0.75,"r2":"Le son du stade couvre un peu la voix.","e2":{"h":3,"f":-3}},{"l":"Venir en simple invité","r":"Une belle photo, une bonne soirée.","e":{"h":4,"m":3}},{"l":"Rester au calme","r":"Une soirée tranquille.","e":{"f":4}}]'::jsonb),
  ('recettes','a','{a} passe aux fourneaux','Une émission de cuisine invite {a} pour son plat fétiche.','[{"l":"Y aller","r":"Le plat est réussi, le public conquis.","e":{"h":8,"m":4},"p":0.8,"r2":"Un peu trop de sel, beaucoup de rires.","e2":{"h":6,"m":2}},{"l":"Envoyer une recette","r":"La fiche est très partagée.","e":{"h":3}},{"l":"Refuser","r":"Chacun son métier.","e":{}}]'::jsonb),
  ('archives_fans','a','Les premières maquettes','Un fan de longue date a gardé les toutes premières maquettes de {a}.','[{"l":"Les publier en bonus","r":"Les fans fondent.","e":{"h":7,"m":2}},{"l":"Les offrir en concert","r":"Un cadeau dont on parle longtemps.","e":{"h":4,"n":2,"a":-3}},{"l":"Les garder pour soi","r":"Un bon souvenir.","e":{"m":4}}]'::jsonb),
  ('home_studio','a','Un coin studio chez soi','{a} aimerait enregistrer ses idées à la maison.','[{"l":"Offrir un équipement complet","r":"Les idées fusent toute la semaine.","e":{"x":65,"m":5,"a":-10}},{"l":"Prêter un micro","r":"De quoi noter l’essentiel.","e":{"x":25,"a":-2}},{"l":"Tout se passe au studio","r":"{a} fera avec.","e":{"m":-3}}]'::jsonb),
  ('voyage','a','Partir chercher des sons','{a} voudrait passer quelques jours à l’étranger pour nourrir sa musique.','[{"l":"Financer le voyage","r":"{a} rentre avec des carnets pleins.","e":{"x":50,"m":9,"f":6,"a":-12}},{"l":"Un week-end","r":"Court, mais ressourçant.","e":{"m":5,"f":5,"a":-4}},{"l":"Pas maintenant","r":"Le voyage attendra.","e":{"m":-4}}]'::jsonb),
  ('direct','a','Un direct avec les fans','{a} propose un direct improvisé ce soir.','[{"l":"Sans rien préparer","r":"Un moment vrai, des milliers de personnes.","e":{"h":9,"m":3},"p":0.7,"r2":"La connexion coupe deux fois, tout le monde en rit.","e2":{"h":3}},{"l":"Avec un petit programme","r":"Bien mené du début à la fin.","e":{"h":6}},{"l":"Un autre soir","r":"Les fans patientent.","e":{"h":-1}}]'::jsonb),
  ('remix','a','Une demande de remix','Un DJ en vue veut remixer un titre de {a}.','[{"l":"Donner les pistes","r":"Le remix fait danser tout l’été.","e":{"h":12,"a":4},"p":0.65,"r2":"Le remix reste discret.","e2":{"h":2}},{"l":"Superviser le remix","r":"Fidèle, et efficace.","e":{"h":7,"f":-3}},{"l":"Refuser","r":"Le titre restera tel quel.","e":{}}]'::jsonb),
  ('lecture','a','Une rencontre au lycée','Une classe étudie un texte de {a} et l’invite à en parler.','[{"l":"Y passer l’après-midi","r":"Des questions passionnantes, un souvenir pour tous.","e":{"n":2,"m":6,"f":-2}},{"l":"Répondre en vidéo","r":"La classe est ravie.","e":{"n":1,"m":2}},{"l":"Décliner","r":"Le professeur comprend.","e":{}}]'::jsonb),
  ('locaux_ouverts','l','Portes ouvertes','L’équipe propose d’ouvrir le label au public une journée.','[{"l":"Une vraie fête","r":"La file fait le tour du pâté de maisons.","e":{"n":4,"h":4,"a":-8}},{"l":"Sur inscription","r":"Une visite intime et réussie.","e":{"n":2,"a":-2}},{"l":"Trop de travail","r":"Une autre année.","e":{}}]'::jsonb),
  ('site_label','l','Refaire le site du label','Une graphiste propose de repenser votre image.','[{"l":"Tout refaire","r":"Une identité nette, vite reconnue.","e":{"n":4,"a":-12}},{"l":"Rafraîchir l’essentiel","r":"Plus clair, plus simple.","e":{"n":2,"a":-4}},{"l":"Garder l’ancien","r":"Il a son charme.","e":{}}]'::jsonb),
  ('energie','l','La facture d’électricité','Un technicien peut réduire la consommation du studio.','[{"l":"Faire les travaux","r":"Les économies tombent dès le premier mois.","e":{"a":7},"p":0.8,"r2":"Le chantier déborde un peu.","e2":{"a":-6}},{"l":"Changer les ampoules","r":"Un petit geste utile.","e":{"a":1}},{"l":"Ne rien changer","r":"On verra l’an prochain.","e":{}}]'::jsonb),
  ('coffret','l','Un coffret pour les fêtes','L’équipe imagine un coffret avec tous les artistes du label.','[{"l":"Une édition luxueuse","r":"Épuisée avant la fin du mois.","e":{"a":20,"h":3},"p":0.55,"r2":"Trop cher : il en reste beaucoup.","e2":{"a":-12}},{"l":"Une édition simple","r":"Elle se vend bien.","e":{"a":6,"h":2}},{"l":"Pas de coffret","r":"On se concentre sur la musique.","e":{}}]'::jsonb),
  ('formation','l','Se former aux outils','L’équipe aimerait deux jours de formation au mixage.','[{"l":"Former tout le monde","r":"Le studio change de dimension.","e":{"x":35,"a":-9,"m":3}},{"l":"Former une personne","r":"Elle partagera ce qu’elle a appris.","e":{"x":15,"a":-3}},{"l":"Apprendre sur le tas","r":"Comme toujours.","e":{}}]'::jsonb),
  ('concours','l','Un prix pour les labels','Un jury récompense les labels indépendants. Faut-il candidater ?','[{"l":"Monter un vrai dossier","r":"Le prix est pour toi !","e":{"n":6,"a":5},"p":0.4,"r2":"Finaliste : le nom circule.","e2":{"n":2,"a":-3}},{"l":"Candidater simplement","r":"Une mention encourageante.","e":{"n":1}},{"l":"Ne pas participer","r":"Le jury fera sans toi.","e":{}}]'::jsonb),
  ('fresque','l','Une fresque sur la façade','Une artiste du quartier propose de peindre la façade du label.','[{"l":"Lui donner carte blanche","r":"On vient de loin pour la photographier.","e":{"n":5,"a":-7}},{"l":"Peindre seulement la porte","r":"Une jolie signature.","e":{"n":2,"a":-2}},{"l":"Garder le mur","r":"Sobre.","e":{}}]'::jsonb),
  ('petit_dej','l','Le petit-déjeuner du lundi','Quelqu’un suggère de commencer chaque semaine ensemble.','[{"l":"En faire un rituel","r":"Les idées circulent, l’ambiance aussi.","e":{"m":6,"a":-3}},{"l":"Une fois par mois","r":"Un bon rendez-vous.","e":{"m":3,"a":-1}},{"l":"Chacun son rythme","r":"Rien ne change.","e":{}}]'::jsonb) $$;
create or replace function public.wm_dossier_vue(p_id uuid) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('id', d.id, 'titre', replace(f.titre, '{a}', coalesce(p.nom, '')), 'texte', replace(f.texte, '{a}', coalesce(p.nom, '')), 'artiste', p.nom, 'artiste_id', d.artist_id, 'photo', a.photo_url, 'restant_s', greatest(0, round(extract(epoch from (d.expire_le - now())))),
    'il_y_a_s', round(extract(epoch from (now() - d.cree_le))), 'choisi', coalesce(d.choix, -1), 'resultat', d.resultat,
    'choix', (select jsonb_agg(jsonb_build_object('libelle', replace(c ->> 'l', '{a}', coalesce(p.nom, '')), 'cout', greatest(0, -coalesce((c -> 'e' ->> 'a')::numeric, 0)) * public.wm_dossier_unite(d.user_id, d.artist_id), 'gain', greatest(0, coalesce((c -> 'e' ->> 'a')::numeric, 0)) * public.wm_dossier_unite(d.user_id, d.artist_id),
        'm', coalesce((c -> 'e' ->> 'm')::int, 0), 'f', coalesce((c -> 'e' ->> 'f')::int, 0), 'h', coalesce((c -> 'e' ->> 'h')::int, 0), 'n', coalesce((c -> 'e' ->> 'n')::int, 0), 'x', coalesce((c -> 'e' ->> 'x')::int, 0), 'risque', c ? 'p') order by o) from jsonb_array_elements(f.choix) with ordinality t(c, o)))
  from public.wm_dossiers d join public.wm_dossiers_def() f on f.code = d.code left join public.wm_profils p on p.artist_id = d.artist_id left join public.artists a on a.id = d.artist_id where d.id = p_id $$;
create or replace function public.wm_dossier_unite(p_uid uuid, p_artiste uuid) returns numeric language sql stable security definer set search_path to 'public' as $$
  select greatest(200, coalesce((select p.salaire from public.wm_profils p where p.artist_id = p_artiste), (select avg(p.salaire) from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id where c.user_id = p_uid and c.actif), 200))::int $$;
create or replace function public.wm_dossiers() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur();
begin
  return jsonb_build_object('ouverts', coalesce((select jsonb_agg(public.wm_dossier_vue(id) order by cree_le desc) from public.wm_dossiers where user_id = v_uid and choix is null and expire_le > now()), '[]'::jsonb),
    'clos', coalesce((select jsonb_agg(public.wm_dossier_vue(id) order by clos_le desc) from (select id, clos_le from public.wm_dossiers where user_id = v_uid and choix is not null order by clos_le desc limit 12) x), '[]'::jsonb));
end $$;
create or replace function public.wm_dossier_choisir(p_id uuid, p_choix integer) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); d record; f record; c jsonb; e jsonb; v_r text; v_a bigint; v_nom text; v_ok boolean := true;
begin
  perform public.wm_regler(v_uid);
  select * into d from public.wm_dossiers where id = p_id and user_id = v_uid and choix is null and expire_le > now() for update;
  if not found then raise exception 'Ce dossier est clos.'; end if;
  select * into f from public.wm_dossiers_def() where code = d.code; c := f.choix -> p_choix;
  if c is null or p_choix < 0 then raise exception 'Choix inconnu.'; end if;
  if c ? 'p' then v_ok := public.wm_alea(d.id::text || p_choix) < (c ->> 'p')::numeric; end if;
  e := case when v_ok then c -> 'e' else c -> 'e2' end; v_r := case when v_ok then c ->> 'r' else c ->> 'r2' end;
  select nom into v_nom from public.wm_profils where artist_id = d.artist_id; v_r := replace(v_r, '{a}', coalesce(v_nom, ''));
  v_a := (coalesce((e ->> 'a')::numeric, 0) * public.wm_dossier_unite(v_uid, d.artist_id))::bigint;
  if v_a <> 0 then perform public.wm_payer(v_uid, 'dossiers', replace(f.titre, '{a}', coalesce(v_nom, '')), v_a); end if;
  update public.wm_labels set notoriete = greatest(0, notoriete + coalesce((e ->> 'n')::int, 0)) where user_id = v_uid;
  update public.wm_contrats set moral = greatest(5, least(100, moral + coalesce((e ->> 'm')::int, 0))), forme = greatest(20, least(100, forme + coalesce((e ->> 'f')::int, 0))), hype = greatest(0, least(100, hype + coalesce((e ->> 'h')::int, 0))),
      xp = xp + case when entrainement is not null then coalesce((e ->> 'x')::int, 0) else 0 end
   where user_id = v_uid and actif and (d.artist_id is null or artist_id = d.artist_id);
  update public.wm_dossiers set choix = p_choix, resultat = v_r, clos_le = now() where id = d.id;
  return jsonb_build_object('reussi', v_ok, 'resultat', v_r, 'argent', v_a, 'm', coalesce((e ->> 'm')::int, 0), 'f', coalesce((e ->> 'f')::int, 0), 'h', coalesce((e ->> 'h')::int, 0), 'n', coalesce((e ->> 'n')::int, 0), 'x', coalesce((e ->> 'x')::int, 0), 'dossiers', public.wm_dossiers());
end $$;

-- 16. Vie du label : appelée à chaque visite (dossiers, offres des rivaux, courbes, concerts abandonnés) ──
create or replace function public.wm_vie(p_uid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare l record; c record; d record; r record; k record; v_m bigint;
begin
  select * into l from public.wm_labels where user_id = p_uid;
  if not found then return; end if;
  perform public.wm_ligue_inscrire(p_uid);
  perform public.wm_missions_regler(p_uid); perform public.wm_tournees_regler(p_uid);
  for k in select id from public.wm_concerts where user_id = p_uid and etat = 'scene' and cree_le < now() - interval '20 minutes' loop perform public.wm_concert_finir(p_uid, k.id); end loop;
  -- Coup de pouce : personne ne reste bloqué sans artiste ni argent
  if l.argent < 2500 and not exists (select 1 from public.wm_contrats where user_id = p_uid and actif) and not exists (select 1 from public.wm_finances where user_id = p_uid and categorie = 'aide' and cree_le > now() - interval '3 hours') then
    perform public.wm_payer(p_uid, 'aide', 'Aide à la création musicale', 5000);
    perform public.wm_message_ajouter(p_uid, 'La Wave', 'Un coup de pouce', 'Ta trésorerie est au plus bas : tu reçois 5000 € pour signer un artiste et repartir.');
  end if;
  if not exists (select 1 from public.wm_historique where user_id = p_uid and le > now() - interval '10 minutes') then
    insert into public.wm_historique (user_id, argent, notoriete, gain) values (p_uid, l.argent, l.notoriete, l.gain_total);
    delete from public.wm_historique where user_id = p_uid and id < (select coalesce(min(id), 0) from (select id from public.wm_historique where user_id = p_uid order by id desc limit 300) x);
  end if;
  if l.dossier_le < now() - interval '9 minutes' and (select count(*) from public.wm_dossiers where user_id = p_uid and choix is null and expire_le > now()) < 4 and exists (select 1 from public.wm_contrats where user_id = p_uid and actif) then
    update public.wm_labels set dossier_le = now() where user_id = p_uid;
    select * into d from public.wm_dossiers_def() f where not exists (select 1 from (select code from public.wm_dossiers where user_id = p_uid order by cree_le desc limit 40) x where x.code = f.code) order by random() limit 1;
    if found then
      select ct.artist_id into c from public.wm_contrats ct where ct.user_id = p_uid and ct.actif order by random() limit 1;
      insert into public.wm_dossiers (user_id, code, artist_id) values (p_uid, d.code, case when d.qui = 'a' then c.artist_id end);
    end if;
    delete from public.wm_dossiers where user_id = p_uid and cree_le < now() - interval '14 days';
  end if;
  if l.offre_le < now() - interval '50 minutes' then
    update public.wm_labels set offre_le = now() where user_id = p_uid;
    select ct.*, p.salaire dem, p.niveau, p.nom into c from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = p_uid and ct.actif and ct.debut_le < now() - interval '30 minutes' and not exists (select 1 from public.wm_offres o where o.artist_id = ct.artist_id and o.etat = 'attente') order by random() limit 1;
    if found and random() < 0.6 then
      select * into r from public.wm_rivaux where force between c.niveau * 1.1 - 25 and c.niveau * 1.1 + 40 order by random() limit 1;
      if found then
        v_m := (round(public.wm_valeur(c.dem, c.progres, c.hype) * (0.8 + 0.9 * random()) / 500) * 500)::bigint;
        if v_m > 0 then
          insert into public.wm_offres (artist_id, vendeur, rival_id, montant, expire_le) values (c.artist_id, p_uid, r.id, v_m, now() + interval '6 hours');
          perform public.wm_message_ajouter(p_uid, r.nom, 'Offre pour ' || c.nom, r.nom || ' propose ' || v_m || ' € pour ' || c.nom || '. L''offre tient six heures : réponds dans Recrutement, onglet Offres.');
        end if;
      end if;
    end if;
  end if;
end $$;

-- 17. Accueil : tout ce qu'il faut voir en arrivant, en un seul appel ─────────────────────────────
create or replace function public.wm_actus_vue(p_n integer default 30) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(jsonb_build_object('type', x.type, 'texte', x.texte, 'photo', a.photo_url, 'moi', coalesce(x.user_id = auth.uid(), false), 'joueur', x.user_id, 'rival', x.rival_id, 'artiste_id', x.artist_id, 'il_y_a_s', round(extract(epoch from (now() - x.le)))) order by x.le desc), '[]'::jsonb)
  from (select * from public.wm_actus order by le desc limit p_n) x left join public.artists a on a.id = x.artist_id $$;
create or replace function public.wm_actus() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$ begin perform public.wm_joueur(); return jsonb_build_object('actus', public.wm_actus_vue(60)); end $$;
create or replace function public.wm_accueil() returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; m record; g record; v_c jsonb := '[]'; v_n integer; c record; v_rang integer;
begin
  perform public.wm_monde_tick(false); perform public.wm_regler(v_uid); perform public.wm_vie(v_uid);
  select * into l from public.wm_labels where user_id = v_uid; select * into m from public.wm_monde;
  select * into g from public.wm_ligue where saison = m.saison and user_id = v_uid; v_rang := public.wm_mon_rang(v_uid);
  -- Conseils : ce qui rapporterait le plus, tout de suite
  select count(*) into v_n from public.wm_contrats where user_id = v_uid and actif;
  if v_n = 0 then v_c := v_c || jsonb_build_array(jsonb_build_object('t', case when exists (select 1 from public.wm_contrats where user_id = v_uid) then 'Signe un artiste' else 'Signe ton premier artiste' end, 'd', 'Un label sans artiste ne rapporte rien.', 'ecran', 'Recrutement', 'i', 'signer'));
  else
    if (select count(*) from public.wm_contrats ct where ct.user_id = v_uid and ct.actif and exists (select 1 from public.wm_projets q where q.user_id = v_uid) and not exists (select 1 from public.wm_projets x where x.user_id = v_uid and x.artist_id = ct.artist_id and x.etat = 'production')) >= 3 then
      v_c := v_c || jsonb_build_array(jsonb_build_object('t', (select count(*) from public.wm_contrats ct where ct.user_id = v_uid and ct.actif and exists (select 1 from public.wm_projets q where q.user_id = v_uid) and not exists (select 1 from public.wm_projets x where x.user_id = v_uid and x.artist_id = ct.artist_id and x.etat = 'production')) || ' artistes sans projet', 'd', '« Produire pour tous » les lance d''un seul geste.', 'ecran', 'Studio', 'i', 'projet'));
    else
    for c in select p.nom, p.artist_id from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.actif and exists (select 1 from public.wm_projets q where q.user_id = v_uid) and not exists (select 1 from public.wm_projets x where x.user_id = v_uid and x.artist_id = ct.artist_id and x.etat = 'production') order by p.niveau desc limit 2 loop
      v_c := v_c || jsonb_build_array(jsonb_build_object('t', c.nom || ' n''a pas de projet', 'd', 'Lance un titre : les ventes comptent pour la journée.', 'ecran', 'Studio', 'artiste', c.artist_id, 'i', 'projet')); end loop;
    end if;
    for c in select p.nom, ct.hype from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.actif and ct.scene_dispo <= now() and ct.forme >= 60 and ct.hype >= 20 order by ct.hype desc limit 1 loop
      v_c := v_c || jsonb_build_array(jsonb_build_object('t', c.nom || ' peut monter sur scène', 'd', 'Hype à ' || round(c.hype) || ' : c''est le bon moment.', 'ecran', 'Concerts', 'i', 'concert')); end loop;
    for c in select p.nom from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.actif and ct.moral < 40 order by ct.moral limit 1 loop
      v_c := v_c || jsonb_build_array(jsonb_build_object('t', 'Moral bas : ' || c.nom, 'd', 'Un entretien ou un meilleur salaire peut aider.', 'ecran', 'Effectif', 'i', 'moral')); end loop;
    if exists (select 1 from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.actif and ct.entrainement is null and public.wm_plafond_points(p.niveau, least(99, p.potentiel + public.wm_inst(v_uid, 'formation')), ct.progres) > 0) then
      v_c := v_c || jsonb_build_array(jsonb_build_object('t', 'Des artistes peuvent progresser', 'd', 'Lance leur entraînement en un clic.', 'ecran', 'Effectif/Caractéristiques', 'i', 'entrainer')); end if;
    if v_n >= 2 and exists (select 1 from public.wm_coupe_matchs k where k.saison = m.saison and k.joue_le is null and (k.a_user = v_uid or k.b_user = v_uid) and k.tour = m.journee - 7 + public.wm_coupe_tours(m.saison)) and not exists (select 1 from public.wm_compos where user_id = v_uid and maj_le > now() - interval '20 hours') then
      v_c := v_c || jsonb_build_array(jsonb_build_object('t', 'Match de coupe ce soir', 'd', 'Vérifie ta composition avant 20 h.', 'ecran', 'Compétition/Coupe', 'i', 'coupe')); end if;
    if v_n >= 2 and (select count(*) from public.wm_battles where a_user = v_uid and le >= public.wm_minuit()) < 3 then v_c := v_c || jsonb_build_array(jsonb_build_object('t', 'Des battles t''attendent', 'd', 'Défie un label et fais grimper ta cote.', 'ecran', 'Compétition/Battles', 'i', 'battle')); end if;
    if not exists (select 1 from public.wm_partenaires p join public.wm_monde w on w.saison = p.saison where p.user_id = v_uid) then v_c := v_c || jsonb_build_array(jsonb_build_object('t', 'Des marques veulent te soutenir', 'd', 'Choisis ton partenaire de la saison.', 'ecran', 'Finances/Partenaires', 'i', 'partenaire')); end if;
    if exists (select 1 from public.wm_collectifs_membres q cross join public.wm_monde w where q.user_id = v_uid and public.wm_collectif_apport(v_uid, greatest(w.debut_le, q.rejoint_le), now()) >= 10
        and exists (select 1 from generate_series(1, 5) p where public.wm_collectif_total(q.collectif_id) >= public.wm_collectif_but(p) and not exists (select 1 from public.wm_collectifs_paliers z where z.user_id = v_uid and z.saison = w.saison and z.palier = p))) then
      v_c := jsonb_build_array(jsonb_build_object('t', 'Un palier du collectif à prendre', 'd', 'Vous l''avez atteint ensemble.', 'ecran', 'Collectif', 'i', 'collectif')) || v_c;
    elsif not exists (select 1 from public.wm_collectifs_membres where user_id = v_uid) and exists (select 1 from public.wm_collectifs where ouvert) then
      v_c := v_c || jsonb_build_array(jsonb_build_object('t', 'Des collectifs recrutent', 'd', 'À plusieurs, chaque palier paie tout le monde.', 'ecran', 'Collectif', 'i', 'collectif')); end if;
    if l.notoriete >= public.wm_notoriete_max(l.division) then v_c := v_c || jsonb_build_array(jsonb_build_object('t', 'Réputation au plafond', 'd', 'En ' || public.wm_division_nom(l.division) || ', elle s''arrête à ' || public.wm_notoriete_max(l.division) || ' : vise la montée.', 'ecran', 'Compétition/Championnat', 'i', 'coupe')); end if;
    if v_n < public.wm_places(l.studio) then v_c := v_c || jsonb_build_array(jsonb_build_object('t', (public.wm_places(l.studio) - v_n) || case when public.wm_places(l.studio) - v_n > 1 then ' places libres' else ' place libre' end, 'd', 'Agrandis ton effectif.', 'ecran', 'Recrutement', 'i', 'signer')); end if;
  end if;
  if v_n > 0 and g.saison is not null and not exists (select 1 from public.wm_conferences q where q.user_id = v_uid and q.saison = m.saison and q.journee = m.journee and jsonb_array_length(q.points) >= 3) then
    v_c := jsonb_build_array(jsonb_build_object('t', 'Conférence de presse', 'd', 'Trois questions sur l''actualité de ton label.', 'ecran', 'Presse', 'i', 'presse')) || v_c; end if;
  if v_n > 0 and exists (select 1 from public.wm_projets q where q.user_id = v_uid) and m.journee <= 3 and not exists (select 1 from public.wm_ambitions q where q.user_id = v_uid and q.saison = m.saison) then v_c := jsonb_build_array(jsonb_build_object('t', 'Fixe ton ambition', 'd', 'Quel classement vises-tu cette saison ?', 'ecran', 'Compétition/Championnat', 'i', 'coupe')) || v_c; end if;
  for c in select p.nom, ct.salaire, ct.revenu_derniere r from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.actif and ct.revenu_derniere > 0 and ct.salaire > ct.revenu_derniere * 1.08 and ct.debut_le < now() - interval '1 hour' order by ct.salaire - ct.revenu_derniere desc limit 1 loop
    v_c := jsonb_build_array(jsonb_build_object('t', c.nom || ' te coûte de l''argent', 'd', 'Son salaire dépasse ses revenus : renégocie.', 'ecran', 'Effectif/Contrats', 'i', 'deficit')) || v_c; end loop;
  if v_n < public.wm_places(l.studio) and exists (select 1 from public.wm_anciens(v_uid)) then v_c := jsonb_build_array(jsonb_build_object('t', 'Tes anciens artistes sont libres', 'd', 'Rappelle-les d''un geste.', 'ecran', 'Effectif', 'i', 'signer')) || v_c; end if;
  if v_n > 0 and l.studio < 6 and l.argent >= public.wm_studio_cout(l.studio) * 1.5 then v_c := jsonb_build_array(jsonb_build_object('t', 'Tu peux déménager', 'd', 'De nouveaux locaux : plus de places, meilleure qualité.', 'ecran', 'Label', 'i', 'locaux')) || v_c; end if;
  if v_n > 0 and not exists (select 1 from public.wm_projets q where q.user_id = v_uid) then v_c := jsonb_build_array(jsonb_build_object('t', 'Enregistre ton premier titre', 'd', 'Un single est prêt en quelques minutes, et ses ventes comptent au championnat.', 'ecran', 'Studio', 'i', 'projet')) || v_c; end if;
  return jsonb_build_object('duel', public.wm_duel_vue(v_uid), 'argent', l.argent, 'notoriete', l.notoriete, 'conseils', (select coalesce(jsonb_agg(e), '[]'::jsonb) from (select e from jsonb_array_elements(v_c) e limit 8) x),
    'saison', m.saison, 'journee', m.journee, 'cloture_s', greatest(0, round(extract(epoch from (m.cloture_le - now())))), 'division_nom', public.wm_division_nom(l.division), 'rang', v_rang,
    'ligue', (select jsonb_agg(jsonb_build_object('rang', x.rang, 'nom', coalesce(b.nom, r.nom), 'moi', coalesce(x.user_id = v_uid, false), 'points', x.points, 'jour', x.jour, 'couleur', r.couleur, 'rival', r.id, 'logo', b.logo) order by x.rang) from public.wm_ligue_vue(g.saison, g.division, g.groupe, now()) x left join public.wm_labels b on b.user_id = x.user_id left join public.wm_rivaux r on r.id = x.rival_id),
    'top', coalesce((select jsonb_agg(jsonb_build_object('rang', t.rang, 'titre', t.titre, 'artiste', p.nom, 'photo', a.photo_url, 'moi', coalesce(t.joueur = v_uid, false), 'label', coalesce(b.nom, r.nom), 'streams', t.streams) order by t.rang) from public.wm_top_a(true, now()) t join public.wm_profils p on p.artist_id = t.artist_id join public.artists a on a.id = t.artist_id left join public.wm_labels b on b.user_id = t.joueur left join public.wm_rivaux r on r.id = t.rival where t.rang <= 5), '[]'::jsonb),
    'dossiers', coalesce((select jsonb_agg(public.wm_dossier_vue(id) order by cree_le desc) from public.wm_dossiers where user_id = v_uid and choix is null and expire_le > now()), '[]'::jsonb),
    'actus', public.wm_actus_vue(14), 'defis', public.wm_defis_vue(v_uid),
    'agenda', coalesce((select jsonb_agg(jsonb_build_object('type', x.ty, 'texte', x.tx, 'dans_s', greatest(0, round(extract(epoch from (x.le - now()))))) order by x.le) from (select * from (
        select 'sortie' ty, '« ' || pr.titre || ' » — ' || p.nom tx, pr.sortie_le le from public.wm_projets pr join public.wm_profils p on p.artist_id = pr.artist_id where pr.user_id = v_uid and pr.etat = 'production'
        union all select 'mission', d.nom, mi.fin_le from public.wm_missions mi join public.wm_missions_def() d on d.code = mi.zone where mi.user_id = v_uid and mi.etat = 'cours'
        union all select 'contrat', 'Fin de contrat : ' || p.nom, ct.fin_le from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.actif and not ct.auto
        union all select 'repos', p.nom || ' peut rejouer', ct.scene_dispo from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.actif and ct.scene_dispo > now()
        union all select 'journee', 'Clôture de la journée ' || m.journee, m.cloture_le) q order by q.le limit 7) x), '[]'::jsonb));
end $$;
create or replace function public.wm_historique_vue() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur();
begin
  return jsonb_build_object('points', coalesce((select jsonb_agg(jsonb_build_object('s', round(extract(epoch from (now() - h.le))), 'argent', h.argent, 'notoriete', h.notoriete, 'gain', h.gain) order by h.id) from (select * from public.wm_historique where user_id = v_uid order by id desc limit 120) h), '[]'::jsonb),
    'categories', coalesce((select jsonb_agg(jsonb_build_object('categorie', c.categorie, 'recettes', c.r, 'depenses', c.d) order by c.r - c.d desc) from (select categorie, sum(greatest(montant, 0)) r, -sum(least(montant, 0)) d from public.wm_finances where user_id = v_uid and cree_le > now() - interval '7 days' group by categorie) c), '[]'::jsonb),
    'ventes_7j', (select jsonb_agg(public.wm_score_joueur(v_uid, now() - (i + 1) * interval '1 day', now() - i * interval '1 day') order by i desc) from generate_series(0, 6) i));
end $$;

-- 16 ter. Battles et Coupe La Wave : trois artistes, trois manches, une tactique ─────────────────────
alter table public.wm_labels add column if not exists cote integer not null default 1000;
create table if not exists public.wm_compos (
  user_id uuid primary key references auth.users(id) on delete cascade, artistes uuid[] not null default '{}', approche text not null default 'technique' check (approche in ('attaque', 'technique', 'public')), maj_le timestamptz not null default now()
);
create table if not exists public.wm_coupe_matchs (
  id bigint generated always as identity primary key, saison integer not null, tour smallint not null, place integer not null,
  a_user uuid references auth.users(id) on delete set null, a_rival integer references public.wm_rivaux(id) on delete cascade, b_user uuid references auth.users(id) on delete set null, b_rival integer references public.wm_rivaux(id) on delete cascade,
  resultat jsonb, vainqueur text check (vainqueur in ('a', 'b')), joue_le timestamptz, unique (saison, tour, place)
);
create table if not exists public.wm_battles (
  id bigint generated always as identity primary key, a_user uuid not null references auth.users(id) on delete cascade, b_user uuid references auth.users(id) on delete cascade, b_rival integer references public.wm_rivaux(id) on delete cascade,
  resultat jsonb not null, gagne boolean not null, delta integer not null, gain bigint not null default 0, le timestamptz not null default now()
);
create index if not exists wm_battles_a on public.wm_battles(a_user, le desc);
create index if not exists wm_battles_b on public.wm_battles(b_user, le desc) where b_user is not null;
do $$ declare t text; begin
  foreach t in array array['wm_compos', 'wm_coupe_matchs', 'wm_battles'] loop
    execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- La valeur d'un artiste (0 à 100) dans chacune des trois manches : micro, plume, scène.
create or replace function public.wm_manche_val(t jsonb, p_m integer) returns numeric language sql immutable set search_path to 'public' as $$
  select 5.0 / 8 * case p_m when 1 then 3 * (t ->> 'flow')::int + 2 * (t ->> 'melodie')::int + 2 * (t ->> 'rythme')::int + (t ->> 'regularite')::int
    when 2 then 3 * (t ->> 'ecriture')::int + 2 * (t ->> 'creativite')::int + 2 * (t ->> 'sang_froid')::int + (t ->> 'determination')::int
    else 3 * (t ->> 'presence')::int + 2 * (t ->> 'charisme')::int + 2 * (t ->> 'energie')::int + (t ->> 'communication')::int end $$;
-- L'effectif d'un label prêt pour une battle : les trois valeurs de chacun, forme, moral et hype compris.
create or replace function public.wm_battle_effectif(p_uid uuid, p_rival integer) returns table(artist_id uuid, nom text, photo text, forme integer, v numeric[]) language sql stable security definer set search_path to 'public' as $$
  select x.artist_id, x.nom, x.photo, x.forme::int, array[round(public.wm_manche_val(x.t, 1) * x.k + x.h, 1), round(public.wm_manche_val(x.t, 2) * x.k + x.h, 1), round(public.wm_manche_val(x.t, 3) * x.k + x.h, 1)]
  from (select c.artist_id, p.nom, a.photo_url photo, c.forme, public.wm_attrs_effectifs(p.attrs, c.progres) t, (0.8 + 0.2 * c.forme / 100.0) * (0.95 + 0.1 * c.moral / 100.0) k, c.hype * 0.05 h
        from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id join public.artists a on a.id = c.artist_id where p_uid is not null and c.user_id = p_uid and c.actif
        union all
        select r.artist_id, p.nom, a.photo_url, 78, p.attrs, 0.975, 2 from public.wm_rivaux_artistes r join public.wm_profils p on p.artist_id = r.artist_id join public.artists a on a.id = r.artist_id where p_uid is null and r.rival_id = p_rival) x $$;
-- L'équipe alignée : la composition choisie si elle tient encore, sinon la meilleure répartition possible.
create or replace function public.wm_equipe(p_uid uuid, p_rival integer, p_cle text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare l record; c record; e record; v_pris uuid[] := '{}'; v_l jsonb := '[]'; i integer; v_id uuid; v_base numeric := 20;
begin
  if p_uid is not null then
    select nom, division, logo, null::text couleur, public.wm_staff_niv(p_uid, 'coach') coach into l from public.wm_labels where user_id = p_uid;
    select * into c from public.wm_compos where user_id = p_uid;
  else
    select nom, division, null::jsonb logo, couleur, 0 coach, force into l from public.wm_rivaux where id = p_rival; v_base := l.force * 0.6;
    select '{}'::uuid[] artistes, (array['attaque', 'technique', 'public'])[1 + floor(public.wm_alea(p_cle || p_rival) * 3)::int] approche into c;
  end if;
  for i in 1..3 loop
    v_id := null;
    if c.artistes is not null and array_length(c.artistes, 1) >= i then select x.artist_id into v_id from public.wm_battle_effectif(p_uid, p_rival) x where x.artist_id = c.artistes[i] and not x.artist_id = any (v_pris); end if;
    -- sans consigne : celui qui apporte le plus à cette manche par rapport à ses deux autres
    if v_id is null then select x.artist_id into v_id from public.wm_battle_effectif(p_uid, p_rival) x where not x.artist_id = any (v_pris) and not (x.artist_id = any (coalesce(c.artistes[i + 1:3], '{}'))) order by x.v[i] * 1.6 - (x.v[1] + x.v[2] + x.v[3]) / 5 desc, x.artist_id limit 1; end if;
    if v_id is null then v_l := v_l || jsonb_build_array(jsonb_build_object('nom', 'Jeune talent', 'v', round(v_base), 'forme', 100));
    else
      select * into e from public.wm_battle_effectif(p_uid, p_rival) x where x.artist_id = v_id; v_pris := v_pris || v_id;
      v_l := v_l || jsonb_build_array(jsonb_build_object('id', e.artist_id, 'nom', e.nom, 'photo', e.photo, 'v', round(e.v[i]), 'forme', e.forme));
    end if;
  end loop;
  return jsonb_build_object('joueur', p_uid, 'rival', p_rival, 'nom', l.nom, 'logo', l.logo, 'couleur', l.couleur, 'division', l.division, 'coach', l.coach, 'approche', coalesce(c.approche, 'technique'), 'artistes', v_l);
end $$;
create or replace function public.wm_manche_nom(p_m integer) returns text language sql immutable set search_path to 'public' as $$ select (array['Au micro', 'À la plume', 'Sur scène'])[p_m] $$;
create or replace function public.wm_affronter(a jsonb, b jsonb, p_cle text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare i integer; v_a numeric; v_b numeric; v_ma integer := 0; v_mb integer := 0; v_ta numeric := 0; v_tb numeric := 0; v_l jsonb := '[]'; v_x text; v_y text; v_d numeric; v_bat jsonb := '{"attaque":"technique","technique":"public","public":"attaque"}'; v_n text; v_ga boolean; v_txt text;
begin
  v_x := a ->> 'approche'; v_y := b ->> 'approche';
  for i in 0..2 loop
    v_a := (a -> 'artistes' -> i ->> 'v')::numeric + 1.2 * (a ->> 'coach')::int + case when v_bat ->> v_x = v_y then 5 else 0 end + 4 * greatest(0, (a ->> 'division')::int - (b ->> 'division')::int) + (public.wm_alea(p_cle || 'a' || i) - 0.5) * 16;
    v_b := (b -> 'artistes' -> i ->> 'v')::numeric + 1.2 * (b ->> 'coach')::int + case when v_bat ->> v_y = v_x then 5 else 0 end + 4 * greatest(0, (b ->> 'division')::int - (a ->> 'division')::int) + (public.wm_alea(p_cle || 'b' || i) - 0.5) * 16;
    v_a := round(greatest(1, least(100, v_a)), 1); v_b := round(greatest(1, least(100, v_b)), 1); if v_a = v_b then v_a := v_a + 0.1; end if;
    v_ga := v_a > v_b; v_d := abs(v_a - v_b); v_n := case when v_ga then a else b end -> 'artistes' -> i ->> 'nom'; if v_ga then v_ma := v_ma + 1; else v_mb := v_mb + 1; end if; v_ta := v_ta + v_a; v_tb := v_tb + v_b;
    v_txt := case when v_d > 18 then (array[v_n || ' domine la manche de bout en bout.', v_n || ' met tout le monde d''accord.', 'Démonstration de ' || v_n || ', le jury est debout.'])[1 + floor(public.wm_alea(p_cle || 't' || i) * 3)::int]
      when v_d > 7 then (array[v_n || ' prend l''avantage avec métier.', 'Le public choisit ' || v_n || ', sans trop hésiter.', v_n || ' trouve le bon ton et l''emporte.'])[1 + floor(public.wm_alea(p_cle || 't' || i) * 3)::int]
      else (array['Manche serrée : ' || v_n || ' passe d''un souffle.', 'Le jury se partage, puis penche pour ' || v_n || '.', 'Au coude à coude jusqu''au bout, ' || v_n || ' l''emporte.'])[1 + floor(public.wm_alea(p_cle || 't' || i) * 3)::int] end;
    v_l := v_l || jsonb_build_array(jsonb_build_object('nom', public.wm_manche_nom(i + 1), 'a', a -> 'artistes' -> i, 'b', b -> 'artistes' -> i, 'sa', v_a, 'sb', v_b, 'gagne', v_ga, 'texte', v_txt));
  end loop;
  return jsonb_build_object('a', a - 'artistes', 'b', b - 'artistes', 'manches', v_l, 'ma', v_ma, 'mb', v_mb, 'gagne', v_ma > v_mb,
    'tactique', case when v_bat ->> v_x = v_y then 'a' when v_bat ->> v_y = v_x then 'b' else '' end);
end $$;

-- ---------- La coupe ----------
create or replace function public.wm_coupe_tours(p_saison integer) returns integer language sql stable security definer set search_path to 'public' as $$ select coalesce(round(log(2, 2 * count(*)))::int, 0) from public.wm_coupe_matchs where saison = p_saison and tour = 1 having count(*) > 0 $$;
create or replace function public.wm_tour_nom(p_reste integer) returns text language sql immutable set search_path to 'public' as $$ select (array['Finale', 'Demi-finales', 'Quarts de finale', 'Huitièmes de finale', 'Seizièmes de finale', 'Trente-deuxièmes', 'Premier tour'])[least(7, p_reste + 1)] $$;
create or replace function public.wm_coupe_tirer(p_saison integer, p_journee integer) returns void language plpgsql security definer set search_path to 'public' as $$
declare v_h integer; v_t integer := 32; v_tours integer := 5;
begin
  if exists (select 1 from public.wm_coupe_matchs where saison = p_saison) then return; end if;
  select count(*) into v_h from public.wm_labels where vu_le > now() - interval '10 days';
  while v_t < 2 * v_h and v_tours < 7 loop v_t := v_t * 2; v_tours := v_tours + 1; end loop;
  if p_journee > 8 - v_tours then return; end if;                                   -- trop tard pour cette saison
  with i as (select user_id u, null::integer r from (select user_id from public.wm_labels where vu_le > now() - interval '10 days' order by vu_le desc limit v_t) z
             union all select null, id from (select id from public.wm_rivaux order by random() limit greatest(0, v_t - v_h)) z),
       n as (select u, r, row_number() over (order by random()) - 1 k from i)
  insert into public.wm_coupe_matchs (saison, tour, place, a_user, a_rival, b_user, b_rival)
  select p_saison, 1, g, x.u, x.r, y.u, y.r from generate_series(0, v_t / 2 - 1) g left join n x on x.k = g left join n y on y.k = g + v_t / 2;
end $$;
-- Un nouveau joueur prend la place d'un label rival tant que le premier tour n'est pas joué.
create or replace function public.wm_coupe_inscrire(p_uid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare v_s integer; m record;
begin
  select saison into v_s from public.wm_monde;
  if exists (select 1 from public.wm_coupe_matchs where saison = v_s and tour = 1 and (a_user = p_uid or b_user = p_uid)) then return; end if;
  select * into m from public.wm_coupe_matchs where saison = v_s and tour = 1 and joue_le is null and (a_rival is not null or b_rival is not null) order by (a_user is not null or b_user is not null), random() limit 1 for update;
  if not found then return; end if;
  if m.b_rival is not null then update public.wm_coupe_matchs set b_user = p_uid, b_rival = null where id = m.id; else update public.wm_coupe_matchs set a_user = p_uid, a_rival = null where id = m.id; end if;
end $$;
create or replace function public.wm_coupe_jouer(p_saison integer, p_journee integer) returns void language plpgsql security definer set search_path to 'public' as $$
declare v_tours integer := public.wm_coupe_tours(p_saison); v_tour integer; m record; r jsonb; v_g boolean; v_nom text; s record; v_div integer; v_prime bigint; v_adv text;
begin
  v_tour := p_journee - (8 - v_tours) + 1;
  if v_tours is null or v_tours = 0 or v_tour < 1 or v_tour > v_tours then return; end if;
  v_nom := public.wm_tour_nom(v_tours - v_tour);
  for m in select * from public.wm_coupe_matchs where saison = p_saison and tour = v_tour and joue_le is null order by place for update loop
    if (m.a_user is null and m.a_rival is null) or (m.b_user is null and m.b_rival is null) then r := null; v_g := not (m.a_user is null and m.a_rival is null);
    else r := public.wm_affronter(public.wm_equipe(m.a_user, m.a_rival, 'c' || m.id), public.wm_equipe(m.b_user, m.b_rival, 'c' || m.id), 'c' || p_saison || '-' || m.id); v_g := (r ->> 'gagne')::boolean; end if;
    update public.wm_coupe_matchs set resultat = r, vainqueur = case when v_g then 'a' else 'b' end, joue_le = now() where id = m.id;
    if r is null then continue; end if;
    for s in select * from (values (m.a_user, v_g, 'b'), (m.b_user, not v_g, 'a')) z(u, gagne, autre) where u is not null loop
      select division into v_div from public.wm_labels where user_id = s.u; v_adv := r -> s.autre ->> 'nom';
      if s.gagne then
        v_prime := case when v_tour = v_tours then public.wm_recompense(v_div, 1) * 3 / 2 else public.wm_recompense(v_div, 1) * v_tour * 3 / 20 end;
        perform public.wm_payer(s.u, 'championnat', 'Coupe La Wave : ' || lower(v_nom), v_prime);
        update public.wm_labels set notoriete = notoriete + case when v_tour = v_tours then 10 else 1 end where user_id = s.u;
        if v_tour = v_tours then perform public.wm_trophee(s.u, 'champion', 'Coupe La Wave', 'Vainqueur, saison ' || p_saison, p_saison); end if;
      end if;
      perform public.wm_message_ajouter(s.u, 'Coupe La Wave', case when s.gagne and v_tour = v_tours then 'La coupe est à toi !' when s.gagne then 'Qualification !' else 'Fin du parcours en coupe' end,
        v_nom || ' contre ' || v_adv || ' : ' || greatest((r ->> 'ma')::int, (r ->> 'mb')::int) || ' manches à ' || least((r ->> 'ma')::int, (r ->> 'mb')::int) || case when s.gagne then '. Prime : ' || v_prime || ' €.' || case when v_tour < v_tours then ' Prochain tour demain à 20 h : prépare ta composition.' else '' end else '. ' || v_adv || ' passe au tour suivant. Rendez-vous la saison prochaine.' end);
    end loop;
    if v_tour >= v_tours - 1 or m.a_user is not null or m.b_user is not null then
      perform public.wm_actu(case when v_tour = v_tours then 'champion' else 'championnat' end, (r -> case when v_g then 'a' else 'b' end ->> 'nom') || case when v_tour = v_tours then ' remporte la Coupe La Wave face à ' else ' élimine ' end || (r -> case when v_g then 'b' else 'a' end ->> 'nom') || case when v_tour = v_tours then ' !' else ' en coupe (' || lower(v_nom) || ').' end,
        case when v_g then m.a_user else m.b_user end, case when v_g then m.a_rival else m.b_rival end);
    end if;
  end loop;
  if v_tour < v_tours then
    insert into public.wm_coupe_matchs (saison, tour, place, a_user, a_rival, b_user, b_rival)
    select p_saison, v_tour + 1, x.place / 2, case x.vainqueur when 'a' then x.a_user else x.b_user end, case x.vainqueur when 'a' then x.a_rival else x.b_rival end, case y.vainqueur when 'a' then y.a_user else y.b_user end, case y.vainqueur when 'a' then y.a_rival else y.b_rival end
    from public.wm_coupe_matchs x join public.wm_coupe_matchs y on y.saison = x.saison and y.tour = x.tour and y.place = x.place + 1 where x.saison = p_saison and x.tour = v_tour and x.place % 2 = 0 on conflict do nothing;
  end if;
end $$;
create or replace function public.wm_cote_label(p_uid uuid, p_rival integer) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select case when p_uid is null and p_rival is null then null else (select jsonb_build_object('joueur', p_uid, 'rival', p_rival, 'nom', coalesce(l.nom, r.nom), 'logo', l.logo, 'couleur', r.couleur, 'division', coalesce(l.division, r.division), 'cote', coalesce(l.cote, 700 + round(r.force * 11)::int), 'directeur', p.pseudo)
    from (select 1) u left join public.wm_labels l on l.user_id = p_uid left join public.profiles p on p.id = p_uid left join public.wm_rivaux r on r.id = p_rival) end $$;
create or replace function public.wm_compo_vue(p_uid uuid) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('equipe', public.wm_equipe(p_uid, null, ''), 'effectif', coalesce((select jsonb_agg(jsonb_build_object('id', e.artist_id, 'nom', e.nom, 'photo', e.photo, 'forme', e.forme, 'v', array[round(e.v[1]), round(e.v[2]), round(e.v[3])]) order by e.v[1] + e.v[2] + e.v[3] desc) from public.wm_battle_effectif(p_uid, null) e), '[]'::jsonb)) $$;
create or replace function public.wm_coupe() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); m record; v_t integer; v_ec integer; k record;
begin
  select * into m from public.wm_monde; v_t := coalesce(public.wm_coupe_tours(m.saison), 0);
  if v_t = 0 then return jsonb_build_object('saison', m.saison, 'tours', 0, 'compo', public.wm_compo_vue(v_uid)); end if;
  v_ec := m.journee - (8 - v_t) + 1;
  select * into k from public.wm_coupe_matchs where saison = m.saison and (a_user = v_uid or b_user = v_uid) order by tour desc limit 1;
  return jsonb_build_object('saison', m.saison, 'tours', v_t, 'tour', greatest(1, v_ec), 'nom', public.wm_tour_nom(v_t - greatest(1, v_ec)), 'joue_s', greatest(0, round(extract(epoch from (m.cloture_le - now())))) + greatest(0, 1 - v_ec) * 86400, 'compo', public.wm_compo_vue(v_uid),
    'prime', (select public.wm_recompense(division, 1) * 3 / 2 from public.wm_labels where user_id = v_uid),
    'mon_tour', k.tour, 'elimine', coalesce(k.joue_le is not null and (k.vainqueur = 'a') <> (k.a_user is not distinct from v_uid), false),
    'adversaire', case when k.joue_le is null then case when k.a_user = v_uid then public.wm_cote_label(k.b_user, k.b_rival) else public.wm_cote_label(k.a_user, k.a_rival) end end,
    'adversaire_equipe', case when k.id is not null and k.joue_le is null then (case when k.a_user = v_uid then public.wm_equipe(k.b_user, k.b_rival, 'x') else public.wm_equipe(k.a_user, k.a_rival, 'x') end) -> 'artistes' end,
    'matchs', (select jsonb_agg(jsonb_build_object('id', c.id, 'tour', c.tour, 'place', c.place, 'a', public.wm_cote_label(c.a_user, c.a_rival), 'b', public.wm_cote_label(c.b_user, c.b_rival), 'ma', (c.resultat ->> 'ma')::int, 'mb', (c.resultat ->> 'mb')::int, 'joue', c.joue_le is not null, 'gagne', c.vainqueur = 'a', 'moi', coalesce(c.a_user = v_uid or c.b_user = v_uid, false)) order by c.tour, c.place)
      from public.wm_coupe_matchs c where c.saison = m.saison and (c.tour > v_t - 4 or c.tour = (select max(x.tour) from public.wm_coupe_matchs x where x.saison = m.saison) or c.a_user = v_uid or c.b_user = v_uid)),
    'vainqueurs', coalesce((select jsonb_agg(jsonb_build_object('saison', c.saison, 'label', case c.vainqueur when 'a' then public.wm_cote_label(c.a_user, c.a_rival) else public.wm_cote_label(c.b_user, c.b_rival) end) order by c.saison desc) from public.wm_coupe_matchs c where c.saison < m.saison and c.saison > m.saison - 8 and c.joue_le is not null and c.tour = public.wm_coupe_tours(c.saison)), '[]'::jsonb));
end $$;
create or replace function public.wm_coupe_match(p_id bigint) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); r jsonb;
begin
  select resultat into r from public.wm_coupe_matchs where id = p_id and joue_le is not null;
  if r is null then raise exception 'Ce match n''a pas encore été joué.'; end if;
  return r;
end $$;
create or replace function public.wm_compo_enregistrer(p_artistes uuid[], p_approche text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur();
begin
  if p_approche is null or p_approche not in ('attaque', 'technique', 'public') then raise exception 'Tactique inconnue.'; end if;
  if coalesce(array_length(p_artistes, 1), 0) > 3 then raise exception 'Trois artistes au plus.'; end if;
  if exists (select 1 from unnest(p_artistes) x where x is not null group by x having count(*) > 1) then raise exception 'Un artiste ne peut jouer qu''une manche.'; end if;
  if exists (select 1 from unnest(p_artistes) x where x is not null and not exists (select 1 from public.wm_contrats where user_id = v_uid and artist_id = x and actif)) then raise exception 'Cet artiste n''est pas dans ton label.'; end if;
  insert into public.wm_compos (user_id, artistes, approche) values (v_uid, coalesce(p_artistes, '{}'), p_approche) on conflict (user_id) do update set artistes = excluded.artistes, approche = excluded.approche, maj_le = now();
  return public.wm_compo_vue(v_uid);
end $$;

-- ---------- Les battles : huit par jour, contre un joueur ou un label rival ----------
create or replace function public.wm_battles() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; v_n integer;
begin
  select * into l from public.wm_labels where user_id = v_uid; select count(*) into v_n from public.wm_battles where a_user = v_uid and le >= public.wm_minuit();
  return jsonb_build_object('cote', l.cote, 'reste', greatest(0, 8 - v_n), 'max', 8, 'recharge_s', round(extract(epoch from (public.wm_minuit() + interval '1 day' - now()))), 'compo', public.wm_compo_vue(v_uid),
    'rang', (select count(*) + 1 from public.wm_labels where cote > l.cote) + (select count(*) from public.wm_rivaux where 700 + round(force * 11) > l.cote),
    'adversaires', coalesce((select jsonb_agg(public.wm_cote_label(x.u, x.r) || jsonb_build_object('gain', x.g) order by x.c desc) from (
        select z.*, greatest(2, round(32 * (1 - 1 / (1 + power(10::numeric, (z.c - l.cote) / 400.0)))))::int g, row_number() over (partition by z.u is not null order by abs(z.c - l.cote), z.r) n
        from (select user_id u, null::int r, cote c from public.wm_labels t where user_id <> v_uid and vu_le > now() - interval '14 days' and exists (select 1 from public.wm_contrats k where k.user_id = t.user_id and k.actif) union all select null, id, 700 + round(force * 11)::int from public.wm_rivaux) z
        where not exists (select 1 from public.wm_battles b where b.a_user = v_uid and b.le > now() - interval '3 hours' and (b.b_user = z.u or b.b_rival = z.r))) x where x.n <= case when x.u is null then 5 else 3 end), '[]'::jsonb),
    'recents', coalesce((select jsonb_agg(jsonb_build_object('adversaire', case when b.a_user = v_uid then public.wm_cote_label(b.b_user, b.b_rival) else public.wm_cote_label(b.a_user, null) end, 'gagne', b.gagne = (b.a_user = v_uid), 'delta', case when b.a_user = v_uid then b.delta else -b.delta end, 'defense', b.a_user <> v_uid, 'il_y_a_s', round(extract(epoch from (now() - b.le)))) order by b.id desc)
        from (select * from public.wm_battles where a_user = v_uid or b_user = v_uid order by id desc limit 8) b), '[]'::jsonb));
end $$;
create or replace function public.wm_battle_lancer(p_joueur uuid default null, p_rival integer default null) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; a record; r jsonb; v_c integer; v_g boolean; v_d integer; v_p numeric; v_gain bigint := 0; v_id bigint; v_e jsonb;
begin
  perform public.wm_regler(v_uid);
  if (p_joueur is null) = (p_rival is null) or p_joueur = v_uid then raise exception 'Adversaire invalide.'; end if;
  perform 1 from public.wm_labels where user_id in (v_uid, p_joueur) order by user_id for update;                                     -- toujours dans le même ordre : pas de blocage croisé
  select * into l from public.wm_labels where user_id = v_uid;
  if (select count(*) from public.wm_battles where a_user = v_uid and le >= public.wm_minuit()) >= 8 then raise exception 'Tes huit battles du jour sont jouées. Rendez-vous demain.'; end if;
  if (select count(*) from public.wm_contrats where user_id = v_uid and actif) < 1 then raise exception 'Il te faut au moins un artiste.'; end if;
  if exists (select 1 from public.wm_battles where a_user = v_uid and le > now() - interval '3 hours' and (b_user = p_joueur or b_rival = p_rival)) then raise exception 'Tu viens d''affronter ce label : attends un peu.'; end if;
  if p_joueur is not null then select cote into v_c from public.wm_labels where user_id = p_joueur; else select 700 + round(force * 11)::int into v_c from public.wm_rivaux where id = p_rival; end if;
  if v_c is null then raise exception 'Label introuvable.'; end if;
  v_id := nextval(pg_get_serial_sequence('public.wm_battles', 'id')); v_e := public.wm_equipe(v_uid, null, '');
  r := public.wm_affronter(v_e, public.wm_equipe(p_joueur, p_rival, 'b' || v_id), 'b' || v_id || gen_random_uuid()); v_g := (r ->> 'gagne')::boolean;
  v_p := 1 / (1 + power(10::numeric, (v_c - l.cote) / 400.0)); v_d := round(32 * ((case when v_g then 1 else 0 end) - v_p)); if v_g then v_d := greatest(2, v_d); else v_d := least(-2, v_d); end if;
  update public.wm_labels set cote = greatest(100, cote + v_d) where user_id = v_uid;
  if p_joueur is not null then
    update public.wm_labels set cote = greatest(100, cote - v_d / 2) where user_id = p_joueur;
    perform public.wm_message_ajouter(p_joueur, l.nom, case when v_g then 'Battle perdue à domicile' else 'Battle gagnée à domicile' end, l.nom || ' a défié ton label : ' || case when v_g then 'victoire de ' || l.nom else 'ta composition tient bon' end || ', ' || greatest((r ->> 'ma')::int, (r ->> 'mb')::int) || ' manches à ' || least((r ->> 'ma')::int, (r ->> 'mb')::int) || '. Cote ' || case when v_g then '' else '+' end || (-v_d / 2) || '.');
  end if;
  if v_g then v_gain := greatest(300, public.wm_recompense(l.division, 1) / 25); perform public.wm_payer(v_uid, 'championnat', 'Battle gagnée contre ' || (r -> 'b' ->> 'nom'), v_gain); end if;
  update public.wm_contrats c set forme = greatest(10, c.forme - 5), hype = least(100, c.hype + case when v_g then 1.5 else 0 end) where c.user_id = v_uid and c.actif and c.artist_id in (select (x ->> 'id')::uuid from jsonb_array_elements(v_e -> 'artistes') x);
  insert into public.wm_battles (id, a_user, b_user, b_rival, resultat, gagne, delta, gain) overriding system value values (v_id, v_uid, p_joueur, p_rival, r, v_g, v_d, v_gain);
  delete from public.wm_battles where a_user = v_uid and le < now() - interval '20 days';
  return r || jsonb_build_object('delta', v_d, 'gain', v_gain, 'cote', (select cote from public.wm_labels where user_id = v_uid));
end $$;

-- 16 quater. La cérémonie : à la fin de chaque saison, quatre prix et trois nommés par prix ───────────
create table if not exists public.wm_prix (
  id bigint generated always as identity primary key, saison integer not null, categorie text not null, rang smallint not null, titre text not null, detail text not null default '',
  user_id uuid references auth.users(id) on delete set null, rival_id integer references public.wm_rivaux(id) on delete set null, artist_id uuid references public.artists(id) on delete cascade, unique (saison, categorie, rang)
);
alter table public.wm_prix enable row level security;
revoke all on public.wm_prix from anon, authenticated;
create or replace function public.wm_prix_nom(p_c text) returns text language sql immutable set search_path to 'public' as $$ select case p_c when 'titre' then 'Titre de la saison' when 'album' then 'Album de la saison' when 'scene' then 'Concert de la saison' else 'Espoir indépendant' end $$;
create or replace function public.wm_ceremonie(p_saison integer, p_de timestamptz, p_a timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare x record; v_gain bigint;
begin
  if exists (select 1 from public.wm_prix where saison = p_saison) then return; end if;
  with s as (select p.type, p.titre, p.qualite, p.ventes_total v, p.user_id u, null::int r, p.artist_id a, l.division d from public.wm_projets p join public.wm_labels l on l.user_id = p.user_id where p.etat = 'sorti' and p.sortie_le >= p_de and p.sortie_le < p_a
             union all select r.type, r.titre, r.qualite, r.ventes_total, null, r.rival_id, r.artist_id, b.division from public.wm_rivaux_sorties r join public.wm_rivaux b on b.id = r.rival_id where r.sortie_le >= p_de and r.sortie_le < p_a),
       n as (select 'titre' c, titre t, case when v >= 1000000 then replace(round((v / 1000000.0)::numeric, 2)::text, '.', ',') || ' M€' else round(v / 1000.0) || ' k€' end || ' de ventes' dt, u, r, a, row_number() over (order by v desc, qualite desc) k from s where type = 'single'
             union all select 'album', titre, 'note ' || qualite, u, r, a, row_number() over (order by qualite desc, v desc) from s where type <> 'single'
             union all select 'espoir', titre, 'note ' || qualite, u, r, a, row_number() over (order by qualite desc, v desc) from s where d >= 4
             union all select 'scene', z.nom, 'note ' || replace(c.note::text, '.', ',') || ', ' || c.public || ' personnes', c.user_id, null, c.artist_id, row_number() over (order by c.note * ln(20 + c.public) desc) from public.wm_concerts c join public.wm_salles() z on z.code = c.salle where c.etat = 'fini' and c.fin_le >= p_de and c.fin_le < p_a)
  insert into public.wm_prix (saison, categorie, rang, titre, detail, user_id, rival_id, artist_id) select p_saison, c, f, left(t, 80), dt, u, r, a from (select o.*, row_number() over (partition by c order by k) f from (select n.*, row_number() over (partition by c, a order by k) i from n) o where i = 1) z where f <= 3;     -- un artiste, une nomination par prix
  for x in select p.*, q.nom artiste, l.division d, l.nom label, r.nom rival from public.wm_prix p left join public.wm_profils q on q.artist_id = p.artist_id left join public.wm_labels l on l.user_id = p.user_id left join public.wm_rivaux r on r.id = p.rival_id where p.saison = p_saison order by p.categorie, p.rang loop
    if x.rang = 1 then perform public.wm_actu('champion', public.wm_prix_nom(x.categorie) || ' : « ' || x.titre || ' », ' || coalesce(x.artiste, '') || ' (' || coalesce(x.label, x.rival, '') || ').', x.user_id, x.rival_id, x.artist_id); end if;
    if x.user_id is not null then
      if x.rang = 1 then
        v_gain := public.wm_recompense(x.d, 1) / 4; perform public.wm_payer(x.user_id, 'championnat', 'Cérémonie : ' || public.wm_prix_nom(x.categorie), v_gain); update public.wm_labels set notoriete = notoriete + 5 where user_id = x.user_id;
        perform public.wm_trophee(x.user_id, 'prix_' || x.categorie, public.wm_prix_nom(x.categorie), x.titre || ' — ' || coalesce(x.artiste, ''), p_saison);
        update public.wm_contrats set moral = least(100, moral + 12), hype = least(100, hype + 10) where user_id = x.user_id and artist_id = x.artist_id and actif;
      end if;
      perform public.wm_message_ajouter(x.user_id, 'La cérémonie', case when x.rang = 1 then 'Un prix pour ton label !' else 'Une nomination pour ton label' end, public.wm_prix_nom(x.categorie) || ', saison ' || p_saison || ' : « ' || x.titre || ' » (' || coalesce(x.artiste, '') || ')' || case when x.rang = 1 then ' remporte le prix. Dotation : ' || v_gain || ' €.' else ' faisait partie des trois nommés.' end);
    end if;
  end loop;
end $$;
create or replace function public.wm_ceremonie_vue(p_uid uuid, p_saison integer) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(jsonb_build_object('saison', p.saison, 'categorie', p.categorie, 'nom', public.wm_prix_nom(p.categorie), 'rang', p.rang, 'titre', p.titre, 'detail', p.detail, 'artiste', q.nom, 'photo', a.photo_url, 'label', coalesce(l.nom, r.nom), 'moi', coalesce(p.user_id = p_uid, false)) order by array_position(array['titre', 'album', 'scene', 'espoir'], p.categorie), p.rang), '[]'::jsonb)
  from public.wm_prix p left join public.wm_profils q on q.artist_id = p.artist_id left join public.artists a on a.id = p.artist_id left join public.wm_labels l on l.user_id = p.user_id left join public.wm_rivaux r on r.id = p.rival_id where p.saison = p_saison $$;

-- 16 quinquies. Les tournées : plusieurs dates d'affilée, sans le joueur, qui continuent hors ligne ─────
create table if not exists public.wm_tournees (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, artist_id uuid not null references public.artists(id) on delete cascade, salle text not null, prix integer not null,
  dates smallint not null check (dates between 1 and 12), faites smallint not null default 0, debut_le timestamptz not null default now(), etat text not null default 'cours' check (etat in ('cours', 'finie', 'arretee')),
  spectateurs integer not null default 0, recette bigint not null default 0, note_total numeric not null default 0, journal jsonb not null default '[]'::jsonb
);
create index if not exists wm_tournees_idx on public.wm_tournees(user_id, debut_le desc);
create unique index if not exists wm_tournees_un on public.wm_tournees(user_id, artist_id) where etat = 'cours';
alter table public.wm_tournees enable row level security;
revoke all on public.wm_tournees from anon, authenticated;
create or replace function public.wm_ville_date(p_i integer) returns text language sql immutable set search_path to 'public' as $$ select (array['Lyon', 'Marseille', 'Lille', 'Bordeaux', 'Bruxelles', 'Toulouse', 'Nantes', 'Strasbourg', 'Genève', 'Rennes', 'Montpellier', 'Nice', 'Liège', 'Grenoble', 'Rouen', 'Paris'])[1 + (p_i % 16)] $$;
-- Joue toutes les dates arrivées à échéance (une toutes les 45 minutes). La régularité et l'endurance de l'artiste tiennent la distance ; la fatigue use les dernières dates.
create or replace function public.wm_tournees_regler(p_uid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare t record; c record; s record; v_le timestamptz; v_n numeric; v_pub integer; v_cout integer; v_merch integer; v_h integer; v_tour integer; l record; v_net bigint; v_a jsonb;
begin
  for t in select * from public.wm_tournees where user_id = p_uid and etat = 'cours' order by debut_le for update loop
    select ct.*, p.nom, p.fans, public.wm_attrs_effectifs(p.attrs, ct.progres) att into c from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = p_uid and ct.artist_id = t.artist_id and ct.actif;
    if not found then update public.wm_tournees set etat = 'arretee' where id = t.id; continue; end if;
    select * into s from public.wm_salles() where code = t.salle; v_tour := public.wm_staff_niv(p_uid, 'tourneur');
    while t.faites < t.dates and t.debut_le + (t.faites + 1) * interval '45 minutes' <= now() loop
      v_le := t.debut_le + (t.faites + 1) * interval '45 minutes'; select * into l from public.wm_labels where user_id = p_uid; v_a := c.att;
      v_n := 2.6 + ((v_a ->> 'presence')::int + (v_a ->> 'energie')::int + (v_a ->> 'charisme')::int + (v_a ->> 'endurance')::int) / 80.0 * 5.2 + 0.12 * v_tour - greatest(0, t.faites - 1) * (0.32 - (v_a ->> 'endurance')::int * 0.012) + (public.wm_alea(t.id::text || t.faites) - 0.5) * 1.6;
      v_n := round(greatest(1.5, least(9.4, v_n)), 1);
      v_pub := greatest(5, least(s.places, round(public.wm_affluence(c.fans, c.hype, t.prix, s.prix, v_tour, l.notoriete) * (0.85 + 0.25 * public.wm_alea(t.id::text || 'p' || t.faites)))))::int;
      v_cout := round(s.cout * 0.9 * (1 - 0.04 * v_tour)); v_merch := round(v_pub * 2.0 * v_n / 6.0 * (1 + 0.08 * public.wm_inst(p_uid, 'merch'))); v_h := round((v_n - 4.8) * 1.6); v_net := v_pub::bigint * t.prix + v_merch - v_cout;
      insert into public.wm_concerts (user_id, artist_id, salle, prix, places, public, cout, billetterie, merch, etat, acte, energie, souffle, situation, note, hype_gain, notoriete, cree_le, fin_le)
        values (p_uid, t.artist_id, t.salle, t.prix, s.places, v_pub, v_cout, v_pub * t.prix, v_merch, 'fini', 5, v_n * 10, 40, 'chaud', v_n, v_h, 0, v_le, v_le);
      update public.wm_labels set argent = greatest(0, argent + v_net), gain_total = gain_total + greatest(0, v_net) where user_id = p_uid;
      insert into public.wm_finances (user_id, categorie, libelle, montant, cree_le) values (p_uid, 'concerts', 'Tournée : ' || c.nom || ' à ' || public.wm_ville_date(ascii(t.id::text) + t.faites), v_net, v_le);
      c.hype := greatest(0, least(100, c.hype + v_h)); c.forme := greatest(15, c.forme - 5);
      update public.wm_contrats set hype = c.hype, forme = greatest(15, forme - 5), moral = greatest(5, least(100, moral + (v_n - 5) * 0.6)) where user_id = p_uid and artist_id = t.artist_id and actif;
      t.faites := t.faites + 1; t.spectateurs := t.spectateurs + v_pub; t.recette := t.recette + v_net; t.note_total := t.note_total + v_n;
      t.journal := t.journal || jsonb_build_array(jsonb_build_object('ville', public.wm_ville_date(ascii(t.id::text) + t.faites - 1), 'public', v_pub, 'note', v_n, 'net', v_net));
    end loop;
    update public.wm_tournees set faites = t.faites, spectateurs = t.spectateurs, recette = t.recette, note_total = t.note_total, journal = t.journal, etat = case when t.faites >= t.dates then 'finie' else 'cours' end where id = t.id;
    if t.faites >= t.dates then
      perform public.wm_notoriete_gagner(p_uid, case when t.note_total / t.dates >= 6 then 2 else 1 end);
      perform public.wm_actu('concert', c.nom || ' boucle sa tournée : ' || t.dates || ' dates, ' || t.spectateurs || ' spectateurs.', p_uid, null, t.artist_id);
      perform public.wm_message_ajouter(p_uid, 'La production', 'Fin de tournée : ' || c.nom, t.dates || ' dates, ' || t.spectateurs || ' spectateurs, note moyenne ' || replace(round(t.note_total / t.dates, 1)::text, '.', ',') || '/10. Bénéfice : ' || t.recette || ' €.');
    end if;
  end loop;
end $$;
create or replace function public.wm_tournees_vue(p_uid uuid) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'artiste_id', t.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'salle', t.salle, 'salle_nom', s.nom, 'prix', t.prix, 'dates', t.dates, 'faites', t.faites, 'etat', t.etat, 'spectateurs', t.spectateurs, 'recette', t.recette, 'note', case when t.faites > 0 then round(t.note_total / t.faites, 1) else 0 end, 'journal', t.journal,
    'prochaine_s', case when t.etat = 'cours' then greatest(0, round(extract(epoch from (t.debut_le + (t.faites + 1) * interval '45 minutes' - now())))) else 0 end, 'il_y_a_s', round(extract(epoch from (now() - t.debut_le)))) order by t.etat = 'cours' desc, t.debut_le desc), '[]'::jsonb)
  from (select * from public.wm_tournees where user_id = p_uid order by etat = 'cours' desc, debut_le desc limit 12) t join public.wm_profils p on p.artist_id = t.artist_id join public.artists a on a.id = t.artist_id join public.wm_salles() s on s.code = t.salle $$;
create or replace function public.wm_tournee_lancer(p_id uuid, p_salle text, p_prix integer, p_dates integer) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; c record; s record; v_frais integer;
begin
  perform public.wm_regler(v_uid); perform public.wm_tournees_regler(v_uid); select * into l from public.wm_labels where user_id = v_uid for update;
  if p_dates is null or p_dates not in (3, 5, 8) then raise exception 'Une tournée compte 3, 5 ou 8 dates.'; end if;
  select ct.*, p.nom into c from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.artist_id = p_id and ct.actif for update of ct;
  if not found then raise exception 'Cet artiste n''est pas dans ton label.'; end if;
  if c.scene_dispo > now() then raise exception '% se repose encore % min.', c.nom, ceil(extract(epoch from (c.scene_dispo - now())) / 60); end if;
  if c.forme < 25 + 5 * p_dates then raise exception '% n''a pas la forme pour % dates.', c.nom, p_dates; end if;
  if (select count(*) from public.wm_tournees where user_id = v_uid and etat = 'cours') >= 2 then raise exception 'Deux tournées à la fois, pas plus.'; end if;
  select * into s from public.wm_salles() where code = p_salle; if not found then raise exception 'Salle inconnue.'; end if;
  if l.notoriete < s.notoriete then raise exception '% demande % de réputation.', s.nom, s.notoriete; end if;
  if p_prix is null or p_prix < 1 or p_prix > s.prix * 4 then raise exception 'Prix du billet invalide.'; end if;
  v_frais := round(s.cout * 0.25 * p_dates * (1 - 0.04 * public.wm_staff_niv(v_uid, 'tourneur')));
  perform public.wm_payer(v_uid, 'concerts', 'Tournée de ' || c.nom || ' : route et technique', -v_frais);
  insert into public.wm_tournees (user_id, artist_id, salle, prix, dates) values (v_uid, p_id, p_salle, p_prix, p_dates);
  update public.wm_contrats set scene_dispo = now() + (p_dates * 45 + 30) * interval '1 minute' where user_id = v_uid and artist_id = p_id and actif;
  perform public.wm_actu('concert', c.nom || ' (' || l.nom || ') part en tournée : ' || p_dates || ' dates.', v_uid, null, p_id);
  return public.wm_tournees();
end $$;
create or replace function public.wm_tournees() returns jsonb language plpgsql security definer set search_path to 'public' as $$ declare v uuid := public.wm_joueur(); begin perform public.wm_regler(v); perform public.wm_tournees_regler(v); return (public.wm_concerts() - 'passes') || jsonb_build_object('tournees', public.wm_tournees_vue(v)); end $$;

-- 16 sexies. Les pépites : une marge de progression à la hauteur d'une longue partie ────────────────
-- Quatre profils de carrière tirés une fois pour toutes par artiste : environ 6 % de pépites, 16 % de grands espoirs, 33 % de belles marges, le reste proche de son sommet.
create or replace function public.wm_potentiel(p_id uuid, p_niveau integer, p_base integer) returns integer language sql immutable set search_path to 'public' as $$
  select least(97, greatest(p_base, p_niveau + round((case when u < 0.06 then 32 + 16 * v when u < 0.22 then 19 + 12 * v when u < 0.55 then 10 + 8 * v else 4 + 4 * v end) * (1 - p_niveau / 125.0))::int))
  from (select public.wm_alea(p_id::text || ':pepite') u, public.wm_alea(p_id::text || ':marge') v) x $$;
create or replace function public.wm_profils_potentiel() returns trigger language plpgsql set search_path to 'public' as $$ begin new.potentiel := public.wm_potentiel(new.artist_id, new.niveau, new.potentiel); return new; end $$;
drop trigger if exists wm_profils_potentiel on public.wm_profils;
create trigger wm_profils_potentiel before insert or update on public.wm_profils for each row execute function public.wm_profils_potentiel();
update public.wm_profils set potentiel = potentiel;

-- 16 septies. Les collectifs : des labels de joueurs qui s'allient. Un mur, des coups de main, un objectif par saison ─────
create table if not exists public.wm_collectifs (
  id uuid primary key default gen_random_uuid(), nom text not null check (char_length(nom) between 3 and 24), devise text not null default '' check (char_length(devise) <= 80), logo jsonb not null default '{}'::jsonb,
  ouvert boolean not null default true, fonde_le timestamptz not null default now()
);
create unique index if not exists wm_collectifs_nom on public.wm_collectifs (lower(nom));
create table if not exists public.wm_collectifs_membres (
  user_id uuid primary key references auth.users(id) on delete cascade, collectif_id uuid not null references public.wm_collectifs(id) on delete cascade,
  role text not null default 'membre' check (role in ('fondateur', 'membre')), rejoint_le timestamptz not null default now()
);
create index if not exists wm_collectifs_membres_idx on public.wm_collectifs_membres(collectif_id);
create table if not exists public.wm_collectifs_mur (
  id bigint generated always as identity primary key, collectif_id uuid not null references public.wm_collectifs(id) on delete cascade, user_id uuid references auth.users(id) on delete cascade,
  genre text not null default 'mot' check (genre in ('mot', 'info')), texte text not null check (char_length(texte) between 1 and 240), le timestamptz not null default now()
);
create index if not exists wm_collectifs_mur_idx on public.wm_collectifs_mur(collectif_id, id desc);
create table if not exists public.wm_collectifs_aides (
  de uuid not null references auth.users(id) on delete cascade, pour uuid not null references auth.users(id) on delete cascade, jour date not null, collectif_id uuid references public.wm_collectifs(id) on delete set null,
  le timestamptz not null default now(), primary key (de, pour, jour)
);
create table if not exists public.wm_collectifs_paliers (
  user_id uuid not null references auth.users(id) on delete cascade, saison integer not null, palier smallint not null, le timestamptz not null default now(), primary key (user_id, saison, palier)
);
do $$ declare t text; begin
  foreach t in array array['wm_collectifs', 'wm_collectifs_membres', 'wm_collectifs_mur', 'wm_collectifs_aides', 'wm_collectifs_paliers'] loop
    execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

create or replace function public.wm_collectif_places() returns integer language sql immutable set search_path to 'public' as $$ select 12 $$;
create or replace function public.wm_collectif_but(p_palier integer) returns integer language sql immutable set search_path to 'public' as $$ select (array[30, 90, 200, 380, 600])[p_palier] $$;
-- Ce que chacun apporte : sorties réussies, concerts réussis, battles gagnées, coups de main. Compté depuis son arrivée, plafonné pour que personne ne porte tout le groupe.
create or replace function public.wm_collectif_apport(p_uid uuid, p_t0 timestamptz, p_t1 timestamptz) returns integer language sql stable security definer set search_path to 'public' as $$
  select least(150,
    coalesce((select sum(case when qualite >= 85 then 7 when qualite >= 70 then 4 else 2 end) from public.wm_projets where user_id = p_uid and etat = 'sorti' and qualite >= 50 and sortie_le > p_t0 and sortie_le <= p_t1), 0)
    + coalesce((select sum(case when note >= 8 then 4 else 2 end) from public.wm_concerts where user_id = p_uid and etat = 'fini' and note >= 6 and fin_le > p_t0 and fin_le <= p_t1), 0)
    + coalesce((select 2 * count(*) from public.wm_battles where a_user = p_uid and gagne and le > p_t0 and le <= p_t1), 0)
    + coalesce((select count(*) from public.wm_collectifs_aides where de = p_uid and le > p_t0 and le <= p_t1), 0))::int $$;
create or replace function public.wm_collectif_total(p_id uuid) returns integer language sql stable security definer set search_path to 'public' as $$
  select coalesce(sum(public.wm_collectif_apport(m.user_id, greatest(w.debut_le, m.rejoint_le), now())), 0)::int from public.wm_collectifs_membres m cross join public.wm_monde w where m.collectif_id = p_id $$;

create or replace function public.wm_collectifs_vue(p_uid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare c record; w record; m record; v_tot integer; v_mien integer; v_s integer; v_j date := (now() at time zone 'Europe/Paris')::date; v_liste jsonb; v_aides integer;
begin
  select * into w from public.wm_monde;
  select jsonb_agg(jsonb_build_object('id', x.id, 'nom', x.nom, 'devise', x.devise, 'logo', x.logo, 'ouvert', x.ouvert, 'membres', x.nb, 'places', public.wm_collectif_places(), 'points', x.pts, 'rang', x.rang, 'moi', exists (select 1 from public.wm_collectifs_membres q where q.collectif_id = x.id and q.user_id = p_uid)) order by x.rang) into v_liste
    from (select y.*, row_number() over (order by y.pts desc, y.fonde_le) rang from (select k.*, (select count(*) from public.wm_collectifs_membres q where q.collectif_id = k.id) nb, public.wm_collectif_total(k.id) pts from public.wm_collectifs k) y) x where x.rang <= 60;
  select * into m from public.wm_collectifs_membres where user_id = p_uid;
  if not found then return jsonb_build_object('dedans', false, 'liste', coalesce(v_liste, '[]'::jsonb)); end if;
  select * into c from public.wm_collectifs where id = m.collectif_id; v_tot := public.wm_collectif_total(c.id); v_mien := public.wm_collectif_apport(p_uid, greatest(w.debut_le, m.rejoint_le), now());
  select studio into v_s from public.wm_labels where user_id = p_uid; select count(*) into v_aides from public.wm_collectifs_aides where de = p_uid and jour = v_j;
  return jsonb_build_object('dedans', true, 'id', c.id, 'nom', c.nom, 'devise', c.devise, 'logo', c.logo, 'ouvert', c.ouvert, 'fondateur', m.role = 'fondateur', 'points', v_tot, 'mien', v_mien, 'mini', 10, 'saison', w.saison, 'aides', greatest(0, 3 - v_aides),
    'fin_s', greatest(0, round(extract(epoch from (w.cloture_le + (7 - w.journee) * interval '1 day' - now())))), 'liste', coalesce(v_liste, '[]'::jsonb),
    'paliers', (select jsonb_agg(jsonb_build_object('palier', p, 'but', public.wm_collectif_but(p), 'argent', 1500::bigint * v_s * v_s * v_s * (array[2, 4, 8, 14, 24])[p], 'pris', exists (select 1 from public.wm_collectifs_paliers z where z.user_id = p_uid and z.saison = w.saison and z.palier = p)) order by p) from generate_series(1, 5) p),
    'equipe', (select jsonb_agg(jsonb_build_object('joueur', q.user_id, 'nom', l.nom, 'pseudo', pr.pseudo, 'logo', l.logo, 'division', l.division, 'studio', l.studio, 'fondateur', q.role = 'fondateur', 'moi', q.user_id = p_uid, 'en_ligne', l.vu_le > now() - interval '3 minutes', 'points', public.wm_collectif_apport(q.user_id, greatest(w.debut_le, q.rejoint_le), now()),
        'aide', exists (select 1 from public.wm_collectifs_aides a where a.de = p_uid and a.pour = q.user_id and a.jour = v_j)) order by public.wm_collectif_apport(q.user_id, greatest(w.debut_le, q.rejoint_le), now()) desc, q.rejoint_le)
      from public.wm_collectifs_membres q join public.wm_labels l on l.user_id = q.user_id left join public.profiles pr on pr.id = q.user_id where q.collectif_id = c.id),
    'mur', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'genre', x.genre, 'texte', x.texte, 'auteur', coalesce(l.nom, ''), 'moi', coalesce(x.user_id = p_uid, false), 'il_y_a_s', round(extract(epoch from (now() - x.le)))) order by x.id) from (select * from public.wm_collectifs_mur where collectif_id = c.id order by id desc limit 40) x left join public.wm_labels l on l.user_id = x.user_id), '[]'::jsonb));
end $$;
create or replace function public.wm_collectifs() returns jsonb language sql stable security definer set search_path to 'public' as $$ select public.wm_collectifs_vue(public.wm_joueur()) $$;

create or replace function public.wm_collectif_creer(p_nom text, p_devise text default '') returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); v_nom text := regexp_replace(trim(coalesce(p_nom, '')), '\s+', ' ', 'g'); v_dev text := left(regexp_replace(trim(coalesce(p_devise, '')), '\s+', ' ', 'g'), 80); v_id uuid; l record;
begin
  if char_length(v_nom) < 3 or char_length(v_nom) > 24 then raise exception 'Le nom du collectif doit faire entre 3 et 24 caractères.'; end if;
  if v_nom ~ '[<>]' or v_dev ~ '[<>]' or v_nom ~* 'https?:|www\.' or v_dev ~* 'https?:|www\.' then raise exception 'Pas de lien ni de balise.'; end if;
  select * into l from public.wm_labels where user_id = v_uid for update;
  if exists (select 1 from public.wm_collectifs_membres where user_id = v_uid) then raise exception 'Tu fais déjà partie d''un collectif.'; end if;
  if exists (select 1 from public.wm_collectifs where lower(nom) = lower(v_nom)) then raise exception 'Ce nom est déjà pris.'; end if;
  insert into public.wm_collectifs (nom, devise, logo) values (v_nom, v_dev, l.logo) returning id into v_id;
  insert into public.wm_collectifs_membres (user_id, collectif_id, role) values (v_uid, v_id, 'fondateur');
  insert into public.wm_collectifs_mur (collectif_id, genre, texte) values (v_id, 'info', l.nom || ' fonde le collectif.');
  perform public.wm_actu('label', l.nom || ' fonde le collectif « ' || v_nom || ' ».', v_uid);
  return public.wm_collectifs_vue(v_uid);
end $$;
create or replace function public.wm_collectif_rejoindre(p_id uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); c record; v_nom text;
begin
  select * into c from public.wm_collectifs where id = p_id for update; if not found then raise exception 'Ce collectif n''existe plus.'; end if;
  if exists (select 1 from public.wm_collectifs_membres where user_id = v_uid) then raise exception 'Tu fais déjà partie d''un collectif.'; end if;
  if not c.ouvert then raise exception 'Ce collectif est fermé.'; end if;
  if (select count(*) from public.wm_collectifs_membres where collectif_id = p_id) >= public.wm_collectif_places() then raise exception 'Ce collectif est complet.'; end if;
  insert into public.wm_collectifs_membres (user_id, collectif_id) values (v_uid, p_id); select nom into v_nom from public.wm_labels where user_id = v_uid;
  insert into public.wm_collectifs_mur (collectif_id, genre, texte) values (p_id, 'info', v_nom || ' rejoint le collectif.');
  return public.wm_collectifs_vue(v_uid);
end $$;
-- Partir (sans argument) ou écarter un membre (fondateur). Le plus ancien reprend un collectif sans fondateur ; un collectif vide disparaît.
create or replace function public.wm_collectif_quitter(p_joueur uuid default null) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); v_qui uuid := coalesce(p_joueur, v_uid); m record; v_nom text;
begin
  select * into m from public.wm_collectifs_membres where user_id = v_uid; if not found then raise exception 'Tu n''es dans aucun collectif.'; end if;
  perform 1 from public.wm_collectifs where id = m.collectif_id for update;
  if v_qui <> v_uid then
    if m.role <> 'fondateur' then raise exception 'Seul le fondateur peut écarter un membre.'; end if;
    if not exists (select 1 from public.wm_collectifs_membres where user_id = v_qui and collectif_id = m.collectif_id) then raise exception 'Ce label n''est pas dans ton collectif.'; end if;
  end if;
  delete from public.wm_collectifs_membres where user_id = v_qui and collectif_id = m.collectif_id; select nom into v_nom from public.wm_labels where user_id = v_qui;
  if not exists (select 1 from public.wm_collectifs_membres where collectif_id = m.collectif_id) then delete from public.wm_collectifs where id = m.collectif_id;
  else
    insert into public.wm_collectifs_mur (collectif_id, genre, texte) values (m.collectif_id, 'info', coalesce(v_nom, 'Un label') || ' quitte le collectif.');
    if not exists (select 1 from public.wm_collectifs_membres where collectif_id = m.collectif_id and role = 'fondateur') then
      update public.wm_collectifs_membres set role = 'fondateur' where user_id = (select user_id from public.wm_collectifs_membres where collectif_id = m.collectif_id order by rejoint_le limit 1);
    end if;
  end if;
  return public.wm_collectifs_vue(v_uid);
end $$;
create or replace function public.wm_collectif_regler(p_devise text, p_ouvert boolean) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); v_dev text := left(regexp_replace(trim(coalesce(p_devise, '')), '\s+', ' ', 'g'), 80); l record;
begin
  if v_dev ~ '[<>]' or v_dev ~* 'https?:|www\.' then raise exception 'Pas de lien ni de balise.'; end if; select * into l from public.wm_labels where user_id = v_uid;
  update public.wm_collectifs c set devise = v_dev, ouvert = coalesce(p_ouvert, true), logo = l.logo from public.wm_collectifs_membres m where m.user_id = v_uid and m.role = 'fondateur' and c.id = m.collectif_id;
  if not found then raise exception 'Seul le fondateur règle le collectif.'; end if; return public.wm_collectifs_vue(v_uid);
end $$;
create or replace function public.wm_collectif_ecrire(p_texte text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); v_t text := regexp_replace(trim(coalesce(p_texte, '')), '\s+', ' ', 'g'); v_c uuid;
begin
  select collectif_id into v_c from public.wm_collectifs_membres where user_id = v_uid for update; if not found then raise exception 'Tu n''es dans aucun collectif.'; end if;
  if char_length(v_t) < 1 or char_length(v_t) > 240 then raise exception 'Entre 1 et 240 caractères.'; end if;
  if v_t ~* 'https?:|www\.|[<>]' then raise exception 'Pas de lien ni de balise sur le mur.'; end if;
  if exists (select 1 from public.wm_collectifs_mur where user_id = v_uid and le > now() - interval '2 seconds') then raise exception 'Doucement : un message à la fois.'; end if;
  if (select count(*) from public.wm_collectifs_mur where user_id = v_uid and le > now() - interval '10 minutes') >= 30 then raise exception 'Trop de messages d''affilée. Reviens dans quelques minutes.'; end if;
  insert into public.wm_collectifs_mur (collectif_id, user_id, texte) values (v_c, v_uid, v_t);
  return public.wm_collectifs_vue(v_uid);
end $$;
-- Effacer un message : le sien, ou n'importe lequel quand on est fondateur
create or replace function public.wm_collectif_effacer(p_id bigint) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); m record;
begin
  select * into m from public.wm_collectifs_membres where user_id = v_uid; if not found then raise exception 'Tu n''es dans aucun collectif.'; end if;
  delete from public.wm_collectifs_mur where id = p_id and collectif_id = m.collectif_id and genre = 'mot' and (user_id = v_uid or m.role = 'fondateur');
  if not found then raise exception 'Ce message ne peut pas être effacé.'; end if; return public.wm_collectifs_vue(v_uid);
end $$;
-- Le coup de main : trois par jour, un par label. Les artistes de l'autre reprennent des forces, et chacun y gagne.
create or replace function public.wm_collectif_aider(p_joueur uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); m record; v_j date := (now() at time zone 'Europe/Paris')::date; v_nom text; l record;
begin
  if p_joueur = v_uid then raise exception 'Un coup de main, c''est pour les autres.'; end if;
  select * into m from public.wm_collectifs_membres where user_id = v_uid for update; if not found then raise exception 'Tu n''es dans aucun collectif.'; end if;
  if not exists (select 1 from public.wm_collectifs_membres where user_id = p_joueur and collectif_id = m.collectif_id) then raise exception 'Ce label n''est pas dans ton collectif.'; end if;
  if (select count(*) from public.wm_collectifs_aides where de = v_uid and jour = v_j) >= 3 then raise exception 'Tes trois coups de main du jour sont donnés.'; end if;
  insert into public.wm_collectifs_aides (de, pour, jour, collectif_id) values (v_uid, p_joueur, v_j, m.collectif_id) on conflict do nothing; if not found then raise exception 'Tu as déjà aidé ce label aujourd''hui.'; end if;
  update public.wm_contrats set forme = least(100, forme + 8), moral = least(100, moral + 4) where user_id = p_joueur and actif;
  select * into l from public.wm_labels where user_id = v_uid; select nom into v_nom from public.wm_labels where user_id = p_joueur;
  perform public.wm_payer(v_uid, 'defis', 'Coup de main à ' || v_nom, 500 * l.studio * l.studio * l.studio);
  perform public.wm_message_ajouter(p_joueur, 'Ton collectif', 'Coup de main de ' || l.nom, 'Ses équipes sont passées au studio : tous tes artistes reprennent 8 points de forme et 4 de moral.');
  insert into public.wm_collectifs_mur (collectif_id, genre, texte) values (m.collectif_id, 'info', l.nom || ' donne un coup de main à ' || v_nom || '.');
  return public.wm_collectifs_vue(v_uid);
end $$;
create or replace function public.wm_collectif_palier(p_palier integer) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); m record; w record; l record; v_a bigint;
begin
  if p_palier is null or p_palier not between 1 and 5 then raise exception 'Palier inconnu.'; end if;
  select * into m from public.wm_collectifs_membres where user_id = v_uid for update; if not found then raise exception 'Tu n''es dans aucun collectif.'; end if;
  select * into w from public.wm_monde; select * into l from public.wm_labels where user_id = v_uid;
  if public.wm_collectif_total(m.collectif_id) < public.wm_collectif_but(p_palier) then raise exception 'Ce palier n''est pas encore atteint.'; end if;
  if public.wm_collectif_apport(v_uid, greatest(w.debut_le, m.rejoint_le), now()) < 10 then raise exception 'Apporte au moins 10 points au collectif pour toucher sa récompense.'; end if;
  insert into public.wm_collectifs_paliers (user_id, saison, palier) values (v_uid, w.saison, p_palier) on conflict do nothing; if not found then raise exception 'Récompense déjà prise.'; end if;
  v_a := 1500::bigint * l.studio * l.studio * l.studio * (array[2, 4, 8, 14, 24])[p_palier];
  perform public.wm_payer(v_uid, 'defis', 'Collectif : palier ' || p_palier, v_a); perform public.wm_notoriete_gagner(v_uid, p_palier);
  return public.wm_collectifs_vue(v_uid) || jsonb_build_object('gain', v_a);
end $$;
-- Fin de saison : ce qui n'a pas été réclamé est versé, et le classement des collectifs est annoncé
create or replace function public.wm_collectifs_clore(p_saison integer, p_t0 timestamptz, p_t1 timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare c record; m record; v_p integer; v_somme bigint; v_nb integer; v_a bigint; v_rang integer := 0;
begin
  for c in select k.id, k.nom, (select coalesce(sum(public.wm_collectif_apport(q.user_id, greatest(p_t0, q.rejoint_le), p_t1)), 0)::int from public.wm_collectifs_membres q where q.collectif_id = k.id) pts from public.wm_collectifs k order by 3 desc, k.fonde_le loop
    v_rang := v_rang + 1; if c.pts <= 0 then continue; end if;
    if v_rang = 1 then perform public.wm_actu('label', 'Le collectif « ' || c.nom || ' » termine la saison ' || p_saison || ' en tête, avec ' || c.pts || ' points.'); end if;
    for m in select q.user_id, l.studio, public.wm_collectif_apport(q.user_id, greatest(p_t0, q.rejoint_le), p_t1) apport from public.wm_collectifs_membres q join public.wm_labels l on l.user_id = q.user_id where q.collectif_id = c.id loop
      v_somme := 0; v_nb := 0;
      if m.apport >= 10 then
        for v_p in 1..5 loop
          exit when c.pts < public.wm_collectif_but(v_p); insert into public.wm_collectifs_paliers (user_id, saison, palier) values (m.user_id, p_saison, v_p) on conflict do nothing;
          if found then v_a := 1500::bigint * m.studio * m.studio * m.studio * (array[2, 4, 8, 14, 24])[v_p]; v_somme := v_somme + v_a; v_nb := v_nb + 1; perform public.wm_notoriete_gagner(m.user_id, v_p); end if;
        end loop;
      end if;
      if v_somme > 0 then perform public.wm_payer(m.user_id, 'defis', 'Collectif : paliers de la saison ' || p_saison, v_somme); end if;
      perform public.wm_message_ajouter(m.user_id, 'Ton collectif', c.nom || ' finit ' || v_rang || case when v_rang = 1 then 'er' else 'e' end || ' de la saison', c.pts || ' points à vous tous, dont ' || m.apport || ' de toi.' || case when v_nb > 0 then ' ' || v_nb || case when v_nb > 1 then ' paliers t''ont été versés : ' else ' palier t''a été versé : ' end || v_somme || ' €.' else '' end || ' Les compteurs repartent à zéro.');
    end loop;
  end loop;
end $$;

-- 16 octies. Les partenaires : une marque par saison, avec ses conditions. Du sûr, ou un pari sur ce qu'on fait le mieux ─────
create table if not exists public.wm_partenaires (
  user_id uuid not null references auth.users(id) on delete cascade, saison integer not null, code text not null, base bigint not null, signature bigint not null,
  signe_le timestamptz not null default now(), verse bigint not null default 0, clos boolean not null default false, primary key (user_id, saison)
);
alter table public.wm_partenaires enable row level security;
revoke all on public.wm_partenaires from anon, authenticated;
-- cle et fois : multiples de la base (qui suit le niveau des locaux) ; maxi : nombre de fois payées
create or replace function public.wm_partenaires_def() returns table(code text, marque text, metier text, couleur text, condition text, cle numeric, fois numeric, maxi integer) language sql immutable set search_path to 'public' as $$
  values ('sur', 'Assurances Belvédère', 'Assurance', '7A8CA8', 'Aucune condition : tout est versé à la signature.', 11, 0, 0),
         ('podium', 'Banque Horizon', 'Banque', '3F7DE0', 'Prime si tu finis la saison sur le podium.', 3, 24, 1),
         ('scene', 'Volt Zéro', 'Boisson', '35B36B', 'Prime par concert noté 6 ou plus.', 2, 1, 22),
         ('tubes', 'Casques Boréal', 'Audio', '9A6BE0', 'Prime par titre entré dans le Top 50.', 2, 5, 5),
         ('studio', 'Micros Sillage', 'Matériel de studio', 'E08A3C', 'Prime par sortie notée 70 ou plus.', 2, 1.5, 15),
         ('battle', 'Rafale Sneakers', 'Mode', 'E0506B', 'Prime par battle gagnée.', 2, 0.9, 25) $$;
create or replace function public.wm_partenaire_compte(p_uid uuid, p_code text, p_t0 timestamptz, p_t1 timestamptz, p_saison integer) returns integer language sql stable security definer set search_path to 'public' as $$
  select case p_code
    when 'podium' then (select count(*) from public.wm_ligue where user_id = p_uid and saison = p_saison and points > 0 and (rang_final <= 3 or rang_final is null and public.wm_mon_rang(p_uid) <= 3))
    when 'scene' then (select count(*) from public.wm_concerts where user_id = p_uid and etat = 'fini' and note >= 6 and fin_le > p_t0 and fin_le <= p_t1)
    when 'tubes' then (select count(*) from public.wm_projets where user_id = p_uid and etat = 'sorti' and meilleur_rang <= 50 and sortie_le > p_t0 and sortie_le <= p_t1)
    when 'studio' then (select count(*) from public.wm_projets where user_id = p_uid and etat = 'sorti' and qualite >= 70 and sortie_le > p_t0 and sortie_le <= p_t1)
    when 'battle' then (select count(*) from public.wm_battles where a_user = p_uid and gagne and le > p_t0 and le <= p_t1) else 0 end::int $$;
create or replace function public.wm_partenaires_vue(p_uid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare w record; p record; d record; v_s integer; v_b bigint; v_part numeric; v_n integer;
begin
  select * into w from public.wm_monde; select studio into v_s from public.wm_labels where user_id = p_uid; v_b := 1500::bigint * v_s * v_s * v_s; v_part := (8 - w.journee) / 7.0;
  select * into p from public.wm_partenaires where user_id = p_uid and saison = w.saison;
  if found then
    select * into d from public.wm_partenaires_def() q where q.code = p.code; v_n := least(d.maxi, public.wm_partenaire_compte(p_uid, p.code, p.signe_le, now(), w.saison));
    return jsonb_build_object('signe', true, 'saison', w.saison, 'fin_s', greatest(0, round(extract(epoch from (w.cloture_le + (7 - w.journee) * interval '1 day' - now())))),
      'actuel', jsonb_build_object('code', d.code, 'marque', d.marque, 'metier', d.metier, 'couleur', d.couleur, 'condition', d.condition, 'signature', p.signature, 'prime', round(p.base * d.fois), 'maxi', d.maxi, 'valeur', v_n, 'gagne', round(p.base * d.fois) * v_n),
      'passes', public.wm_partenaires_passes(p_uid));
  end if;
  return jsonb_build_object('signe', false, 'saison', w.saison, 'fin_s', greatest(0, round(extract(epoch from (w.cloture_le + (7 - w.journee) * interval '1 day' - now())))),
    'offres', (select jsonb_agg(jsonb_build_object('code', q.code, 'marque', q.marque, 'metier', q.metier, 'couleur', q.couleur, 'condition', q.condition, 'signature', round(v_b * q.cle * v_part), 'prime', round(v_b * q.fois), 'maxi', q.maxi) order by q.code <> 'sur', q.marque)
      from (select x.* from public.wm_partenaires_def() x order by x.code <> 'sur', public.wm_alea(p_uid::text || w.saison::text || x.code) limit 4) q),
    'passes', public.wm_partenaires_passes(p_uid));
end $$;
create or replace function public.wm_partenaires_passes(p_uid uuid) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(jsonb_build_object('saison', p.saison, 'marque', d.marque, 'couleur', d.couleur, 'total', p.signature + p.verse) order by p.saison desc), '[]'::jsonb)
  from (select * from public.wm_partenaires where user_id = p_uid and clos order by saison desc limit 10) p join public.wm_partenaires_def() d on d.code = p.code $$;
create or replace function public.wm_partenaires() returns jsonb language sql stable security definer set search_path to 'public' as $$ select public.wm_partenaires_vue(public.wm_joueur()) $$;
create or replace function public.wm_partenaire_signer(p_code text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); v jsonb; o jsonb; w record; v_s integer;
begin
  select studio into v_s from public.wm_labels where user_id = v_uid for update; select * into w from public.wm_monde; v := public.wm_partenaires_vue(v_uid);
  if (v ->> 'signe')::boolean then raise exception 'Tu as déjà un partenaire pour cette saison.'; end if;
  select e into o from jsonb_array_elements(v -> 'offres') e where e ->> 'code' = p_code; if o is null then raise exception 'Cette marque ne t''a rien proposé.'; end if;
  insert into public.wm_partenaires (user_id, saison, code, base, signature) values (v_uid, w.saison, p_code, 1500::bigint * v_s * v_s * v_s, (o ->> 'signature')::bigint);
  perform public.wm_payer(v_uid, 'partenaires', 'Signature : ' || (o ->> 'marque'), (o ->> 'signature')::bigint);
  return public.wm_partenaires_vue(v_uid);
end $$;
-- Fin de saison : la marque règle ce qu'elle doit (appelée une fois les rangs définitifs)
create or replace function public.wm_partenaires_clore(p_saison integer, p_t1 timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare p record; v_n integer; v_a bigint;
begin
  for p in select x.*, d.marque, d.fois, d.maxi from public.wm_partenaires x join public.wm_partenaires_def() d on d.code = x.code where x.saison <= p_saison and not x.clos for update of x loop
    v_n := least(p.maxi, public.wm_partenaire_compte(p.user_id, p.code, p.signe_le, p_t1, p.saison)); v_a := round(p.base * p.fois) * v_n;
    update public.wm_partenaires set clos = true, verse = v_a where user_id = p.user_id and saison = p.saison;
    if v_a > 0 then perform public.wm_payer(p.user_id, 'partenaires', p.marque || ' : primes de la saison ' || p.saison, v_a); end if;
    if p.maxi > 0 then perform public.wm_message_ajouter(p.user_id, p.marque, case when v_a > 0 then 'Merci pour cette saison' else 'Une saison décevante' end, case when v_a > 0 then 'Objectif atteint ' || v_n || ' fois. Nous te versons ' || v_a || ' € de primes.' else 'Notre objectif n''a pas été atteint : pas de prime cette fois.' end || ' De nouvelles marques t''attendent dans tes finances.'); end if;
  end loop;
end $$;
-- 15 quinquies. Les records : ceux du label, et le record mondial (tous les joueurs) à battre ────────
create or replace function public.wm_records() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur();
begin
  return jsonb_build_object('records', (select jsonb_agg(jsonb_build_object('code', d.code, 'nom', d.nom, 'unite', d.unite,
      'valeur', coalesce(m.v, 0), 'detail', coalesce(m.detail, ''), 'artiste', m.artist_id, 'monde', coalesce(w.v, 0), 'label', coalesce(w.label, ''), 'joueur', w.user_id, 'moi', coalesce(w.user_id = v_uid, false)) order by d.ord)
    from (values (1, 'public', 'Plus grande foule', 'nb'), (2, 'scene', 'Meilleur concert', 'note'), (3, 'recette', 'Meilleure recette de concert', 'eur'), (4, 'qualite', 'Sortie la mieux notée', 'cent'), (5, 'ventes', 'Plus grosses ventes', 'eur'), (6, 'vente', 'Plus gros transfert vendu', 'eur')) d(ord, code, nom, unite)
    left join lateral (select * from public.wm_records_de(d.code, v_uid)) m on true
    left join lateral (select r.*, l.nom label from public.wm_records_de(d.code, null) r join public.wm_labels l on l.user_id = r.user_id) w on true));
end $$;
-- La meilleure marque d'un joueur pour un record, ou de tous si aucun joueur n'est donné.
create or replace function public.wm_records_de(p_code text, p_uid uuid) returns table(v numeric, detail text, artist_id uuid, user_id uuid) language plpgsql stable security definer set search_path to 'public' as $$
begin
  if p_code in ('public', 'scene', 'recette') then
    return query select x.v, p.nom || ' — ' || s.nom, x.a, x.u from (
        select case p_code when 'public' then c.public::numeric when 'scene' then c.note else (c.billetterie + c.merch)::numeric end v, c.artist_id a, c.user_id u, c.salle sa, c.fin_le f
        from public.wm_concerts c where c.etat = 'fini' and (p_uid is null or c.user_id = p_uid)) x
      join public.wm_profils p on p.artist_id = x.a join public.wm_salles() s on s.code = x.sa where x.v > 0 order by x.v desc, x.f limit 1;
  elsif p_code in ('qualite', 'ventes') then
    return query select x.v, '« ' || x.t || ' » — ' || p.nom, x.a, x.u from (
        select case p_code when 'qualite' then pr.qualite::numeric else pr.ventes_total::numeric end v, pr.titre t, pr.artist_id a, pr.user_id u, pr.cree_le f
        from public.wm_projets pr where pr.etat = 'sorti' and (p_uid is null or pr.user_id = p_uid)) x
      join public.wm_profils p on p.artist_id = x.a where x.v > 0 order by x.v desc, x.f limit 1;
  else
    return query select o.montant::numeric, p.nom || ' — ' || coalesce(l.nom, r.nom, 'un autre label'), o.artist_id, o.vendeur from public.wm_offres o join public.wm_profils p on p.artist_id = o.artist_id
      left join public.wm_labels l on l.user_id = o.acheteur left join public.wm_rivaux r on r.id = o.rival_id
      where o.etat = 'acceptee' and o.vendeur is not null and (p_uid is null or o.vendeur = p_uid) order by o.montant desc, o.clos_le limit 1;
  end if;
end $$;

-- 16 decies. Les entretiens : parler à un artiste. Sa réaction dépend de son caractère et de ce qui vient de se passer ─────
create table if not exists public.wm_entretiens (
  user_id uuid not null references auth.users(id) on delete cascade, artist_id uuid not null, ton text not null, le timestamptz not null default now(), primary key (user_id, artist_id)
);
alter table public.wm_entretiens enable row level security;
revoke all on public.wm_entretiens from anon, authenticated;
create or replace function public.wm_entretien_s(p_uid uuid, p_artiste uuid) returns integer language sql stable security definer set search_path to 'public' as $$
  select coalesce((select greatest(0, round(extract(epoch from (le + interval '6 hours' - now())))) from public.wm_entretiens where user_id = p_uid and artist_id = p_artiste), 0)::int $$;
create or replace function public.wm_entretien(p_id uuid, p_ton text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); c record; a jsonb; v_q integer; v_n numeric; v_bon boolean; v_rate boolean; v_m integer := 0; v_f integer := 0; v_h integer := 0; v_t text; v_div integer; v_rang integer;
begin
  perform public.wm_regler(v_uid);
  select ct.*, p.nom, p.attrs, p.niveau into c from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.artist_id = p_id and ct.actif for update of ct;
  if not found then raise exception 'Cet artiste ne travaille pas avec toi.'; end if;
  if p_ton is null or p_ton not in ('feliciter', 'encourager', 'recadrer', 'avenir') then raise exception 'Choisis un sujet de discussion.'; end if;
  if public.wm_entretien_s(v_uid, p_id) > 0 then raise exception 'Vous vous êtes parlé il y a peu. Laisse passer quelques heures.'; end if;
  a := public.wm_attrs_effectifs(c.attrs, c.progres);
  select qualite into v_q from public.wm_projets where user_id = v_uid and artist_id = p_id and etat = 'sorti' and sortie_le > now() - interval '2 days' order by sortie_le desc limit 1;
  select note into v_n from public.wm_concerts where user_id = v_uid and artist_id = p_id and etat = 'fini' and fin_le > now() - interval '2 days' order by fin_le desc limit 1;
  v_bon := coalesce(v_q >= greatest(50, least(75, c.niveau + 8)), false) or coalesce(v_n >= 7, false);
  v_rate := not v_bon and (coalesce(v_q < greatest(38, least(60, c.niveau)), false) or coalesce(v_n < 5, false));
  select division into v_div from public.wm_labels where user_id = v_uid; v_rang := public.wm_mon_rang(v_uid);
  case p_ton
    when 'feliciter' then
      if v_bon then v_m := 9; v_h := 1; v_t := '« Merci, ça fait plaisir que tu l''aies remarqué. On remet ça quand tu veux. »';
      elsif (a ->> 'professionnalisme')::int >= 13 then v_m := -2; v_t := '« C''est gentil, mais on sait tous les deux que ce n''était pas mon meilleur travail. »';
      else v_m := 2; v_t := '« Ah, merci. Je ne m''y attendais pas vraiment. »'; end if;
    when 'encourager' then
      if v_rate or c.moral < 55 then v_m := case when (a ->> 'sang_froid')::int <= 9 then 10 else 7 end; v_f := 3; v_t := '« J''avais besoin d''entendre ça. Je repars au travail l''esprit plus léger. »';
      elsif c.forme < 55 then v_m := 3; v_f := 6; v_t := '« Tu as raison, je vais souffler un peu et revenir plus fort. »';
      else v_m := 2; v_t := '« Tout va bien de mon côté, mais merci d''être là. »'; end if;
    when 'recadrer' then
      if v_rate and (a ->> 'determination')::int + (a ->> 'professionnalisme')::int >= 18 then v_m := -1; v_f := 12; v_t := '« Tu as raison. Je sais que je peux faire mieux, et je vais te le montrer. »';
      elsif v_rate then v_m := -7; v_f := 5; v_t := '« Message reçu… Tu aurais pu le dire autrement. »';
      elsif v_bon then v_m := -12; v_t := '« Après ce que je viens de réussir ? Je ne comprends pas. »';
      else v_m := -5; v_f := 3; v_t := '« Je fais déjà ce qu''il faut, tu sais. »'; end if;
    else
      if (a ->> 'ambition')::int >= 11 and (v_div <= 3 or v_rang <= 3) then v_m := 9; v_f := 2; v_t := '« Le label grandit et j''en fais partie. Je veux être là quand on sera tout en haut. »';
      elsif (a ->> 'ambition')::int >= 11 then v_m := -4; v_t := '« De belles paroles. J''attends surtout de nous voir grimper au classement. »';
      else v_m := 5; v_t := '« Je me sens bien ici. Savoir où l''on va, ça me suffit. »'; end if;
  end case;
  update public.wm_contrats set moral = greatest(5, least(100, moral + v_m)), forme = greatest(20, least(100, forme + v_f)), hype = greatest(0, least(100, hype + v_h)) where id = c.id;
  insert into public.wm_entretiens (user_id, artist_id, ton) values (v_uid, p_id, p_ton) on conflict (user_id, artist_id) do update set ton = excluded.ton, le = now();
  return jsonb_build_object('texte', v_t, 'bien', v_m >= 0 or v_f >= 10, 'm', v_m, 'f', v_f, 'h', v_h, 'moral', round(greatest(5, least(100, c.moral + v_m))), 'forme', round(greatest(20, least(100, c.forme + v_f))));
end $$;

-- 16 undecies. L'ambition : annoncer son objectif de saison, avec une prime à la clé et sa réputation en jeu ─────
create table if not exists public.wm_ambitions (
  user_id uuid not null references auth.users(id) on delete cascade, saison integer not null, code text not null, base bigint not null, le timestamptz not null default now(), reussie boolean, primary key (user_id, saison)
);
alter table public.wm_ambitions enable row level security;
revoke all on public.wm_ambitions from anon, authenticated;
create or replace function public.wm_ambitions_def() returns table(code text, nom text, detail text, rang integer, fois integer, gain integer, perte integer) language sql immutable set search_path to 'public' as $$
  values ('moitie', 'Finir dans les cinq premiers', 'Une saison solide, sans pression.', 5, 3, 1, 0),
         ('podium', 'Monter sur le podium', 'Le public t''attend au tournant.', 3, 9, 3, 2),
         ('titre', 'Gagner le championnat', 'Tout ou rien.', 1, 24, 6, 5) $$;
create or replace function public.wm_ambition_vue(p_uid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare w record; x record; d record; v_s integer; v_b bigint; v_r integer := public.wm_mon_rang(p_uid);
begin
  select * into w from public.wm_monde; select division into v_s from public.wm_labels where user_id = p_uid; v_b := round(public.wm_recompense(coalesce(v_s, 5), 1) / 12.0);
  select * into x from public.wm_ambitions where user_id = p_uid and saison = w.saison;
  if found then
    select * into d from public.wm_ambitions_def() q where q.code = x.code;
    return jsonb_build_object('choisie', true, 'code', d.code, 'nom', d.nom, 'rang', d.rang, 'mon_rang', v_r, 'prime', x.base * d.fois, 'gain', d.gain, 'perte', d.perte);
  end if;
  return jsonb_build_object('choisie', false, 'ouverte', w.journee <= 3, 'mon_rang', v_r,
    'offres', case when w.journee <= 3 then (select jsonb_agg(jsonb_build_object('code', q.code, 'nom', q.nom, 'detail', q.detail, 'rang', q.rang, 'prime', v_b * q.fois, 'gain', q.gain, 'perte', q.perte) order by q.fois) from public.wm_ambitions_def() q) end);
end $$;
create or replace function public.wm_ambition() returns jsonb language sql stable security definer set search_path to 'public' as $$ select public.wm_ambition_vue(public.wm_joueur()) $$;
create or replace function public.wm_ambition_choisir(p_code text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); w record; v_s integer;
begin
  select division into v_s from public.wm_labels where user_id = v_uid for update; select * into w from public.wm_monde;
  if not exists (select 1 from public.wm_ambitions_def() where code = p_code) then raise exception 'Cette ambition n''existe pas.'; end if;
  if w.journee > 3 then raise exception 'L''ambition s''annonce pendant les trois premières journées.'; end if;
  if exists (select 1 from public.wm_ambitions where user_id = v_uid and saison = w.saison) then raise exception 'Ton ambition est déjà annoncée pour cette saison.'; end if;
  insert into public.wm_ambitions (user_id, saison, code, base) values (v_uid, w.saison, p_code, round(public.wm_recompense(coalesce(v_s, 5), 1) / 12.0));
  return public.wm_ambition_vue(v_uid);
end $$;
-- Fin de saison : on tient les comptes (appelée une fois les rangs définitifs)
create or replace function public.wm_ambitions_clore(p_saison integer) returns void language plpgsql security definer set search_path to 'public' as $$
declare x record; v_ok boolean;
begin
  for x in select a.*, d.nom, d.rang, d.fois, d.gain, d.perte, l.rang_final, coalesce(l.points, 0) pts from public.wm_ambitions a join public.wm_ambitions_def() d on d.code = a.code left join public.wm_ligue l on l.user_id = a.user_id and l.saison = a.saison where a.saison <= p_saison and a.reussie is null for update of a loop
    v_ok := coalesce(x.rang_final <= x.rang, false) and x.pts > 0;
    update public.wm_ambitions set reussie = v_ok where user_id = x.user_id and saison = x.saison;
    update public.wm_labels set notoriete = greatest(0, notoriete + case when v_ok then x.gain else -x.perte end) where user_id = x.user_id;
    if v_ok then perform public.wm_payer(x.user_id, 'championnat', 'Ambition tenue : ' || x.nom, x.base * x.fois); end if;
    perform public.wm_message_ajouter(x.user_id, 'Conseil du label', case when v_ok then 'Pari tenu' else 'Objectif manqué' end,
      case when v_ok then 'Tu avais annoncé : « ' || x.nom || ' ». C''est fait. Prime : ' || (x.base * x.fois) || ' €, réputation +' || x.gain || '.'
      else 'Tu avais annoncé : « ' || x.nom || ' ». Ce n''est pas pour cette fois.' || case when x.perte > 0 then ' Ta réputation perd ' || x.perte || '.' else '' end || ' La nouvelle saison commence : fixe un nouvel objectif.' end);
  end loop;
end $$;
-- 16 undecies. La conférence de presse : une par journée, trois questions tirées de la situation réelle du label ─────────────
create table if not exists public.wm_conferences (
  user_id uuid not null references auth.users(id) on delete cascade, saison integer not null, journee integer not null, media integer not null,
  questions jsonb not null, points jsonb not null default '[]', le timestamptz not null default now(), primary key (user_id, saison, journee)
);
alter table public.wm_conferences enable row level security;
revoke all on public.wm_conferences from anon, authenticated;
create or replace function public.wm_medias_def() returns table(id integer, nom text, detail text, aime text) language sql immutable set search_path to 'public' as $$ values
  (0, 'Le Quotidien des Ondes', 'Un journal exigeant. On y respecte les réponses directes.', 'franc'),
  (1, 'Radio Méridien', 'Une matinale grand public. On y aime la simplicité.', 'modeste'),
  (2, 'Backstage Hebdo', 'Un magazine à sensation. On y guette la petite phrase.', 'piquant'),
  (3, 'La Revue du Sillon', 'Un mensuel de passionnés. On y déteste la langue de bois.', 'franc'),
  (4, 'Télé Corniche', 'Une chaîne locale chaleureuse. On y préfère les gens accessibles.', 'modeste'),
  (5, 'Refrain Choc', 'Un site qui vit du buzz. On y attend du répondant.', 'piquant') $$;
-- Chaque question a une réponse par ton, et un ton qui passe mal quel que soit le média.
create or replace function public.wm_presse_def() returns table(code text, question text, franc text, modeste text, piquant text, piege text) language sql immutable set search_path to 'public' as $$ values
  ('haut', '{label} est {rang} de {division}. Vous vous voyez déjà en haut ?', 'Oui. On a travaillé pour ça et on compte y rester.', 'Rien n''est joué, il reste des journées et de beaux labels derrière nous.', 'Demandez plutôt aux autres s''ils nous voient encore.', ''),
  ('milieu', 'Une {rang} place : est-ce suffisant pour un label comme le vôtre ?', 'Non. On vise plus haut et on sait ce qui nous manque.', 'C''est honnête. On avance à notre rythme.', 'Regardez bien le classement, il va changer très vite.', ''),
  ('bas', '{label} est {rang}. Faut-il s''inquiéter ?', 'La situation est difficile. J''en prends la responsabilité.', 'On apprend. Le public nous soutient et ça compte.', 'Ceux qui nous enterrent vont devoir ranger leurs pelles.', 'piquant'),
  ('duel', 'Le duel du jour vous oppose à {adv}. Comment l''abordez-vous ?', 'Pour le gagner. Un duel, ça ne se prépare pas autrement.', 'Avec respect : c''est un label qui travaille bien.', 'J''ai déjà réservé la table pour fêter ça.', ''),
  ('rival', '{rival} vous devance de {ecart}. Un mot pour eux ?', 'Ils font du bon travail. À nous d''en faire un meilleur.', 'Bravo à eux, on suit leur parcours avec respect.', 'Qu''ils profitent de la vue, on arrive.', ''),
  ('sortie_bien', '« {titre} » de {artiste} est salué par la critique. Votre secret ?', 'Du temps, des moyens et une vraie exigence en studio.', 'Tout le mérite revient à {artiste} et à l''équipe.', 'Le secret ? Avoir de meilleures oreilles que la concurrence.', 'piquant'),
  ('sortie_mal', '« {titre} » de {artiste} a reçu un accueil mitigé. Que s''est-il passé ?', 'On l''a sorti trop vite. On ne refera pas la même erreur.', 'Tout le monde n''a pas aimé, et on l''entend.', 'La critique s''est déjà trompée, elle a l''habitude.', 'piquant'),
  ('concert_bien', 'On parle encore du concert de {artiste} à {lieu}. Vous y étiez ?', 'Bien sûr. C''est exactement le niveau que j''attends sur scène.', 'Au fond de la salle, et j''ai chanté avec tout le monde.', 'Ceux qui n''y étaient pas font déjà semblant d''y avoir été.', ''),
  ('concert_mal', 'La soirée de {artiste} à {lieu} n''a pas convaincu. Un regret ?', 'Oui. La préparation n''était pas au niveau.', 'On remercie surtout les gens qui se sont déplacés.', 'La sonorisation, peut-être. Ou les journalistes.', 'piquant'),
  ('ambition', 'Votre objectif annoncé : « {ambition} ». Toujours d''actualité ?', 'Plus que jamais. Un objectif, ça se tient.', 'On fera de notre mieux, le reste ne dépend pas que de nous.', 'On me reparlera de cette question à la fin de la saison.', 'modeste'),
  ('moral', 'On dit l''ambiance tendue autour de {artiste}. Est-ce vrai ?', 'Il y a eu des désaccords. On se parle, et ça avance.', 'Chacun a ses hauts et ses bas, on s''épaule.', 'Vos sources écoutent aux mauvaises portes.', 'franc'),
  ('metier', 'Qu''est-ce qui fait un bon label, selon vous ?', 'Des choix clairs, même quand ils déplaisent.', 'Des gens qui s''écoutent, tout simplement.', 'Un patron qui répond aux conférences de presse.', ''),
  ('stream', 'Les plateformes ont-elles tué l''album ?', 'Non. Un mauvais album se tue très bien tout seul.', 'Chacun écoute comme il veut, et c''est tant mieux.', 'L''album va bien. Ce sont les playlists qui sentent le renfermé.', ''),
  ('jeunes', 'Que cherchez-vous chez un jeune talent ?', 'Du caractère. La technique, ça s''apprend.', 'Une sincérité qui me touche, je n''ai pas de recette.', 'Quelqu''un que les autres labels regretteront.', ''),
  ('argent', 'La musique est-elle devenue une affaire d''argent ?', 'Il en faut pour créer. Le nier serait mentir.', 'Pour nous, ça commence toujours par une chanson.', 'Si c''était le cas, je ferais un autre métier.', 'piquant'),
  ('ville', 'Que retiendra-t-on de {label} dans dix ans ?', 'Un catalogue solide, dont on n''aura pas à rougir.', 'Quelques refrains que les gens fredonnent encore, j''espère.', 'Dans dix ans ? C''est vous qui viendrez me demander une place.', ''),
  ('public', 'Un message pour le public qui vous suit ?', 'Soyez exigeants avec nous, ça nous fait progresser.', 'Merci, sincèrement. Sans vous, il n''y a rien.', 'Montez le son, les voisins finiront par aimer.', '') $$;
create or replace function public.wm_conf_tour(p_q jsonb, p_texte text) returns text language plpgsql immutable set search_path to 'public' as $$
declare k text; v text := p_texte; begin
  for k in select jsonb_object_keys(p_q) loop v := replace(v, '{' || k || '}', coalesce(p_q ->> k, '')); end loop; return v; end $$;
create or replace function public.wm_conference_vue(p_uid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare m record; c record; d record; p record; q jsonb; n integer;
begin
  select * into m from public.wm_monde; select * into c from public.wm_conferences where user_id = p_uid and saison = m.saison and journee = m.journee;
  if not found then return jsonb_build_object('ouverte', false); end if;
  select * into p from public.wm_medias_def() x where x.id = c.media; n := jsonb_array_length(c.points);
  if n >= 3 then return jsonb_build_object('ouverte', false, 'media', p.nom, 'detail', p.detail, 'n', 3); end if;
  q := c.questions -> n; select * into d from public.wm_presse_def() x where x.code = q ->> 'code';
  return jsonb_build_object('ouverte', true, 'media', p.nom, 'detail', p.detail, 'n', n, 'question', public.wm_conf_tour(q, d.question),
    'reponses', (select jsonb_agg(jsonb_build_object('ton', x.t, 'texte', public.wm_conf_tour(q, x.r)) order by md5(p_uid::text || d.code || x.t || m.journee)) from (values ('franc', d.franc), ('modeste', d.modeste), ('piquant', d.piquant)) x(t, r)));
end $$;
create or replace function public.wm_conference() returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); m record; l record; g record; r record; s record; k record; v_rang integer; q jsonb := '[]'; v_base jsonb; v_sel jsonb; v_amb text;
begin
  select * into m from public.wm_monde; select * into l from public.wm_labels where user_id = v_uid;
  if not found or not exists (select 1 from public.wm_contrats where user_id = v_uid and actif) then return jsonb_build_object('ouverte', false); end if;
  if not exists (select 1 from public.wm_conferences where user_id = v_uid and saison = m.saison and journee = m.journee) then
    v_rang := public.wm_mon_rang(v_uid); select * into g from public.wm_ligue where saison = m.saison and user_id = v_uid;
    v_base := jsonb_build_object('label', l.nom, 'rang', case when v_rang = 1 then '1re' else v_rang || 'e' end, 'division', public.wm_division_nom(l.division));
    q := q || jsonb_build_array(v_base || jsonb_build_object('p', 1, 'code', case when v_rang <= 3 then 'haut' when v_rang <= 7 then 'milieu' else 'bas' end));
    v_amb := public.wm_duel_vue(v_uid) ->> 'nom'; if v_amb is not null then q := q || jsonb_build_array(v_base || jsonb_build_object('p', 2, 'code', 'duel', 'adv', v_amb)); end if; v_amb := null;
    if v_rang > 1 then
      select coalesce(b.nom, z.nom) nom, x.points into r from public.wm_ligue_vue(g.saison, g.division, g.groupe, now()) x left join public.wm_labels b on b.user_id = x.user_id left join public.wm_rivaux z on z.id = x.rival_id where x.rang = v_rang - 1 limit 1;
      select x.points into k from public.wm_ligue_vue(g.saison, g.division, g.groupe, now()) x where x.user_id = v_uid;
      if r.nom is not null and r.points > k.points then q := q || jsonb_build_array(v_base || jsonb_build_object('p', 2, 'code', 'rival', 'rival', r.nom, 'ecart', (r.points - k.points) || case when r.points - k.points > 1 then ' points' else ' point' end)); end if;
    end if;
    select x.titre, x.qualite, p.nom into s from public.wm_projets x join public.wm_profils p on p.artist_id = x.artist_id where x.user_id = v_uid and x.etat = 'sorti' and x.sortie_le > now() - interval '30 hours' and (x.qualite >= 60 or x.qualite < 45) order by x.sortie_le desc limit 1;
    if found then q := q || jsonb_build_array(v_base || jsonb_build_object('p', 1, 'code', case when s.qualite >= 60 then 'sortie_bien' else 'sortie_mal' end, 'titre', s.titre, 'artiste', s.nom)); end if;
    select x.note, p.nom, sl.nom lieu into s from public.wm_concerts x join public.wm_profils p on p.artist_id = x.artist_id join public.wm_salles() sl on sl.code = x.salle where x.user_id = v_uid and x.etat = 'fini' and x.fin_le > now() - interval '30 hours' and (x.note >= 7 or x.note < 5) order by x.fin_le desc limit 1;
    if found then q := q || jsonb_build_array(v_base || jsonb_build_object('p', 1, 'code', case when s.note >= 7 then 'concert_bien' else 'concert_mal' end, 'artiste', s.nom, 'lieu', s.lieu)); end if;
    select d.nom into v_amb from public.wm_ambitions a join public.wm_ambitions_def() d on d.code = a.code where a.user_id = v_uid and a.saison = m.saison;
    if v_amb is not null then q := q || jsonb_build_array(v_base || jsonb_build_object('p', 2, 'code', 'ambition', 'ambition', v_amb)); end if;
    select p.nom into s from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id where c.user_id = v_uid and c.actif and c.moral < 45 order by c.moral limit 1;
    if found then q := q || jsonb_build_array(v_base || jsonb_build_object('p', 1, 'code', 'moral', 'artiste', s.nom)); end if;
    q := q || (select jsonb_agg(v_base || jsonb_build_object('p', 3, 'code', x)) from unnest(array['metier', 'stream', 'jeunes', 'argent', 'ville', 'public']) x);
    -- Deux questions d'actualité au plus, puis une question de fond, dans un ordre propre à la journée
    with t as (select x.e, (x.e ->> 'p')::int p, row_number() over (partition by (x.e ->> 'p')::int = 3 order by (x.e ->> 'p')::int, md5(v_uid::text || m.saison || '/' || m.journee || (x.e ->> 'code'))) num from jsonb_array_elements(q) x(e))
      select jsonb_agg(e - 'p' order by p, num) into v_sel from (select * from t where (p < 3 and num <= 2) or p = 3 order by p, num limit 3) y;
    insert into public.wm_conferences (user_id, saison, journee, media, questions) values (v_uid, m.saison, m.journee, (hashtext(v_uid::text || m.saison || '/' || m.journee) & 2147483647) % 6, v_sel) on conflict do nothing;
  end if;
  return public.wm_conference_vue(v_uid);
end $$;
create or replace function public.wm_conference_repondre(p_ton text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); m record; c record; q jsonb; d record; p record; n integer; v_s integer; v_h integer; v_r integer := 0; v_t text; v_somme integer; v_rep text; v_nom text;
begin
  perform public.wm_regler(v_uid); select * into m from public.wm_monde;
  select * into c from public.wm_conferences where user_id = v_uid and saison = m.saison and journee = m.journee for update;
  if not found then raise exception 'La conférence est terminée. La suivante a lieu à la prochaine journée.'; end if;
  n := jsonb_array_length(c.points); if n >= 3 then raise exception 'La conférence est terminée. La suivante a lieu à la prochaine journée.'; end if;
  if p_ton is null or p_ton not in ('franc', 'modeste', 'piquant') then raise exception 'Choisis une réponse.'; end if;
  q := c.questions -> n; select * into d from public.wm_presse_def() x where x.code = q ->> 'code'; select * into p from public.wm_medias_def() x where x.id = c.media;
  v_s := case when d.piege = p_ton then -1 when p.aime = p_ton then 1 else 0 end; v_h := case v_s when 1 then 4 when 0 then 1 else -3 end;
  v_t := case v_s when 1 then (array['La salle prend des notes : la phrase fera le tour des rédactions.', 'Quelques sourires, et une question de plus qu''on voulait te poser.', 'C''est exactement ce que ce public voulait entendre.'])[1 + n]
    when 0 then (array['La réponse passe, sans marquer les esprits.', 'On note poliment. Question suivante.', 'Une réponse correcte, qui ne fera pas la une.'])[1 + n]
    else (array['Un silence gêné. Sur ce sujet, le ton est mal choisi.', 'La phrase est reprise hors contexte dans l''heure.', 'Les visages se ferment : la réponse passe mal.'])[1 + n] end;
  update public.wm_contrats set hype = greatest(0, least(100, hype + v_h)) where user_id = v_uid and actif;
  update public.wm_conferences set points = points || to_jsonb(v_s) where user_id = v_uid and saison = m.saison and journee = m.journee;
  if n = 2 then
    select v_s + coalesce(sum(x::int), 0) into v_somme from jsonb_array_elements_text(c.points) x; v_r := case when v_somme >= 3 then 2 when v_somme >= 1 then 1 when v_somme <= -1 then -1 else 0 end;
    if v_r <> 0 then update public.wm_labels set notoriete = greatest(0, notoriete + v_r) where user_id = v_uid; end if;
    v_rep := case p_ton when 'franc' then d.franc when 'modeste' then d.modeste else d.piquant end; select nom into v_nom from public.wm_labels where user_id = v_uid;
    if v_somme >= 1 then perform public.wm_actu('presse', v_nom || ' dans ' || p.nom || ' : « ' || public.wm_conf_tour(q, v_rep) || ' »', v_uid); end if;
  end if;
  return public.wm_conference_vue(v_uid) || jsonb_build_object('reaction', v_t, 'score', v_s, 'hype', v_h, 'fini', n = 2, 'reput', v_r,
    'bilan', case when n < 2 then null when v_r = 2 then 'Une conférence parfaite. On en parlera demain.' when v_r = 1 then 'Une bonne conférence, l''image du label en sort grandie.' when v_r = 0 then 'Une conférence sans vague.' else 'Une conférence à oublier.' end);
end $$;

-- 16 nonies. Le parcours d'un artiste : sa valeur au fil des heures et les moments qui comptent ─────
create table if not exists public.wm_parcours_points (
  contrat_id uuid not null references public.wm_contrats(id) on delete cascade, le timestamptz not null default now(),
  niveau smallint not null, valeur bigint not null, hype smallint not null, primary key (contrat_id, le)
);
alter table public.wm_parcours_points enable row level security;
revoke all on public.wm_parcours_points from anon, authenticated;
create or replace function public.wm_parcours_noter() returns void language plpgsql security definer set search_path to 'public' as $$
begin
  insert into public.wm_parcours_points (contrat_id, niveau, valeur, hype)
  select c.id, public.wm_niveau_effectif(p.niveau, c.progres), public.wm_valeur(p.salaire, c.progres, c.hype), round(c.hype)
  from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id
  where c.actif and not exists (select 1 from public.wm_parcours_points x where x.contrat_id = c.id and x.le > now() - interval '3 hours') on conflict do nothing;
  delete from public.wm_parcours_points where le < now() - interval '45 days';
end $$;
create or replace function public.wm_parcours(p_id uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); c record; p record;
begin
  select * into p from public.wm_profils where artist_id = p_id; if not found then raise exception 'Artiste introuvable.'; end if;
  select * into c from public.wm_contrats where artist_id = p_id and actif and user_id = v_uid limit 1;
  return jsonb_build_object(
    'points', case when c.id is null then '[]'::jsonb else coalesce((select jsonb_agg(jsonb_build_object('s', round(extract(epoch from (now() - x.le))), 'niveau', x.niveau, 'valeur', x.valeur, 'hype', x.hype) order by x.le) from public.wm_parcours_points x where x.contrat_id = c.id), '[]'::jsonb)
      || jsonb_build_array(jsonb_build_object('s', 0, 'niveau', public.wm_niveau_effectif(p.niveau, c.progres), 'valeur', public.wm_valeur(p.salaire, c.progres, c.hype), 'hype', round(c.hype))) end,
    'faits', coalesce((select jsonb_agg(jsonb_build_object('quoi', f.quoi, 'titre', f.titre, 'detail', f.detail, 'note', f.note, 's', round(extract(epoch from (now() - f.le)))) order by f.le desc) from (
      select * from (
        select 'sortie' quoi, x.titre, case x.type when 'ep' then 'EP' when 'album' then 'Album' else 'Single' end || ' chez ' || l.nom || case when x.meilleur_rang <= 50 then ', ' || x.meilleur_rang || case when x.meilleur_rang = 1 then 'er' else 'e' end || ' du Top 50' else '' end detail, x.qualite::numeric note, x.sortie_le le
          from public.wm_projets x join public.wm_labels l on l.user_id = x.user_id where x.artist_id = p_id and x.etat = 'sorti'
        union all select 'sortie', x.titre, case x.type when 'ep' then 'EP' when 'album' then 'Album' else 'Single' end || ' chez ' || r.nom, x.qualite, x.sortie_le from public.wm_rivaux_sorties x join public.wm_rivaux r on r.id = x.rival_id where x.artist_id = p_id
        union all select 'concert', coalesce(s.nom, x.salle), replace(to_char(x.public, 'FM999,999,999'), ',', ' ') || ' personnes' || case when x.rappel then ', avec rappel' else '' end, x.note * 10, x.fin_le
          from public.wm_concerts x left join public.wm_salles() s on s.code = x.salle where x.artist_id = p_id and x.etat = 'fini'
        union all select 'prix', public.wm_prix_nom(x.categorie), case when x.rang = 1 then 'Récompense' else 'Nomination' end || ', saison ' || x.saison, null, (select m.debut_le - (m.saison - x.saison - 1) * interval '7 days' from public.wm_monde m limit 1)
          from public.wm_prix x where x.artist_id = p_id and x.categorie <> 'label'
      ) u where u.le is not null order by u.le desc limit 30) f), '[]'::jsonb));
end $$;
-- 16 terdecies. Produire pour tous : pour chaque artiste libre, le meilleur thème et la gamme la plus rentable, en un geste ─────
create or replace function public.wm_produire_tous(p_type text default 'single', p_essai boolean default true) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); c record; t record; v_tier text; a jsonb; v_g numeric; v_mieux numeric; v_b jsonb; v_th text; v_ti text; v_n integer := 0; v_cout bigint := 0; v_gain numeric := 0; v_reste bigint; v_passes integer := 0;
begin
  if p_type is null or p_type not in ('single', 'ep', 'album') then raise exception 'Type de projet inconnu.'; end if;
  perform public.wm_regler(v_uid);
  select argent into v_reste from public.wm_labels where user_id = v_uid;
  if p_type = 'album' and (select studio from public.wm_labels where user_id = v_uid) < 3 then raise exception 'Il faut un label de niveau 3 pour produire un album.'; end if;
  begin   -- l'aperçu lance pour de vrai puis annule tout : le devis est exact
  for c in select ct.artist_id, ct.fin_le, ct.auto, p.nom from public.wm_contrats ct join public.wm_profils p on p.artist_id = ct.artist_id where ct.user_id = v_uid and ct.actif and not exists (select 1 from public.wm_projets q where q.user_id = v_uid and q.artist_id = ct.artist_id and q.etat = 'production') order by p.niveau desc, p.nom loop
    v_mieux := 0; v_th := null;
    for t in select code from public.wm_themes() loop
      foreach v_tier in array array['basique', 'standard', 'premium'] loop
        a := public.wm_projet_apercu(c.artist_id, p_type, v_tier, t.code);
        v_g := ((a ->> 'ventes_min')::numeric + (a ->> 'ventes_max')::numeric) / 2 - (a ->> 'cout')::numeric;
        if v_g > v_mieux and (a ->> 'cout')::bigint <= v_reste and (c.auto or now() + (a ->> 'duree_s')::int * interval '1 second' <= c.fin_le) then v_mieux := v_g; v_th := t.code; v_ti := v_tier; v_b := a; end if;
      end loop;
    end loop;
    if v_th is null then v_passes := v_passes + 1; continue; end if;
    perform public.wm_lancer_projet(c.artist_id, p_type, public.wm_titre_auto(gen_random_uuid()::text), v_ti, v_th);
    v_n := v_n + 1; v_cout := v_cout + (v_b ->> 'cout')::bigint; v_reste := v_reste - (v_b ->> 'cout')::bigint; v_gain := v_gain + v_mieux;
  end loop;
  if p_essai then raise exception 'essai' using errcode = 'WM001'; end if;
  exception when sqlstate 'WM001' then null;
  end;
  return jsonb_build_object('n', v_n, 'passes', v_passes, 'cout', v_cout, 'benefice', round(v_gain), 'argent', (select argent from public.wm_labels where user_id = v_uid), 'projets', case when p_essai then null else public.wm_projets() end);
end $$;
-- 16 quaterdecies. Les anciens : ceux dont le contrat est arrivé à terme pendant une longue absence reviennent d'un geste, avec leurs progrès ─────
create or replace function public.wm_anciens(p_uid uuid) returns table(contrat uuid, artist_id uuid, nom text, niveau integer, salaire integer) language sql stable security definer set search_path to 'public' as $$
  select x.id, x.artist_id, x.nom, x.niveau, x.sal from (
    select distinct on (c.artist_id) c.id, c.artist_id, c.fin_motif, c.fin_le, p.nom, p.niveau, least(c.salaire, p.salaire)::int sal from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id where c.user_id = p_uid and not c.actif order by c.artist_id, c.fin_le desc, c.cree_le desc) x
  where x.fin_motif = 'terme' and x.fin_le > now() - interval '30 days' and not exists (select 1 from public.wm_contrats k where k.artist_id = x.artist_id and k.actif) and not exists (select 1 from public.wm_rivaux_artistes r where r.artist_id = x.artist_id)
  order by x.niveau desc, x.nom $$;
create or replace function public.wm_rappeler(p_essai boolean default true) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := public.wm_joueur(); l record; c record; v_n integer := 0; v_cout bigint := 0; v_noms text[] := '{}'; v_pl integer; v_p integer;
begin
  perform public.wm_regler(v_uid);
  select * into l from public.wm_labels where user_id = v_uid for update;
  v_pl := public.wm_places(l.studio) - (select count(*) from public.wm_contrats where user_id = v_uid and actif);
  for c in select * from public.wm_anciens(v_uid) loop
    exit when v_n >= v_pl; v_p := 6 * c.salaire; continue when v_cout + v_p > l.argent;
    v_n := v_n + 1; v_cout := v_cout + v_p; v_noms := v_noms || c.nom;
    if not p_essai then
      update public.wm_contrats set actif = true, fin_motif = null, auto = true, debut_le = now(), fin_le = now() + greatest(duree_s, 3600) * interval '1 second', salaire = c.salaire, prime = v_p, moral = greatest(moral, 55), forme = greatest(forme, 70), revenu_derniere = round((select x.salaire from public.wm_profils x where x.artist_id = c.artist_id) * 1.26), hype_le = now(), promo_fin = null, promo_dispo = now(), scene_dispo = now() where id = c.contrat;
      perform public.wm_payer(v_uid, 'signature', 'Retour de ' || c.nom, -v_p);
    end if;
  end loop;
  return jsonb_build_object('n', v_n, 'cout', v_cout, 'noms', array_to_string(v_noms[1:4], ', ') || case when v_n > 4 then '…' else '' end, 'argent', (select argent from public.wm_labels where user_id = v_uid));
end $$;
-- 16 quindecies. Le ménage de chaque clôture : les journaux anciens s'effacent, ce qui sert aux objectifs et aux records reste ─────
create or replace function public.wm_menage() returns void language plpgsql security definer set search_path to 'public' as $$
begin
  delete from public.wm_finances where cree_le < now() - interval '45 days';
  delete from public.wm_encheres where etat not in ('ouverte', 'conclue') and fin_le < now() - interval '3 days';
  delete from public.wm_offres where etat not in ('attente', 'acceptee') and coalesce(clos_le, expire_le) < now() - interval '14 days';
  delete from public.wm_conferences where le < now() - interval '30 days';
  delete from public.wm_collectifs_mur x where x.id < (select min(y.id) from (select k.id from public.wm_collectifs_mur k where k.collectif_id = x.collectif_id order by k.id desc limit 200) y);
  update public.wm_contrats c set auto = false where c.actif and c.auto and exists (select 1 from public.artists a where a.id = c.artist_id and (coalesce(a.banni, false) or not coalesce(a.francophone, true)));   -- banni du site : le contrat va à son terme, sans reconduction
end $$;
-- 16 sexdecies. Les absents : le serveur sort les titres prêts sans attendre leur joueur, et garde le bilan pour son retour ─────
create or replace function public.wm_rapport_fusion(a jsonb, b jsonb) returns jsonb language sql immutable set search_path to 'public' as $$
  select case when a is null then b when b is null then a else jsonb_build_object('secondes', (a ->> 'secondes')::bigint + (b ->> 'secondes')::bigint, 'gains', (a ->> 'gains')::bigint + (b ->> 'gains')::bigint,
    'evenements', case when jsonb_array_length(a -> 'evenements') > 60 then a -> 'evenements' else (a -> 'evenements') || (b -> 'evenements') end) end $$;
create or replace function public.wm_absents_regler(p_tous boolean) returns integer language plpgsql security definer set search_path to 'public' as $$
declare x record; r jsonb; n integer := 0;
begin
  for x in select l.user_id from public.wm_labels l
    where ((p_tous or l.maj_le < now() - interval '10 minutes') and exists (select 1 from public.wm_projets p where p.user_id = l.user_id and p.etat = 'production' and p.sortie_le <= now()))
       or (l.vu_le < now() - interval '7 days' and exists (select 1 from public.wm_contrats c where c.user_id = l.user_id and c.actif and c.fin_le <= now()))
    for update of l skip locked
  loop
    r := public.wm_regler(x.user_id); n := n + 1;
    update public.wm_labels set absence = public.wm_rapport_fusion(absence, r) where user_id = x.user_id;
  end loop;
  return n;
end $$;
-- 16 septdecies. Un artiste retiré du site (supprimé, banni) quitte le jeu sans rien coûter à personne ─────────────────────────────
create or replace function public.wm_retrait_rendre(p_uid uuid, p_nom text, p_montant bigint, p_texte text) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  update public.wm_labels set argent = argent + p_montant where user_id = p_uid; if not found then return; end if;
  insert into public.wm_finances (user_id, categorie, libelle, montant) values (p_uid, 'transferts', p_nom || ' quitte le jeu (somme rendue)', p_montant);
  perform public.wm_message_ajouter(p_uid, 'Recrutement', p_nom || ' quitte le jeu', p_texte || ' Tes ' || p_montant || ' € te sont rendus.');
end $$;
create or replace function public.wm_artiste_retrait() returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_id uuid; v_nom text; r record;
begin
  if tg_table_name = 'artists' then v_id := (to_jsonb(old) ->> 'id')::uuid; else v_id := (to_jsonb(old) ->> 'artist_id')::uuid; end if;
  begin                                                                                          -- le jeu ne doit jamais empêcher une suppression sur le site
    select nom into v_nom from public.wm_profils where artist_id = v_id; v_nom := coalesce(v_nom, 'Un artiste');
    for r in delete from public.wm_offres where artist_id = v_id and etat = 'attente' returning acheteur, rival_id, montant loop
      if r.acheteur is not null and r.rival_id is null then perform public.wm_retrait_rendre(r.acheteur, v_nom, r.montant, 'Ton offre est annulée : ' || v_nom || ' n''est plus disponible.'); end if;
    end loop;
    for r in delete from public.wm_encheres where artist_id = v_id and etat = 'ouverte' returning meneur, mise loop
      if r.meneur is not null then perform public.wm_retrait_rendre(r.meneur, v_nom, r.mise, 'L''enchère est annulée : ' || v_nom || ' n''est plus disponible.'); end if;
    end loop;
    delete from public.wm_rivaux_artistes where artist_id = v_id;
    if tg_table_name = 'artists' then
      for r in select user_id, prime from public.wm_contrats where artist_id = v_id and actif loop
        perform public.wm_retrait_rendre(r.user_id, v_nom, coalesce(r.prime, 0), v_nom || ' n''est plus disponible et quitte ton label.');
      end loop;
    end if;
  exception when others then raise warning 'wm_artiste_retrait : %', sqlerrm; end;
  return old;
end $$;
drop trigger if exists wm_artiste_retrait on public.artists;
create trigger wm_artiste_retrait before delete on public.artists for each row execute function public.wm_artiste_retrait();
drop trigger if exists wm_artiste_retrait on public.wm_profils;
create trigger wm_artiste_retrait before delete on public.wm_profils for each row execute function public.wm_artiste_retrait();

-- 17 bis. Fonctions existantes, raccordées au monde ────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.wm_regler(p_uid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  v_primes numeric := 0; v_bonus_type integer; v_hype numeric; v_hm numeric; v_att jsonb; v_feat record; v_vt numeric; v_hg integer; v_cert text; v_crit jsonb; v_merch integer; v_detente integer; v_repet integer; v_com integer; v_enr integer;
begin
  perform public.wm_encheres_cloturer();
  select * into v_label from public.wm_labels where user_id = p_uid for update;
  if not found then return null; end if;
  v_merch := public.wm_inst(p_uid, 'merch'); v_detente := public.wm_inst(p_uid, 'detente'); v_repet := public.wm_inst(p_uid, 'repetition'); v_com := public.wm_inst(p_uid, 'communication'); v_enr := public.wm_inst(p_uid, 'enregistrement');
  v_t0 := greatest(v_label.maj_le, v_now - interval '12 hours');
  v_secs := extract(epoch from (v_now - v_t0));
  if v_secs < 1 then
    return jsonb_build_object('secondes', 0, 'gains', 0, 'evenements', '[]'::jsonb);
  end if;

  -- Renouvellement automatique : un contrat échu repart pour la même durée contre la prime habituelle (six minutes de salaire).
  -- Au-delà de 7 jours sans visite, plus rien n'est renouvelé : les artistes redeviennent libres pour les autres labels.
  if v_label.vu_le > v_now - interval '7 days' then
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
    select c.*, p.salaire as dem, p.nom, p.attrs as pattrs, p.niveau as pniv, least(99, p.potentiel + public.wm_inst(p_uid, 'formation')) as ppot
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
    v_cible := greatest(10, least(100, 60 + 1.2 * v_detente + (v_ct.salaire::numeric / v_dem - 1) * 50));
    v_hype := 10 + (v_ct.hype - 10) * exp(-0.6931 * greatest(0, extract(epoch from (v_now - v_ct.hype_le))) / 14400.0);
    v_hm := (v_ct.hype + v_hype) / 2;
    v_moral := greatest(5, least(100, v_cible + (v_ct.moral - v_cible) * v_b
      + (((hashtext(p_uid::text || ':' || v_ct.artist_id::text || ':' || floor(extract(epoch from v_fin) / 60)::text || ':m') & 2147483647) % 7) - 3) * (1 - v_b)));

    v_taux := public.wm_revenu_min(v_dem, (v_ct.forme + v_forme) / 2, (v_ct.moral + v_moral) / 2) / 60.0;
    v_ps := coalesce(v_ct.promo_fin, v_debut) - interval '120 seconds';
    v_promo := greatest(0, extract(epoch from (least(v_fin, coalesce(v_ct.promo_fin, v_debut)) - greatest(v_debut, v_ps))));
    v_taux := v_taux * (1 + v_hm / 250.0) * (1 + 0.04 * v_merch);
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
                     * ((v_ct.forme + v_forme) / 200.0) * (1 + 0.1 * (v_label.studio - 1)) * (1 + 0.12 * public.wm_staff_niv(p_uid, 'coach')) * (1 + 0.06 * v_repet) / 60.0 * v_dt;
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
       set forme = v_forme, moral = v_moral, hype = v_hype, hype_le = v_now, progres = v_prog, xp = v_xp, entrainement = v_entr,
           revenu_derniere = round(v_taux * 60 * case when v_ct.promo_fin is not null and v_ct.promo_fin > v_now then 2 else 1 end)
     where id = v_ct.id;
  end loop;

  -- Sorties arrivées à terme
  for v_pr in
    select pr.*, p.nom, p.salaire as dem, p.attrs as pattrs, p.niveau as pniv, c.progres, c.forme as cforme, c.id as cid, c.hype as chype
    from public.wm_projets pr
    join public.wm_profils p on p.artist_id = pr.artist_id
    join public.wm_contrats c on c.artist_id = pr.artist_id and c.user_id = pr.user_id and c.actif
    where pr.user_id = p_uid and pr.etat = 'production' and pr.sortie_le <= v_now
    order by pr.id
  loop
    v_def := public.wm_projet_def(v_pr.type);
    v_att := public.wm_attrs_effectifs(v_pr.pattrs, v_pr.progres);
    select f.nom, f.niveau, f.fans into v_feat from public.wm_profils f where f.artist_id = v_pr.feat_id;
    v_q := public.wm_qualite_projet(v_att, v_pr.tier, v_label.studio, v_pr.cforme, v_pr.theme, v_feat.niveau, public.wm_niveau_effectif(v_pr.pniv, v_pr.progres),
             (select count(*)::int from (select x.theme from public.wm_projets x where x.user_id = p_uid and x.artist_id = v_pr.artist_id and x.etat = 'sorti' order by x.sortie_le desc limit 3) y where y.theme = v_pr.theme),
             v_enr, public.wm_staff_niv(p_uid, 'ingenieur')) + 2 * public.wm_complicite(p_uid, v_pr.artist_id, v_pr.feat_id)
           + ((hashtext(p_uid::text || ':' || v_pr.id::text) & 2147483647) % 13) - 6;
    v_q := greatest(5, least(99, round(v_q)));
    v_hg := round((v_q - 42) * 0.35 * case v_pr.type when 'album' then 1.8 when 'ep' then 1.3 else 1 end + coalesce((select hype from public.wm_promos() where code = v_pr.promo), 0) + v_com * 0.6)::int;
    v_crit := public.wm_critiques(v_pr.id::text, v_q, v_pr.theme, v_pr.nom);
    v_vt := round(v_pr.dem * (1 + 0.05 * public.wm_progres_total(v_pr.progres))) * (v_def ->> 'ventes')::numeric * power(v_q / 100.0, 2)
            * (0.85 + v_pr.chype / 100.0) * v_pr.tendance * v_pr.demande * public.wm_coef_promo(v_pr.promo, v_att) * public.wm_coef_feat(v_feat.fans);
    update public.wm_contrats set hype = greatest(0, least(100, hype + v_hg)) where id = v_pr.cid;
    update public.wm_projets
       set etat = 'sorti', qualite = v_q, critiques = v_crit, hype_gain = v_hg, vu = false, ventes_total = round(v_vt)
     where id = v_pr.id;
    perform public.wm_actu('sortie', v_label.nom || ' sort « ' || v_pr.titre || ' » de ' || v_pr.nom || coalesce(' avec ' || v_feat.nom, '') || ' : ' || v_q::int || '/100.', p_uid, null, v_pr.artist_id);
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
      and sortie_le + (8 * duree_s) * interval '1 second' > v_label.maj_le
    order by id
  loop
    v_pay := 0;
    for v_k in 0..7 loop
      v_cs := v_pr.sortie_le + (v_k * v_pr.duree_s) * interval '1 second';
      v_ce := v_cs + v_pr.duree_s * interval '1 second';
      v_ov := extract(epoch from (least(v_ce, v_now) - greatest(v_cs, v_label.maj_le)));
      if v_ov > 0 then v_pay := v_pay + v_pr.ventes_total * public.wm_poids_ventes(v_k) * v_ov / v_pr.duree_s; end if;
    end loop;
    v_pay := round(v_pay * (1 + 0.08 * public.wm_staff_niv(p_uid, 'presse')));
    if v_pay > 0 then
      update public.wm_projets set ventes_encaissees = ventes_encaissees + v_pay where id = v_pr.id;
      v_cert := public.wm_certif(public.wm_streams(v_pr.ventes_encaissees + v_pay));
      if v_cert is not null and v_cert is distinct from v_pr.certif then
        update public.wm_projets set certif = v_cert where id = v_pr.id;
        v_bonus := v_bonus + case v_cert when 'diamant' then 4 when 'platine' then 3 else 2 end;
        perform public.wm_trophee(p_uid, 'disque_' || v_cert, 'Disque ' || case v_cert when 'or' then 'd''or' when 'platine' then 'de platine' else 'de diamant' end, v_pr.titre);
        v_ev := v_ev || jsonb_build_array('« ' || v_pr.titre || ' » devient disque ' || case v_cert when 'or' then 'd''or' when 'platine' then 'de platine' else 'de diamant' end || ' !');
        perform public.wm_actu('certif', '« ' || v_pr.titre || ' » (' || v_label.nom || ') est certifié disque ' || case v_cert when 'or' then 'd''or' when 'platine' then 'de platine' else 'de diamant' end || '.', p_uid, null, v_pr.artist_id);
      end if;
      v_ventes := v_ventes + v_pay;
    end if;
  end loop;

  -- Contrats arrivés à terme (les projets en production de l'artiste sont annulés par le déclencheur)
  for v_ct in
    select c.id, p.nom from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id
    where c.user_id = p_uid and c.actif and c.fin_le <= v_now
  loop
    v_ev := v_ev || jsonb_build_array('Le contrat de ' || v_ct.nom || ' arrive à terme : départ de ton label.');
    update public.wm_contrats set actif = false, fin_motif = 'terme' where id = v_ct.id;
  end loop;

  v_charges := (public.wm_loyer_min(p_uid) + public.wm_staff_cout_min(p_uid)) / 60.0 * v_secs;
  v_gains := v_rev_tot - v_sal_tot - v_ent_tot - v_charges;
  if v_secs > 600 then v_gains := greatest(0, v_gains) * 0.25; end if;      -- hors ligne : un quart du bénéfice courant, jamais de perte
  v_gains := v_gains + v_ventes;                                              -- les ventes des sorties sont dues en entier

  -- Notoriété : un point par heure de bénéfice ; l'essentiel vient des sorties réussies et des objectifs
  v_frac := v_label.notor_frac + (v_bonus * 0.5 + case when v_gains > 0 then least(1, v_secs / 3600.0) else 0 end) / (1 + power(v_label.notoriete / 30.0, 2));
  v_notor := floor(v_frac)::int;
  v_frac := v_frac - v_notor;

  update public.wm_labels
     set argent = greatest(0, argent + round(v_gains - v_primes)), gain_total = gain_total + round(greatest(0, v_gains)),
         maj_le = v_now, notor_frac = v_frac, notoriete = notoriete + v_notor
   where user_id = p_uid
   returning * into v_label;

  for v_texte in select jsonb_array_elements_text(v_ev) loop
    insert into public.wm_evenements (user_id, texte) values (p_uid, v_texte);
    perform public.wm_message_ajouter(p_uid, 'Ton label',
      case when v_texte like '%sort : qualit%' then 'Nouvelle sortie' when v_texte like '%devient disque%' then 'Certification' when v_texte like '%contrat%' then 'Contrat'
           when v_texte like '%progresse%' or v_texte like '%progresser%' then 'Progression' when v_texte like '%moral%' then 'Moral' else 'Info' end,
      v_texte);
  end loop;
  delete from public.wm_evenements where user_id = p_uid and id < (select coalesce(min(id), 0) from (
    select id from public.wm_evenements where user_id = p_uid order by id desc limit 40) x);

  return jsonb_build_object('secondes', round(v_secs), 'gains', round(v_gains - v_primes), 'evenements', v_ev);
end $function$;

CREATE OR REPLACE FUNCTION public.wm_ameliorer_studio()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_cout bigint;
begin
  if v_uid is null then raise exception 'Connecte-toi pour améliorer ton label.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  if v_label.studio >= 6 then raise exception 'Ton label est déjà au niveau maximum.'; end if;
  v_cout := public.wm_studio_cout(v_label.studio);
  if v_label.argent < v_cout then raise exception 'Pas assez d''argent : l''amélioration coûte % €.', v_cout; end if;
  update public.wm_labels set argent = argent - v_cout, studio = studio + 1 where user_id = v_uid;
  insert into public.wm_finances (user_id, categorie, libelle, montant)
  values (v_uid, 'studio', 'Label niveau ' || (v_label.studio + 1), -v_cout);
  perform public.wm_actu('label', v_label.nom || ' s''installe dans des locaux plus grands (niveau ' || (v_label.studio + 1) || ').', v_uid);
  return public.wm_projets();
end $function$;

CREATE OR REPLACE FUNCTION public.wm_taux(p_uid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
              * (1 + v_ct.hype / 250.0) * (1 + 0.04 * public.wm_inst(p_uid, 'merch'))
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
    'entrainement_s', round(v_ent, 2), 'charges_s', round((public.wm_loyer_min(p_uid) + public.wm_staff_cout_min(p_uid)) / 60.0, 2),
    'net_s', round(v_rev + v_ventes - v_sal - v_ent - (public.wm_loyer_min(p_uid) + public.wm_staff_cout_min(p_uid)) / 60.0, 2),
    'artistes', v_arts, 'projets', v_projs, 'gain_total', v_label.gain_total);
end $function$;

CREATE OR REPLACE FUNCTION public.wm_projets()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    'argent', v_label.argent, 'studio', v_label.studio, 'places', public.wm_places(v_label.studio),
    'studio_cout', public.wm_studio_cout(v_label.studio),
    'types', jsonb_build_array(
      public.wm_projet_def('single') || '{"type":"single","studio_min":1}'::jsonb,
      public.wm_projet_def('ep')     || '{"type":"ep","studio_min":1}'::jsonb,
      public.wm_projet_def('album')  || '{"type":"album","studio_min":3}'::jsonb),
    'themes', (select jsonb_agg(jsonb_build_object('code', t.code, 'nom', t.nom, 'descr', t.descr, 'a1', t.a1, 'a2', t.a2, 'coef', (public.wm_tendances(public.wm_bloc()) ->> t.code)::numeric,
        'suivant', case when public.wm_staff_niv(v_uid, 'presse') >= 1 then (public.wm_tendances(public.wm_bloc() + 1) ->> t.code)::numeric else 0 end) order by (public.wm_tendances(public.wm_bloc()) ->> t.code)::numeric desc, t.nom) from public.wm_themes() t),
    'tendances_s', round((public.wm_bloc() + 1) * 21600 - extract(epoch from now())),
    'promos', (select jsonb_agg(jsonb_build_object('code', p.code, 'nom', p.nom, 'descr', p.descr, 'cout', p.cout, 'att', p.att, 'hype', p.hype, 'studio', p.studio) order by p.ord) from public.wm_promos() p),
    'artistes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.artist_id, 'nom', p.nom, 'photo', a.photo_url,
        'niveau', public.wm_niveau_effectif(p.niveau, c.progres),
        'restant_s', greatest(0, round(extract(epoch from (c.fin_le - now())))),
        'forme', round(c.forme)::int, 'moral', round(c.moral)::int, 'hype', round(c.hype)::int, 'style', p.style, 'demande', public.wm_demande(v_uid, p.artist_id), 'attrs', public.wm_attrs_effectifs(p.attrs, c.progres),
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
        'etat', pr.etat, 'qualite', pr.qualite, 'theme', pr.theme, 'promo', pr.promo, 'feat', (select f.nom from public.wm_profils f where f.artist_id = pr.feat_id), 'critiques', pr.critiques,
        'hype_gain', pr.hype_gain, 'certif', pr.certif, 'streams', public.wm_streams(pr.ventes_total), 'meilleur_rang', pr.meilleur_rang, 'vu', pr.vu, 'tendance', pr.tendance,
        'age_s', round(extract(epoch from (now() - pr.sortie_le))),
        'ventes_total', pr.ventes_total, 'ventes_encaissees', pr.ventes_encaissees
      ) order by (pr.etat = 'production') desc, pr.sortie_le desc)
      from (
        select * from public.wm_projets
        where user_id = v_uid and etat <> 'annule'
        order by (etat = 'production') desc, sortie_le desc limit 40
      ) pr
      join public.wm_profils p on p.artist_id = pr.artist_id
      join public.artists a on a.id = pr.artist_id
    ), '[]'::jsonb)
  );
end $function$;

CREATE OR REPLACE FUNCTION public.wm_etat()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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

  perform public.wm_monde_tick(false);
  v_rapport := public.wm_rapport_fusion((select absence from public.wm_labels where user_id = v_uid), public.wm_regler(v_uid));
  perform public.wm_vie(v_uid);
  update public.wm_labels set vu_le = now(), absence = null where user_id = v_uid;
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
      'places', public.wm_places(v_label.studio), 'division', v_label.division, 'logo', v_label.logo,
      'disques', (select count(*) from public.wm_trophees t where t.user_id = v_uid and t.code like 'disque%'), 'coupes', (select count(*) from public.wm_trophees t where t.user_id = v_uid and t.code = 'champion'), 'prix', (select count(*) from public.wm_trophees t where t.user_id = v_uid and t.code not like 'disque%' and t.code <> 'champion'),
      'saison', (select saison from public.wm_monde), 'journee', (select journee from public.wm_monde), 'cloture_s', (select greatest(0, round(extract(epoch from (cloture_le - now())))) from public.wm_monde),
      'rang', public.wm_mon_rang(v_uid), 'dossiers', (select count(*) from public.wm_dossiers d where d.user_id = v_uid and d.choix is null and d.expire_le > now()),
      'offres', (select count(*) from public.wm_offres o where o.vendeur = v_uid and o.etat = 'attente' and o.expire_le > now()),
      'concert', (select c.id from public.wm_concerts c where c.user_id = v_uid and c.etat = 'scene'),
      'missions', (select count(*) from public.wm_missions m where m.user_id = v_uid and m.etat <> 'lue' and m.fin_le <= now()),
      'sorties', (select count(*) from public.wm_projets s where s.user_id = v_uid and s.etat = 'sorti' and not s.vu),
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
end $function$;

CREATE OR REPLACE FUNCTION public.wm_effectif()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    'places', public.wm_places(v_label.studio), 'studio', v_label.studio, 'argent', v_label.argent, 'anciens', (select count(*) from public.wm_anciens(v_uid)),
    'masse_salariale', coalesce((select sum(c.salaire) from public.wm_contrats c where c.user_id = v_uid and c.actif), 0),
    'artistes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.artist_id, 'nom', p.nom, 'photo', a.photo_url, 'style', p.style,
        'niveau', public.wm_niveau_effectif(p.niveau, c.progres), 'pot', p.potentiel, 'fans', p.fans,
        'attrs', public.wm_attrs_effectifs(p.attrs, c.progres), 'hype', round(c.hype)::int, 'valeur', public.wm_valeur(p.salaire, c.progres, c.hype),
        'scene_s', greatest(0, round(extract(epoch from (c.scene_dispo - now())))), 'gains', (select coalesce(sum(pr.ventes_encaissees), 0) from public.wm_projets pr where pr.user_id = v_uid and pr.artist_id = c.artist_id),
        'forme', round(c.forme)::int, 'moral', round(c.moral)::int, 'salaire', c.salaire, 'revenu', c.revenu_derniere,
        'restant_s', greatest(0, round(extract(epoch from (c.fin_le - now())))),
        'auto', c.auto, 'promo_s', greatest(0, coalesce(round(extract(epoch from (c.promo_fin - now()))), 0)), 'promo_recharge_s', greatest(0, round(extract(epoch from (c.promo_dispo - now())))), 'promo', c.promo_fin is not null and c.promo_fin > now(),
        'cout_ent', case when public.wm_plafond_points(p.niveau, p.potentiel, c.progres) > 0 then round(p.salaire * (1 + 0.05 * public.wm_progres_total(c.progres)) * 0.2) else 0 end, 'entrainement', case when c.entrainement is null then null else public.wm_att_nom(c.entrainement) end,
        'projet', (select pr.titre from public.wm_projets pr where pr.user_id = v_uid and pr.artist_id = c.artist_id and pr.etat = 'production')
      ) order by p.niveau desc, p.nom)
      from public.wm_contrats c
      join public.wm_profils p on p.artist_id = c.artist_id
      join public.artists a on a.id = c.artist_id
      where c.user_id = v_uid and c.actif
    ), '[]'::jsonb)
  );
end $function$;

CREATE OR REPLACE FUNCTION public.wm_fiche_artiste(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  v_riv record;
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
  select r.id, r.nom, r.couleur into v_riv from public.wm_rivaux_artistes x join public.wm_rivaux r on r.id = x.rival_id where x.artist_id = p_id;
  if v_riv.id is not null then v_autre := v_riv.nom; end if;
  v_obs := exists (select 1 from public.wm_observations where user_id = v_uid and artist_id = p_id);
  v_exact := v_obs or v_mien;
  v_pot := v_p.potentiel + public.wm_bruit(v_uid, p_id, 'pot', 13) - 6;
  v_ratio := (public.wm_exigence(v_p.niveau, v_label.notoriete + case when public.wm_decouvert(v_uid, p_id) then 15 else 0 end) * case when public.wm_decouvert(v_uid, p_id) then 0.9 else 1 end);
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
    'valeur', v_p.valeur, 'salaire', v_p.salaire, 'prime', v_p.salaire * case when v_mien then 6 else 20 end,
    'revenu_estime', round(v_p.salaire * 1.42 * 0.89),
    'pot', case when v_exact then v_p.potentiel else greatest(1, least(99, v_pot)) end,
    'pot_lo', case when v_exact then v_p.potentiel else greatest(1, v_pot - 6) end,
    'pot_hi', case when v_exact then v_p.potentiel else least(99, v_pot + 6) end,
    'rival', v_riv.id, 'chez', case when v_ct.id is not null and not v_mien then v_ct.user_id end,
    'offre', (select jsonb_build_object('id', o.id, 'montant', o.montant, 'restant_s', greatest(0, round(extract(epoch from (o.expire_le - now()))))) from public.wm_offres o where o.artist_id = p_id and o.acheteur = v_uid and o.etat = 'attente' and o.expire_le > now() limit 1),
    'carriere', public.wm_carriere(v_uid, p_id),
    'places_libres', public.wm_places(v_label.studio) - (select count(*) from public.wm_contrats c where c.user_id = v_uid and c.actif),
    'observe', v_exact, 'cout_observation', v_cout,
    'loyaute', case when v_exact then v_p.loyaute end,
    'attrs', public.wm_attrs_vue(v_uid, p_id, v_attrs, v_exact),
    'statut', case when v_riv.id is not null then 'pris' when v_ct.id is null then 'libre' when v_mien then 'a_moi' else 'pris' end,
    'label', v_autre,
    'suivi', exists (select 1 from public.wm_suivis where user_id = v_uid and artist_id = p_id),
    'attrait', case when v_ratio <= 1 then 'interesse' when v_ratio <= 1.5 then 'reticent' else 'hors_de_portee' end,
    'exigence', round(v_ratio, 2), 'notoriete_requise', public.wm_notoriete_requise(v_p.niveau),
    'contrat', case when v_mien then jsonb_build_object(
        'salaire', v_ct.salaire, 'prime', v_ct.prime,
        'restant_s', round(v_reste), 'auto', v_ct.auto,
        'hype', round(v_ct.hype)::int, 'scene_s', greatest(0, round(extract(epoch from (v_ct.scene_dispo - now())))), 'valeur', public.wm_valeur(v_p.salaire, v_ct.progres, v_ct.hype),
        'forme', round(v_ct.forme)::int, 'moral', round(v_ct.moral)::int, 'revenu', coalesce(nullif(v_ct.revenu_derniere, 0), round(v_p.salaire * 1.42 * 0.89)),
        'entretien_s', public.wm_entretien_s(v_uid, p_id), 'indemnite', round(v_reste / 60.0 * v_ct.salaire * 0.5),
        'promo_s', case when v_ct.promo_fin is not null and v_ct.promo_fin > now() then round(extract(epoch from (v_ct.promo_fin - now()))) else 0 end,
        'promo_recharge_s', case when v_ct.promo_dispo > now() then round(extract(epoch from (v_ct.promo_dispo - now()))) else 0 end
      ) end,
    'progression', case when v_mien then jsonb_build_object(
        'entrainement', v_ct.entrainement,
        'entrainement_nom', case when v_ct.entrainement is null then null else public.wm_att_nom(v_ct.entrainement) end,
        'xp', floor(v_ct.xp)::int,
        'gagnes', public.wm_progres_total(v_ct.progres),
        'restants', public.wm_plafond_points(v_p.niveau, least(99, v_p.potentiel + public.wm_inst(v_uid, 'formation')), v_ct.progres),
        'cout_semaine', round(v_p.salaire * (1 + 0.05 * public.wm_progres_total(v_ct.progres)) * 0.2),
        'progres', v_ct.progres
      ) end,
    'projet', case when v_pr.id is not null then jsonb_build_object(
        'titre', v_pr.titre, 'type', v_pr.type,
        'restant_s', greatest(0, round(extract(epoch from (v_pr.sortie_le - now()))))) end,
    'argent', v_label.argent, 'notoriete', v_label.notoriete
  );
end $function$;

CREATE OR REPLACE FUNCTION public.wm_entrainer(p_id uuid, p_cle text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  if public.wm_plafond_points(v_p.niveau, least(99, v_p.potentiel + public.wm_inst(v_uid, 'formation')), v_ct.progres) <= 0 then
    raise exception '% a atteint son potentiel : plus de progression possible.', v_p.nom;
  end if;
  update public.wm_contrats
     set entrainement = p_cle, xp = case when entrainement = p_cle then xp else 0 end
   where id = v_ct.id;
  return public.wm_fiche_artiste(p_id);
end $function$;

CREATE OR REPLACE FUNCTION public.wm_marche(p_filtres jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_q text := translate(lower(trim(coalesce(p_filtres->>'q', ''))), 'àâäéèêëîïôöùûüç', 'aaaeeeeiioouuuc');
  v_style integer := nullif(p_filtres->>'style', '')::integer;
  v_nmin integer := coalesce((p_filtres->>'niv_min')::integer, 1);
  v_nmax integer := coalesce((p_filtres->>'niv_max')::integer, 99);
  v_libres boolean := coalesce((p_filtres->>'libres')::boolean, true);
  v_suivis boolean := coalesce((p_filtres->>'suivis')::boolean, false);
  v_abordable boolean := coalesce((p_filtres->>'abordable')::boolean, false);
  v_tri text := coalesce(p_filtres->>'tri', 'niveau');
  v_asc boolean := coalesce(p_filtres->>'sens', 'desc') = 'asc';
  v_par integer := greatest(1, least(30, coalesce((p_filtres->>'par_page')::integer, 14)));
  v_page integer := greatest(0, coalesce((p_filtres->>'page')::integer, 0));
  v_argent bigint; v_notor integer;
  v_total integer;
  v_lignes jsonb;
begin
  if v_uid is null then raise exception 'Connecte-toi pour recruter.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  select argent, notoriete into v_argent, v_notor from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  if v_tri not in ('niveau', 'pot', 'fans', 'salaire', 'valeur', 'nom') then v_tri := 'niveau'; end if;

  with l as (
    select p.*, a.photo_url,
           ct.user_id as ct_user, coalesce(lb.nom, rv.nom) as ct_label, ra.rival_id,
           (coalesce(ct.user_id = v_uid, false) or o.user_id is not null) as observe,
           (s.user_id is not null) as suivi,
           p.potentiel + public.wm_bruit(v_uid, p.artist_id, 'pot', 13) - 6 as pot_est
    from public.wm_profils p
    join public.artists a on a.id = p.artist_id
    left join public.wm_contrats ct on ct.artist_id = p.artist_id and ct.actif
    left join public.wm_labels lb on lb.user_id = ct.user_id
    left join public.wm_rivaux_artistes ra on ra.artist_id = p.artist_id
    left join public.wm_rivaux rv on rv.id = ra.rival_id
    left join public.wm_observations o on o.user_id = v_uid and o.artist_id = p.artist_id
    left join public.wm_suivis s on s.user_id = v_uid and s.artist_id = p.artist_id
    where p.niveau between v_nmin and v_nmax
      and (v_style is null or p.style_id is not distinct from v_style)
      and (v_q = '' or translate(lower(p.nom), 'àâäéèêëîïôöùûüç', 'aaaeeeeiioouuuc') like '%' || v_q || '%')
      and (not v_libres or (ct.id is null and ra.rival_id is null))
      and (not v_suivis or s.user_id is not null)
      and (not v_abordable or (p.salaire * 20 * public.wm_exigence(p.niveau, v_notor) <= v_argent and public.wm_exigence(p.niveau, v_notor) <= 1.5))
  ),
  tot as (select count(*) as n from l),
  page as (
    select l.* from l
    order by
      case when v_asc then (case v_tri when 'niveau' then l.niveau::bigint when 'pot' then l.pot_est::bigint
        when 'fans' then l.fans when 'salaire' then l.salaire::bigint when 'valeur' then l.valeur end) end asc nulls last,
      case when not v_asc then (case v_tri when 'niveau' then l.niveau::bigint when 'pot' then l.pot_est::bigint
        when 'fans' then l.fans when 'salaire' then l.salaire::bigint when 'valeur' then l.valeur end) end desc nulls last,
      case when v_tri = 'nom' and v_asc then l.nom end asc,
      case when v_tri = 'nom' and not v_asc then l.nom end desc,
      l.fans desc, l.nom
    limit v_par offset v_page * v_par
  )
  select (select n from tot),
         coalesce(jsonb_agg(jsonb_build_object(
           'id', g.artist_id, 'nom', g.nom, 'photo', g.photo_url, 'style', g.style,
           'niveau', g.niveau, 'fans', g.fans, 'valeur', g.valeur, 'salaire', g.salaire,
           'pot', case when g.observe then g.potentiel else greatest(1, least(99, g.pot_est)) end,
           'pot_lo', case when g.observe then g.potentiel else greatest(1, g.pot_est - 6) end,
           'pot_hi', case when g.observe then g.potentiel else least(99, g.pot_est + 6) end,
           'statut', case when g.ct_user = v_uid then 'a_moi' when g.ct_user is not null or g.rival_id is not null then 'pris' else 'libre' end,
           'label', case when g.ct_user is distinct from v_uid then g.ct_label end, 'attrs', public.wm_attrs_vue(v_uid, g.artist_id, g.attrs, g.observe), 'accessible', public.wm_exigence(g.niveau, v_notor) <= 1.5, 'requis', public.wm_notoriete_requise(g.niveau),
           'observe', g.observe, 'suivi', g.suivi
         ) order by
           case when v_asc then (case v_tri when 'niveau' then g.niveau::bigint when 'pot' then g.pot_est::bigint
             when 'fans' then g.fans when 'salaire' then g.salaire::bigint when 'valeur' then g.valeur end) end asc nulls last,
           case when not v_asc then (case v_tri when 'niveau' then g.niveau::bigint when 'pot' then g.pot_est::bigint
             when 'fans' then g.fans when 'salaire' then g.salaire::bigint when 'valeur' then g.valeur end) end desc nulls last,
           case when v_tri = 'nom' and v_asc then g.nom end asc,
           case when v_tri = 'nom' and not v_asc then g.nom end desc,
           g.fans desc, g.nom
         ), '[]'::jsonb)
  into v_total, v_lignes
  from page g;

  return jsonb_build_object(
    'total', v_total, 'page', v_page, 'par_page', v_par,
    'pages', greatest(1, ceil(v_total::numeric / v_par)::integer),
    'artistes', v_lignes
  );
end $function$;

CREATE OR REPLACE FUNCTION public.wm_proposer_contrat(p_id uuid, p_duree integer, p_salaire integer, p_prime integer, p_signer boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  if exists (select 1 from public.wm_rivaux_artistes where artist_id = p_id) then raise exception 'Cet artiste est sous contrat dans un autre label : fais une offre de transfert.'; end if;
  v_renouv := v_ct.id is not null;
  if not v_renouv and (select count(*) from public.wm_contrats where user_id = v_uid and actif) >= public.wm_places(v_label.studio) then
    raise exception 'Ton effectif est complet (% artistes) : agrandis tes locaux ou libère une place.', public.wm_places(v_label.studio);
  end if;

  v_requis := (public.wm_exigence(v_p.niveau, v_label.notoriete + case when public.wm_decouvert(v_uid, p_id) then 15 else 0 end) * case when public.wm_decouvert(v_uid, p_id) then 0.9 else 1 end);
  v_f := case p_duree when 26 then 0.92 when 52 then 1 when 104 then 1.04 else 1.07 end;
  v_r := (0.7 * p_salaire / v_p.salaire + 0.3 * p_prime / ((case when v_renouv then 6.0 else 20.0 end) * v_p.salaire)) * v_f;
  v_x := v_requis / v_f;
  v_contre := jsonb_build_object('duree', p_duree,
                                 'salaire', (ceil(v_p.salaire * v_x / 10) * 10)::integer,
                                 'prime', (ceil((case when v_renouv then 6 else 20 end) * v_p.salaire * v_x / 10) * 10)::integer);

  if v_requis > 1.5 then
    v_verdict := 'refus'; v_msg := 'Ton label n''est pas encore assez connu : il faut ' || public.wm_notoriete_requise(v_p.niveau) || ' de réputation pour convaincre, tu en as ' || v_label.notoriete || '.';
  elsif v_r >= v_requis then
    v_verdict := 'accepte'; v_msg := 'Accord trouvé : ces conditions conviennent.';
  elsif v_r >= v_requis * 0.85 then
    v_verdict := 'contre'; v_msg := 'On n''est pas loin. La demande : ' || (v_contre->>'salaire') || ' € par minute et ' || (v_contre->>'prime') || ' € de prime.';
  else
    v_verdict := 'refus';
    v_msg := case when v_requis > 1.3 then 'Ton label ne convainc pas encore assez.' else 'Cette offre est très loin de ses attentes.' end;
  end if;

  if p_signer then
    if v_verdict <> 'accepte' then raise exception '%', v_msg; end if;
    if v_label.argent < p_prime then raise exception 'Pas assez d''argent pour la prime de signature (% €).', p_prime; end if;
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
end $function$;

CREATE OR REPLACE FUNCTION public.wm_liberer(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  if v_label.argent < v_indemnite then raise exception 'Pas assez d''argent pour l''indemnité de rupture (% €).', v_indemnite; end if;
  update public.wm_labels set argent = argent - v_indemnite where user_id = v_uid returning argent into v_label.argent;
  update public.wm_contrats set actif = false, fin_motif = 'rupture' where id = v_ct.id;
  if v_indemnite > 0 then
    insert into public.wm_finances (user_id, categorie, libelle, montant)
    values (v_uid, 'indemnites', 'Rupture du contrat de ' || coalesce(v_nom, 'l''artiste'), -v_indemnite);
  end if;
  return jsonb_build_object('argent', v_label.argent, 'indemnite', v_indemnite);
end $function$;

CREATE OR REPLACE FUNCTION public.wm_encheres_cloturer()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_e record;
  v_nom text;
  v_sal integer;
  v_places integer; v_rn text;
begin
  for v_e in select * from public.wm_encheres where etat = 'ouverte' and fin_le <= now() order by fin_le for update skip locked loop
    select nom, salaire into v_nom, v_sal from public.wm_profils where artist_id = v_e.artist_id;
    if v_e.meneur is null and v_e.rival_id is not null and not exists (select 1 from public.wm_contrats where artist_id = v_e.artist_id and actif) then
      insert into public.wm_rivaux_artistes (artist_id, rival_id) values (v_e.artist_id, v_e.rival_id) on conflict do nothing;
      update public.wm_encheres set etat = 'conclue' where id = v_e.id;
      select r.nom into v_rn from public.wm_rivaux r where r.id = v_e.rival_id;
      perform public.wm_actu('transfert', v_rn || ' remporte ' || coalesce(v_nom, 'un artiste') || ' aux enchères pour ' || v_e.mise || ' €.', null, v_e.rival_id, v_e.artist_id);
    elsif v_e.meneur is null then
      update public.wm_encheres set etat = 'annulee' where id = v_e.id;
    else
      select count(*) into v_places from public.wm_contrats where user_id = v_e.meneur and actif;
      if exists (select 1 from public.wm_contrats where artist_id = v_e.artist_id and actif) then
        update public.wm_labels set argent = argent + v_e.mise where user_id = v_e.meneur;
        update public.wm_encheres set etat = 'annulee' where id = v_e.id;
        perform public.wm_message_ajouter(v_e.meneur, 'Enchères', 'Enchère annulée : ' || coalesce(v_nom, 'artiste'),
          coalesce(v_nom, 'L''artiste') || ' a signé ailleurs avant la fin : tes ' || v_e.mise || ' € te sont rendus.');
      elsif v_places >= public.wm_places((select studio from public.wm_labels where user_id = v_e.meneur)) then
        update public.wm_labels set argent = argent + v_e.mise where user_id = v_e.meneur;
        update public.wm_encheres set etat = 'annulee' where id = v_e.id;
        perform public.wm_message_ajouter(v_e.meneur, 'Enchères', 'Enchère remportée mais effectif complet',
          'Ton effectif est complet : tu ne peux pas signer ' || coalesce(v_nom, 'l''artiste') || '. Tes ' || v_e.mise || ' € te sont rendus.');
      else
        insert into public.wm_contrats (user_id, artist_id, debut_le, fin_le, salaire, prime, moral)
        values (v_e.meneur, v_e.artist_id, v_e.fin_le, v_e.fin_le + interval '24 hours', coalesce(v_sal, 0), 0, 70);
        delete from public.wm_suivis where user_id = v_e.meneur and artist_id = v_e.artist_id;
        update public.wm_encheres set etat = 'conclue' where id = v_e.id;
        insert into public.wm_finances (user_id, categorie, libelle, montant)
        values (v_e.meneur, 'encheres', 'Enchère remportée : ' || coalesce(v_nom, 'artiste'), 0);
        perform public.wm_message_ajouter(v_e.meneur, 'Enchères', 'Enchère remportée : ' || coalesce(v_nom, 'artiste'),
          'Tu remportes ' || coalesce(v_nom, 'l''artiste') || ' pour ' || v_e.mise || ' € : le contrat de 24 h est signé.');
        perform public.wm_actu('transfert', (select nom from public.wm_labels where user_id = v_e.meneur) || ' remporte ' || coalesce(v_nom, 'un artiste') || ' aux enchères pour ' || v_e.mise || ' €.', v_e.meneur, null, v_e.artist_id);
      end if;
    end if;
  end loop;
end $function$;

CREATE OR REPLACE FUNCTION public.wm_encheres_renouveler()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_nb integer;
  v_p record;
  v_i integer;
begin
  select count(*) into v_nb from public.wm_encheres where etat = 'ouverte';
  for v_i in 1..greatest(0, 5 - v_nb) loop
    select p.* into v_p from public.wm_profils p
    where p.niveau between (case v_i % 5 when 1 then 25 when 2 then 40 when 3 then 55 when 4 then 65 else 35 end) and (case v_i % 5 when 1 then 45 when 2 then 60 when 3 then 72 when 4 then 95 else 80 end)
      and not exists (select 1 from public.wm_rivaux_artistes ra where ra.artist_id = p.artist_id)
      and not exists (select 1 from public.wm_contrats c where c.artist_id = p.artist_id and c.actif)
      and not exists (select 1 from public.wm_encheres e where e.artist_id = p.artist_id and e.etat = 'ouverte')
      and not exists (select 1 from public.wm_encheres e where e.artist_id = p.artist_id and e.cree_le > now() - interval '2 hours')
    order by random() limit 1;
    exit when not found;
    insert into public.wm_encheres (artist_id, fin_le, mise)
    values (v_p.artist_id, now() + (8 + floor(random() * 25)) * interval '1 minute', v_p.salaire * 30)
    on conflict do nothing;
  end loop;
end $function$;

alter table public.wm_encheres add column if not exists mise_le timestamptz not null default now();
CREATE OR REPLACE FUNCTION public.wm_encherir(p_id uuid, p_mise integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_e public.wm_encheres%rowtype;
  v_nom text;
  v_min integer;
  v_places integer;
  v_debit integer;
begin
  if v_uid is null then raise exception 'Connecte-toi pour enchérir.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  if p_mise is null or p_mise <= 0 or p_mise > 100000000 then raise exception 'Mise invalide.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  select * into v_e from public.wm_encheres where id = p_id for update;
  if not found or v_e.etat <> 'ouverte' or v_e.fin_le <= now() then raise exception 'Cette enchère est terminée.'; end if;
  select nom into v_nom from public.wm_profils where artist_id = v_e.artist_id;
  v_min := case when v_e.meneur is null and v_e.rival_id is null then v_e.mise else v_e.mise + greatest(100, ceil(v_e.mise * 0.05)::int) end;
  if p_mise < v_min then raise exception 'La mise minimale est de % €.', v_min; end if;
  if exists (select 1 from public.wm_contrats where artist_id = v_e.artist_id and actif) or exists (select 1 from public.wm_rivaux_artistes where artist_id = v_e.artist_id) then raise exception 'Cet artiste vient de signer ailleurs.'; end if;
  select count(*) into v_places from public.wm_contrats where user_id = v_uid and actif;
  select v_places + count(*) into v_places from public.wm_encheres where meneur = v_uid and etat = 'ouverte' and id <> p_id;
  if v_places >= public.wm_places(v_label.studio) then raise exception 'Ton effectif (contrats et enchères en tête) est complet.'; end if;
  v_debit := p_mise - case when v_e.meneur = v_uid then v_e.mise else 0 end;
  if v_label.argent < v_debit then raise exception 'Pas assez d''argent : il manque % €.', v_debit - v_label.argent; end if;

  update public.wm_labels set argent = argent - v_debit where user_id = v_uid;
  if v_e.meneur is not null and v_e.meneur <> v_uid then
    update public.wm_labels set argent = argent + v_e.mise where user_id = v_e.meneur;
    perform public.wm_message_ajouter(v_e.meneur, 'Enchères', 'Surenchéri sur ' || coalesce(v_nom, 'un artiste'),
      v_label.nom || ' a misé ' || p_mise || ' € sur ' || coalesce(v_nom, 'l''artiste') || ' : tes ' || v_e.mise || ' € te sont rendus. Tu peux surenchérir.');
  end if;
  update public.wm_encheres
     set mise = p_mise, meneur = v_uid, rival_id = null, mise_le = now(), nb_mises = nb_mises + 1,
         fin_le = greatest(fin_le, now() + interval '45 seconds')
   where id = p_id;
  return public.wm_encheres();
end $function$;

CREATE OR REPLACE FUNCTION public.wm_encheres()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir les enchères.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  perform public.wm_encheres_renouveler();
  perform public.wm_rivaux_encherir();
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  return jsonb_build_object(
    'argent', v_label.argent,
    'places_libres', public.wm_places(v_label.studio) - (select count(*) from public.wm_contrats c where c.user_id = v_uid and c.actif),
    'encheres', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', e.id, 'artist_id', e.artist_id, 'nom', p.nom, 'photo', (select a.photo_url from public.artists a where a.id = e.artist_id), 'style', p.style, 'niveau', p.niveau,
        'salaire', p.salaire, 'mise', e.mise, 'nb_mises', e.nb_mises,
        'restant_s', greatest(0, round(extract(epoch from (e.fin_le - now())))),
        'meneur', coalesce(e.meneur = v_uid, false), 'meneur_nom', coalesce((select l.nom from public.wm_labels l where l.user_id = e.meneur), (select r.nom from public.wm_rivaux r where r.id = e.rival_id)), 'pot', case when exists (select 1 from public.wm_observations o where o.user_id = v_uid and o.artist_id = e.artist_id) then p.potentiel end, 'valeur', p.valeur,
        'prochaine', case when e.meneur is null and e.rival_id is null then e.mise else e.mise + greatest(100, ceil(e.mise * 0.05)::int) end
      ) order by e.fin_le)
      from public.wm_encheres e join public.wm_profils p on p.artist_id = e.artist_id
      where e.etat = 'ouverte'), '[]'::jsonb),
    'resultats', coalesce((
      select jsonb_agg(jsonb_build_object('nom', p.nom, 'mise', e.mise, 'etat', e.etat, 'gagne', coalesce(e.meneur = v_uid, false), 'par', coalesce((select l.nom from public.wm_labels l where l.user_id = e.meneur), (select r.nom from public.wm_rivaux r where r.id = e.rival_id)), 'il_y_a_s', round(extract(epoch from (now() - e.fin_le)))) order by e.fin_le desc)
      from (select * from public.wm_encheres where etat = 'conclue' order by fin_le desc limit 8) e
      join public.wm_profils p on p.artist_id = e.artist_id), '[]'::jsonb)
  );
end $function$;

drop function if exists public.wm_creer_label(text);
CREATE OR REPLACE FUNCTION public.wm_creer_label(p_nom text, p_logo jsonb default null)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_uid uuid := auth.uid(); v_nom text := regexp_replace(trim(coalesce(p_nom, '')), '\s+', ' ', 'g');
begin
  if v_uid is null then raise exception 'Connecte-toi pour créer ton label.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  if char_length(v_nom) < 2 or char_length(v_nom) > 30 then raise exception 'Le nom du label doit faire entre 2 et 30 caractères.'; end if;
  if exists (select 1 from public.wm_labels where user_id = v_uid) then raise exception 'Tu as déjà un label.'; end if;
  if exists (select 1 from public.wm_labels where lower(nom) = lower(v_nom)) then raise exception 'Ce nom de label est déjà pris.'; end if;
  if exists (select 1 from public.wm_rivaux where lower(nom) = lower(v_nom)) then raise exception 'Ce nom de label est déjà pris.'; end if;
  insert into public.wm_labels (user_id, nom, logo) values (v_uid, v_nom, public.wm_logo_valider(p_logo));
  perform public.wm_ligue_inscrire(v_uid);
  perform public.wm_actu('label', 'Un nouveau label ouvre ses portes : ' || v_nom || '.', v_uid);
  return public.wm_etat();
end $function$;

CREATE OR REPLACE FUNCTION public.wm_annuler_projet(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION public.wm_promo(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  update public.wm_contrats set promo_fin = now() + interval '120 seconds', promo_dispo = now() + interval '600 seconds', hype = least(100, hype + 3) where id = v_ct.id;
  return public.wm_fiche_artiste(p_id);
end $function$;

CREATE OR REPLACE FUNCTION public.wm_staff()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_out jsonb := '[]'::jsonb;
  v_p record;
  v_n integer;
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir ton staff.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  for v_p in
    select * from (values
      (1, 'manager',   'Manager de label',  'Négocie de meilleurs contrats : les artistes rapportent plus.',      '+6 % de revenus des artistes par niveau', 6),
      (2, 'presse',    'Attaché de presse', 'Fait parler des sorties, et annonce les prochaines tendances.',                  '+8 % de ventes des sorties par niveau',   5),
      (3, 'coach',     'Coach',             'Accélère l''entraînement de tout l''effectif.',                      '+12 % d''XP d''entraînement par niveau',  5),
      (4, 'ingenieur', 'Ingénieur du son',  'Polit chaque production avant sa sortie.',                          '+1,2 de qualité des sorties par niveau',  7),
      (5, 'recruteur', 'Recruteur',         'Connaît toutes les scènes locales : ses missions trouvent mieux.',  'Une découverte de plus tous les 2 niveaux, missions 10 % plus courtes par niveau', 5),
      (6, 'tourneur',  'Tourneur',          'Remplit les salles et négocie leur location.',                      '+8 % de public et −4 % de location par niveau', 6)
    ) t(ord, code, nom, descr, effet, sal) order by ord
  loop
    v_n := public.wm_staff_niv(v_uid, v_p.code);
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'poste', v_p.code, 'nom', v_p.nom, 'description', v_p.descr, 'effet', v_p.effet,
      'niveau', v_n, 'max', 5, 'salaire_min', v_n * v_p.sal, 'salaire_suivant_min', (v_n + 1) * v_p.sal,
      'prix_suivant', case when v_n >= 5 then null else public.wm_staff_prix(v_n + 1) end));
  end loop;
  return jsonb_build_object('argent', v_label.argent, 'cout_min', public.wm_staff_cout_min(v_uid), 'postes', v_out);
end $function$;

CREATE OR REPLACE FUNCTION public.wm_staff_cout_min(p_uid uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(niveau * case poste when 'manager' then 6 when 'presse' then 5 when 'coach' then 5 when 'recruteur' then 5 when 'tourneur' then 6 else 7 end), 0)::numeric
  from public.wm_staff where user_id = p_uid;
$function$;

CREATE OR REPLACE FUNCTION public.wm_staff_embaucher(p_poste text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_n integer;
  v_prix integer;
  v_nom text;
begin
  if v_uid is null then raise exception 'Connecte-toi pour recruter.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  if p_poste is null or p_poste not in ('manager', 'presse', 'coach', 'ingenieur', 'recruteur', 'tourneur') then raise exception 'Poste inconnu.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  v_n := public.wm_staff_niv(v_uid, p_poste);
  if v_n >= 5 then raise exception 'Ce poste est déjà au niveau maximum.'; end if;
  v_prix := public.wm_staff_prix(v_n + 1);
  if v_label.argent < v_prix then raise exception 'Pas assez d''argent : il faut % €.', v_prix; end if;
  v_nom := case p_poste when 'manager' then 'Manager de label' when 'presse' then 'Attaché de presse' when 'coach' then 'Coach' when 'recruteur' then 'Recruteur' when 'tourneur' then 'Tourneur' else 'Ingénieur du son' end;
  update public.wm_labels set argent = argent - v_prix where user_id = v_uid;
  insert into public.wm_staff (user_id, poste, niveau) values (v_uid, p_poste, v_n + 1)
  on conflict (user_id, poste) do update set niveau = excluded.niveau;
  insert into public.wm_finances (user_id, categorie, libelle, montant)
  values (v_uid, 'staff', v_nom || ' niveau ' || (v_n + 1), -v_prix);
  perform public.wm_message_ajouter(v_uid, 'Ressources humaines', v_nom || ' niveau ' || (v_n + 1),
    case when v_n = 0 then 'Tu as recruté un nouveau membre du staff : ' || v_nom || '.' else v_nom || ' passe au niveau ' || (v_n + 1) || '.' end
    || ' Son salaire est prélevé chaque minute avec les charges du label.');
  return public.wm_staff();
end $function$;

CREATE OR REPLACE FUNCTION public.wm_test(p_action text, p_valeur integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  elsif p_action = 'dossier' then
    update public.wm_labels set dossier_le = now() - interval '1 day' where user_id = v_uid; perform public.wm_vie(v_uid);
  elsif p_action = 'reposer' then
    update public.wm_contrats set scene_dispo = now(), forme = 95 where user_id = v_uid and actif;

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
    delete from public.wm_concerts where user_id = v_uid; delete from public.wm_dossiers where user_id = v_uid; delete from public.wm_offres where v_uid in (vendeur, acheteur);
    delete from public.wm_missions where user_id = v_uid; delete from public.wm_trophees where user_id = v_uid; delete from public.wm_defis_faits where user_id = v_uid; delete from public.wm_historique where user_id = v_uid;
    delete from public.wm_ambitions where user_id = v_uid; delete from public.wm_conferences where user_id = v_uid; delete from public.wm_entretiens where user_id = v_uid; delete from public.wm_partenaires where user_id = v_uid; delete from public.wm_pourparlers where user_id = v_uid; delete from public.wm_tournees where user_id = v_uid; delete from public.wm_compos where user_id = v_uid; delete from public.wm_battles where a_user = v_uid;
    -- un label rival reprend la place laissée : la poule garde ses dix labels
    update public.wm_ligue x set user_id = null, rival_id = (select r.id from public.wm_rivaux r where not exists (select 1 from public.wm_ligue k where k.saison = x.saison and k.division = x.division and k.groupe = x.groupe and k.rival_id = r.id) order by abs(r.division - x.division), r.force limit 1) where x.user_id = v_uid and x.saison = (select saison from public.wm_monde);
    delete from public.wm_ligue where user_id = v_uid;
    update public.wm_testeurs set argent_avant = case when illimite then 10000 end where user_id = v_uid;
    update public.wm_labels set argent = 10000, notoriete = 0, notor_frac = 0, gain_total = 0, studio = 1, division = 5, installations = '{}'::jsonb, absence = null, maj_le = now(), vu_le = now(), cree_le = now() where user_id = v_uid;

  elsif p_action is distinct from 'etat' then
    raise exception 'Action inconnue.';
  end if;

  select * into v_t from public.wm_testeurs where user_id = v_uid;
  select * into v_label from public.wm_labels where user_id = v_uid;
  return jsonb_build_object('autorise', true, 'illimite', v_t.illimite, 'argent', v_label.argent, 'studio', v_label.studio);
end $function$;

CREATE OR REPLACE FUNCTION public.wm_objectifs_def()
 RETURNS TABLE(ord integer, code text, titre text, descr text, mesure text, but bigint, argent integer, notoriete integer, ecran text)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select * from (values
    (1, 'signer1', 'Premier contrat', 'Signe un artiste.', 'contrats', 1::bigint, 2000, 1, 'Recrutement'),
    (2, 'single1', 'Premier single', 'Sors un titre avec un de tes artistes.', 'sorties', 1::bigint, 3000, 1, 'Studio'),
    (3, 'local1', 'Premier local', 'Quitte ta chambre : passe ton label au niveau 2.', 'studio', 2::bigint, 2000, 1, 'Label'),
    (4, 'effectif3', 'Une vraie équipe', 'Aie trois artistes sous contrat en même temps.', 'effectif', 3::bigint, 4000, 1, 'Recrutement'),
    (5, 'entrainer1', 'Au travail', 'Fais gagner un point à un artiste à l''entraînement.', 'points', 1::bigint, 3000, 1, 'Effectif'),
    (6, 'staff1', 'Bien entouré', 'Recrute un membre du staff.', 'staff', 1::bigint, 4000, 1, 'Label'),
    (7, 'studio2', 'Meilleur son', 'Passe ton label au niveau 3.', 'studio', 3::bigint, 6000, 1, 'Label'),
    (8, 'sorties5', 'Cadence de sortie', 'Sors cinq projets.', 'sorties', 5::bigint, 8000, 1, 'Studio'),
    (9, 'qualite60', 'Bonne critique', 'Sors un projet noté 60 ou plus.', 'qualite', 60::bigint, 8000, 1, 'Studio'),
    (10, 'album1', 'Premier album', 'Sors un album.', 'albums', 1::bigint, 12000, 1, 'Studio'),
    (11, 'gain100k', 'Rentable', 'Gagne 100 000 € au total.', 'gains', 100000::bigint, 15000, 1, 'Finances'),
    (12, 'effectif6', 'Écurie', 'Aie six artistes sous contrat en même temps.', 'effectif', 6::bigint, 15000, 1, 'Recrutement'),
    (13, 'enchere1', 'Adjugé !', 'Remporte une enchère.', 'encheres', 1::bigint, 12000, 1, 'Recrutement'),
    (14, 'qualite75', 'Coup de cœur', 'Sors un projet noté 75 ou plus.', 'qualite', 75::bigint, 25000, 2, 'Studio'),
    (15, 'studio3', 'Studio pro', 'Passe ton label au niveau 4.', 'studio', 4::bigint, 25000, 1, 'Label'),
    (16, 'sorties25', 'Catalogue', 'Sors vingt-cinq projets.', 'sorties', 25::bigint, 40000, 2, 'Studio'),
    (17, 'artiste70', 'Tête d''affiche', 'Signe un artiste de niveau 70 ou plus.', 'niveau', 70::bigint, 50000, 2, 'Recrutement'),
    (18, 'gain1m', 'Premier million', 'Gagne 1 000 000 € au total.', 'gains', 1000000::bigint, 100000, 2, 'Finances'),
    (19, 'staff10', 'Bureau complet', 'Cumule dix niveaux de staff.', 'staff', 10::bigint, 80000, 2, 'Label'),
    (20, 'studio4', 'Label qui compte', 'Passe ton label au niveau 5.', 'studio', 5::bigint, 100000, 3, 'Label'),
    (21, 'qualite85', 'Chef-d''œuvre', 'Sors un projet noté 85 ou plus.', 'qualite', 85::bigint, 120000, 3, 'Studio'),
    (22, 'sorties100', 'Cent sorties', 'Sors cent projets.', 'sorties', 100::bigint, 250000, 4, 'Studio'),
    (23, 'gain10m', 'Major', 'Gagne 10 000 000 € au total.', 'gains', 10000000::bigint, 500000, 5, 'Finances'),
    (24, 'artiste90', 'Superstar', 'Signe un artiste de niveau 90 ou plus.', 'niveau', 90::bigint, 1000000, 7, 'Recrutement'),
    (25, 'studio5', 'Empire', 'Passe ton label au niveau 6.', 'studio', 6::bigint, 500000, 5, 'Label'),
    (26, 'concert1', 'Lever de rideau', 'Donne ton premier concert.', 'concerts', 1::bigint, 3000, 1, 'Concerts'),
    (27, 'mission1', 'L''oreille aux aguets', 'Termine une mission de recrutement.', 'missions', 1::bigint, 3000, 1, 'Recrutement'),
    (28, 'dossier5', 'Chef d''orchestre', 'Règle cinq dossiers.', 'dossiers', 5::bigint, 5000, 1, 'Messages'),
    (29, 'complet1', 'Complet !', 'Remplis une salle à 100 %.', 'complets', 1::bigint, 10000, 1, 'Concerts'),
    (30, 'inst1', 'Mieux équipé', 'Construis une installation.', 'installations', 1::bigint, 5000, 1, 'Label'),
    (31, 'top50', 'Dans le Top 50', 'Classe un titre dans le Top 50.', 'top50', 1::bigint, 15000, 1, 'Compétition'),
    (32, 'note9', 'Soirée légendaire', 'Obtiens 9 ou plus à un concert.', 'note10', 90::bigint, 30000, 1, 'Concerts'),
    (33, 'transfert1', 'Sur le marché', 'Achète un artiste à un autre label.', 'transferts', 1::bigint, 20000, 1, 'Recrutement'),
    (34, 'or1', 'Disque d''or', 'Fais certifier une sortie.', 'certifs', 1::bigint, 50000, 2, 'Studio'),
    (35, 'div4', 'Promotion', 'Monte en Division Indé.', 'montees', 1::bigint, 50000, 2, 'Compétition'),
    (36, 'concert25', 'Sur la route', 'Donne vingt-cinq concerts.', 'concerts', 25::bigint, 80000, 2, 'Concerts'),
    (37, 'top10', 'Top 10', 'Classe un titre dans les dix premiers.', 'top10', 1::bigint, 100000, 2, 'Compétition'),
    (38, 'div3', 'Niveau national', 'Monte en Division Nationale.', 'montees', 2::bigint, 200000, 3, 'Compétition'),
    (39, 'n1', 'Numéro 1', 'Prends la tête du Top 50.', 'n1', 1::bigint, 400000, 4, 'Compétition'),
    (40, 'inst20', 'Bâtisseur', 'Cumule vingt niveaux d''installations.', 'installations', 20::bigint, 400000, 3, 'Label'),
    (41, 'champion1', 'Champion', 'Gagne un championnat, dans n''importe quelle division.', 'titres', 1::bigint, 300000, 4, 'Compétition'),
    (42, 'certif10', 'Mur de disques', 'Obtiens dix certifications.', 'certifs', 10::bigint, 500000, 4, 'Studio'),
    (43, 'div2', 'Dans la cour des grands', 'Monte en Division Major.', 'montees', 3::bigint, 1000000, 5, 'Compétition'),
    (44, 'stade1', 'Le stade', 'Joue au Stade Horizon.', 'stade', 1::bigint, 1500000, 7, 'Concerts'),
    (45, 'div1', 'L''élite', 'Monte en Division Élite.', 'montees', 4::bigint, 5000000, 8, 'Compétition'),
    (46, 'gain1g', 'Milliardaire', 'Gagne 1 000 000 000 € au total.', 'gains', 1000000000::bigint, 50000000, 14, 'Finances'),
    (47, 'elite', 'Sur le toit', 'Gagne la Division Élite.', 'elite', 1::bigint, 50000000, 17, 'Compétition'),
    (48, 'battle1', 'Premier face-à-face', 'Gagne une battle.', 'battles', 1::bigint, 4000, 1, 'Compétition'),
    (49, 'tournee1', 'Sur les routes', 'Termine une tournée.', 'tournees', 1::bigint, 15000, 1, 'Concerts'),
    (50, 'partenaire1', 'Bien accompagné', 'Signe avec un partenaire.', 'partenaires', 1::bigint, 5000, 1, 'Finances'),
    (51, 'collectif1', 'L''union fait la force', 'Rejoins ou fonde un collectif.', 'collectif', 1::bigint, 8000, 1, 'Collectif'),
    (52, 'battle25', 'Sans rival', 'Gagne vingt-cinq battles.', 'battles', 25::bigint, 100000, 2, 'Compétition'),
    (53, 'coupe3', 'Belle épopée', 'Gagne trois matchs de coupe.', 'coupe', 3::bigint, 120000, 2, 'Compétition'),
    (54, 'coupe1', 'La coupe est pleine', 'Remporte la Coupe La Wave.', 'coupes', 1::bigint, 600000, 4, 'Compétition'),
    (55, 'tournee10', 'Infatigable', 'Termine dix tournées.', 'tournees', 10::bigint, 300000, 3, 'Concerts'),
    (56, 'public100k', 'Cent mille voix', 'Réunis 100 000 spectateurs, tous concerts et tournées confondus.', 'spectateurs', 100000::bigint, 250000, 3, 'Concerts'),
    (57, 'public1m', 'Un million de voix', 'Réunis 1 000 000 de spectateurs.', 'spectateurs', 1000000::bigint, 3000000, 6, 'Concerts'),
    (58, 'certif50', 'Plus un mur de libre', 'Obtiens cinquante certifications.', 'certifs', 50::bigint, 5000000, 6, 'Studio'),
    (59, 'champion5', 'Dynastie', 'Gagne cinq championnats.', 'titres', 5::bigint, 10000000, 8, 'Compétition'),
    (60, 'duo3', 'Ça matche', 'Fais enregistrer trois titres au même duo.', 'duo', 3::bigint, 20000, 1, 'Studio'),
    (61, 'duo5', 'Duo inséparable', 'Fais enregistrer cinq titres au même duo.', 'duo', 5::bigint, 120000, 2, 'Studio')
  ) t(ord, code, titre, descr, mesure, but, argent, notoriete, ecran);
  $function$;

CREATE OR REPLACE FUNCTION public.wm_mesures(p_uid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    'concerts', (select count(*) from public.wm_concerts where user_id = p_uid and etat = 'fini'),
    'complets', (select count(*) from public.wm_concerts where user_id = p_uid and etat = 'fini' and public >= places),
    'note10',   (select coalesce(round(max(note) * 10), 0) from public.wm_concerts where user_id = p_uid and etat = 'fini'),
    'battles',  (select count(*) from public.wm_battles where a_user = p_uid and gagne),
    'duo', (select coalesce(max(n), 0) from (select count(*) n from public.wm_projets where user_id = p_uid and etat = 'sorti' and feat_id is not null group by least(artist_id, feat_id), greatest(artist_id, feat_id)) d),
    'tournees', (select count(*) from public.wm_tournees where user_id = p_uid and etat = 'finie'),
    'partenaires', (select count(*) from public.wm_partenaires where user_id = p_uid),
    'collectif', (select count(*) from public.wm_collectifs_membres where user_id = p_uid),
    'coupe',    (select count(*) from public.wm_coupe_matchs where (a_user = p_uid and vainqueur = 'a') or (b_user = p_uid and vainqueur = 'b')),
    'coupes',   (select count(*) from public.wm_trophees where user_id = p_uid and titre = 'Coupe La Wave'),
    'spectateurs', (select coalesce(sum(public), 0) from public.wm_concerts where user_id = p_uid and etat = 'fini') + (select coalesce(sum(spectateurs), 0) from public.wm_tournees where user_id = p_uid),
    'stade',    (select count(*) from public.wm_concerts where user_id = p_uid and etat = 'fini' and salle = 'stade'),
    'missions', (select count(*) from public.wm_missions where user_id = p_uid and (etat <> 'cours' or fin_le <= now())),
    'dossiers', (select count(*) from public.wm_dossiers where user_id = p_uid and choix is not null),
    'installations', (select coalesce(sum(value::int), 0) from public.wm_labels, jsonb_each_text(installations) where user_id = p_uid),
    'top50',    (select count(*) from public.wm_projets where user_id = p_uid and meilleur_rang <= 50),
    'top10',    (select count(*) from public.wm_projets where user_id = p_uid and meilleur_rang <= 10),
    'n1',       (select count(*) from public.wm_projets where user_id = p_uid and meilleur_rang = 1),
    'transferts', (select count(*) from public.wm_offres where acheteur = p_uid and etat = 'acceptee'),
    'certifs',  (select count(*) from public.wm_projets where user_id = p_uid and certif is not null),
    'montees',  (select coalesce(max(5 - division), 0) from (select division from public.wm_labels where user_id = p_uid union all select division from public.wm_ligue where user_id = p_uid) d),
    'titres',   (select count(*) from public.wm_ligue where user_id = p_uid and rang_final = 1),
    'elite',    (select count(*) from public.wm_ligue where user_id = p_uid and rang_final = 1 and division = 1),
    'gains',    (select gain_total from public.wm_labels where user_id = p_uid));
$function$;

CREATE OR REPLACE FUNCTION public.wm_messages()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Connecte-toi pour lire tes messages.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  if not exists (select 1 from public.wm_messages where user_id = v_uid) then
    perform public.wm_message_ajouter(v_uid, 'La Wave', 'Bienvenue dans ton label',
      'Signe un artiste, sors un premier titre, puis monte sur scène : chaque journée compte pour le championnat. Tout ce qui se passe dans ton label arrivera ici.');
  end if;
  return jsonb_build_object(
    'non_lus', (select count(*) from public.wm_messages where user_id = v_uid and not lu),
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object('id', m.id, 'de', m.de, 'objet', m.objet, 'texte', m.texte, 'lu', m.lu,
                                          'il_y_a_s', round(extract(epoch from (now() - m.cree_le)))) order by m.id desc)
      from (select * from public.wm_messages where user_id = v_uid order by id desc limit 60) m), '[]'::jsonb));
end $function$;

-- 18. Droits : seules les fonctions de l'écran sont ouvertes aux joueurs connectés ─────────────────
do $$ declare f record; v_ouvertes text[] := array['wm_rappeler','wm_produire_tous','wm_etat','wm_accueil','wm_actus','wm_top','wm_championnat','wm_palmares','wm_records','wm_entretien','wm_calendrier','wm_parcours','wm_conference','wm_conference_repondre','wm_ambition','wm_ambition_choisir','wm_labels_liste','wm_label_public','wm_logo_enregistrer','wm_projets','wm_projet_apercu','wm_lancer_projet','wm_annuler_projet','wm_sorties_vues','wm_invites',
  'wm_concerts','wm_concert_lancer','wm_concert_jouer','wm_concert_auto','wm_offre_faire','wm_offres','wm_offre_repondre','wm_offre_retirer','wm_missions','wm_mission_lancer','wm_locaux','wm_installer','wm_defi_reclamer','wm_dossiers','wm_dossier_choisir','wm_historique_vue','wm_creer_label','wm_coupe','wm_coupe_match','wm_compo_enregistrer','wm_battles','wm_battle_lancer','wm_tournees','wm_tournee_lancer','wm_collectifs','wm_collectif_creer','wm_collectif_rejoindre','wm_collectif_quitter','wm_collectif_regler','wm_collectif_ecrire','wm_collectif_effacer','wm_collectif_aider','wm_collectif_palier','wm_partenaires','wm_partenaire_signer'];
  v_nouvelles text[] := array['wm_complicite','wm_notoriete_gagner','wm_records_de','wm_entretien_s','wm_duel_adv','wm_duel_ids','wm_ligue_nom','wm_duel_vue','wm_parcours_noter','wm_medias_def','wm_presse_def','wm_conf_tour','wm_conference_vue','wm_ambitions_def','wm_ambition_vue','wm_ambitions_clore','wm_demande','wm_studio_cout','wm_joueur','wm_alea','wm_places','wm_inst','wm_themes','wm_tendances','wm_bloc','wm_promos','wm_qualite_projet','wm_lassitude','wm_coef_promo','wm_coef_feat','wm_streams','wm_certif','wm_actu','wm_trophee','wm_payer','wm_critiques','wm_titre_auto','wm_valeur','wm_ventes_entre','wm_score_joueur','wm_carriere',
  'wm_rivaux_recruter','wm_rival_sortir','wm_rivaux_encherir','wm_top_a','wm_division_nom','wm_rival_score','wm_rival_notoriete','wm_ligue_vue','wm_ligue_groupe_creer','wm_ligue_inscrire','wm_mon_rang','wm_recompense','wm_journee_clore','wm_saison_clore','wm_monde_tick','wm_logo_valider','wm_feat_cout','wm_salles','wm_affluence','wm_situation','wm_affinite','wm_concert_vue',
  'wm_anciens','wm_menage','wm_retrait_rendre','wm_artiste_retrait','wm_rapport_fusion','wm_absents_regler','wm_concert_pas','wm_concert_finir','wm_transferer','wm_offres_expirer','wm_missions_def','wm_missions_regler','wm_decouvert','wm_inst_def','wm_inst_prix','wm_defis_def','wm_defis_mesure','wm_minuit','wm_defis_vue','wm_dossiers_def','wm_dossier_vue','wm_dossier_unite','wm_vie','wm_actus_vue','wm_manche_val','wm_battle_effectif','wm_equipe','wm_manche_nom','wm_affronter','wm_coupe_tours','wm_tour_nom','wm_coupe_tirer','wm_coupe_inscrire','wm_coupe_jouer','wm_cote_label','wm_compo_vue','wm_prix_nom','wm_ceremonie','wm_ceremonie_vue','wm_ville_date','wm_tournees_regler','wm_tournees_vue','wm_potentiel','wm_notoriete_max','wm_labels_plafond','wm_profils_potentiel','wm_collectif_places','wm_collectif_but','wm_collectif_apport','wm_collectif_total','wm_collectifs_vue','wm_collectifs_clore','wm_partenaires_def','wm_partenaire_compte','wm_partenaires_vue','wm_partenaires_passes','wm_partenaires_clore','wm_loyer_min'];
begin
  for f in select p.oid::regprocedure::text sig, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = any (v_ouvertes || v_nouvelles) loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    if f.proname = any (v_ouvertes) then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop;
end $$;

-- 18 bis. Vérification : chaque fonction doit être valide maintenant que toutes existent ───────────
set check_function_bodies = on;
do $$ declare f record; begin
  for f in select p.oid, l.lanname from pg_proc p join pg_namespace n on n.oid = p.pronamespace join pg_language l on l.oid = p.prolang where n.nspname = 'public' and p.proname like 'wm\_%' and l.lanname in ('sql', 'plpgsql') loop
    if f.lanname = 'sql' then perform pg_catalog.fmgr_sql_validator(f.oid); else perform plpgsql_validator(f.oid); end if;
  end loop;
end $$;

-- 19. Horloge du monde : toutes les cinq minutes, même sans joueur connecté ───────────────────────
select cron.schedule('wm-monde', '*/5 * * * *', 'select public.wm_monde_tick(true)');
select public.wm_monde_tick(true);
