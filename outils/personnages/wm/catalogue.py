"""Le catalogue du créateur de personnage de Wave Manager : ce qu'on peut choisir, tiré des ressources MakeHuman (CC0).

Un curseur de visage = un nom, ce qu'il fait quand on le pousse vers le « plus » ou vers le « moins » (des fichiers
« target » MakeHuman, relatifs à `data/targets`). Les fichiers dont le nom commence par `l-` existent aussi en `r-` :
on charge les deux côtés ensemble pour que le visage reste symétrique.
"""

# (id, groupe, nom, plus, moins) : « plus » et « moins » = fichiers target, sans l'extension
CURSEURS = [
    # ---- Visage
    ('visage_ovale', 'Visage', 'Visage ovale', ['head/head-oval'], []),
    ('visage_rond', 'Visage', 'Visage rond', ['head/head-round'], []),
    ('visage_carre', 'Visage', 'Visage carré', ['head/head-square'], []),
    ('visage_triangle', 'Visage', 'Visage triangulaire', ['head/head-triangular'], []),
    ('visage_joufflu', 'Visage', 'Joues pleines', ['head/head-fat-incr'], ['head/head-fat-decr']),
    ('visage_age', 'Visage', 'Traits marqués', ['head/head-age-incr'], ['head/head-age-decr']),
    ('front_hauteur', 'Visage', 'Hauteur du front', ['forehead/forehead-scale-vert-incr'], ['forehead/forehead-scale-vert-decr']),
    ('front_bombe', 'Visage', 'Front bombé', ['forehead/forehead-nubian-incr'], ['forehead/forehead-nubian-decr']),
    ('joues_pommettes', 'Visage', 'Pommettes', ['cheek/l-cheek-bones-incr', 'cheek/r-cheek-bones-incr'],
     ['cheek/l-cheek-bones-decr', 'cheek/r-cheek-bones-decr']),
    ('joues_volume', 'Visage', 'Volume des joues', ['cheek/l-cheek-volume-incr', 'cheek/r-cheek-volume-incr'],
     ['cheek/l-cheek-volume-decr', 'cheek/r-cheek-volume-decr']),
    ('menton_largeur', 'Visage', 'Largeur du menton', ['chin/chin-width-incr'], ['chin/chin-width-decr']),
    ('menton_hauteur', 'Visage', 'Hauteur du menton', ['chin/chin-height-incr'], ['chin/chin-height-decr']),
    ('menton_avance', 'Visage', 'Menton avancé', ['chin/chin-prominent-incr'], ['chin/chin-prominent-decr']),
    ('machoire', 'Visage', 'Mâchoire', ['chin/chin-jaw-drop-incr'], ['chin/chin-jaw-drop-decr']),
    ('menton_fossette', 'Visage', 'Fossette du menton', ['chin/chin-cleft-incr'], ['chin/chin-cleft-decr']),
    # ---- Yeux
    ('yeux_taille', 'Yeux', 'Taille des yeux', ['eyes/l-eye-scale-incr', 'eyes/r-eye-scale-incr'],
     ['eyes/l-eye-scale-decr', 'eyes/r-eye-scale-decr']),
    ('yeux_ouverture', 'Yeux', 'Ouverture', ['eyes/l-eye-height2-incr', 'eyes/r-eye-height2-incr'],
     ['eyes/l-eye-height2-decr', 'eyes/r-eye-height2-decr']),
    ('yeux_position', 'Yeux', 'Hauteur des yeux', ['eyes/l-eye-trans-up', 'eyes/r-eye-trans-up'],
     ['eyes/l-eye-trans-down', 'eyes/r-eye-trans-down']),
    ('yeux_ecart', 'Yeux', 'Écart des yeux', ['eyes/l-eye-trans-out', 'eyes/r-eye-trans-out'],
     ['eyes/l-eye-trans-in', 'eyes/r-eye-trans-in']),
    ('yeux_inclinaison', 'Yeux', 'Inclinaison', ['eyes/l-eye-corner2-up', 'eyes/r-eye-corner2-up'],
     ['eyes/l-eye-corner2-down', 'eyes/r-eye-corner2-down']),
    ('yeux_pli', 'Yeux', 'Pli de la paupière', ['eyes/l-eye-epicanthus-out', 'eyes/r-eye-epicanthus-out'],
     ['eyes/l-eye-epicanthus-in', 'eyes/r-eye-epicanthus-in']),
    ('yeux_cernes', 'Yeux', 'Cernes', ['eyes/l-eye-bag-incr', 'eyes/r-eye-bag-incr'],
     ['eyes/l-eye-bag-decr', 'eyes/r-eye-bag-decr']),
    ('yeux_enfonces', 'Yeux', 'Yeux enfoncés', ['eyes/l-eye-push1-in', 'eyes/r-eye-push1-in'],
     ['eyes/l-eye-push1-out', 'eyes/r-eye-push1-out']),
    # ---- Nez
    ('nez_largeur', 'Nez', 'Largeur du nez', ['nose/nose-scale-horiz-incr'], ['nose/nose-scale-horiz-decr']),
    ('nez_hauteur', 'Nez', 'Longueur du nez', ['nose/nose-scale-vert-incr'], ['nose/nose-scale-vert-decr']),
    ('nez_saillie', 'Nez', 'Nez saillant', ['nose/nose-scale-depth-incr'], ['nose/nose-scale-depth-decr']),
    ('nez_pointe', 'Nez', 'Bout du nez', ['nose/nose-point-up'], ['nose/nose-point-down']),
    ('nez_bosse', 'Nez', 'Arête (bosse)', ['nose/nose-hump-incr'], ['nose/nose-hump-decr']),
    ('nez_narines', 'Nez', 'Narines', ['nose/nose-nostrils-width-incr'], ['nose/nose-nostrils-width-decr']),
    ('nez_ailes', 'Nez', 'Ailes du nez', ['nose/nose-flaring-incr'], ['nose/nose-flaring-decr']),
    ('nez_base', 'Nez', 'Base du nez', ['nose/nose-base-up'], ['nose/nose-base-down']),
    ('nez_courbe', 'Nez', 'Profil convexe', ['nose/nose-curve-convex'], ['nose/nose-curve-concave']),
    # ---- Bouche
    ('bouche_largeur', 'Bouche', 'Largeur', ['mouth/mouth-scale-horiz-incr'], ['mouth/mouth-scale-horiz-decr']),
    ('bouche_hauteur', 'Bouche', 'Épaisseur', ['mouth/mouth-scale-vert-incr'], ['mouth/mouth-scale-vert-decr']),
    ('bouche_saillie', 'Bouche', 'Bouche avancée', ['mouth/mouth-scale-depth-incr'], ['mouth/mouth-scale-depth-decr']),
    ('bouche_position', 'Bouche', 'Hauteur de la bouche', ['mouth/mouth-trans-up'], ['mouth/mouth-trans-down']),
    ('bouche_sourire', 'Bouche', 'Coins relevés', ['mouth/mouth-angles-up'], ['mouth/mouth-angles-down']),
    ('levre_haut', 'Bouche', 'Lèvre du haut', ['mouth/mouth-upperlip-height-incr'], ['mouth/mouth-upperlip-height-decr']),
    ('levre_bas', 'Bouche', 'Lèvre du bas', ['mouth/mouth-lowerlip-height-incr'], ['mouth/mouth-lowerlip-height-decr']),
    ('levre_volume', 'Bouche', 'Lèvres pulpeuses', ['mouth/mouth-lowerlip-volume-incr'], ['mouth/mouth-lowerlip-volume-decr']),
    ('bouche_arc', 'Bouche', 'Arc de Cupidon', ['mouth/mouth-cupidsbow-incr'], ['mouth/mouth-cupidsbow-decr']),
    # ---- Oreilles
    ('oreilles_taille', 'Oreilles', 'Taille', ['ears/l-ear-scale-incr', 'ears/r-ear-scale-incr'],
     ['ears/l-ear-scale-decr', 'ears/r-ear-scale-decr']),
    ('oreilles_decollees', 'Oreilles', 'Décollées', ['ears/l-ear-wing-incr', 'ears/r-ear-wing-incr'],
     ['ears/l-ear-wing-decr', 'ears/r-ear-wing-decr']),
    ('oreilles_lobe', 'Oreilles', 'Lobes', ['ears/l-ear-lobe-incr', 'ears/r-ear-lobe-incr'],
     ['ears/l-ear-lobe-decr', 'ears/r-ear-lobe-decr']),
    ('oreilles_hauteur', 'Oreilles', 'Hauteur', ['ears/l-ear-trans-up', 'ears/r-ear-trans-up'],
     ['ears/l-ear-trans-down', 'ears/r-ear-trans-down']),
    ('oreilles_pointues', 'Oreilles', 'Oreilles pointues', ['ears/l-ear-shape-pointed', 'ears/r-ear-shape-pointed'], []),
]

