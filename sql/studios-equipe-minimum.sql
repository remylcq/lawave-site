-- Studios : (1) durée minimale de la séance affichée sur l'encadré, (2) liste de tous les studios pour l'espace équipe.
--
-- (1) com_studio_duree_min(studio) : la durée minimale (en heures) de la formule qui donne le « dès X €/h », c'est-à-dire la même
--     formule que com_studio_tarif_heure. com_studios_liste et com_studio la renvoient dans « duree_min » ; le site affiche
--     « Séance de 2h minimum » sous le prix dès que la durée est de 2 h ou plus.
-- (2) studios_equipe_liste() : réservé à l'équipe ; tous les studios (publiés ou en attente), avec leur gérant, leur proposeur et
--     ce qu'ils contiennent. La suppression passe par com_studio_supprimer (sql/studio-supprimer.sql).
-- RETRAIT : drop function public.studios_equipe_liste(); drop function public.com_studio_duree_min(public.com_studios);
--           (remettre les anciennes versions de com_studios_liste et com_studio depuis l'historique du dépôt).

create or replace function public.com_studio_duree_min(s public.com_studios)
returns integer
language sql
stable security definer
set search_path to 'public'
as $$
  select t.duree_h
    from public.com_studios_tarifs t
   where t.studio_id = s.id
   order by t.prix::numeric / greatest(t.duree_h, 1), t.duree_h
   limit 1;
$$;

-- Fonction interne : appelée seulement par com_studios_liste, com_studio et studios_equipe_liste (qui s'exécutent avec les droits de leur propriétaire).
revoke all on function public.com_studio_duree_min(public.com_studios) from public, anon, authenticated;

do $$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.com_studios_liste(text,text,integer,integer)'::regprocedure);
  if position('duree_min' in v_def) = 0 then
    v_def := replace(v_def, 'public.com_studio_tarif_heure(s) as th from', 'public.com_studio_tarif_heure(s) as th, public.com_studio_duree_min(s) as dm from');
    v_def := replace(v_def, '''tarif_heure'', t.th,', '''tarif_heure'', t.th, ''duree_min'', t.dm,');
    if position('duree_min' in v_def) = 0 or position('as dm' in v_def) = 0 then raise exception 'com_studios_liste : motif introuvable'; end if;
    execute v_def;
  end if;

  v_def := pg_get_functiondef('public.com_studio(uuid)'::regprocedure);
  if position('duree_min' in v_def) = 0 then
    v_def := replace(v_def, '''tarif_heure'', public.com_studio_tarif_heure(s),', '''tarif_heure'', public.com_studio_tarif_heure(s), ''duree_min'', public.com_studio_duree_min(s),');
    if position('duree_min' in v_def) = 0 then raise exception 'com_studio : motif introuvable'; end if;
    execute v_def;
  end if;
end $$;

create or replace function public.studios_equipe_liste()
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $$
begin
  if not coalesce(public.est_equipe(), false) then raise exception 'Réservé à l''équipe.'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', s.id, 'nom', s.nom, 'ville', s.ville, 'statut', s.statut, 'logo_url', s.logo_url, 'cree_le', s.cree_le,
             'gerant', (select p.pseudo from public.profiles p where p.id = s.gerant),
             'propose_par', (select p.pseudo from public.profiles p where p.id = s.propose_par),
             'tarif_heure', public.com_studio_tarif_heure(s),
             'nb_tarifs', (select count(*) from public.com_studios_tarifs t where t.studio_id = s.id),
             'nb_avis', (select count(*) from public.com_studios_avis a where a.studio_id = s.id),
             'nb_demandes', (select count(*) from public.com_studios_demandes d where d.studio_id = s.id)
           ) order by (s.statut = 'en_attente') desc, s.cree_le desc)
      from public.com_studios s), '[]'::jsonb);
end $$;

revoke all on function public.studios_equipe_liste() from public, anon;
grant execute on function public.studios_equipe_liste() to authenticated;
