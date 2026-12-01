-- Interviews en magazines : l'artiste du site lié à une interview (facultatif).
-- artist_handle = artists.instagram_handle ; la lecture affiche alors un lien vers sa page. artist_name reste le nom affiché.
-- RETRAIT : alter table public.magazines drop column artist_handle;
alter table public.magazines add column if not exists artist_handle text check (artist_handle is null or char_length(artist_handle) <= 120);
