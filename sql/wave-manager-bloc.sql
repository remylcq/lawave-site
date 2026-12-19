-- Wave Manager — le « reste » : staff, enchères, boutique de tenues, messagerie.
-- À passer après wave-manager-temps-reel.sql et wave-manager-revue.sql. Argent de jeu uniquement. Sans danger à rejouer.
--
--  Staff       wm_staff()  wm_staff_embaucher(poste)     4 postes à 5 niveaux : un bonus contre un salaire par minute et un gros achat.
--  Enchères    wm_encheres()  wm_encherir(id, mise)      3 artistes libres sont mis aux enchères en permanence ; le gagnant signe 24 h.
--  Boutique    wm_boutique()  wm_acheter(type, code)  wm_equiper(type, code)   coiffures, tenues, chaussures, chapeaux.
--  Messagerie  wm_messages()  wm_messages_lire(id)       les événements du label deviennent des messages conservés.
-- wm_regler / wm_taux / wm_etat / wm_perso_enregistrer sont redéfinies (bonus du staff, clôture des enchères, messages).
-- RETRAIT : remettre ces 4 fonctions depuis leurs fichiers d'origine, puis drop des fonctions wm_staff*, wm_encher*, wm_boutique,
--           wm_acheter, wm_equiper, wm_messages*, wm_tenue_*, wm_message_ajouter et des tables wm_staff, wm_encheres, wm_tenues, wm_messages.

-- ---------- 1. Tables ----------
create table if not exists public.wm_staff (
  user_id uuid not null references auth.users(id) on delete cascade,
  poste   text not null check (poste in ('manager', 'presse', 'coach', 'ingenieur')),
  niveau  smallint not null default 0 check (niveau between 0 and 5),
  primary key (user_id, poste)
);

create table if not exists public.wm_encheres (
  id        uuid primary key default gen_random_uuid(),
  artist_id uuid not null references public.artists(id) on delete cascade,
  fin_le    timestamptz not null,
  mise      integer not null,
  meneur    uuid references auth.users(id) on delete set null,
  nb_mises  integer not null default 0,
  etat      text not null default 'ouverte' check (etat in ('ouverte', 'conclue', 'annulee')),
  cree_le   timestamptz not null default now()
);
create index if not exists wm_encheres_etat_idx on public.wm_encheres (etat, fin_le);
create unique index if not exists wm_encheres_artiste_ouverte on public.wm_encheres (artist_id) where etat = 'ouverte';

create table if not exists public.wm_tenues (
  user_id   uuid not null references auth.users(id) on delete cascade,
  code      text not null,                 -- « type:id », par exemple « tenue:male_elegantsuit01 »
  achete_le timestamptz not null default now(),
  primary key (user_id, code)
);

create table if not exists public.wm_messages (
  id      bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  de      text not null,
  objet   text not null,
  texte   text not null,
  lu      boolean not null default false,
  cree_le timestamptz not null default now()
);
create index if not exists wm_messages_idx on public.wm_messages (user_id, id desc);

alter table public.wm_staff    enable row level security;
alter table public.wm_encheres enable row level security;
alter table public.wm_tenues   enable row level security;
alter table public.wm_messages enable row level security;
revoke all on public.wm_staff, public.wm_encheres, public.wm_tenues, public.wm_messages from anon, authenticated;

-- ---------- 2. Messagerie : l'outil interne ----------
create or replace function public.wm_message_ajouter(p_uid uuid, p_de text, p_objet text, p_texte text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
begin
  insert into public.wm_messages (user_id, de, objet, texte) values (p_uid, left(p_de, 40), left(p_objet, 60), left(p_texte, 600));
  delete from public.wm_messages where user_id = p_uid and id < (
    select coalesce(min(id), 0) from (select id from public.wm_messages where user_id = p_uid order by id desc limit 100) x);
end $$;

-- ---------- 3. Staff ----------
create or replace function public.wm_staff_niv(p_uid uuid, p_poste text)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select niveau from public.wm_staff where user_id = p_uid and poste = p_poste), 0)::int;
$$;

-- Salaire du staff, par minute : (manager 6, presse 5, coach 5, ingénieur 7) × niveau.
create or replace function public.wm_staff_cout_min(p_uid uuid)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(sum(niveau * case poste when 'manager' then 6 when 'presse' then 5 when 'coach' then 5 else 7 end), 0)::numeric
  from public.wm_staff where user_id = p_uid;
