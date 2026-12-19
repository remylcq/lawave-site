# Personnages de Wave Manager (MakeHuman → Unity)

Fabrique les deux personnages (`perso_h.fbx`, `perso_f.fbx`) du créateur de Wave Manager, avec leurs textures et un manifeste JSON, à partir de MPFB et des assets MakeHuman (CC0). Tout se règle dans `catalogue.py` (curseurs, coiffures, tenues, chaussures, chapeaux).

```powershell
$env:SORTIE = "E:\Projets\LabelTycoon\Assets\Personnages"
D:\Blender\blender.exe -b -P outils\personnages\wm\fabriquer_wm.py -- h
D:\Blender\blender.exe -b -P outils\personnages\wm\fabriquer_wm.py -- f
unity command script eval --project-path E:\Projets\LabelTycoon --code "return ImporterPersonnages.Executer();"   # prefabs Perso_H / Perso_F
```

Une pièce par possibilité (corps, yeux, 12 sourcils, 4 cils, 10 coiffures, tenues, 6 chaussures, 2 chapeaux) dans un seul FBX ; le jeu n'affiche que les pièces choisies. Les curseurs du visage sont des *blendshapes* `<id>_p` / `<id>_m`, calculés en recollant chaque pièce au corps déformé par les cibles MakeHuman.

Textures (réglables par `TEX`, `TEX_PEAU`, `TEX_YEUX`, `TEX_CHEVEUX`… dans l'environnement) : peau 2048, tenues et coiffures 1024, chaussures / chapeaux 512, reliefs (normal maps) 512, yeux et sourcils 256. Le flou venait de textures réduites de 2048 à 256 et d'un rendu à 45 % de la résolution ; le détail revient par :
- l'occlusion de MakeHuman (`*_ao.png`) multipliée dans les tenues, les plis et les coutures sont « peints » dans la texture ;
- le relief des tenues (`*_normal.png`), accentuation des détails fins et contraste local ;
- l'occlusion de la peau cuite avec Cycles (`ao_peau`) : orbites, dessous du nez et du menton, cou, aisselles ;
- les yeux retouchés (iris agrandi, blanc assombri vers les bords) ;
- côté Unity : mipmaps, filtrage trilinéaire, compression « crunch », rendu à 100 % avec MSAA (`CreerScene.cs`).

Pièges résolus (ne pas y retomber) :
- les normales du maillage de peau MPFB ne sont pas toutes orientées vers l'extérieur : l'occlusion se cuit sur une copie aux normales recalculées, sinon le torse et les membres sortent noirs ;
- noms de matériaux préfixés par le sexe (sinon les deux personnages se partagent les matériaux) ;
- MPFB ajoute des modificateurs *masque* et des groupes `Delete.<vêtement>` : on retire les uns et les autres avant l'export, sinon la peau disparaît sous les vêtements et ~20 % des sommets de la peau perdent leurs poids d'os ;
- les groupes de sommets qui ne sont pas des os déformants sont supprimés avant la limite à 4 influences ;
- le crâne bas poly dépasse des cheveux : coiffures étirées vers le haut (`rehausser`), tenues gonflées de 1 cm le long des normales (`gonfler`) ;
- la texture des cheveux est renforcée (alpha ×3) sinon la tête paraît chauve ;
- côté Unity, l'ordre des sous-maillages des tenues (haut / bas) est retrouvé par la hauteur, et le FBX doit être importé avec un rig *Generic*.

Le catalogue est recopié dans `sql/wave-manager-perso.sql` (validation côté serveur) : le garder identique.
