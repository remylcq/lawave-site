"""Fabrique les modèles du créateur de personnage de Wave Manager (Unity) depuis MakeHuman (MPFB, ressources CC0) :

    blender -b -P outils/personnages/wm/fabriquer_wm.py -- h        (ou f)

Sortie, dans $SORTIE (défaut : <ce dossier>/_sortie) :
    perso_<sexe>.fbx          un squelette MakeHuman « game engine » + un maillage par pièce : le corps (maillage bas
                              poly de 1 600 sommets), les yeux, tous les sourcils / cils / coiffures / tenues / chaussures /
                              chapeaux du catalogue ; Unity n'affiche que ceux que le joueur choisit.
    Textures/*.png            textures réduites (style PS2) ; les coiffures, sourcils, cils, tenues sont en niveaux de gris
                              pour que le jeu les teinte à la couleur choisie.
    manifeste_<sexe>.json     ce que contient le FBX (pièces, matériaux, curseurs) : lu par l'éditeur Unity.

Les curseurs de visage sont des formes clés (blend shapes) du corps, des yeux, des sourcils et des cils : chaque cible
MakeHuman est appliquée au corps complet, puis les pièces collées au corps sont ajustées (ClothesService.fit_clothes_to_human)
pour en relever le déplacement. Une forme « <curseur>_p » pousse le curseur vers le plus, « <curseur>_m » vers le moins.

Variables : SORTIE, LIMITE (n : une seule variante par catégorie, pour essayer vite), TEX / TEX_PEAU / TEX_YEUX (tailles).
"""
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'mpfb'))
sys.path.insert(0, HERE)

import numpy as np
import bpy

import mh
import catalogue as C

args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
SEXE = args[0] if args else 'h'
assert SEXE in ('h', 'f')
SORTIE = os.environ.get('SORTIE', os.path.join(HERE, '_sortie'))
LIMITE = int(os.environ.get('LIMITE', '0'))
TEX = int(os.environ.get('TEX', '256'))
TEX_PEAU = int(os.environ.get('TEX_PEAU', '512'))
TEX_YEUX = int(os.environ.get('TEX_YEUX', '128'))
COUPE = 0.95            # une tenue : au-dessus = « haut », au-dessous = « bas » (deux couleurs au choix)
TRIS_TENUE = 4200       # triangles visés par tenue
TRIS_CHEVEUX = 9000      # les cheveux ne sont pas réduits : la décimation troue le cuir chevelu
TRIS_CHAUSSURES = 1200
TRIS_CHAPEAU = 900

HS = mh.activer()
from bl_ext.user_default.mpfb.entities.objectproperties import GeneralObjectProperties
from bl_ext.user_default.mpfb.services.clothesservice import ClothesService
from bl_ext.user_default.mpfb.services.locationservice import LocationService
from bl_ext.user_default.mpfb.services.targetservice import TargetService

DONNEES = mh.dossier_donnees()
CIBLES = LocationService.get_mpfb_data('targets')
DOSSIER_TEX = os.path.join(SORTIE, 'Textures')
os.makedirs(DOSSIER_TEX, exist_ok=True)
mh.TMP = DOSSIER_TEX

t0 = time.time()


def chrono(msg):
    global t0
    print('[%5.1f s] %s' % (time.time() - t0, msg))
    t0 = time.time()


def limiter(liste):
    return liste[:LIMITE] if LIMITE else liste


# ------------------------------------------------------------------ 1. le corps

def creer_humain():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    info = HS._create_default_human_info_dict()
    info['name'] = 'perso'
    info['phenotype'] = {'gender': 1.0 if SEXE == 'h' else 0.0, 'age': 0.5, 'muscle': 0.5, 'weight': 0.5,
                         'proportions': 0.5, 'height': 0.5, 'cupsize': 0.5, 'firmness': 0.5,
                         'race': dict(caucasian=1.0, asian=0.0, african=0.0)}
    info['rig'] = 'game_engine'
    info['eyes'] = 'low-poly/low-poly.mhclo'
    info['eyebrows'] = ''
    info['eyelashes'] = ''
    info['hair'] = ''
    info['clothes'] = []
    info['proxy'] = '%s/%s.proxy' % (C.PROXY[SEXE], C.PROXY[SEXE])
    info['skin_mhmat'] = '%s/%s.mhmat' % (C.PEAU[SEXE], C.PEAU[SEXE])
    info['skin_material_type'] = 'GAMEENGINE'
    reg = HS.get_default_deserialization_settings()
    reg['subdiv_levels'] = 0
    return HS.deserialize_from_dict(info, reg)