$$;

create or replace function public.wm_staff_prix(p_niveau integer)
returns integer
language sql
immutable
set search_path = public
as $$
  select (array[3000, 9000, 22000, 50000, 110000])[p_niveau];
$$;

create or replace function public.wm_staff()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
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
      (2, 'presse',    'Attaché de presse', 'Fait parler des sorties : elles se vendent mieux.',                  '+8 % de ventes des sorties par niveau',   5),
      (3, 'coach',     'Coach',             'Accélère l''entraînement de tout l''effectif.',                      '+12 % d''XP d''entraînement par niveau',  5),
      (4, 'ingenieur', 'Ingénieur du son',  'Polit chaque production avant sa sortie.',                          '+2 de qualité des sorties par niveau',    7)
    ) t(ord, code, nom, descr, effet, sal) order by ord
  loop
    v_n := public.wm_staff_niv(v_uid, v_p.code);
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'poste', v_p.code, 'nom', v_p.nom, 'description', v_p.descr, 'effet', v_p.effet,
      'niveau', v_n, 'max', 5, 'salaire_min', v_n * v_p.sal, 'salaire_suivant_min', (v_n + 1) * v_p.sal,
      'prix_suivant', case when v_n >= 5 then null else public.wm_staff_prix(v_n + 1) end));
  end loop;
  return jsonb_build_object('argent', v_label.argent, 'cout_min', public.wm_staff_cout_min(v_uid), 'postes', v_out);
end $$;

