-- Interviews en magazines (page Contenu) : la table `magazines`, le bucket public `magazines` et leurs droits.
--
-- Lecture : tout le monde voit les magazines publiés (is_published) ; l'équipe voit aussi les brouillons.
-- Écriture (table ET fichiers) : réservée à l'équipe, par est_equipe() (compte Supabase Auth dont le profil est admin,
-- avec la 2FA si elle est exigée) ; ni les visiteurs ni les membres ne peuvent rien écrire.
-- Les adresses d'images doivent pointer vers le bucket `magazines` de ce projet (aucun lien externe n'entre en base).
-- Le site : magazines.js (rangée en 3D, lecture, gestion dans l'espace équipe, onglet Contenu).
-- RETRAIT : drop table public.magazines; vider le bucket puis delete from storage.buckets where id = 'magazines';
--           drop function public.magazines_url_ok(text); drop function public.magazines_urls_ok(text[]); drop function public.magazines_touch();

create or replace function public.magazines_url_ok(p text)
returns boolean
language sql
immutable
set search_path to 'public'
as $$
  select coalesce(p ~ '^https://bqataeghgjyiqrnnesqq\.supabase\.co/storage/v1/object/public/magazines/[A-Za-z0-9._/-]+$', false)
$$;

create or replace function public.magazines_urls_ok(p text[])
returns boolean
language sql
immutable
set search_path to 'public'
as $$
  select coalesce(bool_and(public.magazines_url_ok(u)), true) from unnest(p) u
$$;

create table if not exists public.magazines (
  id           uuid primary key default gen_random_uuid(),
  title        text not null check (char_length(btrim(title)) between 1 and 120),
  subtitle     text check (subtitle is null or char_length(subtitle) <= 200),
  artist_name  text check (artist_name is null or char_length(artist_name) <= 120),
  cover_url    text not null check (public.magazines_url_ok(cover_url)),
  page_urls    text[] not null default '{}' check (cardinality(page_urls) <= 60 and public.magazines_urls_ok(page_urls)),
  spine_color  text not null default '#1489DE' check (spine_color ~ '^#[0-9A-Fa-f]{6}$'),
  release_date date,
  is_published boolean not null default false,
  position     integer not null default 0,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create index if not exists magazines_ordre on public.magazines (is_published, position, release_date desc);

create or replace function public.magazines_touch()
returns trigger
language plpgsql
set search_path to 'public'
as $$
begin
  new.updated_at := now();
  return new;
end $$;

revoke all on function public.magazines_touch() from public, anon, authenticated;

drop trigger if exists magazines_maj on public.magazines;
create trigger magazines_maj before update on public.magazines
  for each row execute function public.magazines_touch();

alter table public.magazines enable row level security;

revoke all on public.magazines from public, anon, authenticated;
grant select on public.magazines to anon, authenticated;
grant insert, update, delete on public.magazines to authenticated;

drop policy if exists "magazines lecture" on public.magazines;
create policy "magazines lecture" on public.magazines for select to anon, authenticated
  using (is_published or public.est_equipe());

drop policy if exists "magazines ajout equipe" on public.magazines;
create policy "magazines ajout equipe" on public.magazines for insert to authenticated
  with check (public.est_equipe());

drop policy if exists "magazines modification equipe" on public.magazines;
create policy "magazines modification equipe" on public.magazines for update to authenticated
  using (public.est_equipe()) with check (public.est_equipe());

drop policy if exists "magazines suppression equipe" on public.magazines;
create policy "magazines suppression equipe" on public.magazines for delete to authenticated
  using (public.est_equipe());

-- Le bucket : lecture publique, dépôt / remplacement / retrait réservés à l'équipe, images JPG, PNG ou WEBP de 8 Mo au plus.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('magazines', 'magazines', true, 8388608, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = true, file_size_limit = 8388608, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

drop policy if exists "magazines fichiers lecture publique" on storage.objects;
create policy "magazines fichiers lecture publique" on storage.objects for select to public
  using (bucket_id = 'magazines');

drop policy if exists "magazines fichiers depot equipe" on storage.objects;
create policy "magazines fichiers depot equipe" on storage.objects for insert to authenticated
  with check (bucket_id = 'magazines' and public.est_equipe());

drop policy if exists "magazines fichiers modification equipe" on storage.objects;
create policy "magazines fichiers modification equipe" on storage.objects for update to authenticated
  using (bucket_id = 'magazines' and public.est_equipe()) with check (bucket_id = 'magazines' and public.est_equipe());

drop policy if exists "magazines fichiers suppression equipe" on storage.objects;
create policy "magazines fichiers suppression equipe" on storage.objects for delete to authenticated
  using (bucket_id = 'magazines' and public.est_equipe());
