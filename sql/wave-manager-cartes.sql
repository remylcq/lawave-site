-- =====================================================================
-- La Wave — Wave Manager : les artistes en cartes et les packs
--
-- Chaque artiste francophone du site (non banni) est une carte. Sa rareté et sa puissance se calculent
-- tout seules d'après ses fans Deezer (déjà tenus à jour par le site) : un artiste qui monte dans la vraie vie
-- monte dans le jeu. Le joueur ouvre des packs avec l'argent de son label ; une carte déjà possédée
-- devient un doublon et fait monter le prestige de l'artiste (prestige = exemplaires - 1).
--
--   wm_artistes             les artistes possédés par chaque compte (+ nombre d'exemplaires). Aucun droit direct.
--   wm_rang(fans)           interne : rareté de 1 (commune) à 5 (légendaire).
--                           < 50 k fans : 1 ; < 300 k : 2 ; < 1 M : 3 ; < 3 M : 4 ; au-delà : 5.
--   wm_puissance(fans, id)  interne : 1..99, échelle logarithmique des fans (+/- 3 selon l'identifiant).
--   wm_rarete_nom(rang)     interne : libellé français de la rareté.
--   wm_catalogue_artistes() interne : les artistes jouables (non bannis, francophones) avec rang et puissance.
--   wm_packs_def()          interne : les packs (prix, nombre de cartes, rareté garantie, probabilités).
--   wm_tirer_rang()         interne : tire une rareté selon les probabilités d'un pack.
--   wm_packs()              les packs à vendre (sans les probabilités).
--   wm_ouvrir_pack(id)      paie le pack (retrait atomique), tire les artistes, renvoie l'argent restant et les cartes.
--   wm_artistes_liste()     la collection du compte : total jouable, possédés, et chaque artiste avec son prestige.
--
-- L'argent du jeu n'a aucun lien avec de l'argent réel, ni avec les WC du site. Tout le hasard est tiré ici.
-- À passer APRÈS wave-manager-socle.sql. Sans danger à rejouer.
-- RETRAIT : drop function public.wm_artistes_liste(); drop function public.wm_ouvrir_pack(text);
--           drop function public.wm_packs(); drop function public.wm_tirer_rang(numeric[], integer);
--           drop function public.wm_packs_def(); drop function public.wm_catalogue_artistes();
--           drop function public.wm_rarete_nom(integer); drop function public.wm_puissance(bigint, uuid);
--           drop function public.wm_rang(bigint); drop table public.wm_artistes;
-- =====================================================================

create table if not exists public.wm_artistes (
  user_id      uuid not null references auth.users(id) on delete cascade,
  artist_id    uuid not null references public.artists(id) on delete cascade,
  exemplaires  integer not null default 1 check (exemplaires >= 1),
  obtenu_le    timestamptz not null default now(),
  primary key (user_id, artist_id)
);

alter table public.wm_artistes enable row level security;
revoke all on public.wm_artistes from anon, authenticated;

create or replace function public.wm_rang(p_fans bigint)
returns integer
language sql
immutable
set search_path = public
as $$
  select case
    when coalesce(p_fans, 0) >= 3000000 then 5
    when coalesce(p_fans, 0) >= 1000000 then 4
    when coalesce(p_fans, 0) >= 300000  then 3
    when coalesce(p_fans, 0) >= 50000   then 2
    else 1
  end;
$$;

create or replace function public.wm_puissance(p_fans bigint, p_id uuid)
returns integer
language sql
immutable
set search_path = public
as $$
  select greatest(1, least(99, round(
    20 + 75 * least(1::numeric, greatest(0::numeric, (ln(greatest(coalesce(p_fans, 0), 1000)::numeric) - 6.9) / 9.4))
       + ((hashtext(p_id::text) & 2147483647) % 7) - 3
  )::integer));
$$;

create or replace function public.wm_rarete_nom(p_rang integer)
returns text
language sql
immutable
set search_path = public
as $$
  select (array['Commune', 'Peu commune', 'Rare', 'Épique', 'Légendaire'])[greatest(1, least(5, p_rang))];
$$;

create or replace function public.wm_catalogue_artistes()
returns table (id uuid, nom text, photo text, fans bigint, rang integer, puissance integer)
language sql
stable
security definer
set search_path = public
as $$
  select a.id,
         coalesce(nullif(a.display_name, ''), a.instagram_handle),
         a.photo_url,
         a.deezer_fans,
         public.wm_rang(a.deezer_fans),
         public.wm_puissance(a.deezer_fans, a.id)
  from public.artists a
  where coalesce(a.banni, false) = false
    and coalesce(a.francophone, true) = true
    and coalesce(nullif(a.display_name, ''), a.instagram_handle) is not null;
$$;

-- Les packs. poids = chance relative de tirer chaque rareté (commune … légendaire) ;
-- garantie = rareté minimale de la dernière carte si aucune des précédentes ne l'atteint.
create or replace function public.wm_packs_def()
returns jsonb
language sql
immutable
set search_path = public
as $$
  select '[
    {"id":"decouverte","nom":"Pack Découverte","prix":500,"cartes":3,"garantie":1,"poids":[62,25,10,2.7,0.3],"texte":"3 artistes au hasard."},
    {"id":"pro","nom":"Pack Pro","prix":2000,"cartes":4,"garantie":3,"poids":[30,35,25,8.5,1.5],"texte":"4 artistes dont 1 Rare ou mieux."},
    {"id":"elite","nom":"Pack Élite","prix":8000,"cartes":5,"garantie":4,"poids":[10,25,40,20,5],"texte":"5 artistes dont 1 Épique ou mieux."}
  ]'::jsonb;
$$;

create or replace function public.wm_tirer_rang(p_poids numeric[], p_min integer)
returns integer
language plpgsql
volatile
set search_path = public
as $$
declare
  v_total numeric := 0;
  v_tirage numeric;
  v_cumul numeric := 0;
  i integer;
begin
  for i in greatest(1, p_min)..5 loop v_total := v_total + p_poids[i]; end loop;
  v_tirage := random() * v_total;
  for i in greatest(1, p_min)..5 loop
    v_cumul := v_cumul + p_poids[i];
    if v_tirage < v_cumul then return i; end if;
  end loop;
  return 5;
end $$;

create or replace function public.wm_packs()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'Connecte-toi pour voir les packs.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  return jsonb_build_object('packs', (
    select jsonb_agg(e - 'poids' - 'garantie') from jsonb_array_elements(public.wm_packs_def()) e
  ));