create or replace function public.wm_staff_embaucher(p_poste text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_label public.wm_labels%rowtype;
  v_n integer;
  v_prix integer;
  v_nom text;
begin
  if v_uid is null then raise exception 'Connecte-toi pour recruter.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  if p_poste is null or p_poste not in ('manager', 'presse', 'coach', 'ingenieur') then raise exception 'Poste inconnu.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  v_n := public.wm_staff_niv(v_uid, p_poste);
  if v_n >= 5 then raise exception 'Ce poste est déjà au niveau maximum.'; end if;
  v_prix := public.wm_staff_prix(v_n + 1);
  if v_label.argent < v_prix then raise exception 'Pas assez d''argent : il faut % $.', v_prix; end if;
  v_nom := case p_poste when 'manager' then 'Manager de label' when 'presse' then 'Attaché de presse' when 'coach' then 'Coach' else 'Ingénieur du son' end;
  update public.wm_labels set argent = argent - v_prix where user_id = v_uid;
  insert into public.wm_staff (user_id, poste, niveau) values (v_uid, p_poste, v_n + 1)
  on conflict (user_id, poste) do update set niveau = excluded.niveau;
  insert into public.wm_finances (user_id, categorie, libelle, montant)
  values (v_uid, 'staff', v_nom || ' niveau ' || (v_n + 1), -v_prix);
  perform public.wm_message_ajouter(v_uid, 'Ressources humaines', v_nom || ' niveau ' || (v_n + 1),
    case when v_n = 0 then 'Tu as recruté un nouveau membre du staff : ' || v_nom || '.' else v_nom || ' passe au niveau ' || (v_n + 1) || '.' end
    || ' Son salaire est prélevé chaque minute avec les charges du label.');
  return public.wm_staff();
end $$;

-- ---------- 4. Enchères ----------
-- Clôture des enchères échues : le meneur signe l'artiste 24 h (salaire demandé, sans prime) ; sinon l'argent est rendu.
create or replace function public.wm_encheres_cloturer()
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_e record;
  v_nom text;
  v_sal integer;
  v_places integer;
begin
  for v_e in select * from public.wm_encheres where etat = 'ouverte' and fin_le <= now() order by fin_le for update skip locked loop
    select nom, salaire into v_nom, v_sal from public.wm_profils where artist_id = v_e.artist_id;
    if v_e.meneur is null then
      update public.wm_encheres set etat = 'annulee' where id = v_e.id;
    else
      select count(*) into v_places from public.wm_contrats where user_id = v_e.meneur and actif;
      if exists (select 1 from public.wm_contrats where artist_id = v_e.artist_id and actif) then
        update public.wm_labels set argent = argent + v_e.mise where user_id = v_e.meneur;
        update public.wm_encheres set etat = 'annulee' where id = v_e.id;
        perform public.wm_message_ajouter(v_e.meneur, 'Enchères', 'Enchère annulée : ' || coalesce(v_nom, 'artiste'),
          coalesce(v_nom, 'L''artiste') || ' a signé ailleurs avant la fin : tes ' || v_e.mise || ' $ te sont rendus.');
      elsif v_places >= 8 then
        update public.wm_labels set argent = argent + v_e.mise where user_id = v_e.meneur;
        update public.wm_encheres set etat = 'annulee' where id = v_e.id;
        perform public.wm_message_ajouter(v_e.meneur, 'Enchères', 'Enchère remportée mais effectif complet',
          'Ton effectif est complet : tu ne peux pas signer ' || coalesce(v_nom, 'l''artiste') || '. Tes ' || v_e.mise || ' $ te sont rendus.');
      else
        insert into public.wm_contrats (user_id, artist_id, debut_le, fin_le, salaire, prime, moral)
        values (v_e.meneur, v_e.artist_id, v_e.fin_le, v_e.fin_le + interval '24 hours', coalesce(v_sal, 0), 0, 70);
        delete from public.wm_suivis where user_id = v_e.meneur and artist_id = v_e.artist_id;
        update public.wm_encheres set etat = 'conclue' where id = v_e.id;
        insert into public.wm_finances (user_id, categorie, libelle, montant)
        values (v_e.meneur, 'encheres', 'Enchère remportée : ' || coalesce(v_nom, 'artiste'), 0);
        perform public.wm_message_ajouter(v_e.meneur, 'Enchères', 'Enchère remportée : ' || coalesce(v_nom, 'artiste'),
          'Tu remportes ' || coalesce(v_nom, 'l''artiste') || ' pour ' || v_e.mise || ' $ : il signe 24 h avec ton label.');
      end if;
    end if;
  end loop;
end $$;

-- Garde toujours trois enchères ouvertes : un artiste libre de niveau 40 ou plus, choisi au hasard.
create or replace function public.wm_encheres_renouveler()
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_nb integer;
  v_p record;
  v_i integer;
begin
  select count(*) into v_nb from public.wm_encheres where etat = 'ouverte';
  for v_i in 1..greatest(0, 3 - v_nb) loop
    select p.* into v_p from public.wm_profils p
    where p.niveau >= 40
      and not exists (select 1 from public.wm_contrats c where c.artist_id = p.artist_id and c.actif)
      and not exists (select 1 from public.wm_encheres e where e.artist_id = p.artist_id and e.etat = 'ouverte')
      and not exists (select 1 from public.wm_encheres e where e.artist_id = p.artist_id and e.cree_le > now() - interval '2 hours')
    order by random() limit 1;
    exit when not found;
    insert into public.wm_encheres (artist_id, fin_le, mise)
    values (v_p.artist_id, now() + (10 + floor(random() * 11)) * interval '1 minute', v_p.salaire * 30)
    on conflict do nothing;
  end loop;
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
        'id', e.id, 'artist_id', e.artist_id, 'nom', p.nom, 'style', p.style, 'niveau', p.niveau,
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

create or replace function public.wm_encherir(p_id uuid, p_mise integer)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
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
  v_min := case when v_e.meneur is null then v_e.mise else v_e.mise + greatest(100, ceil(v_e.mise * 0.05)::int) end;
  if p_mise < v_min then raise exception 'La mise minimale est de % $.', v_min; end if;
  if exists (select 1 from public.wm_contrats where artist_id = v_e.artist_id and actif) then raise exception 'Cet artiste vient de signer ailleurs.'; end if;
  select count(*) into v_places from public.wm_contrats where user_id = v_uid and actif;
  select v_places + count(*) into v_places from public.wm_encheres where meneur = v_uid and etat = 'ouverte' and id <> p_id;
  if v_places >= 8 then raise exception 'Ton effectif (contrats et enchères en tête) est complet.'; end if;
  v_debit := p_mise - case when v_e.meneur = v_uid then v_e.mise else 0 end;
  if v_label.argent < v_debit then raise exception 'Pas assez d''argent : il manque % $.', v_debit - v_label.argent; end if;

  update public.wm_labels set argent = argent - v_debit where user_id = v_uid;
  if v_e.meneur is not null and v_e.meneur <> v_uid then
    update public.wm_labels set argent = argent + v_e.mise where user_id = v_e.meneur;
    perform public.wm_message_ajouter(v_e.meneur, 'Enchères', 'Surenchéri sur ' || coalesce(v_nom, 'un artiste'),
      'Quelqu''un a misé ' || p_mise || ' $ sur ' || coalesce(v_nom, 'l''artiste') || ' : tes ' || v_e.mise || ' $ te sont rendus. Tu peux surenchérir.');
  end if;
  update public.wm_encheres
     set mise = p_mise, meneur = v_uid, nb_mises = nb_mises + 1,
         fin_le = greatest(fin_le, now() + interval '30 seconds')
   where id = p_id;
  return public.wm_encheres();
end $$;

-- ---------- 5. Boutique de tenues ----------
-- Prix d'un élément du personnage : 0 = gratuit, null = inconnu. Même catalogue que sql/wave-manager-perso.sql.
create or replace function public.wm_tenue_prix(p_type text, p_code text)
returns integer
language sql
immutable
set search_path = public
as $$
  select case p_type
    when 'cheveux' then case p_code
      when '' then 0 when 'short01' then 0 when 'short02' then 0 when 'bob01' then 0 when 'long01' then 0
      when 'short03' then 400 when 'short04' then 400 when 'bob02' then 600 when 'ponytail01' then 800 when 'afro01' then 1000 when 'braid01' then 1200 end
    when 'tenue' then case p_code
      when '' then 0 when 'male_casualsuit01' then 0 when 'female_casualsuit01' then 0
      when 'male_casualsuit02' then 1500 when 'male_casualsuit03' then 1500 when 'male_casualsuit04' then 2000
      when 'male_casualsuit05' then 2000 when 'male_casualsuit06' then 2000 when 'male_worksuit01' then 3500 when 'male_elegantsuit01' then 6000
      when 'female_casualsuit02' then 1500 when 'female_sportsuit01' then 3000 when 'female_elegantsuit01' then 6000 end
    when 'chaussures' then case p_code
      when '' then 0 when 'shoes01' then 0 when 'shoes02' then 800 when 'shoes03' then 800 when 'shoes04' then 800 when 'shoes05' then 1500 when 'shoes06' then 1500 end
    when 'chapeau' then case p_code when '' then 0 when 'fedora01' then 2500 when 'fedora_cocked' then 3500 end
  end;
$$;

-- Le joueur peut-il porter cet élément ? gratuit, acheté, ou déjà porté (apparences enregistrées avant la boutique).
create or replace function public.wm_tenue_permis(p_uid uuid, p_type text, p_code text, p_actuel jsonb)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.wm_tenue_prix(p_type, p_code) = 0, false)
      or exists (select 1 from public.wm_tenues where user_id = p_uid and code = p_type || ':' || p_code)
      or (p_actuel is not null and coalesce(p_actuel ->> p_type, '') = p_code);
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
  foreach v_t in array array['tenue', 'cheveux', 'chaussures', 'chapeau'] loop
    v_liste := case v_t
      when 'cheveux' then array['short01', 'short02', 'short03', 'short04', 'bob01', 'bob02', 'long01', 'ponytail01', 'braid01', 'afro01']
      when 'chaussures' then array['shoes01', 'shoes02', 'shoes03', 'shoes04', 'shoes05', 'shoes06']
      when 'chapeau' then array['fedora01', 'fedora_cocked']
      when 'tenue' then case when v_sexe = 'h'
        then array['male_casualsuit01', 'male_casualsuit02', 'male_casualsuit03', 'male_casualsuit04', 'male_casualsuit05', 'male_casualsuit06', 'male_worksuit01', 'male_elegantsuit01']
        else array['female_casualsuit01', 'female_casualsuit02', 'female_sportsuit01', 'female_elegantsuit01'] end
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

