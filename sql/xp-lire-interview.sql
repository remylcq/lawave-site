-- Défi quotidien « Lire une interview » (magazines de la page Contenu).
--
-- Geste de découverte « lecture_magazine » : le site l'envoie (xp_action_client) quand un magazine publié s'ouvre en lecture ;
-- 1 XP par magazine lu (une fois par magazine, 3 par jour au plus) et la quête du jour « Lire une interview » rapporte 5 XP.
-- L'adresse envoyée doit être celle d'un magazine publié : on ne peut pas inventer des lectures pour faire monter l'XP.
-- RETRAIT : delete from public.xp_quetes_def where id = 'q-interview'; delete from public.xp_actions where action = 'lecture_magazine';
--           puis remettre xp_action_client sans 'lecture_magazine' (version de sql/xp-refonte.sql).

insert into public.xp_actions (action, libelle, icone, xp, plafond, bonus)
values ('lecture_magazine', 'Lire une interview', '📰', 1, 3, false)
on conflict (action) do update set libelle = excluded.libelle, icone = excluded.icone, xp = excluded.xp, plafond = excluded.plafond, bonus = excluded.bonus;

insert into public.xp_quetes_def (id, action, libelle, icone, objectif, xp)
values ('q-interview', 'lecture_magazine', 'Lire une interview', '📰', 1, 5)
on conflict (id) do update set action = excluded.action, libelle = excluded.libelle, icone = excluded.icone, objectif = excluded.objectif, xp = excluded.xp;

create or replace function public.xp_action_client(p_action text, p_ref text)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_uid uuid := auth.uid(); v_ref text := left(coalesce(trim(p_ref), ''), 80);
begin
  if v_uid is null or v_ref = '' then return; end if;
  if p_action not in ('visite_artiste', 'decouverte_sortie', 'visite_profil', 'lecture_magazine') then return; end if;
  if p_action = 'visite_profil' and v_ref = v_uid::text then return; end if;
  if p_action = 'lecture_magazine' and not exists (select 1 from public.magazines m where m.id::text = v_ref and m.is_published) then return; end if;
  perform public.xp_crediter(v_uid, p_action, v_ref);
end $function$;
