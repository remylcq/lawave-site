# Wave Manager — le jeu compilé (Unity WebGL)

Ce dossier est servi tel quel sur le site (`lawave.fr/manager/`) ; la page `#manager` de `index.html` l'ouvre dans un iframe (voir `manager.js`).

- `index.html` : lanceur écrit à la main (barre de chargement, puis `window.wmUnity` pour que le jeu reçoive les messages de la page).
- `Build/` : fichiers produits par Unity (`WebGL.loader.js`, `.data/.framework.js/.wasm.unityweb`). Compression gzip avec *Decompression Fallback* : aucun réglage du serveur n'est nécessaire.

## Mettre à jour le jeu

Le projet Unity est dans `E:\Projets\LabelTycoon` (Unity 6000.3.31f1). Depuis ce projet :

```powershell
unity build E:\Projets\LabelTycoon --target WebGL --execute-method Construire.WebGL   # Editor fermé
copy E:\Projets\LabelTycoon\Build\WebGL\Build\* manager\Build\
```

Les personnages du créateur viennent de `outils/personnages/wm/` (voir son `LISEZMOI.md`) ; leur validation côté serveur est dans `sql/wave-manager-perso.sql`.

Les artistes en cartes (boutique de packs, ouverture, collection) sont dans `sql/wave-manager-cartes.sql` : rareté et puissance se calculent d'après les fans Deezer, le paiement et le tirage se font au serveur (`wm_ouvrir_pack`). Le jeu télécharge les photos des artistes sur le CDN de Deezer : c'est pourquoi `manager/.htaccess` autorise `*.dzcdn.net` dans `connect-src` (à ne pas retirer, sinon les cartes n'affichent que l'initiale).

Puis commit + PR : une fusion sur `main` publie `manager/**` par SFTP (workflow « Mise en ligne »).
Chaque rebuild ajoute une quinzaine de Mo à l'historique git : ne reconstruire que lorsqu'il y a vraiment du nouveau.