end $$;

create or replace function public.wm_ouvrir_pack(p_pack text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_pack jsonb;
  v_prix bigint;
  v_n integer;
  v_garantie integer;
  v_poids numeric[];
  v_argent bigint;
  v_i integer;
  v_min integer;
  v_garanti boolean := false;
  v_rang integer;
  v_art record;
  v_ex integer;
  v_cartes jsonb := '[]'::jsonb;
begin
  if v_uid is null then raise exception 'Connecte-toi pour ouvrir un pack.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;

  select e into v_pack from jsonb_array_elements(public.wm_packs_def()) e where e->>'id' = p_pack;
  if v_pack is null then raise exception 'Ce pack n''existe pas.'; end if;
  v_prix := (v_pack->>'prix')::bigint;
  v_n := (v_pack->>'cartes')::integer;
  v_garantie := (v_pack->>'garantie')::integer;
  select array_agg(t.x::numeric order by t.ord) into v_poids from jsonb_array_elements_text(v_pack->'poids') with ordinality t(x, ord);

  -- Paiement atomique : une seule ligne modifiée, jamais d'argent négatif, même avec deux requêtes en même temps.
  update public.wm_labels set argent = argent - v_prix where user_id = v_uid and argent >= v_prix returning argent into v_argent;
  if not found then
    if not exists (select 1 from public.wm_labels where user_id = v_uid) then raise exception 'Crée d''abord ton label.'; end if;
    raise exception 'Pas assez d''argent pour ce pack.';
  end if;

  for v_i in 1..v_n loop
    v_min := case when v_i = v_n and not v_garanti then v_garantie else 1 end;
    v_rang := public.wm_tirer_rang(v_poids, v_min);
    select * into v_art from public.wm_catalogue_artistes() c where c.rang = v_rang order by random() limit 1;
    if not found then
      select * into v_art from public.wm_catalogue_artistes() c where c.rang >= v_min order by random() limit 1;
    end if;
    if not found then raise exception 'Aucun artiste disponible pour le moment.'; end if;   -- annule aussi le paiement
    if v_art.rang >= v_garantie then v_garanti := true; end if;

    insert into public.wm_artistes (user_id, artist_id) values (v_uid, v_art.id)
    on conflict (user_id, artist_id) do update set exemplaires = public.wm_artistes.exemplaires + 1
    returning exemplaires into v_ex;

    v_cartes := v_cartes || jsonb_build_object(
      'id', v_art.id, 'nom', v_art.nom, 'photo', v_art.photo,
      'rang', v_art.rang, 'rarete', public.wm_rarete_nom(v_art.rang), 'puissance', v_art.puissance,
      'nouveau', v_ex = 1, 'exemplaires', v_ex, 'prestige', v_ex - 1
    );
  end loop;

  return jsonb_build_object('argent', v_argent, 'cartes', v_cartes);
end $$;

create or replace function public.wm_artistes_liste()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Connecte-toi pour voir tes artistes.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;

  return jsonb_build_object(
    'total', (select count(*) from public.wm_catalogue_artistes()),
    'possedes', (select count(*) from public.wm_artistes a join public.wm_catalogue_artistes() c on c.id = a.artist_id where a.user_id = v_uid),
    'artistes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'nom', c.nom, 'photo', c.photo,
        'rang', c.rang, 'rarete', public.wm_rarete_nom(c.rang), 'puissance', c.puissance,
        'exemplaires', a.exemplaires, 'prestige', a.exemplaires - 1
      ) order by c.rang desc, c.fans desc nulls last, c.nom)
      from public.wm_artistes a join public.wm_catalogue_artistes() c on c.id = a.artist_id
      where a.user_id = v_uid
    ), '[]'::jsonb)
  );
end $$;

revoke all on function public.wm_rang(bigint)                  from public, anon, authenticated;
revoke all on function public.wm_puissance(bigint, uuid)       from public, anon, authenticated;
revoke all on function public.wm_rarete_nom(integer)           from public, anon, authenticated;
revoke all on function public.wm_catalogue_artistes()          from public, anon, authenticated;
revoke all on function public.wm_packs_def()                   from public, anon, authenticated;
revoke all on function public.wm_tirer_rang(numeric[], integer) from public, anon, authenticated;
revoke all on function public.wm_packs()                       from public, anon;
revoke all on function public.wm_ouvrir_pack(text)             from public, anon;
revoke all on function public.wm_artistes_liste()              from public, anon;
grant execute on function public.wm_packs()                    to authenticated;
grant execute on function public.wm_ouvrir_pack(text)          to authenticated;
grant execute on function public.wm_artistes_liste()           to authenticated;
