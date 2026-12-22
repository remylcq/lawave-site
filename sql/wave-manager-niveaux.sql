-- Wave Manager : cinq niveaux de label au lieu de quatre.
-- Le niveau 5 coûte 1 500 000 $ et ajoute un objectif « Major ». À passer après wave-manager-objectifs.sql ; peut être relancé sans risque.
-- Les fonctions sont modifiées sur place à partir de leur version en service (droits conservés) ; si un passage attendu manque, tout est annulé.
-- Retour en arrière : repasser wave-manager-objectifs.sql, puis remettre la contrainte « between 1 and 4 » (aucun label ne doit être au niveau 5).

alter table public.wm_labels drop constraint if exists wm_labels_studio_check;
alter table public.wm_labels add constraint wm_labels_studio_check check (studio between 1 and 5);

do $maj$
declare
  r record; v_def text;
begin
  for r in
    select * from (values
      ('wm_ameliorer_studio', 'if v_label.studio >= 4 then raise exception ''Ton studio est déjà au niveau maximum.''',
                              'if v_label.studio >= 5 then raise exception ''Ton label est déjà au niveau maximum.'''),
      ('wm_ameliorer_studio', 'when 2 then 40000 else 250000 end',            'when 2 then 40000 when 3 then 250000 else 1500000 end'),
      ('wm_ameliorer_studio', 'Connecte-toi pour améliorer ton studio.',      'Connecte-toi pour améliorer ton label.'),
      ('wm_ameliorer_studio', '''Studio niveau ''',                           '''Label niveau '''),
      ('wm_projets',          'when 3 then 250000 end',                       'when 3 then 250000 when 4 then 1500000 end'),
      ('wm_lancer_projet',    'Il faut un studio de niveau 2 pour produire un album.', 'Il faut un label de niveau 2 pour produire un album.'),
      ('wm_objectifs_def',    'Passe ton studio au niveau 2.',                'Passe ton label au niveau 2.'),
      ('wm_objectifs_def',    'Passe ton studio au niveau 3.',                'Passe ton label au niveau 3.'),
      ('wm_objectifs_def',    'Passe ton studio au niveau 4.',                'Passe ton label au niveau 4.'),
      ('wm_objectifs_def',    '''Studio de légende''',                        '''Label qui compte'''),
      ('wm_objectifs_def',    '''niveau'', 90::bigint, 1000000, 20, ''Recrutement'')',
                              '''niveau'', 90::bigint, 1000000, 20, ''Recrutement''),' || chr(10) ||
                              '    (24, ''studio5'', ''Major'', ''Passe ton label au niveau 5.'', ''studio'', 5::bigint, 500000, 15, ''Projets'')')
    ) t(fonction, avant, apres)
  loop
    select pg_get_functiondef(p.oid) into strict v_def
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = r.fonction;
    if position(r.apres in v_def) > 0 then continue; end if;             -- déjà fait
    if position(r.avant in v_def) = 0 then raise exception 'Passage introuvable dans % : %', r.fonction, r.avant; end if;
    execute replace(v_def, r.avant, r.apres);
  end loop;
end
$maj$;
