-- Wave Manager : la chambre devient le premier niveau (six niveaux au lieu de cinq) et l'argent s'affiche en euros.
-- Les labels existants gardent leur local : leur numéro de niveau monte de 1. Quitter la chambre coûte 3 000 €, les autres prix ne changent pas.
-- À passer après wave-manager-niveaux.sql ; peut être relancé sans risque. Si un passage attendu manque, tout est annulé.
-- Retour en arrière : update wm_labels set studio = greatest(1, studio - 1), contrainte « between 1 and 5 », puis repasser objectifs.sql et niveaux.sql.

do $maj$
declare
  r record; v_def text; v_neuf text;
begin
  -- 1. Un niveau de plus, une seule fois (la contrainte dit si c'est déjà fait)
  if (select pg_get_constraintdef(oid) from pg_constraint where conname = 'wm_labels_studio_check' and conrelid = 'public.wm_labels'::regclass) not like '%6%' then
    alter table public.wm_labels drop constraint wm_labels_studio_check;
    update public.wm_labels set studio = studio + 1;
    alter table public.wm_labels add constraint wm_labels_studio_check check (studio between 1 and 6);
  end if;

  -- 2. Prix, niveau maximum, albums
  for r in
    select * from (values
      ('wm_ameliorer_studio', 'if v_label.studio >= 5 then', 'if v_label.studio >= 6 then'),
      ('wm_ameliorer_studio', 'case v_label.studio when 1 then 6000 when 2 then 40000 when 3 then 250000 else 1500000 end',
                              'case v_label.studio when 1 then 3000 when 2 then 6000 when 3 then 40000 when 4 then 250000 else 1500000 end'),
      ('wm_projets',          'case v_label.studio when 1 then 6000 when 2 then 40000 when 3 then 250000 when 4 then 1500000 end',
                              'case v_label.studio when 1 then 3000 when 2 then 6000 when 3 then 40000 when 4 then 250000 when 5 then 1500000 end'),
      ('wm_projets',          '{"type":"album","studio_min":2}', '{"type":"album","studio_min":3}'),
      ('wm_lancer_projet',    'if p_type = ''album'' and v_label.studio < 2 then raise exception ''Il faut un label de niveau 2 pour produire un album.''',
                              'if p_type = ''album'' and v_label.studio < 3 then raise exception ''Il faut un label de niveau 3 pour produire un album.''')
    ) t(fonction, avant, apres)
  loop
    select pg_get_functiondef(p.oid) into strict v_def
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = r.fonction;
    if position(r.apres in v_def) > 0 then continue; end if;             -- déjà fait
    if position(r.avant in v_def) = 0 then raise exception 'Passage introuvable dans % : %', r.fonction, r.avant; end if;
    execute replace(v_def, r.avant, r.apres);
  end loop;

  -- 3. Objectifs : les mêmes locaux un numéro plus haut, et un premier but, quitter la chambre
  create or replace function public.wm_objectifs_def()
  returns table(ord integer, code text, titre text, descr text, mesure text, but bigint, argent integer, notoriete integer, ecran text)
  language sql immutable set search_path to 'public'
  as $function$
  select * from (values
    (1, 'signer1', 'Premier contrat', 'Signe un artiste.', 'contrats', 1::bigint, 2000, 1, 'Recrutement'),
    (2, 'single1', 'Premier single', 'Sors un titre avec un de tes artistes.', 'sorties', 1::bigint, 3000, 2, 'Projets'),
    (3, 'local1', 'Premier local', 'Quitte ta chambre : passe ton label au niveau 2.', 'studio', 2::bigint, 2000, 2, 'Projets'),
    (4, 'effectif3', 'Une vraie équipe', 'Aie trois artistes sous contrat en même temps.', 'effectif', 3::bigint, 4000, 2, 'Recrutement'),
    (5, 'entrainer1', 'Au travail', 'Fais gagner un point à un artiste à l''entraînement.', 'points', 1::bigint, 3000, 1, 'Effectif'),
    (6, 'staff1', 'Bien entouré', 'Recrute un membre du staff.', 'staff', 1::bigint, 4000, 2, 'Staff'),
    (7, 'studio2', 'Meilleur son', 'Passe ton label au niveau 3.', 'studio', 3::bigint, 6000, 3, 'Projets'),
    (8, 'sorties5', 'Cadence de sortie', 'Sors cinq projets.', 'sorties', 5::bigint, 8000, 3, 'Projets'),
    (9, 'qualite60', 'Bonne critique', 'Sors un projet noté 60 ou plus.', 'qualite', 60::bigint, 8000, 3, 'Projets'),
    (10, 'album1', 'Premier album', 'Sors un album.', 'albums', 1::bigint, 12000, 4, 'Projets'),
    (11, 'gain100k', 'Rentable', 'Gagne 100 000 € au total.', 'gains', 100000::bigint, 15000, 4, 'Finances'),
    (12, 'effectif6', 'Écurie', 'Aie six artistes sous contrat en même temps.', 'effectif', 6::bigint, 15000, 4, 'Recrutement'),
    (13, 'enchere1', 'Adjugé !', 'Remporte une enchère.', 'encheres', 1::bigint, 12000, 4, 'Enchères'),
    (14, 'qualite75', 'Coup de cœur', 'Sors un projet noté 75 ou plus.', 'qualite', 75::bigint, 25000, 6, 'Projets'),
    (15, 'studio3', 'Studio pro', 'Passe ton label au niveau 4.', 'studio', 4::bigint, 25000, 5, 'Projets'),
    (16, 'sorties25', 'Catalogue', 'Sors vingt-cinq projets.', 'sorties', 25::bigint, 40000, 6, 'Projets'),
    (17, 'artiste70', 'Tête d''affiche', 'Signe un artiste de niveau 70 ou plus.', 'niveau', 70::bigint, 50000, 6, 'Recrutement'),
    (18, 'gain1m', 'Premier million', 'Gagne 1 000 000 € au total.', 'gains', 1000000::bigint, 100000, 8, 'Finances'),
    (19, 'staff10', 'Bureau complet', 'Cumule dix niveaux de staff.', 'staff', 10::bigint, 80000, 8, 'Staff'),
    (20, 'studio4', 'Label qui compte', 'Passe ton label au niveau 5.', 'studio', 5::bigint, 100000, 10, 'Projets'),
    (21, 'qualite85', 'Chef-d''œuvre', 'Sors un projet noté 85 ou plus.', 'qualite', 85::bigint, 120000, 10, 'Projets'),
    (22, 'sorties100', 'Cent sorties', 'Sors cent projets.', 'sorties', 100::bigint, 250000, 12, 'Projets'),
    (23, 'gain10m', 'Major', 'Gagne 10 000 000 € au total.', 'gains', 10000000::bigint, 500000, 15, 'Finances'),
    (24, 'artiste90', 'Superstar', 'Signe un artiste de niveau 90 ou plus.', 'niveau', 90::bigint, 1000000, 20, 'Recrutement'),
    (25, 'studio5', 'Empire', 'Passe ton label au niveau 6.', 'studio', 6::bigint, 500000, 15, 'Projets')
  ) t(ord, code, titre, descr, mesure, but, argent, notoriete, ecran);
  $function$;

  -- 4. Les messages du serveur en euros
  for r in
    select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname like 'wm\_%' and p.prosrc like '% $%'
  loop
    v_def := pg_get_functiondef(r.oid);
    v_neuf := regexp_replace(v_def, ' \$(?!function)', ' €', 'g');
    if v_neuf <> v_def then execute v_neuf; end if;
  end loop;
end
$maj$;
