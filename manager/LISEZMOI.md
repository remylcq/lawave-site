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

La gestion du label (façon Football Manager : recrutement, effectif, contrats, finances, calendrier) est dans `sql/wave-manager-fm.sql`, qui remplace les cartes et les packs de `sql/wave-manager-cartes.sql` (conservé pour l'historique). Les profils d'artistes (niveau, potentiel, 18 caractéristiques, salaire) se calculent d'après les données réelles du site (fans Deezer, sorties, concerts) et se rafraîchissent chaque nuit (`wm-profils`). Tout se joue au serveur : une semaine de jeu dure `wm_reglages.semaine_secondes` secondes réelles (300 en bêta ; `update wm_reglages set semaine_secondes = 1800` pour ralentir). **Temps réel (jeu « idle ») :** `sql/wave-manager-temps-reel.sql` (à passer après les deux précédents) remplace les semaines par des secondes : revenus et salaires à la seconde, les artistes travaillent hors ligne (12 h maximum), contrats de 2 h à 72 h, projets de 30 s à 2 min…, coup de projecteur ×2. `wm_continuer` n'existe plus. Les projets (single / EP / album), l'entraînement des artistes et le studio sont dans `sql/wave-manager-projets.sql` (à passer après `wave-manager-fm.sql`) : coût et ventes proportionnels au salaire de l'artiste, qualité d'après cinq caractéristiques + gamme + studio, ventes étalées sur 8 semaines, progression plafonnée par le potentiel. Le jeu télécharge les photos des artistes sur le CDN de Deezer : c'est pourquoi `manager/.htaccess` autorise `*.dzcdn.net` dans `connect-src` (à ne pas retirer, sinon les fiches n'affichent que l'initiale).

Puis commit + PR : une fusion sur `main` publie `manager/**` par SFTP (workflow « Mise en ligne »).
Chaque rebuild ajoute une quinzaine de Mo à l'historique git : ne reconstruire que lorsqu'il y a vraiment du nouveau.

Le « reste » (`sql/wave-manager-bloc.sql`) : staff (4 postes, bonus contre salaire), enchères entre joueurs (3 artistes libres, remboursement du perdant), boutique de tenues (le créateur n'accepte que gratuit / acheté / déjà porté), messagerie. Côté Unity : `Bloc.cs` (écrans + `VieDuPerso`), animations procédurales dans `Personnage.cs`, décor Poly Haven (CC0) dans `Assets/Decor`.