def type_objet(o):
    return (GeneralObjectProperties.get_value('object_type', entity_reference=o) or '').lower()


def ajouter(base, sous_dossier, nom, type_mpfb):
    """Ajoute un asset MakeHuman (collé au corps tel qu'il est maintenant) et le renvoie."""
    chemin = os.path.join(DONNEES, sous_dossier, nom, nom + '.mhclo')
    if not os.path.exists(chemin):
        print('   MANQUE', chemin)
        return None
    return HS.add_mhclo_asset(chemin, base, asset_type=type_mpfb, subdiv_levels=0, material_type='NONE')


def texture_de(sous_dossier, nom):
    """Le fichier de texture (diffuse) d'un asset MakeHuman, d'après sa fiche .mhclo puis .mhmat."""
    dossier = os.path.join(DONNEES, sous_dossier, nom)
    mhclo = os.path.join(dossier, nom + '.mhclo')
    mat = None
    with open(mhclo, encoding='utf-8') as f:
        for ligne in f:
            if ligne.startswith('material '):
                mat = os.path.join(dossier, ligne.split(None, 1)[1].strip())
                break
    return mh.lire_mhmat(mat).get('diffuseTexture') if mat and os.path.exists(mat) else None


# ------------------------------------------------------------------ 2. les curseurs (formes clés)

def etats_curseurs():
    """[(nom de la forme, [fichiers target])] pour chaque sens de chaque curseur, plus le clignement."""
    out = []
    for cid, groupe, nom, plus, moins in C.CURSEURS:
        for suffixe, fichiers in (('_p', plus), ('_m', moins)):
            if not fichiers:
                continue
            if all(os.path.exists(os.path.join(CIBLES, f + '.target.gz')) for f in fichiers):
                out.append((cid + suffixe, fichiers))
            else:
                print('   cible absente, ignorée :', cid + suffixe)
    out.append(('clin', C.CLIGNEMENT))
    return out


def charger_cibles(base, etats):
    fichiers = sorted({f for _, fs in etats for f in fs})
    for f in fichiers:
        TargetService.load_target(base, os.path.join(CIBLES, f + '.target.gz'), weight=0.0, name='wm:' + f)
    return fichiers


def regler(base, fichiers):
    for k in base.data.shape_keys.key_blocks:
        if k.name.startswith('wm:'):
            k.value = 0.0
    for f in fichiers:
        base.data.shape_keys.key_blocks['wm:' + f].value = 1.0
    bpy.context.view_layer.update()


def positions(o):
    a = np.empty(len(o.data.vertices) * 3, np.float32)
    o.data.vertices.foreach_get('co', a)
    return a


def coller(o, base):
    ClothesService.fit_clothes_to_human(o, base, set_parent=False)
    return positions(o)


DECALAGES = {'yeux': (0.0, -0.007, 0.0)}      # les globes sont enfoncés dans le visage du maillage bas poly : on les avance (Blender : -y = devant)


def formes_cles(base, pieces, etats):
    """Donne à chaque pièce une forme clé par état : le déplacement de ses sommets quand le curseur est à fond."""
    regler(base, [])
    repos = {o: coller(o, base) for o in pieces}
    deltas = {o: [] for o in pieces}
    for nom, fichiers in etats:
        regler(base, fichiers)
        for o in pieces:
            d = coller(o, base) - repos[o]
            deltas[o].append((nom, d))
    regler(base, [])
    for o in pieces:
        coller(o, base)
        dec = np.tile(np.array(DECALAGES.get(o.name, (0, 0, 0)), np.float32), len(o.data.vertices))
        repos[o] = repos[o] + dec
        o.data.vertices.foreach_set('co', repos[o])
        o.data.update()
        o.shape_key_add(name='Basis')
        for nom, d in deltas[o]:
            if np.abs(d).max() < 1e-6:
                continue            # cette pièce ne bouge pas avec ce curseur
            k = o.shape_key_add(name=nom)
            k.data.foreach_set('co', (repos[o] + d).astype(np.float32))