create or replace function public.wm_acheter(p_type text, p_code text)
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
  v_prix integer;
begin
  if v_uid is null then raise exception 'Connecte-toi pour acheter.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  v_prix := public.wm_tenue_prix(p_type, p_code);
  if v_prix is null then raise exception 'Article inconnu.'; end if;
  perform public.wm_regler(v_uid);
  select * into v_label from public.wm_labels where user_id = v_uid for update;
  if not found then raise exception 'Crée d''abord ton label.'; end if;
  select apparence into v_ap from public.wm_personnages where user_id = v_uid;
  if v_ap is null then raise exception 'Crée d''abord ton personnage.'; end if;
  if p_type = 'tenue' and p_code <> '' and ((p_code like 'male\_%' and v_ap ->> 'sexe' <> 'h') or (p_code like 'female\_%' and v_ap ->> 'sexe' <> 'f')) then
    raise exception 'Cette tenue ne va pas à ton personnage.';
  end if;
  if public.wm_tenue_permis(v_uid, p_type, p_code, v_ap) then raise exception 'Tu possèdes déjà cet article.'; end if;
  if v_label.argent < v_prix then raise exception 'Pas assez d''argent : il faut % $.', v_prix; end if;
  update public.wm_labels set argent = argent - v_prix where user_id = v_uid;
  insert into public.wm_tenues (user_id, code) values (v_uid, p_type || ':' || p_code) on conflict do nothing;
  insert into public.wm_finances (user_id, categorie, libelle, montant) values (v_uid, 'boutique', 'Boutique : ' || p_code, -v_prix);
  return public.wm_boutique();
