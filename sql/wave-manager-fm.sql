-- =====================================================================
-- La Wave — Wave Manager : version « Football Manager »
--
-- Remplace les cartes et les packs. Le joueur dirige un label : il observe des artistes, négocie leur contrat,
-- gère son effectif semaine après semaine et surveille ses finances.
--
-- Les artistes sont les vrais artistes du site (francophones, non bannis). Leurs caractéristiques ne sont pas
-- inventées au hasard : elles se calculent d'après leurs fans Deezer, leurs sorties, leurs concerts, leur style
-- principal et leurs réseaux (table wm_profils, recalculée chaque nuit). Chaque caractéristique va de 1 à 20,
-- comme dans Football Manager ; le niveau et le potentiel vont de 1 à 99.
--
--   wm_reglages        durée d'une semaine de jeu (en secondes réelles) et date de départ du calendrier.
--   wm_profils         le profil calculé de chaque artiste (niveau, potentiel, 18 caractéristiques, salaire demandé…).
--   wm_contrats        les contrats : un artiste ne peut être sous contrat que dans UN label à la fois.
--   wm_observations    les artistes que le joueur a observés (sinon ses caractéristiques s'affichent en fourchettes).
--   wm_suivis          la liste de suivi du joueur.
--   wm_finances        le journal des recettes et des dépenses du label.
--
--   wm_marche(filtres)                  recrutement : liste filtrée, triée, paginée.
--   wm_fiche_artiste(id)                la fiche détaillée d'un artiste.
--   wm_observer(id)                     paie une observation : les caractéristiques deviennent exactes.
--   wm_suivre(id, etat)                 ajoute ou retire de la liste de suivi.
--   wm_proposer_contrat(id, duree, salaire, prime, signer)   évalue (signer = false) ou signe une offre.
--   wm_liberer(id)                      rompt un contrat (indemnité = la moitié des salaires restants).
--   wm_effectif()                       les artistes sous contrat du joueur.
--   wm_continuer(nombre)                joue la ou les semaines suivantes (recettes, salaires, forme, moral, fins de contrat).
--   wm_finances()                       résumé des 12 dernières semaines et journal.
--   wm_etat()                           (étendu) calendrier, effectif et masse salariale.
--
-- Le temps est celui du serveur : une semaine de jeu passe toutes les `semaine_secondes` secondes réelles (300 au
-- départ, à allonger quand le jeu s'ouvrira : update wm_reglages set semaine_secondes = 1800). Un label ne peut
-- jouer que les semaines déjà écoulées, donc personne ne va plus vite que les autres.
-- Tout est déterministe (aucun random()) : même entrée, même résultat. L'argent du jeu n'a aucun lien avec de l'argent
-- réel, ni avec les WC du site.
--
-- À passer APRÈS wave-manager-socle.sql et wave-manager-perso.sql. Sans danger à rejouer.
-- Les cartes sont retirées : table wm_artistes (3 lignes d'essai) et fonctions de packs supprimées.
-- RETRAIT : select cron.unschedule('wm-profils');
--           drop function public.wm_finances(); drop function public.wm_continuer(integer);
--           drop function public.wm_effectif(); drop function public.wm_liberer(uuid);
--           drop function public.wm_proposer_contrat(uuid, integer, integer, integer, boolean);
--           drop function public.wm_suivre(uuid, boolean); drop function public.wm_observer(uuid);
--           drop function public.wm_fiche_artiste(uuid); drop function public.wm_marche(jsonb);
--           drop function public.wm_attrs_vue(uuid, uuid, jsonb, boolean); drop function public.wm_profils_actualiser();
--           drop function public.wm_bruit(uuid, uuid, text, integer); drop function public.wm_biais_style(integer, text);
--           drop function public.wm_style_nom(integer); drop function public.wm_att(numeric, numeric, uuid, text);
--           drop table public.wm_finances, public.wm_suivis, public.wm_observations, public.wm_contrats, public.wm_profils;
--           alter table public.wm_labels drop column semaine; drop function public.wm_semaine_courante();
--           drop table public.wm_reglages;   (puis rejouer wave-manager-cartes.sql pour retrouver les packs)
-- =====================================================================

-- ---------- 0. Retrait des cartes ----------
drop function if exists public.wm_artistes_liste();
drop function if exists public.wm_ouvrir_pack(text);
drop function if exists public.wm_packs();
drop function if exists public.wm_tirer_rang(numeric[], integer);
drop function if exists public.wm_packs_def();
drop function if exists public.wm_catalogue_artistes();
drop function if exists public.wm_rarete_nom(integer);
drop function if exists public.wm_puissance(bigint, uuid);
drop function if exists public.wm_rang(bigint);
drop table if exists public.wm_artistes;

-- ---------- 1. Calendrier ----------
create table if not exists public.wm_reglages (
  id               boolean primary key default true check (id),
  depart           timestamptz not null default now(),
  semaine_secondes integer not null default 300 check (semaine_secondes >= 10),
  date_depart      date not null default date '2027-01-04'
);
alter table public.wm_reglages enable row level security;
revoke all on public.wm_reglages from anon, authenticated;
insert into public.wm_reglages (id) values (true) on conflict (id) do nothing;

create or replace function public.wm_semaine_courante()
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select 1 + floor(extract(epoch from (now() - r.depart)) / r.semaine_secondes)::integer
  from public.wm_reglages r where r.id;
$$;

alter table public.wm_labels add column if not exists semaine integer not null default public.wm_semaine_courante();

-- ---------- 2. Tables ----------
create table if not exists public.wm_profils (
  artist_id     uuid primary key references public.artists(id) on delete cascade,
  nom           text not null,
  style_id      integer,
  style         text not null,
  niveau        smallint not null,
  potentiel     smallint not null,
  fans          bigint not null default 0,
  nb_sorties    integer not null default 0,
  sorties_12m   integer not null default 0,
  concerts      integer not null default 0,
  anciennete    integer not null default 0,     -- en mois, depuis la première sortie
  attrs         jsonb not null,                 -- 18 caractéristiques de 1 à 20
  loyaute       smallint not null,
  salaire       integer not null,               -- salaire demandé par semaine
  valeur        bigint not null,
  maj           timestamptz not null default now()
);
create index if not exists wm_profils_niveau_idx on public.wm_profils (niveau desc);

create table if not exists public.wm_contrats (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references auth.users(id) on delete cascade,
  artist_id        uuid not null references public.artists(id) on delete cascade,
  debut_semaine    integer not null,
  fin_semaine      integer not null,            -- dernière semaine payée
  salaire          integer not null check (salaire >= 0),   -- par semaine
  prime            integer not null default 0,
  forme            smallint not null default 75,
  moral            smallint not null default 65,
  revenu_derniere  integer not null default 0,
  actif            boolean not null default true,
  fin_motif        text,
  cree_le          timestamptz not null default now()
);
create unique index if not exists wm_contrats_artiste_actif on public.wm_contrats (artist_id) where actif;
create index if not exists wm_contrats_label_idx on public.wm_contrats (user_id) where actif;

create table if not exists public.wm_observations (
  user_id   uuid not null references auth.users(id) on delete cascade,
  artist_id uuid not null references public.artists(id) on delete cascade,
  le        timestamptz not null default now(),
  primary key (user_id, artist_id)
);

create table if not exists public.wm_suivis (
  user_id   uuid not null references auth.users(id) on delete cascade,
  artist_id uuid not null references public.artists(id) on delete cascade,
  le        timestamptz not null default now(),
  primary key (user_id, artist_id)
);

create table if not exists public.wm_finances (
  id        bigint generated always as identity primary key,
  user_id   uuid not null references auth.users(id) on delete cascade,
  semaine   integer not null,
  categorie text not null,
  libelle   text not null,
  montant   bigint not null,
  cree_le   timestamptz not null default now()
);
create index if not exists wm_finances_label_idx on public.wm_finances (user_id, semaine desc, id desc);

alter table public.wm_profils enable row level security;
alter table public.wm_contrats enable row level security;
alter table public.wm_observations enable row level security;
alter table public.wm_suivis enable row level security;
alter table public.wm_finances enable row level security;
revoke all on public.wm_profils, public.wm_contrats, public.wm_observations, public.wm_suivis, public.wm_finances from anon, authenticated;

-- ---------- 3. Outils internes ----------

-- Une caractéristique : base + biais + petit écart propre à l'artiste (±2,4), bornée de 1 à 20.
create or replace function public.wm_att(p_base numeric, p_biais numeric, p_id uuid, p_cle text)
returns smallint
language sql
immutable
set search_path = public
as $$
  select greatest(1, least(20, round(
    p_base + p_biais + (((hashtext(p_id::text || ':' || p_cle) & 2147483647) % 71) - 35) / 35.0 * 2.4
  )))::smallint;
$$;

create or replace function public.wm_style_nom(p_style integer)
returns text
language sql
immutable
set search_path = public
as $$
  select case p_style
    when 116 then 'Rap' when 132 then 'Pop' when 165 then 'R&B' when 106 then 'Électro' when 113 then 'Dance'
    when 2 then 'Afro' when 85 then 'Alternatif' when 144 then 'Reggae' when 152 then 'Rock' when 98 then 'Classique'
    when 129 then 'Jazz' when 197 then 'Latino' when 169 then 'Soul' when 16 then 'Asiatique'
    else 'Variété' end;
$$;

-- Ce que chaque style apporte à chaque caractéristique (le rap fait un meilleur flow, l'électro une meilleure production…).
create or replace function public.wm_biais_style(p_style integer, p_cle text)
returns numeric
language sql
immutable
set search_path = public
as $$
  select coalesce((((case p_style
    when 116 then '{"flow":3,"ecriture":2,"rythme":1,"communication":1}'
    when 132 then '{"melodie":3,"charisme":1,"image":2}'
    when 165 then '{"melodie":2,"flow":2,"charisme":1}'
    when 106 then '{"production":3,"rythme":2,"energie":1}'
    when 113 then '{"production":2,"rythme":2,"energie":2}'
    when 2   then '{"rythme":2,"energie":1,"charisme":1}'
    when 85  then '{"creativite":2,"ecriture":1,"polyvalence":1}'
    when 144 then '{"rythme":2,"melodie":1}'
    when 152 then '{"energie":2,"presence":2,"melodie":1}'
    when 98  then '{"melodie":3,"ecriture":1}'
    when 129 then '{"polyvalence":2,"melodie":2,"creativite":1}'
    when 197 then '{"rythme":2,"charisme":1,"energie":1}'
    when 169 then '{"melodie":2,"flow":1,"presence":1}'
    else '{}' end)::jsonb) ->> p_cle)::numeric, 0);
$$;

-- Bruit propre à un joueur et à un artiste (0 .. p_n - 1) : sert aux fourchettes d'un artiste non observé.
create or replace function public.wm_bruit(p_user uuid, p_id uuid, p_cle text, p_n integer)
returns integer
language sql
immutable
set search_path = public
as $$
  select (hashtext(p_user::text || ':' || p_id::text || ':' || p_cle) & 2147483647) % p_n;
$$;

-- Les caractéristiques telles que le joueur les voit : exactes, ou en fourchette de 3 points s'il n'a pas observé l'artiste.
create or replace function public.wm_attrs_vue(p_user uuid, p_id uuid, p_attrs jsonb, p_exact boolean)
returns jsonb
language sql
immutable
set search_path = public
as $$
  select coalesce(jsonb_object_agg(
    e.key,
    case when p_exact then jsonb_build_object('v', e.value::int)
    else jsonb_build_object(
      'lo', greatest(1, e.value::int - public.wm_bruit(p_user, p_id, 'a:' || e.key, 4)),
      'hi', least(20, greatest(1, e.value::int - public.wm_bruit(p_user, p_id, 'a:' || e.key, 4)) + 3))
    end
  ), '{}'::jsonb)
  from jsonb_each_text(p_attrs) e;
$$;

-- ---------- 4. Les profils d'artistes ----------
create or replace function public.wm_profils_actualiser()
returns integer
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_n integer;
begin
  with base as (
    select a.id,
           coalesce(nullif(a.display_name, ''), a.instagram_handle) as nom,
           a.instagram_handle as h,
           coalesce(a.deezer_fans, 0) as fans,
           (coalesce(a.tiktok_url, '') <> '')::int + (coalesce(a.youtube_url, '') <> '')::int + (coalesce(a.twitter_url, '') <> '')::int as reseaux
    from public.artists a
    where not coalesce(a.banni, false)
      and coalesce(a.francophone, true)
      and coalesce(nullif(a.display_name, ''), a.instagram_handle) is not null
  ),
  stats as (
    select b.id, b.nom, b.fans, b.reseaux,
           coalesce(s.nb, 0) as nb, coalesce(s.r12, 0) as r12, coalesce(s.feats, 0) as feats, coalesce(s.nbg, 0) as nbg,
           coalesce((current_date - s.premiere) / 30, 0) as anc,
           s.style_id,
           coalesce(c.n, 0) as concerts
    from base b
    left join lateral (
      select count(*) as nb,
             count(*) filter (where coalesce(x.release_date, x.created_at::date) >= current_date - 365) as r12,
             count(*) filter (where jsonb_typeof(x.featuring) = 'array' and jsonb_array_length(x.featuring) > 0) as feats,
             count(distinct x.genre_id) filter (where x.genre_id > 0) as nbg,
             min(coalesce(x.release_date, x.created_at::date)) as premiere,
             (select g.genre_id from public.submissions g
               where g.status = 'approved' and g.artist_handle = b.h and g.genre_id > 0
               group by g.genre_id order by count(*) desc, g.genre_id limit 1) as style_id
      from public.submissions x
      where x.status = 'approved' and x.artist_handle = b.h and not coalesce(x.banni, false)
    ) s on true
    left join lateral (select count(*) as n from public.artiste_concerts k where k.artist_handle = b.h) c on true
  ),
  niv as (
    select s.*,
           greatest(1, least(99, round(
             20 + 75 * least(1::numeric, greatest(0::numeric, (ln(greatest(s.fans, 1000)::numeric) - 6.9) / 9.4))
                + ((hashtext(s.id::text) & 2147483647) % 7) - 3
           )))::int as niveau
    from stats s
  ),
  pot as (
    select n.*,
           least(99, n.niveau + greatest(0, round(
             (greatest(0::numeric, 14 - n.anc / 8.0) + least(n.r12, 10) * 0.8 + ((hashtext(n.id::text || ':pot') & 2147483647) % 9))
             * (1 - n.niveau / 115.0)
           )::int))::int as potentiel
    from niv n
  ),
  att as (
    select p.*, p.niveau / 5.0 as b,
           public.wm_style_nom(p.style_id) as style_nom
    from pot p
  ),
  calc as (
    select t.*,
      jsonb_build_object(
        'flow',              public.wm_att(t.b, public.wm_biais_style(t.style_id, 'flow'), t.id, 'flow'),
        'ecriture',          public.wm_att(t.b, public.wm_biais_style(t.style_id, 'ecriture') + least(t.nb, 80) / 80.0 * 1.5 - 0.5, t.id, 'ecriture'),
        'melodie',           public.wm_att(t.b, public.wm_biais_style(t.style_id, 'melodie'), t.id, 'melodie'),
        'rythme',            public.wm_att(t.b, public.wm_biais_style(t.style_id, 'rythme'), t.id, 'rythme'),
        'production',        public.wm_att(t.b, public.wm_biais_style(t.style_id, 'production'), t.id, 'production'),
        'polyvalence',       public.wm_att(t.b, public.wm_biais_style(t.style_id, 'polyvalence') + least(greatest(t.nbg - 1, 0), 4) * 0.9 + least(t.feats, 12) * 0.12, t.id, 'polyvalence'),
        'creativite',        public.wm_att(t.b, public.wm_biais_style(t.style_id, 'creativite') + least(greatest(t.nbg - 1, 0), 4) * 0.5 + (t.potentiel - t.niveau) / 12.0, t.id, 'creativite'),
        'regularite',        public.wm_att(t.b, (least(t.r12, 12) - 4) * 0.35, t.id, 'regularite'),
        'sang_froid',        public.wm_att(t.b, least(t.anc, 120) / 120.0 * 2 - 0.5, t.id, 'sang_froid'),
        'determination',     public.wm_att(t.b, (least(t.nb, 60) / 60.0 - 0.3) * 4, t.id, 'determination'),
        'professionnalisme', public.wm_att(t.b, least(t.anc, 72) / 72.0 * 1.6 + case when t.r12 >= 4 then 1 else 0 end - 0.6, t.id, 'professionnalisme'),
        'ambition',          public.wm_att(t.b, (t.potentiel - t.niveau) / 7.0 - 0.5, t.id, 'ambition'),
        'presence',          public.wm_att(t.b, public.wm_biais_style(t.style_id, 'presence') + least(t.concerts, 25) * 0.12, t.id, 'presence'),
        'charisme',          public.wm_att(t.b, public.wm_biais_style(t.style_id, 'charisme') + t.reseaux * 0.3 + least(t.concerts, 25) * 0.05, t.id, 'charisme'),
        'endurance',         public.wm_att(t.b, least(t.concerts, 25) * 0.1 + least(t.r12, 12) * 0.1 - 0.5, t.id, 'endurance'),
        'energie',           public.wm_att(t.b, public.wm_biais_style(t.style_id, 'energie') + least(t.concerts, 25) * 0.06, t.id, 'energie'),
        'image',             public.wm_att(t.b, public.wm_biais_style(t.style_id, 'image') + t.reseaux * 0.8 - 0.5, t.id, 'image'),
        'communication',     public.wm_att(t.b, public.wm_biais_style(t.style_id, 'communication') + least(t.feats, 15) * 0.12 + t.reseaux * 0.5 - 0.5, t.id, 'communication')
      ) as attrs,
      (1 + ((hashtext(t.id::text || ':loyaute') & 2147483647) % 20))::int as loyaute,
      (round(60 * exp(0.058 * t.niveau) / 10) * 10)::int as salaire
    from att t
  )
  insert into public.wm_profils (artist_id, nom, style_id, style, niveau, potentiel, fans, nb_sorties, sorties_12m, concerts,
                                 anciennete, attrs, loyaute, salaire, valeur, maj)
  select c.id, c.nom, c.style_id, c.style_nom, c.niveau, c.potentiel, c.fans, c.nb, c.r12, c.concerts,
         c.anc, c.attrs, c.loyaute, c.salaire, (round(c.salaire * 78 / 100.0) * 100)::bigint, now()
  from calc c
  on conflict (artist_id) do update set
    nom = excluded.nom, style_id = excluded.style_id, style = excluded.style, niveau = excluded.niveau,
    potentiel = excluded.potentiel, fans = excluded.fans, nb_sorties = excluded.nb_sorties, sorties_12m = excluded.sorties_12m,
    concerts = excluded.concerts, anciennete = excluded.anciennete, attrs = excluded.attrs, loyaute = excluded.loyaute,
    salaire = excluded.salaire, valeur = excluded.valeur, maj = now();
  get diagnostics v_n = row_count;

  -- Un artiste banni ou devenu non francophone sort du jeu, sauf s'il est sous contrat.
  delete from public.wm_profils p
  where not exists (
          select 1 from public.artists a
          where a.id = p.artist_id and not coalesce(a.banni, false) and coalesce(a.francophone, true))
    and not exists (select 1 from public.wm_contrats c where c.artist_id = p.artist_id and c.actif);

  return v_n;
end $$;

-- ---------- 5. Recrutement ----------
create or replace function public.wm_marche(p_filtres jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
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
  v_argent bigint;
  v_total integer;
  v_lignes jsonb;
begin
  if v_uid is null then raise exception 'Connecte-toi pour recruter.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  select argent into v_argent from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  if v_tri not in ('niveau', 'pot', 'fans', 'salaire', 'valeur', 'nom') then v_tri := 'niveau'; end if;

  with l as (
    select p.*, a.photo_url,
           ct.user_id as ct_user, lb.nom as ct_label,
           (coalesce(ct.user_id = v_uid, false) or o.user_id is not null) as observe,
           (s.user_id is not null) as suivi,
           p.potentiel + public.wm_bruit(v_uid, p.artist_id, 'pot', 13) - 6 as pot_est
    from public.wm_profils p
    join public.artists a on a.id = p.artist_id
    left join public.wm_contrats ct on ct.artist_id = p.artist_id and ct.actif
    left join public.wm_labels lb on lb.user_id = ct.user_id
    left join public.wm_observations o on o.user_id = v_uid and o.artist_id = p.artist_id
    left join public.wm_suivis s on s.user_id = v_uid and s.artist_id = p.artist_id
    where p.niveau between v_nmin and v_nmax
      and (v_style is null or p.style_id is not distinct from v_style)
      and (v_q = '' or translate(lower(p.nom), 'àâäéèêëîïôöùûüç', 'aaaeeeeiioouuuc') like '%' || v_q || '%')
      and (not v_libres or ct.id is null)
      and (not v_suivis or s.user_id is not null)
      and (not v_abordable or p.salaire * 6 <= v_argent)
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
           'statut', case when g.ct_user = v_uid then 'a_moi' when g.ct_user is not null then 'pris' else 'libre' end,
           'label', case when g.ct_user is not null and g.ct_user <> v_uid then g.ct_label end,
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
end $$;

-- La fiche détaillée d'un artiste.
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
  v_autre text;
  v_obs boolean;
  v_exact boolean;
  v_ratio numeric;
  v_pot integer;
  v_cout bigint;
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
  v_obs := exists (select 1 from public.wm_observations where user_id = v_uid and artist_id = p_id);
  v_exact := v_obs or (v_ct.id is not null and v_ct.user_id = v_uid);
  v_pot := v_p.potentiel + public.wm_bruit(v_uid, p_id, 'pot', 13) - 6;
  v_ratio := 1 + greatest(0, v_p.niveau - 35 - v_label.notoriete) * 0.02;
  v_cout := greatest(100, round(v_p.salaire * 0.4, -1))::bigint;

  return jsonb_build_object(
    'id', p_id, 'nom', v_p.nom, 'photo', v_a.photo_url, 'ville', v_a.ville,
    'bio', left(coalesce(v_a.bio, ''), 260),
    'style', v_p.style, 'niveau', v_p.niveau, 'fans', v_p.fans,
    'nb_sorties', v_p.nb_sorties, 'sorties_12m', v_p.sorties_12m, 'concerts', v_p.concerts, 'anciennete', v_p.anciennete,
    'valeur', v_p.valeur, 'salaire', v_p.salaire, 'prime', v_p.salaire * 6,
    'revenu_estime', round(v_p.salaire * 1.5 * 0.86),
    'pot', case when v_exact then v_p.potentiel else greatest(1, least(99, v_pot)) end,
    'pot_lo', case when v_exact then v_p.potentiel else greatest(1, v_pot - 6) end,
    'pot_hi', case when v_exact then v_p.potentiel else least(99, v_pot + 6) end,
    'observe', v_exact, 'cout_observation', v_cout,
    'loyaute', case when v_exact then v_p.loyaute end,
    'attrs', public.wm_attrs_vue(v_uid, p_id, v_p.attrs, v_exact),
    'statut', case when v_ct.id is null then 'libre' when v_ct.user_id = v_uid then 'a_moi' else 'pris' end,
    'label', v_autre,
    'suivi', exists (select 1 from public.wm_suivis where user_id = v_uid and artist_id = p_id),
    'attrait', case when v_ratio <= 1 then 'interesse' when v_ratio <= 1.3 then 'reticent' else 'hors_de_portee' end,
    'exigence', round(v_ratio, 2),
    'contrat', case when v_ct.id is not null and v_ct.user_id = v_uid then jsonb_build_object(
        'salaire', v_ct.salaire, 'prime', v_ct.prime, 'debut', v_ct.debut_semaine, 'fin', v_ct.fin_semaine,
        'restant', greatest(0, v_ct.fin_semaine - v_label.semaine + 1),
        'forme', v_ct.forme, 'moral', v_ct.moral, 'revenu', v_ct.revenu_derniere,
        'indemnite', round(greatest(0, v_ct.fin_semaine - v_label.semaine + 1) * v_ct.salaire * 0.5)
      ) end,
    'argent', v_label.argent, 'notoriete', v_label.notoriete
  );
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
  insert into public.wm_finances (user_id, semaine, categorie, libelle, montant)
  values (v_uid, (select semaine from public.wm_labels where user_id = v_uid), 'observation', 'Observation de ' || v_p.nom, -v_cout);
  return public.wm_fiche_artiste(p_id);
end $$;

create or replace function public.wm_suivre(p_id uuid, p_etat boolean)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Connecte-toi pour suivre un artiste.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  if not exists (select 1 from public.wm_profils where artist_id = p_id) then raise exception 'Cet artiste n''est pas disponible dans le jeu.'; end if;
  if p_etat then
    insert into public.wm_suivis (user_id, artist_id) values (v_uid, p_id) on conflict do nothing;
  else
    delete from public.wm_suivis where user_id = v_uid and artist_id = p_id;
  end if;
  return jsonb_build_object('suivi', p_etat);
end $$;

-- ---------- 6. Contrats ----------
-- Évalue ou signe une offre. L'artiste exige un salaire d'autant plus élevé que son niveau dépasse la notoriété
-- de ton label (au-delà de 35 : +2 % par point d'écart). La prime à la signature et la durée comptent aussi.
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
    v_verdict := 'contre'; v_msg := 'Il veut mieux : il demande ' || (v_contre->>'salaire') || ' $ par semaine et ' || (v_contre->>'prime') || ' $ de prime.';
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
         set fin_semaine = greatest(fin_semaine, v_label.semaine) + p_duree, salaire = p_salaire, prime = p_prime,
             moral = least(100, moral + 5)
       where id = v_ct.id;
    else
      insert into public.wm_contrats (user_id, artist_id, debut_semaine, fin_semaine, salaire, prime, moral)
      values (v_uid, p_id, v_label.semaine, v_label.semaine + p_duree - 1, p_salaire, p_prime, v_moral);
      delete from public.wm_suivis where user_id = v_uid and artist_id = p_id;
    end if;
    if p_prime > 0 then
      insert into public.wm_finances (user_id, semaine, categorie, libelle, montant)
      values (v_uid, v_label.semaine, 'primes', case when v_renouv then 'Prime de prolongation : ' else 'Prime de signature : ' end || v_p.nom, -p_prime);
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
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  select * into v_ct from public.wm_contrats where artist_id = p_id and user_id = v_uid and actif;
  if not found then raise exception 'Cet artiste n''est pas sous contrat chez toi.'; end if;
  select nom into v_nom from public.wm_profils where artist_id = p_id;
  v_indemnite := round(greatest(0, v_ct.fin_semaine - v_label.semaine + 1) * v_ct.salaire * 0.5);
  if v_label.argent < v_indemnite then raise exception 'Pas assez d''argent pour l''indemnité de rupture (% $).', v_indemnite; end if;
  update public.wm_labels set argent = argent - v_indemnite where user_id = v_uid returning argent into v_label.argent;
  update public.wm_contrats set actif = false, fin_motif = 'rupture' where id = v_ct.id;
  if v_indemnite > 0 then
    insert into public.wm_finances (user_id, semaine, categorie, libelle, montant)
    values (v_uid, v_label.semaine, 'indemnites', 'Rupture du contrat de ' || coalesce(v_nom, 'l''artiste'), -v_indemnite);
  end if;
  return jsonb_build_object('argent', v_label.argent, 'indemnite', v_indemnite);
end $$;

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
        'niveau', p.niveau, 'pot', p.potentiel, 'fans', p.fans,
        'forme', c.forme, 'moral', c.moral, 'salaire', c.salaire, 'revenu', c.revenu_derniere,
        'fin', c.fin_semaine, 'restant', greatest(0, c.fin_semaine - v_label.semaine + 1)
      ) order by p.niveau desc, p.nom)
      from public.wm_contrats c
      join public.wm_profils p on p.artist_id = c.artist_id
      join public.artists a on a.id = c.artist_id
      where c.user_id = v_uid and c.actif
    ), '[]'::jsonb)
  );
end $$;

-- ---------- 7. Le temps qui passe ----------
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
  v_rev integer;
  v_alea numeric;
  v_forme integer;
  v_moral integer;
  v_cible numeric;
  v_rev_tot bigint;
  v_sal_tot bigint;
  v_charges integer := 100;
  v_solde bigint;
  v_ev jsonb;
  v_rapports jsonb := '[]'::jsonb;
  v_date date;
  v_depart date;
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
    v_rev_tot := 0; v_sal_tot := 0; v_ev := '[]'::jsonb;

    for v_ct in
      select c.*, p.salaire as dem, p.nom
      from public.wm_contrats c join public.wm_profils p on p.artist_id = c.artist_id
      where c.user_id = v_uid and c.actif
      order by c.id
    loop
      v_alea := ((hashtext(v_uid::text || ':' || v_ct.artist_id::text || ':' || v_sem) & 2147483647) % 1000) / 1000.0;
      v_rev := round(v_ct.dem * 1.5 * (0.55 + 0.45 * v_ct.forme / 100.0) * (0.8 + 0.4 * v_alea)
                     * case when v_ct.moral < 40 then 0.85 else 1 end);
      v_rev_tot := v_rev_tot + v_rev;
      v_sal_tot := v_sal_tot + v_ct.salaire;

      v_forme := greatest(20, least(100, round(
        v_ct.forme + (75 - v_ct.forme) * 0.15
        + ((hashtext(v_uid::text || ':' || v_ct.artist_id::text || ':' || v_sem || ':f') & 2147483647) % 17) - 8)));
      v_cible := greatest(10, least(100, 60 + (v_ct.salaire::numeric / v_ct.dem - 1) * 50));
      v_moral := greatest(5, least(100, round(
        v_ct.moral + (v_cible - v_ct.moral) * 0.2
        + ((hashtext(v_uid::text || ':' || v_ct.artist_id::text || ':' || v_sem || ':m') & 2147483647) % 7) - 3)));

      if v_moral < 35 and v_ct.moral >= 35 then
        v_ev := v_ev || jsonb_build_array(v_ct.nom || ' a le moral bas : augmente son salaire ou prolonge-le.');
      end if;
      if v_ct.fin_semaine - v_sem = 0 then
        v_ev := v_ev || jsonb_build_array('Le contrat de ' || v_ct.nom || ' arrive à terme : il quitte ton label.');
        update public.wm_contrats set actif = false, fin_motif = 'terme', forme = v_forme, moral = v_moral, revenu_derniere = v_rev where id = v_ct.id;
      else
        if v_ct.fin_semaine - v_sem in (4, 12) then
          v_ev := v_ev || jsonb_build_array('Le contrat de ' || v_ct.nom || ' se termine dans ' || (v_ct.fin_semaine - v_sem) || ' semaines.');
        end if;
        update public.wm_contrats set forme = v_forme, moral = v_moral, revenu_derniere = v_rev where id = v_ct.id;
      end if;
    end loop;

    v_solde := v_rev_tot - v_sal_tot - v_charges;
    update public.wm_labels
       set argent = argent + v_solde, semaine = v_sem + 1,
           notoriete = greatest(0, notoriete + case when v_solde > 0 then 1 else -1 end)
     where user_id = v_uid
     returning * into v_label;

    if v_rev_tot > 0 then
      insert into public.wm_finances (user_id, semaine, categorie, libelle, montant) values (v_uid, v_sem, 'revenus', 'Revenus des artistes', v_rev_tot);
    end if;
    if v_sal_tot > 0 then
      insert into public.wm_finances (user_id, semaine, categorie, libelle, montant) values (v_uid, v_sem, 'salaires', 'Salaires des artistes', -v_sal_tot);
    end if;
    insert into public.wm_finances (user_id, semaine, categorie, libelle, montant) values (v_uid, v_sem, 'charges', 'Loyer et frais du bureau', -v_charges);

    v_date := v_depart + (v_sem - 1) * 7;
    v_rapports := v_rapports || jsonb_build_array(jsonb_build_object(
      'semaine', v_sem, 'date', v_date, 'revenus', v_rev_tot, 'salaires', v_sal_tot, 'charges', v_charges,
      'solde', v_solde, 'evenements', v_ev));
  end loop;

  return jsonb_build_object('semaine', v_label.semaine, 'argent', v_label.argent, 'notoriete', v_label.notoriete, 'rapports', v_rapports);
end $$;

create or replace function public.wm_finances()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_depart date;
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir tes finances.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  select * into v_label from public.wm_labels where user_id = v_uid;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  select date_depart into v_depart from public.wm_reglages where id;
  return jsonb_build_object(
    'argent', v_label.argent, 'semaine', v_label.semaine,
    'semaines', coalesce((
      select jsonb_agg(x order by x.semaine desc) from (
        select f.semaine, (v_depart + (f.semaine - 1) * 7)::text as date,
               coalesce(sum(f.montant) filter (where f.categorie = 'revenus'), 0) as revenus,
               coalesce(-sum(f.montant) filter (where f.categorie = 'salaires'), 0) as salaires,
               coalesce(-sum(f.montant) filter (where f.categorie = 'charges'), 0) as charges,
               coalesce(-sum(f.montant) filter (where f.categorie not in ('revenus', 'salaires', 'charges')), 0) as autres,
               sum(f.montant) as solde
        from public.wm_finances f where f.user_id = v_uid
        group by f.semaine order by f.semaine desc limit 12
      ) x
    ), '[]'::jsonb),
    'journal', coalesce((
      select jsonb_agg(jsonb_build_object('semaine', j.semaine, 'libelle', j.libelle, 'montant', j.montant) order by j.id desc)
      from (select * from public.wm_finances where user_id = v_uid order by id desc limit 30) j
    ), '[]'::jsonb)
  );
end $$;

-- ---------- 8. L'état du joueur (étendu) ----------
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
      'effectif', (select count(*) from public.wm_contrats c where c.user_id = v_uid and c.actif),
      'masse_salariale', coalesce((select sum(c.salaire) from public.wm_contrats c where c.user_id = v_uid and c.actif), 0)
    ) end
  );