# ------------------------------------------------------------------ 3. la géométrie

def triangles(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def activer(o):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def reduire(o, cible):
    """Décime une pièce rigide (sans formes clés) jusqu'à `cible` triangles environ."""
    n = triangles(o)
    if n <= cible:
        return
    activer(o)
    md = o.modifiers.new('wm_reduire', 'DECIMATE')
    md.decimate_type = 'COLLAPSE'
    md.ratio = cible / n
    md.use_collapse_triangulate = True
    bpy.ops.object.modifier_move_to_index(modifier=md.name, index=0)
    bpy.ops.object.modifier_apply(modifier=md.name)


def nettoyer_modificateurs(o):
    for m in list(o.modifiers):
        if m.type != 'ARMATURE':
            o.modifiers.remove(m)


def limiter_poids(o, k=4):
    """Au plus k os par sommet (Unity n'en garde pas plus), poids renormalisés."""
    noms = {g.index: g.name for g in o.vertex_groups}
    for v in o.data.vertices:
        gs = sorted(((g.group, g.weight) for g in v.groups), key=lambda t: -t[1])
        if len(gs) <= k:
            continue
        gardes = gs[:k]
        tot = sum(w for _, w in gardes) or 1.0
        for idx, _ in gs:
            o.vertex_groups[noms[idx]].remove([v.index])
        for idx, w in gardes:
            o.vertex_groups[noms[idx]].add([v.index], w / tot, 'REPLACE')


def nommer(o, nom):
    o.name = nom
    o.data.name = nom


# ------------------------------------------------------------------ 4. les textures et matériaux

def ecrire_png(nom, a):
    mh.image_depuis_tableau(nom, a, couleur=True, jpeg=False)
    return nom + '.png'


def texture_couleur(nom, chemin, taille):
    return ecrire_png(nom, mh.charger_tableau(chemin, taille))


def texture_gris(nom, chemin, taille, renfort=1.0):
    """Niveaux de gris normalisés (blanc = la couleur choisie) ; la transparence est conservée,
    renforcée (alpha x renfort) : à petite taille les mèches deviennent translucides et la tête paraît chauve."""
    a = mh.charger_tableau(chemin, taille)
    lum = 0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2]
    plein = a[..., 3] > 0.5
    ref = np.percentile(lum[plein], 95) if plein.any() else 1.0
    lum = np.clip(lum / max(ref, 0.05), 0, 1)
    a[..., 0] = a[..., 1] = a[..., 2] = lum
    if renfort != 1.0:
        a[..., 3] = np.clip(a[..., 3] * renfort, 0, 1)
    return ecrire_png(nom, a)


def poser_materiaux(o, nom, fentes):
    """Remplace les matériaux de la pièce par des matériaux vides nommés ; l'éditeur Unity les remplace par les vrais."""
    o.data.materials.clear()
    noms = []
    for i in range(fentes):
        m = bpy.data.materials.new('%s_%s_m%d' % (nom, SEXE, i))
        o.data.materials.append(m)
        noms.append(m.name)
    return noms


def partager_en_deux(o):
    """Les faces au-dessus de COUPE vont dans la fente 0 (haut), les autres dans la fente 1 (bas)."""
    for p in o.data.polygons:
        p.material_index = 0 if (o.matrix_world @ p.center).z > COUPE else 1


EPAISSEUR = {'tenue': 0.011, 'chaussures': 0.005, 'chapeau': 0.004}    # mètres : la peau du maillage bas poly dépasse sinon des vêtements


def gonfler(o, d):
    """Éloigne chaque sommet de `d` mètres le long de sa normale."""
    if d <= 0:
        return
    n = len(o.data.vertices)
    p = np.empty(n * 3, np.float32)
    nm = np.empty(n * 3, np.float32)
    o.data.vertices.foreach_get('co', p)
    o.data.vertices.foreach_get('normal', nm)
    o.data.vertices.foreach_set('co', p + nm * d)
    o.data.update()