end $$;

create or replace function public.wm_equiper(p_type text, p_code text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_ap jsonb;
begin
  if v_uid is null then raise exception 'Connecte-toi pour t''habiller.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  if p_type not in ('tenue', 'cheveux', 'chaussures', 'chapeau') or public.wm_tenue_prix(p_type, p_code) is null then raise exception 'Article inconnu.'; end if;
  select apparence into v_ap from public.wm_personnages where user_id = v_uid for update;
  if v_ap is null then raise exception 'Crée d''abord ton personnage.'; end if;
  if p_type = 'tenue' and p_code <> '' and ((p_code like 'male\_%' and v_ap ->> 'sexe' <> 'h') or (p_code like 'female\_%' and v_ap ->> 'sexe' <> 'f')) then
    raise exception 'Cette tenue ne va pas à ton personnage.';
  end if;
  if not public.wm_tenue_permis(v_uid, p_type, p_code, v_ap) then raise exception 'Achète d''abord cet article.'; end if;
  v_ap := public.wm_perso_valider(jsonb_set(v_ap, array[p_type], to_jsonb(p_code)));
  update public.wm_personnages set apparence = v_ap, maj = now() where user_id = v_uid;
  return public.wm_boutique() || jsonb_build_object('perso', v_ap);
end $$;

-- Le créateur : seuls les éléments gratuits, achetés ou déjà portés sont acceptés.
create or replace function public.wm_perso_enregistrer(p_apparence jsonb)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_ap jsonb;
  v_ancien jsonb;
  v_t text;
begin
  if v_uid is null then raise exception 'Connecte-toi pour créer ton personnage.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;

  v_ap := public.wm_perso_valider(p_apparence);
  select apparence into v_ancien from public.wm_personnages where user_id = v_uid;
  foreach v_t in array array['tenue', 'cheveux', 'chaussures', 'chapeau'] loop
    if not public.wm_tenue_permis(v_uid, v_t, coalesce(v_ap ->> v_t, ''), v_ancien) then
      raise exception 'Cet article est à acheter dans la boutique.';
    end if;
  end loop;

  insert into public.wm_personnages (user_id, apparence) values (v_uid, v_ap)
  on conflict (user_id) do update set apparence = excluded.apparence, maj = now();

  return public.wm_etat();
end $$;

-- Ceux qui ont déjà un personnage gardent ce qu'ils portent.
insert into public.wm_tenues (user_id, code)
select p.user_id, t.type || ':' || (p.apparence ->> t.type)
from public.wm_personnages p
cross join (values ('tenue'), ('cheveux'), ('chaussures'), ('chapeau')) t(type)
where coalesce(p.apparence ->> t.type, '') <> '' and coalesce(public.wm_tenue_prix(t.type, p.apparence ->> t.type), 0) > 0
on conflict do nothing;

-- ---------- 6. Messagerie ----------
create or replace function public.wm_messages()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Connecte-toi pour lire tes messages.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  perform public.wm_regler(v_uid);
  if not exists (select 1 from public.wm_messages where user_id = v_uid) then
    perform public.wm_message_ajouter(v_uid, 'La Wave', 'Bienvenue dans ton label',
      'Signe des artistes, lance des sorties, recrute du staff et tente ta chance aux enchères : tout ce qui se passe dans ton label arrivera ici.');
  end if;
  return jsonb_build_object(
    'non_lus', (select count(*) from public.wm_messages where user_id = v_uid and not lu),
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object('id', m.id, 'de', m.de, 'objet', m.objet, 'texte', m.texte, 'lu', m.lu,
                                          'il_y_a_s', round(extract(epoch from (now() - m.cree_le)))) order by m.id desc)
      from (select * from public.wm_messages where user_id = v_uid order by id desc limit 60) m), '[]'::jsonb));