end $$;

-- ---------- 9. Droits et tâche de nuit ----------
revoke all on function public.wm_semaine_courante()                                   from public, anon, authenticated;
revoke all on function public.wm_att(numeric, numeric, uuid, text)                    from public, anon, authenticated;
revoke all on function public.wm_style_nom(integer)                                   from public, anon, authenticated;
revoke all on function public.wm_biais_style(integer, text)                           from public, anon, authenticated;
revoke all on function public.wm_bruit(uuid, uuid, text, integer)                     from public, anon, authenticated;
revoke all on function public.wm_attrs_vue(uuid, uuid, jsonb, boolean)                from public, anon, authenticated;
revoke all on function public.wm_profils_actualiser()                                 from public, anon, authenticated;
revoke all on function public.wm_marche(jsonb)                                        from public, anon;
revoke all on function public.wm_fiche_artiste(uuid)                                  from public, anon;
revoke all on function public.wm_observer(uuid)                                       from public, anon;
revoke all on function public.wm_suivre(uuid, boolean)                                from public, anon;
revoke all on function public.wm_proposer_contrat(uuid, integer, integer, integer, boolean) from public, anon;
revoke all on function public.wm_liberer(uuid)                                        from public, anon;
revoke all on function public.wm_effectif()                                           from public, anon;
revoke all on function public.wm_continuer(integer)                                   from public, anon;
revoke all on function public.wm_finances()                                           from public, anon;
revoke all on function public.wm_etat()                                               from public, anon;
grant execute on function public.wm_marche(jsonb)                                     to authenticated;
grant execute on function public.wm_fiche_artiste(uuid)                               to authenticated;
grant execute on function public.wm_observer(uuid)                                    to authenticated;
grant execute on function public.wm_suivre(uuid, boolean)                             to authenticated;
grant execute on function public.wm_proposer_contrat(uuid, integer, integer, integer, boolean) to authenticated;
grant execute on function public.wm_liberer(uuid)                                     to authenticated;
grant execute on function public.wm_effectif()                                        to authenticated;
grant execute on function public.wm_continuer(integer)                                to authenticated;
grant execute on function public.wm_finances()                                        to authenticated;
grant execute on function public.wm_etat()                                            to authenticated;

select public.wm_profils_actualiser();
select cron.schedule('wm-profils', '15 4 * * *', 'select public.wm_profils_actualiser()');
