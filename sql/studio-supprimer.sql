-- Supprimer un studio : son gérant, celui qui l'a proposé, ou l'équipe (admins) peuvent le retirer de l'annuaire.
-- Les tarifs, artistes liés, avis et demandes de réservation partent avec lui (clés étrangères en cascade). Les photos déjà
-- envoyées restent dans le stockage (bucket public « Covers »), sans lien depuis le site. L'action est notée au journal d'audit.
-- RETRAIT : drop function public.com_studio_supprimer(uuid);

create or replace function public.com_studio_supprimer(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_moi uuid := public.com_moi();
  s public.com_studios;
begin
  select * into s from public.com_studios where id = p_id;
  if not found then raise exception 'Studio introuvable.'; end if;
  -- coalesce : sans lui, un studio sans proposeur (NULL) laissait passer n'importe quel membre.
  if not (coalesce(s.gerant = v_moi, false) or coalesce(s.propose_par = v_moi, false) or coalesce(public.est_equipe(), false)) then
    raise exception 'Tu ne gères pas ce studio.';
  end if;

  delete from public.com_studios where id = p_id;

  perform public.audit_noter('studio_supprime', s.nom, jsonb_build_object('studio', p_id, 'ville', s.ville, 'par_equipe', public.est_equipe()));

  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.com_studio_supprimer(uuid) from public, anon;
grant execute on function public.com_studio_supprimer(uuid) to authenticated;

-- Même défaut corrigé dans com_studio_modifier : le test de droit « not (gérant = moi or proposeur = moi or équipe) » valait NULL
-- (donc laissait passer) dès que propose_par était vide. Aucun studio actuel n'était concerné (les 5 ont un proposeur et un gérant).
do $$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.com_studio_modifier(uuid,jsonb)'::regprocedure);
  if position('coalesce(s.gerant = v_moi, false)' in v_def) = 0 then
    v_def := replace(v_def,
      'if not (s.gerant = v_moi or s.propose_par = v_moi or public.est_equipe()) then',
      'if not (coalesce(s.gerant = v_moi, false) or coalesce(s.propose_par = v_moi, false) or coalesce(public.est_equipe(), false)) then');
    execute v_def;
  end if;
end $$;