end $$;

create or replace function public.wm_messages_lire(p_id bigint default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Connecte-toi pour lire tes messages.'; end if;
  if not public.wm_acces() then raise exception 'Wave Manager n''est pas encore ouvert à ton compte.'; end if;
  update public.wm_messages set lu = true where user_id = v_uid and not lu and (p_id is null or id = p_id);
  return public.wm_messages();
end $$;



-- ---------- 7. Fonctions du temps réel, redéfinies avec le staff, les enchères et les messages ----------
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
  perform public.wm_encheres_cloturer();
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
    perform public.wm_message_ajouter(p_uid, 'Ton label',
      case when v_texte like '%sort : qualit%' then 'Nouvelle sortie' when v_texte like '%contrat%' then 'Contrat'
           when v_texte like '%progresse%' or v_texte like '%progresser%' then 'Progression' when v_texte like '%moral%' then 'Moral' else 'Info' end,
      v_texte);
  end loop;
  delete from public.wm_evenements where user_id = p_uid and id < (select coalesce(min(id), 0) from (
    select id from public.wm_evenements where user_id = p_uid order by id desc limit 40) x);

  return jsonb_build_object('secondes', round(v_secs), 'gains', round(v_gains), 'evenements', v_ev);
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
    v_arts := v_arts || jsonb_build_array(jsonb_build_object('nom', v_ct.nom, 'revenu_s', round(v_taux, 2), 'salaire_s', round(v_ct.salaire / 60.0, 2)));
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
      'non_lus', (select count(*) from public.wm_messages m where m.user_id = v_uid and not m.lu)
    ) end
  );
end $$;

-- ---------- 8. Droits ----------
revoke all on function public.wm_message_ajouter(uuid, text, text, text)  from public, anon, authenticated;
revoke all on function public.wm_staff_niv(uuid, text)                    from public, anon, authenticated;
revoke all on function public.wm_staff_cout_min(uuid)                     from public, anon, authenticated;
revoke all on function public.wm_staff_prix(integer)                      from public, anon, authenticated;
revoke all on function public.wm_encheres_cloturer()                      from public, anon, authenticated;
revoke all on function public.wm_encheres_renouveler()                    from public, anon, authenticated;
revoke all on function public.wm_tenue_prix(text, text)                   from public, anon, authenticated;
revoke all on function public.wm_tenue_permis(uuid, text, text, jsonb)    from public, anon, authenticated;
revoke all on function public.wm_regler(uuid)                             from public, anon, authenticated;
revoke all on function public.wm_taux(uuid)                               from public, anon, authenticated;
revoke all on function public.wm_etat()                                   from public, anon;
revoke all on function public.wm_perso_enregistrer(jsonb)                 from public, anon;
revoke all on function public.wm_staff()                                  from public, anon;
revoke all on function public.wm_staff_embaucher(text)                    from public, anon;
revoke all on function public.wm_encheres()                               from public, anon;
revoke all on function public.wm_encherir(uuid, integer)                  from public, anon;
revoke all on function public.wm_boutique()                               from public, anon;
revoke all on function public.wm_acheter(text, text)                      from public, anon;
revoke all on function public.wm_equiper(text, text)                      from public, anon;
revoke all on function public.wm_messages()                               from public, anon;
revoke all on function public.wm_messages_lire(bigint)                    from public, anon;
grant execute on function public.wm_etat()                                to authenticated;
grant execute on function public.wm_perso_enregistrer(jsonb)              to authenticated;
grant execute on function public.wm_staff()                               to authenticated;
grant execute on function public.wm_staff_embaucher(text)                 to authenticated;
grant execute on function public.wm_encheres()                            to authenticated;
grant execute on function public.wm_encherir(uuid, integer)               to authenticated;
grant execute on function public.wm_boutique()                            to authenticated;
grant execute on function public.wm_acheter(text, text)                   to authenticated;
grant execute on function public.wm_equiper(text, text)                   to authenticated;
grant execute on function public.wm_messages()                            to authenticated;
grant execute on function public.wm_messages_lire(bigint)                 to authenticated;