# Pas un curseur du créateur : le clignement des yeux (animation).
CLIGNEMENT = ['expression/units/caucasian/eye-left-closure', 'expression/units/caucasian/eye-right-closure']

SOURCILS = ['eyebrow%03d' % i for i in range(1, 13)]
CILS = ['eyelashes%02d' % i for i in range(1, 5)]
YEUX = ['brown', 'brownlight', 'green', 'bluegreen', 'blue', 'lightblue', 'deepblue', 'grey', 'ice']

PEAU = {'h': 'young_caucasian_male', 'f': 'young_caucasian_female'}
PROXY = {'h': 'male1591', 'f': 'female1605'}

CHEVEUX = ['short01', 'short02', 'short03', 'short04', 'bob01', 'bob02', 'long01', 'ponytail01', 'braid01', 'afro01']
TENUES = {
    'h': ['male_casualsuit01', 'male_casualsuit02', 'male_casualsuit03', 'male_casualsuit04', 'male_casualsuit05',
          'male_casualsuit06', 'male_elegantsuit01', 'male_worksuit01'],
    'f': ['female_casualsuit01', 'female_casualsuit02', 'female_elegantsuit01', 'female_sportsuit01'],
}
CHAUSSURES = ['shoes01', 'shoes02', 'shoes03', 'shoes04', 'shoes05', 'shoes06']
CHAPEAUX = ['fedora01', 'fedora_cocked']