def ponderer_depuis(o, base):
    """Recopie sur `o` les poids d'os du maillage de base (sommet le plus proche) : la peau bas poly arrive de MPFB avec
    environ un quart de ses sommets sans poids (bras et torse restaient figés à la pose de repos)."""
    o.vertex_groups.clear()
    print('   base : %d sommets, %d faces, modificateurs %s' % (len(base.data.vertices), len(base.data.polygons), [m.type for m in base.modifiers]))
    nettoyer_modificateurs(base)
    activer(o)
    base.select_set(True)
    bpy.context.view_layer.objects.active = base
    bpy.ops.object.data_transfer(use_reverse_transfer=False, data_type='VGROUP_WEIGHTS', vert_mapping='NEAREST',
                                 layers_select_src='ALL', layers_select_dst='NAME', mix_mode='REPLACE')
    reporter_sur_os_deformants(o, base.parent)
    noms = {g.index: g.name for g in o.vertex_groups}
    sans = sum(1 for v in o.data.vertices if not any(g.weight > 0 and noms[g.group] in {b.name for b in base.parent.data.bones if b.use_deform} for g in v.groups))
    print('   pondération de %s : %d groupes, %d sommets sans poids sur un os déformant' % (o.name, len(o.vertex_groups), sans))


def garder_os_deformants(o, rig):
    """Supprime tout groupe de sommets qui n'est pas un os déformant du squelette (groupes d'aide, « Delete.* »)."""
    ok = {b.name for b in rig.data.bones if b.use_deform}
    for g in list(o.vertex_groups):
        if g.name not in ok:
            o.vertex_groups.remove(g)


def reporter_sur_os_deformants(o, rig):
    """Les poids portés par un os non déformant (absent de l'export) sont reportés sur son plus proche ancêtre déformant."""
    os_ = rig.data.bones
    def cible(nom):
        b = os_.get(nom)
        while b is not None and not b.use_deform:
            b = b.parent
        return b.name if b is not None else None
    groupes = {g.name: g for g in o.vertex_groups}
    for nom, g in list(groupes.items()):
        b = os_.get(nom)
        if b is None or b.use_deform:
            continue
        dest = cible(nom)
        if dest is None:
            continue
        gd = groupes.get(dest) or o.vertex_groups.new(name=dest)
        groupes[dest] = gd
        for v in o.data.vertices:
            for ga in v.groups:
                if ga.group == g.index and ga.weight > 0:
                    w = ga.weight
                    try:
                        w += next(x.weight for x in v.groups if x.group == gd.index)
                    except StopIteration:
                        pass
                    gd.add([v.index], min(w, 1.0), 'REPLACE')
                    break
    for nom in list(groupes):
        b = os_.get(nom)
        if b is None or not b.use_deform:
            # groupes d'aide de MakeHuman (non-os) et os non déformants : ils absents de l'export mais comptent dans les 4 influences gardées
            o.vertex_groups.remove(groupes[nom])


def rehausser(o, haut_crane, marge=0.032, epaisseur=0.008):
    """Étire la coiffure vers le haut (au-dessus du niveau des yeux) pour qu'elle dépasse le crâne de `marge`,
    et l'épaissit un peu (`epaisseur`) autour de la tête."""
    vs = o.data.vertices
    p = np.empty(len(vs) * 3, np.float32)
    vs.foreach_get('co', p)
    p = p.reshape(-1, 3)
    haut = p[:, 2].max()
    z0 = haut_crane - 0.12
    k = max(0.0, (haut_crane + marge - haut) / max(haut - z0, 0.01))
    haut_tete = np.clip((p[:, 2] - (z0 - 0.04)) / 0.06, 0, 1)          # 0 sous les tempes, 1 au-dessus
    dxy = p[:, :2] - np.array([0.0, -0.045], np.float32)
    n = np.linalg.norm(dxy, axis=1, keepdims=True)
    dxy = dxy / np.maximum(n, 1e-4)
    p[:, :2] += dxy * epaisseur * haut_tete[:, None]
    haut_z = p[:, 2] > z0
    p[haut_z, 2] = z0 + (p[haut_z, 2] - z0) * (1.0 + k)
    vs.foreach_set('co', p.reshape(-1))
    o.data.update()
    print('   %-24s rehaussée de %.1f cm (k=%.2f)' % (o.name, (p[:, 2].max() - haut) * 100, k))


# ------------------------------------------------------------------ principal

def principal():
    base = creer_humain()
    rig = base.parent
    rig.name = 'Squelette'
    rig.data.name = 'Squelette'
    chrono('humain créé')

    # ---- les pièces qui bougent avec le visage
    corps = next(o for o in bpy.data.objects if o.type == 'MESH' and type_objet(o) == 'proxymeshes')
    yeux = next(o for o in bpy.data.objects if o.type == 'MESH' and type_objet(o) == 'eyes')
    for o in (corps, yeux):
        nettoyer_modificateurs(o)
    nommer(corps, 'corps')
    nommer(yeux, 'yeux')
    ponderer_depuis(corps, base)
    morphs = [corps, yeux]
    manifeste = dict(sexe=SEXE, fbx='perso_%s.fbx' % SEXE, pieces=[], curseurs=[], yeux=[])

    sourcils = []
    for n in limiter(C.SOURCILS):
        o = ajouter(base, 'eyebrows', n, 'Eyebrows')
        if o:
            nommer(o, 'sourcils_' + n)
            sourcils.append((n, o))
    cils = []
    for n in limiter(C.CILS):
        o = ajouter(base, 'eyelashes', n, 'Eyelashes')
        if o:
            nommer(o, 'cils_' + n)
            cils.append((n, o))
    morphs += [o for _, o in sourcils] + [o for _, o in cils]

    # ---- coiffures, tenues, chaussures, chapeaux : rigides
    rigides = []

    def piece(dossier, n, type_mpfb, prefixe, cible):
        o = ajouter(base, dossier, n, type_mpfb)
        if not o:
            return None
        nettoyer_modificateurs(o)
        nommer(o, '%s_%s' % (prefixe, n))
        print('   %-28s %5d triangles d\'origine, cible %d' % (o.name, triangles(o), cible))
        reduire(o, cible)
        gonfler(o, EPAISSEUR.get(prefixe, 0.0))
        rigides.append(o)
        return o

    for n in limiter(C.CHEVEUX):
        o = piece('hair', n, 'Hair', 'cheveux', TRIS_CHEVEUX)
        if o:
            tx = texture_gris('cheveux_' + n, texture_de('hair', n), 512, 3.0)
            manifeste['pieces'].append(dict(nom=o.name, type='cheveux', id=n, fentes=[dict(mat=poser_materiaux(o, o.name, 1)[0], tex=tx, alpha=True, teinte='cheveux')]))
    for n in limiter(C.TENUES[SEXE]):
        o = piece('clothes', n, 'Clothes', 'tenue', TRIS_TENUE)
        if o:
            tx = texture_gris('tenue_' + n, texture_de('clothes', n), TEX)
            m = poser_materiaux(o, o.name, 2)
            partager_en_deux(o)
            manifeste['pieces'].append(dict(nom=o.name, type='tenue', id=n, fentes=[
                dict(mat=m[0], tex=tx, alpha=False, teinte='haut'), dict(mat=m[1], tex=tx, alpha=False, teinte='bas')]))
    for n in limiter(C.CHAUSSURES):
        o = piece('clothes', n, 'Clothes', 'chaussures', TRIS_CHAUSSURES)
        if o:
            tx = texture_gris('chaussures_' + n, texture_de('clothes', n), TEX)
            manifeste['pieces'].append(dict(nom=o.name, type='chaussures', id=n, fentes=[dict(mat=poser_materiaux(o, o.name, 1)[0], tex=tx, alpha=False, teinte='chaussures')]))
    for n in limiter(C.CHAPEAUX):
        o = piece('clothes', n, 'Clothes', 'chapeau', TRIS_CHAPEAU)
        if o:
            tx = texture_gris('chapeau_' + n, texture_de('clothes', n), TEX)
            manifeste['pieces'].append(dict(nom=o.name, type='chapeau', id=n, fentes=[dict(mat=poser_materiaux(o, o.name, 1)[0], tex=tx, alpha=False, teinte='chapeau')]))
    chrono('pièces ajoutées (%d rigides)' % len(rigides))

    # ---- les curseurs
    etats = etats_curseurs()
    charger_cibles(base, etats)
    chrono('%d cibles chargées' % len([k for k in base.data.shape_keys.key_blocks if k.name.startswith('wm:')]))
    formes_cles(base, morphs, etats)
    # les cheveux sont recollés au même état du corps que la peau, puis rehaussés : le crâne du maillage bas poly
    # dépasse sinon de la coiffure (la peau cache les cheveux, la tête paraît chauve)
    haut_crane = max((corps.matrix_world @ v.co).z for v in corps.data.vertices)
    for o in rigides:
        if o.name.startswith('cheveux_'):
            coller(o, base)
            rehausser(o, haut_crane)
    chrono('formes clés : %d états sur %d pièces' % (len(etats), len(morphs)))
    for cid, groupe, nom, plus, moins in C.CURSEURS:
        manifeste['curseurs'].append(dict(id=cid, groupe=groupe, nom=nom,
                                          plus=any(e[0] == cid + '_p' for e in etats), moins=any(e[0] == cid + '_m' for e in etats)))

    # ---- textures et matériaux du corps, des yeux, des sourcils et des cils
    peau = texture_couleur('peau_' + SEXE, mh.lire_mhmat(os.path.join(DONNEES, 'skins', C.PEAU[SEXE], C.PEAU[SEXE] + '.mhmat'))['diffuseTexture'], TEX_PEAU)
    manifeste['pieces'].append(dict(nom='corps', type='corps', id='corps', fentes=[dict(mat=poser_materiaux(corps, 'corps', 1)[0], tex=peau, alpha=False, teinte='peau')]))
    for n in C.YEUX:
        mat = os.path.join(DONNEES, 'eyes', 'materials', n + '.mhmat')
        tex = mh.lire_mhmat(mat).get('diffuseTexture')
        manifeste['yeux'].append(dict(id=n, tex=texture_couleur('yeux_' + n, tex, TEX_YEUX)))
    manifeste['pieces'].append(dict(nom='yeux', type='yeux', id='yeux', fentes=[dict(mat=poser_materiaux(yeux, 'yeux', 1)[0], tex=manifeste['yeux'][0]['tex'], alpha=False, teinte='yeux')]))
    for n, o in sourcils:
        tx = texture_gris('sourcils_' + n, texture_de('eyebrows', n), 128, 1.6)
        manifeste['pieces'].append(dict(nom=o.name, type='sourcils', id=n, fentes=[dict(mat=poser_materiaux(o, o.name, 1)[0], tex=tx, alpha=True, teinte='sourcils')]))
    for n, o in cils:
        tx = texture_gris('cils_' + n, texture_de('eyelashes', n), 128, 1.6)
        manifeste['pieces'].append(dict(nom=o.name, type='cils', id=n, fentes=[dict(mat=poser_materiaux(o, o.name, 1)[0], tex=tx, alpha=True, teinte='cils')]))
    chrono('textures')

    # ---- export
    exportables = morphs + rigides
    for o in exportables:
        nettoyer_modificateurs(o)       # MPFB masque la peau sous les vêtements (modificateur « masque ») : on garde tout le corps
        garder_os_deformants(o, rig)    # MPFB ajoute des groupes « Delete.<vêtement> » : ils volaient les 4 influences gardées
        limiter_poids(o)
        if o.parent is not rig:
            o.parent = rig
    for o in bpy.data.objects:
        o.select_set(False)
    rig.select_set(True)
    for o in exportables:
        o.select_set(True)
    chemin = os.path.join(SORTIE, 'perso_%s.fbx' % SEXE)
    bpy.ops.export_scene.fbx(
        filepath=chemin, use_selection=True, object_types={'ARMATURE', 'MESH'}, add_leaf_bones=False,
        use_armature_deform_only=True, bake_anim=False, path_mode='STRIP', embed_textures=False,
        apply_scale_options='FBX_SCALE_ALL', mesh_smooth_type='FACE', use_mesh_modifiers=True, use_triangles=True)
    manifeste['triangles'] = {o.name: triangles(o) for o in exportables}
    with open(os.path.join(SORTIE, 'manifeste_%s.json' % SEXE), 'w', encoding='utf-8') as f:
        json.dump(manifeste, f, ensure_ascii=False, indent=1)
    chrono('exporté : %s (%.0f Ko)' % (chemin, os.path.getsize(chemin) / 1024))
    for n, t in sorted(manifeste['triangles'].items()):
        print('   %-28s %5d triangles' % (n, t))


principal()
