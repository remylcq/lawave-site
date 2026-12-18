/*
 * La Wave — Interviews en magazines (page Contenu).
 *
 * Trois choses, chargées à la demande (jamais au démarrage du site) :
 *   - la rangée de magazines en 3D (« étagère ») au-dessus des vidéos de la page Contenu ;
 *   - le mode lecture plein écran : double page avec tournage de page en 3D sur ordinateur, une page à la fois sur
 *     téléphone, zoom, clavier, glisser du doigt ;
 *   - la gestion dans l'espace équipe (onglet Contenu) : ajouter, modifier, publier / masquer, réordonner, supprimer.
 *
 * Données : table public.magazines et bucket public « magazines » (sql/magazines.sql). Tout le monde lit les magazines
 * publiés ; seule l'équipe (est_equipe(), côté base) peut écrire, la page ne fait que se plier à ce que la base accepte.
 *
 * Utilise les globales d'index.html : supabaseClient, Fichiers, escapeHtml, escapeAttribute, openConfirmPanel,
 * closeConfirmPanel.
 */

(function(){

  'use strict';

  const TABLE = 'magazines';
  const BUCKET = 'magazines';
  const COULEUR_DEFAUT = '#1489DE';
  const LARGEUR_MAX = 2800;
  const QUALITE = 0.93;
  const POIDS_MAX = 7.5 * 1024 * 1024;
  const PAGES_MAX = 60;

  const esc = (t) => escapeHtml(t == null ? '' : t);
  const attr = (t) => escapeAttribute(t == null ? '' : t);
  const mouvementReduit = () => !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
  const attendre = (ms) => new Promise(ok => setTimeout(ok, ms));

  // ---------------------------------------------------------------------
  // Feuille de style (posée une seule fois)
  // ---------------------------------------------------------------------

  const CSS = `
    .mag-section{margin:0 0 26px;}
    .mag-section[hidden]{display:none;}

    /* ----- La rangée ----- */
    .mag-etagere{
      --mw:250px; --mh:333px;
      display:flex; gap:52px; overflow-x:auto; overflow-y:hidden; padding:48px 36px 30px; margin:0 -6px;
      scroll-snap-type:x proximity; -webkit-overflow-scrolling:touch; scrollbar-width:none; perspective:1600px;
    }
    .mag-etagere::-webkit-scrollbar{display:none;}
    .mag-etagere.saisie{cursor:grabbing; scroll-snap-type:none; scroll-behavior:auto;}
    .mag-etagere.saisie .mag-livre{pointer-events:none;}
    .mag-rail{position:relative;}
    .mag-fleche{
      all:unset; box-sizing:border-box; position:absolute; top:calc(50% - 22px); z-index:3; display:grid; place-items:center; width:46px; height:46px; border-radius:50%; cursor:pointer;
      background:rgba(10,14,20,.78); -webkit-backdrop-filter:blur(10px); backdrop-filter:blur(10px); border:1px solid rgba(255,255,255,.2); color:#fff;
      transition:background .2s, transform .2s;
    }
    .mag-fleche[hidden]{display:none;}
    .mag-fleche.g{left:6px;}
    .mag-fleche.d{right:6px;}
    .mag-fleche:hover{background:rgba(20,137,222,.55); transform:scale(1.06);}
    .mag-fleche:focus-visible{outline:2px solid #9bd8ff; outline-offset:2px;}
    .mag-fleche svg{width:20px; height:20px; fill:none; stroke:currentColor; stroke-width:2.2; stroke-linecap:round; stroke-linejoin:round;}
    .mag-item{flex:none; width:var(--mw); display:flex; flex-direction:column; align-items:center; gap:16px; scroll-snap-align:center;}

    .mag-livre{
      all:unset; box-sizing:border-box; position:relative; display:block; width:var(--mw); height:var(--mh); cursor:pointer;
      transform-style:preserve-3d; -webkit-tap-highlight-color:transparent; transition:opacity .3s;
    }
    .mag-livre:focus-visible{outline:2px solid var(--blue, #1489DE); outline-offset:10px; border-radius:10px;}
    .mag-livre.parti{opacity:0;}
    .mag-corps{
      position:absolute; inset:0; transform-style:preserve-3d; transform:rotateY(-27deg) rotateX(3deg);
      transition:transform .6s cubic-bezier(.2,.8,.2,1);
    }
    .mag-livre:hover .mag-corps, .mag-livre:focus-visible .mag-corps, .mag-livre.touche .mag-corps{transform:translateY(-14px) rotateY(0deg) rotateX(0deg);}  /* de face : une couverture penchée est rééchantillonnée par le navigateur et perd en netteté */

    .mag-face, .mag-fond, .mag-dos, .mag-bord{position:absolute; backface-visibility:hidden; -webkit-backface-visibility:hidden;}
    .mag-face{
      inset:0; transform:translateZ(calc(var(--me) / 2)); overflow:hidden; border-radius:2px 7px 7px 2px; background:#10151c;
      box-shadow:inset 0 0 0 1px rgba(255,255,255,.08);
    }
    .mag-face img{display:block; width:100%; height:100%; object-fit:cover; max-width:none;}
    /* Le pli du dos, puis le reflet du papier glacé : un trait de lumière qui glisse quand le magazine se redresse. */
    .mag-face::before{content:''; position:absolute; inset:0 auto 0 0; width:9%; background:linear-gradient(90deg, rgba(0,0,0,.42), rgba(0,0,0,0)); z-index:1;}
    .mag-reflet{
      position:absolute; inset:0; z-index:2; pointer-events:none; opacity:.9; background-size:220% 100%; background-position:0 0;
      background-image:linear-gradient(112deg, rgba(255,255,255,0) 24%, rgba(255,255,255,.3) 40%, rgba(255,255,255,.07) 50%, rgba(255,255,255,0) 62%);
      transition:background-position .9s cubic-bezier(.2,.8,.2,1);
    }
    .mag-livre:hover .mag-reflet, .mag-livre:focus-visible .mag-reflet, .mag-livre.touche .mag-reflet{background-position:100% 0;}
    .mag-fond{inset:0; transform:rotateY(180deg) translateZ(calc(var(--me) / 2)); background:var(--tranche); filter:brightness(.62); border-radius:7px 2px 2px 7px;}
    .mag-dos{
      top:0; height:100%; left:calc((var(--mw) - var(--me)) / 2); width:var(--me); background:var(--tranche);
      transform:rotateY(-90deg) translateZ(calc(var(--mw) / 2)); display:flex; align-items:center; justify-content:center; overflow:hidden;
      background-image:linear-gradient(90deg, rgba(0,0,0,.3), rgba(255,255,255,.12) 40%, rgba(0,0,0,.25));
    }
    .mag-dos span{
      writing-mode:vertical-rl; transform:rotate(180deg); font:600 13px/1 'Space Grotesk', 'Inter', sans-serif; letter-spacing:.12em;
      text-transform:uppercase; color:#fff; text-shadow:0 1px 2px rgba(0,0,0,.5); max-height:88%; overflow:hidden; white-space:nowrap; text-overflow:ellipsis;
    }
    .mag-bord{
      top:2px; bottom:2px; left:calc((var(--mw) - var(--me)) / 2); width:var(--me);
      transform:rotateY(90deg) translateZ(calc(var(--mw) / 2 - 2px));
      background:repeating-linear-gradient(90deg, #f5f1e8 0 1px, #cfc9ba 1px 2px);
    }
    .mag-ombre{
      position:absolute; left:6%; right:-8%; bottom:-20px; height:24px; border-radius:50%; pointer-events:none;
      background:radial-gradient(ellipse at center, rgba(0,0,0,.6), rgba(0,0,0,0) 70%); filter:blur(7px);
      transition:transform .6s cubic-bezier(.2,.8,.2,1), opacity .6s;
    }
    .mag-livre:hover .mag-ombre, .mag-livre:focus-visible .mag-ombre, .mag-livre.touche .mag-ombre{transform:translateY(8px) scaleX(.88); opacity:.7;}

    .mag-legende{display:flex; flex-direction:column; align-items:center; gap:3px; text-align:center; max-width:calc(var(--mw) + 24px);}
    .mag-legende b{font:600 16px/1.25 'Space Grotesk', 'Inter', sans-serif; color:var(--ink, #fff);}
    .mag-legende span{font-size:13.5px; color:var(--muted, rgba(255,255,255,.55));}

    @media (max-width:640px){
      .mag-etagere{--mw:200px; --mh:267px; gap:36px; padding:38px 24px 24px;}
    }
    @media (prefers-reduced-motion: reduce){
      .mag-corps, .mag-reflet, .mag-ombre{transition:none;}
      .mag-corps{transform:none;}
      .mag-dos, .mag-bord, .mag-fond{display:none;}
      .mag-livre:hover .mag-corps, .mag-livre:focus-visible .mag-corps, .mag-livre.touche .mag-corps{transform:none;}
      .mag-livre:hover .mag-ombre, .mag-livre:focus-visible .mag-ombre, .mag-livre.touche .mag-ombre{transform:none; opacity:1;}
    }

    /* ----- Le mode lecture ----- */
    .mag-fige{overflow:hidden !important;}
    .mag-lecteur{
      position:fixed; inset:0; z-index:9500; display:flex; flex-direction:column; align-items:center; justify-content:center;
      background:rgba(4,6,10,.88); -webkit-backdrop-filter:blur(16px); backdrop-filter:blur(16px);
      opacity:0; transition:opacity .35s; color:#fff; touch-action:pan-y; -webkit-user-select:none; user-select:none;
    }
    .mag-lecteur.ouvert{opacity:1;}
    .mag-haut{position:absolute; top:0; left:0; right:0; display:flex; align-items:center; gap:14px; padding:max(14px, env(safe-area-inset-top)) 16px 10px 22px; z-index:6;}
    .mag-haut h3{margin:0; flex:1; min-width:0; font:600 15px/1.3 'Space Grotesk', 'Inter', sans-serif; overflow:hidden; white-space:nowrap; text-overflow:ellipsis;}
    .mag-artiste{color:#9bd8ff; text-decoration:underline; text-underline-offset:2px;}
    .mag-haut h3 small{display:block; font:400 12.5px/1.3 'Inter', sans-serif; color:rgba(255,255,255,.6);}
    .mag-compteur{font:500 13px/1 'IBM Plex Mono', monospace; color:rgba(255,255,255,.75); white-space:nowrap;}
    .mag-btn{
      all:unset; box-sizing:border-box; display:grid; place-items:center; width:44px; height:44px; border-radius:50%; cursor:pointer;
      background:rgba(255,255,255,.08); border:1px solid rgba(255,255,255,.16); color:#fff; transition:background .2s, transform .2s;
    }
    .mag-btn:hover{background:rgba(255,255,255,.18);}
    .mag-btn:focus-visible{outline:2px solid #9bd8ff; outline-offset:2px;}
    .mag-btn[disabled]{opacity:.28; cursor:default; pointer-events:none;}
    .mag-btn svg{width:20px; height:20px; fill:none; stroke:currentColor; stroke-width:2.2; stroke-linecap:round; stroke-linejoin:round;}

    .mag-scene{position:relative; width:calc(var(--pw) * 2); height:var(--ph); perspective:2800px; margin-top:28px;}
    .mag-scene.seule{width:var(--pw);}
    .mag-scene.cache{opacity:0;}
    .mag-demi, .mag-recto, .mag-verso{position:absolute; top:0; width:var(--pw); height:var(--ph); background:#0e131a; overflow:hidden; cursor:zoom-in;}
    .mag-demi img, .mag-recto img, .mag-verso img{display:block; width:100%; height:100%; object-fit:contain; max-width:none; pointer-events:none;}
    .mag-demi.g{left:0; border-radius:6px 0 0 6px;}
    .mag-demi.d{left:var(--pw); border-radius:0 6px 6px 0;}
    .mag-scene.seule .mag-demi{left:0; border-radius:6px;}
    .mag-demi.vide{background:transparent; cursor:default; pointer-events:none;}
    .mag-demi.g::after, .mag-recto.g::after, .mag-verso.d::after{content:''; position:absolute; inset:0 0 0 auto; width:14%; pointer-events:none; background:linear-gradient(270deg, rgba(0,0,0,.34), rgba(0,0,0,0));}
    .mag-demi.d::after, .mag-recto.d::after, .mag-verso.g::after{content:''; position:absolute; inset:0 auto 0 0; width:14%; pointer-events:none; background:linear-gradient(90deg, rgba(0,0,0,.34), rgba(0,0,0,0));}
    .mag-scene.seule .mag-demi::after{display:none;}
    .mag-scene:not(.seule)::before{content:''; position:absolute; top:-6px; bottom:-6px; left:-6px; right:-6px; border-radius:10px; background:rgba(255,255,255,.03); box-shadow:0 30px 80px rgba(0,0,0,.6); pointer-events:none;}

    .mag-feuille{position:absolute; top:0; width:var(--pw); height:var(--ph); z-index:5; transform-style:preserve-3d; transition:transform .8s cubic-bezier(.45,.05,.2,1);}
    .mag-feuille.d{left:var(--pw); transform-origin:left center;}
    .mag-feuille.g{left:0; transform-origin:right center;}
    .mag-recto, .mag-verso{left:0; backface-visibility:hidden; -webkit-backface-visibility:hidden;}
    .mag-verso{transform:rotateY(180deg);}
    .mag-feuille.d.tourne{transform:rotateY(-180deg);}
    .mag-feuille.g.tourne{transform:rotateY(180deg);}

    .mag-scene.seule .mag-glisse{position:absolute; inset:0; transition:transform .38s cubic-bezier(.2,.8,.2,1), opacity .38s;}
    .mag-scene.seule .mag-glisse.sort-g{transform:translateX(-26%); opacity:0;}
    .mag-scene.seule .mag-glisse.sort-d{transform:translateX(26%); opacity:0;}
    .mag-scene.seule .mag-glisse.vient-g{transform:translateX(-26%); opacity:0;}
    .mag-scene.seule .mag-glisse.vient-d{transform:translateX(26%); opacity:0;}

    .mag-pied{display:flex; align-items:center; justify-content:center; gap:14px; margin-top:22px; padding-bottom:max(10px, env(safe-area-inset-bottom)); z-index:6;}
    .mag-vol{position:fixed; z-index:9600; margin:0; border-radius:3px 7px 7px 3px; object-fit:cover; box-shadow:0 24px 60px rgba(0,0,0,.55); transition:left .6s cubic-bezier(.2,.8,.2,1), top .6s cubic-bezier(.2,.8,.2,1), width .6s cubic-bezier(.2,.8,.2,1), height .6s cubic-bezier(.2,.8,.2,1); pointer-events:none;}

    /* Agrandissement : l'image se déplace et grossit par transformation (pincement, molette, glissé, double clic ou double touche). */
    .mag-zoom{position:absolute; inset:0; z-index:9; display:none; background:rgba(3,5,8,.96);}
    .mag-zoom.ouvert{display:block;}
    .mag-toile{position:absolute; inset:0; overflow:hidden; touch-action:none; cursor:zoom-in; -webkit-user-select:none; user-select:none;}
    .mag-toile.zoome{cursor:grab;}
    .mag-toile.saisi{cursor:grabbing;}
    .mag-toile img{position:absolute; left:0; top:0; max-width:none; transform-origin:0 0; will-change:transform; border-radius:3px; pointer-events:none; -webkit-user-drag:none; box-shadow:0 20px 70px rgba(0,0,0,.6);}
    .mag-toile.anim img{transition:transform .28s cubic-bezier(.2,.8,.2,1);}
    .mag-zoom > .mag-btn{position:fixed; top:max(14px, env(safe-area-inset-top)); right:16px; z-index:10;}
    .mag-zbarre{position:fixed; left:50%; bottom:max(18px, env(safe-area-inset-bottom)); transform:translateX(-50%); z-index:10; display:flex; align-items:center; gap:6px; padding:6px;
      border-radius:999px; background:rgba(10,14,20,.78); -webkit-backdrop-filter:blur(14px); backdrop-filter:blur(14px); border:1px solid rgba(255,255,255,.16);}
    .mag-zpct{all:unset; box-sizing:border-box; min-width:64px; height:44px; line-height:44px; text-align:center; cursor:pointer; color:#fff; font:500 13px/44px 'IBM Plex Mono', monospace; border-radius:22px;}
    .mag-zpct:hover{background:rgba(255,255,255,.1);}
    .mag-zpct:focus-visible{outline:2px solid #9bd8ff; outline-offset:2px;}
    .mag-zaide{position:fixed; left:50%; bottom:calc(max(18px, env(safe-area-inset-bottom)) + 62px); transform:translateX(-50%); z-index:10; padding:8px 14px; border-radius:999px; pointer-events:none;
      background:rgba(10,14,20,.78); color:rgba(255,255,255,.85); font:500 13px/1.2 'Inter', sans-serif; white-space:nowrap; transition:opacity .6s;}
    .mag-zaide.part{opacity:0;}

    @media (prefers-reduced-motion: reduce){
      .mag-lecteur{transition:opacity .15s;}
      .mag-feuille{transition:none;}
      .mag-scene.seule .mag-glisse{transition:opacity .2s;}
      .mag-vol{transition:none;}
    }

    /* ----- Gestion dans l'espace équipe ----- */
    .mag-admin{display:grid; gap:12px; max-width:860px;}
    .mag-admin-liste{display:grid; gap:10px;}
    .mag-ligne{
      display:grid; grid-template-columns:auto minmax(0,1fr) auto; gap:12px 16px; align-items:center; padding:12px 16px; border-radius:var(--radius, 16px);
      background:var(--glass, rgba(255,255,255,.04)); border:1px solid var(--line, rgba(255,255,255,.1));
    }
    .mag-ligne .mini{width:46px; height:62px; border-radius:4px; object-fit:cover; background:#10151c; border-left:4px solid var(--tranche, #1489DE);}
    .mag-ligne h4{margin:0 0 3px; font-size:15px; display:flex; flex-wrap:wrap; gap:8px; align-items:center;}
    .mag-ligne .meta{display:block; font-size:12.5px; color:var(--muted, rgba(255,255,255,.55));}
    .mag-ligne .actions{display:flex; flex-wrap:wrap; gap:8px; justify-content:flex-end;}
    .mag-ligne .confirm-panel{grid-column:1 / -1;}
    .mag-pastille{display:inline-block; padding:1px 8px; border-radius:999px; font-size:11px; font-weight:600; color:var(--ink-soft, #cfd6df); background:rgba(255,255,255,.08);}
    .mag-pastille.publie{color:#8fe3ab; background:rgba(46,160,90,.16);}
    .mag-form{display:grid; gap:16px; padding:18px; border-radius:var(--radius, 16px); background:var(--glass, rgba(255,255,255,.04)); border:1px solid var(--line, rgba(255,255,255,.1));}
    .mag-form h4{margin:0; font-size:16px;}
    .mag-grille{display:grid; grid-template-columns:repeat(2, minmax(0,1fr)); gap:14px;}
    .mag-champ{display:grid; gap:6px; font-size:13px; color:var(--ink-soft, #cfd6df);}
    .mag-champ.large{grid-column:1 / -1;}
    .mag-artiste-champ{position:relative;}
    .mag-sugg{display:grid; gap:2px; padding:4px; border-radius:10px; background:rgba(255,255,255,.05); border:1px solid rgba(255,255,255,.12);}
    .mag-sugg[hidden], .mag-lie[hidden]{display:none;}
    .mag-sugg button{all:unset; box-sizing:border-box; display:flex; justify-content:space-between; gap:10px; padding:9px 10px; border-radius:7px; cursor:pointer; font-size:14px;}
    .mag-sugg button:hover, .mag-sugg button:focus-visible{background:rgba(20,137,222,.22);}
    .mag-sugg small{color:var(--muted, rgba(255,255,255,.55));}
    .mag-lie{display:flex; align-items:center; justify-content:space-between; gap:10px; font-size:13px; padding:8px 10px; border-radius:8px; background:rgba(20,137,222,.14);}
    .mag-lie button{all:unset; cursor:pointer; text-decoration:underline; font-size:12.5px;}
    .mag-champ input[type=color]{width:64px; height:40px; padding:2px; cursor:pointer;}
    .mag-coche{display:flex; align-items:center; gap:10px; font-size:14px;}
    .mag-couv{display:flex; align-items:center; gap:14px; flex-wrap:wrap;}
    .mag-couv .apercu{width:90px; height:120px; border-radius:6px; object-fit:cover; background:#10151c; border:1px dashed var(--line, rgba(255,255,255,.2));}
    .mag-pages{display:grid; grid-template-columns:repeat(auto-fill, minmax(112px, 1fr)); gap:10px;}
    .mag-page{position:relative; display:grid; gap:6px; padding:8px; border-radius:10px; background:rgba(255,255,255,.04); border:1px solid var(--line, rgba(255,255,255,.1));}
    .mag-page img{width:100%; aspect-ratio:3 / 4; object-fit:cover; border-radius:6px; background:#10151c;}
    .mag-page .num{position:absolute; top:12px; left:12px; padding:1px 7px; border-radius:999px; font:600 11px/1.5 'IBM Plex Mono', monospace; background:rgba(0,0,0,.65); color:#fff;}
    .mag-page .rang{display:flex; gap:4px; justify-content:center;}
    .mag-page .rang button{all:unset; box-sizing:border-box; width:30px; height:28px; display:grid; place-items:center; border-radius:8px; cursor:pointer; background:rgba(255,255,255,.08); font-size:14px; color:#fff;}
    .mag-page .rang button:hover{background:rgba(255,255,255,.2);}
    .mag-page .rang button:focus-visible{outline:2px solid #9bd8ff;}
    .mag-page .rang button[disabled]{opacity:.3; cursor:default;}
    .mag-depot{border:1px dashed var(--line, rgba(255,255,255,.22)); border-radius:12px; padding:14px; text-align:center; font-size:13px; color:var(--muted, rgba(255,255,255,.6)); cursor:pointer;}
    .mag-depot.survol{border-color:var(--blue, #1489DE); color:#fff;}
    .mag-actions-form{display:flex; flex-wrap:wrap; gap:10px;}
    @media (max-width:640px){
      .mag-grille{grid-template-columns:1fr;}
      .mag-ligne{grid-template-columns:auto minmax(0,1fr);}
      .mag-ligne .actions{grid-column:1 / -1; justify-content:flex-start;}
    }
  `;

  function poserStyle(){

    if(document.getElementById('magazines-style')) return;

    const s = document.createElement('style');
    s.id = 'magazines-style';
    s.textContent = CSS;
    document.head.appendChild(s);
  }

  const ICONES = {
    croix: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg>',
    gauche: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 5l-7 7 7 7"/></svg>',
    droite: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 5l7 7-7 7"/></svg>',
    plus: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>',
    moins: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12h14"/></svg>'
  };

  // ---------------------------------------------------------------------
  // Lecture des magazines
  // ---------------------------------------------------------------------

  function dateLisible(d){

    if(!d) return '';

    const x = new Date(String(d).slice(0, 10) + 'T00:00:00');
    if(isNaN(x)) return '';

    return x.toLocaleDateString('fr-FR', { month: 'long', year: 'numeric' });
  }

  function couleurSure(c){
    return /^#[0-9a-f]{6}$/i.test(String(c || '')) ? c : COULEUR_DEFAUT;
  }

  // Seules les adresses https entrent dans la page.
  function urlSure(u){
    return /^https:\/\//i.test(String(u || '')) ? String(u) : '';
  }

  async function lirePubliees(){

    const { data, error } = await supabaseClient
      .from(TABLE)
      .select('id,title,subtitle,artist_name,artist_handle,cover_url,page_urls,spine_color,release_date,position')
      .eq('is_published', true)
      .order('position', { ascending: true })
      .order('release_date', { ascending: false, nullsFirst: false });

    if(error) throw error;

    return (data || []).filter(m => urlSure(m.cover_url));
  }

  // ---------------------------------------------------------------------
  // La rangée (page Contenu)
  // ---------------------------------------------------------------------

  // L'artiste du site lié à l'interview : un lien vers sa page quand elle existe encore, sinon son nom seul.
  function lienArtiste(m){
    const h = m.artist_handle;
    const connu = h && typeof artistsByHandle !== 'undefined' && artistsByHandle && artistsByHandle[h];
    return connu
      ? '<a class="mag-artiste" href="#artiste/' + encodeURIComponent(h) + '">' + esc(m.artist_name) + '</a>'
      : esc(m.artist_name);
  }

  function livreHtml(m, i){

    const pages = (m.page_urls || []).length;
    const epaisseur = Math.max(14, Math.min(38, 12 + pages * 0.75));

    return `
      <div class="mag-item">
        <button type="button" class="mag-livre" data-i="${i}" title="${attr(m.title)}" aria-label="${attr('Lire « ' + m.title + ' »' + (m.artist_name ? ', interview de ' + m.artist_name : ''))}"
                style="--tranche:${attr(couleurSure(m.spine_color))}; --me:${epaisseur.toFixed(1)}px;">
          <span class="mag-corps" aria-hidden="true">
            <span class="mag-fond"></span>
            <span class="mag-bord"></span>
            <span class="mag-dos"><span>${esc(m.title)}</span></span>
            <span class="mag-face">
              <img src="${attr(urlSure(m.cover_url))}" alt="" loading="lazy" decoding="async" draggable="false">
              <span class="mag-reflet"></span>
            </span>
          </span>
          <span class="mag-ombre" aria-hidden="true"></span>
        </button>
      </div>`;
  }

  let liste = [];
  let nettoyerRangee = null;

  async function afficher(zone){

    if(!zone) return;

    poserStyle();

    let publiees;

    try{
      publiees = await lirePubliees();
    }catch(e){
      // Table pas encore là, ou réseau coupé : la page Contenu reste telle quelle, sans bloc vide.
      zone.hidden = true;
      return;
    }

    liste = publiees;

    if(!publiees.length){
      zone.hidden = true;
      zone.innerHTML = '';
      return;
    }

    zone.innerHTML = `
      <div class="contenu-entete"><span class="eyebrow mono">Interviews</span></div>
      <div class="mag-rail">
        <div class="mag-etagere" role="list" aria-label="Interviews de La Wave">
          ${publiees.map(livreHtml).join('')}
        </div>
        <button type="button" class="mag-fleche g" aria-label="Magazines précédents" hidden>${ICONES.gauche}</button>
        <button type="button" class="mag-fleche d" aria-label="Magazines suivants" hidden>${ICONES.droite}</button>
      </div>
      <div class="hairline" style="margin-top:6px;"></div>`;

    zone.hidden = false;

    const etagere = zone.querySelector('.mag-etagere');

    etagere.querySelectorAll('.mag-item').forEach(el => el.setAttribute('role', 'listitem'));

    // Le toucher soulève le magazine (comme le survol à la souris) avant de l'ouvrir.
    etagere.addEventListener('pointerdown', (ev) => {
      if(ev.pointerType === 'mouse') return;
      const b = ev.target.closest('.mag-livre');
      if(b) b.classList.add('touche');
    });

    ['pointerup', 'pointercancel', 'pointerleave'].forEach(nom => {
      etagere.addEventListener(nom, () => etagere.querySelectorAll('.mag-livre.touche').forEach(b => b.classList.remove('touche')));
    });

    // Parcourir la rangée : flèches (affichées seulement quand il reste des magazines hors écran), glisser à la souris,
    // doigt et clavier (Tab puis Entrée) fonctionnent déjà d'eux-mêmes.
    const rail = zone.querySelector('.mag-rail');
    const fG = rail.querySelector('.mag-fleche.g'), fD = rail.querySelector('.mag-fleche.d');

    const majFleches = () => {
      const max = etagere.scrollWidth - etagere.clientWidth;
      fG.hidden = max <= 4 || etagere.scrollLeft <= 4;
      fD.hidden = max <= 4 || etagere.scrollLeft >= max - 4;
    };

    const defiler = (sens) => etagere.scrollBy({ left: sens * Math.max(200, etagere.clientWidth * 0.8), behavior: mouvementReduit() ? 'auto' : 'smooth' });
    fG.addEventListener('click', () => defiler(-1));
    fD.addEventListener('click', () => defiler(1));
    etagere.addEventListener('scroll', majFleches, { passive: true });
    window.addEventListener('resize', majFleches);
    if(nettoyerRangee) nettoyerRangee();
    if(window.ResizeObserver) new ResizeObserver(majFleches).observe(etagere);
    etagere.querySelectorAll('img').forEach(i => i.addEventListener('load', majFleches, { once: true }));
    majFleches();

    // Glisser à la souris : la rangée suit la main ; un glissé n'ouvre pas le magazine sous le curseur.
    let prise = null;

    etagere.addEventListener('pointerdown', (ev) => {
      if(ev.pointerType !== 'mouse' || ev.button !== 0) return;
      prise = { x: ev.clientX, g: etagere.scrollLeft, bouge: false };
    });

    const surGlisse = (ev) => {
      if(!prise) return;
      const dx = ev.clientX - prise.x;
      if(!prise.bouge && Math.abs(dx) > 6){ prise.bouge = true; etagere.classList.add('saisie'); }
      if(prise.bouge) etagere.scrollLeft = prise.g - dx;
    };
    window.addEventListener('pointermove', surGlisse);

    const lacher = () => {
      if(!prise) return;
      const eclate = prise.bouge;
      prise = null;
      etagere.classList.remove('saisie');
      if(eclate){ etagere.dataset.glisse = '1'; setTimeout(() => { delete etagere.dataset.glisse; }, 60); }
    };
    window.addEventListener('pointerup', lacher);
    window.addEventListener('pointercancel', lacher);

    // La rangée est redessinée à chaque passage sur la page : les écouteurs de la précédente sont retirés.
    nettoyerRangee = () => {
      ['resize'].forEach(n => window.removeEventListener(n, majFleches));
      window.removeEventListener('pointermove', surGlisse);
      window.removeEventListener('pointerup', lacher);
      window.removeEventListener('pointercancel', lacher);
    };

    etagere.addEventListener('click', (ev) => {

      if(etagere.dataset.glisse){ ev.preventDefault(); ev.stopPropagation(); return; }

      const b = ev.target.closest('.mag-livre');
      if(!b) return;

      const m = liste[Number(b.dataset.i)];
      if(m) lire(m, b);
    });
  }

  // ---------------------------------------------------------------------
  // Le mode lecture
  // ---------------------------------------------------------------------

  let lecteurOuvert = null;

  function imageCharge(url){
    return new Promise(ok => {
      const i = new Image();
      i.onload = () => ok(i);
      i.onerror = () => ok(null);
      i.src = url;
    });
  }

  async function lire(m, declencheur){

    if(lecteurOuvert) return;

    poserStyle();

    const pages = [urlSure(m.cover_url)].concat((m.page_urls || []).map(urlSure).filter(Boolean));
    const total = pages.length;
    const reduit = mouvementReduit();

    lecteurOuvert = { fermer: () => {} };

    // Défi du jour « Lire une interview » : la base crédite l'XP (une fois par magazine, sql/xp-lire-interview.sql).
    try{ if(typeof xpAction === 'function' && typeof currentUser !== 'undefined' && currentUser) xpAction('lecture_magazine', m.id); }catch(e){}

    // La couverture donne le format de toutes les pages.
    const couv = await Promise.race([imageCharge(pages[0]), attendre(1800).then(() => null)]);
    const ratio = couv && couv.naturalWidth && couv.naturalHeight ? Math.max(0.45, Math.min(1.3, couv.naturalWidth / couv.naturalHeight)) : 0.75;

    const racine = document.createElement('div');
    racine.className = 'mag-lecteur';
    racine.setAttribute('role', 'dialog');
    racine.setAttribute('aria-modal', 'true');
    racine.setAttribute('aria-label', 'Lecture de « ' + m.title + ' »');

    racine.innerHTML = `
      <div class="mag-haut">
        <h3>${esc(m.title)}${m.artist_name ? `<small>Interview de ${lienArtiste(m)}</small>` : ''}</h3>
        <span class="mag-compteur" aria-live="polite"></span>
        <button type="button" class="mag-btn" data-a="fermer" aria-label="Fermer la lecture">${ICONES.croix}</button>
      </div>
      <div class="mag-scene cache"></div>
      <div class="mag-pied">
        <button type="button" class="mag-btn" data-a="prec" aria-label="Page précédente">${ICONES.gauche}</button>
        <button type="button" class="mag-btn" data-a="suiv" aria-label="Page suivante">${ICONES.droite}</button>
      </div>
      <div class="mag-zoom" aria-label="Page agrandie">
        <div class="mag-toile"></div>
        <button type="button" class="mag-btn" data-a="dezoomer" aria-label="Fermer l'agrandissement">${ICONES.croix}</button>
        <div class="mag-zbarre">
          <button type="button" class="mag-btn" data-a="zmoins" aria-label="Dézoomer">${ICONES.moins}</button>
          <button type="button" class="mag-zpct" data-a="zreset" aria-label="Taille d'origine">100 %</button>
          <button type="button" class="mag-btn" data-a="zplus" aria-label="Zoomer">${ICONES.plus}</button>
        </div>
        <div class="mag-zaide"></div>
      </div>`;

    document.body.appendChild(racine);
    document.documentElement.classList.add('mag-fige');

    const scene = racine.querySelector('.mag-scene');
    const compteur = racine.querySelector('.mag-compteur');
    const btnPrec = racine.querySelector('[data-a="prec"]');
    const btnSuiv = racine.querySelector('[data-a="suiv"]');
    const zoom = racine.querySelector('.mag-zoom');

    let seule = false;     // une page à la fois (téléphone) ou double page
    let pos = 0;           // double page : numéro de la double page ; une page : numéro de la page
    let occupe = false;
    let ferme = false;

    const nbDoubles = Math.floor(total / 2) + 1;

    const verrou = () => seule ? total : nbDoubles;

    const modeSeul = () => window.innerWidth < 820 || window.innerWidth < window.innerHeight;

    function mesurer(){

      const vw = window.innerWidth, vh = window.innerHeight;
      const nouveau = modeSeul();
      const dispoH = vh - 64 - 28 - 70 - 14;

      const largeurMax = vw * (nouveau ? 0.94 : 0.9);
      const ph = Math.max(180, Math.min(dispoH, (largeurMax / (nouveau ? 1 : 2)) / ratio));
      const pw = ph * ratio;

      racine.style.setProperty('--pw', pw.toFixed(1) + 'px');
      racine.style.setProperty('--ph', ph.toFixed(1) + 'px');

      return nouveau;
    }

    // Les deux pages d'une double page : [gauche, droite], null quand il n'y en a pas.
    function paire(k){
      if(k === 0) return [null, 0];
      const g = 2 * k - 1, d = 2 * k;
      return [g < total ? g : null, d < total ? d : null];
    }

    const demi = (idx, cote) => idx == null
      ? `<div class="mag-demi ${cote} vide"></div>`
      : `<div class="mag-demi ${cote}" data-p="${idx}"><img src="${attr(pages[idx])}" alt="Page ${idx + 1} sur ${total}" decoding="async" draggable="false"></div>`;

    function majCompteur(){

      if(seule){
        compteur.textContent = (pos + 1) + ' / ' + total;
      }else{
        const [g, d] = paire(pos);
        const vus = [g, d].filter(x => x != null).map(x => x + 1);
        compteur.textContent = vus.join('–') + ' / ' + total;
      }

      btnPrec.disabled = pos <= 0;
      btnSuiv.disabled = pos >= verrou() - 1;
    }

    function precharger(){

      const voisins = seule
        ? [pos - 1, pos + 1]
        : [pos - 1, pos + 1].filter(k => k >= 0 && k < nbDoubles).flatMap(k => paire(k));

      voisins.forEach(i => {
        if(i != null && i >= 0 && i < total){
          const im = new Image();
          im.src = pages[i];
        }
      });
    }

    function dessiner(){

      seule = mesurer();
      scene.className = 'mag-scene' + (seule ? ' seule' : '') + (scene.classList.contains('cache') ? ' cache' : '');

      if(seule){
        pos = Math.min(pos, total - 1);
        scene.innerHTML = `<div class="mag-glisse">${demi(pos, 'd')}</div>`;
      }else{
        pos = Math.min(pos, nbDoubles - 1);
        const [g, d] = paire(pos);
        scene.innerHTML = demi(g, 'g') + demi(d, 'd');
      }

      majCompteur();
      precharger();
    }

    // Une page tournée : la feuille porte la page courante au recto et la suivante au verso ; dessous, la page qui apparaît.
    async function tourner(sens){

      if(occupe || ferme) return;

      const cible = pos + sens;
      if(cible < 0 || cible >= verrou()) return;

      occupe = true;

      if(seule){

        const vieille = scene.querySelector('.mag-glisse');

        if(reduit){
          pos = cible;
          scene.innerHTML = `<div class="mag-glisse">${demi(pos, 'd')}</div>`;
        }else{
          const neuve = document.createElement('div');
          neuve.className = 'mag-glisse vient-' + (sens > 0 ? 'd' : 'g');
          neuve.innerHTML = demi(cible, 'd');
          scene.appendChild(neuve);
          void neuve.offsetWidth;
          vieille.classList.add('sort-' + (sens > 0 ? 'g' : 'd'));
          neuve.className = 'mag-glisse';
          await attendre(400);
          pos = cible;
          scene.innerHTML = `<div class="mag-glisse">${demi(pos, 'd')}</div>`;
        }

      }else if(reduit){

        pos = cible;
        const [g, d] = paire(pos);
        scene.innerHTML = demi(g, 'g') + demi(d, 'd');

      }else{

        const [gA, dA] = paire(pos);
        const [gB, dB] = paire(cible);

        const feuille = document.createElement('div');

        if(sens > 0){
          // En avant : la page de droite se tourne vers la gauche ; dessous, la nouvelle page de droite attend.
          feuille.className = 'mag-feuille d';
          feuille.innerHTML = `<div class="mag-recto d">${dA != null ? `<img src="${attr(pages[dA])}" alt="">` : ''}</div>
                               <div class="mag-verso g">${gB != null ? `<img src="${attr(pages[gB])}" alt="">` : ''}</div>`;
          scene.querySelector('.mag-demi.d').outerHTML = demi(dB, 'd');
        }else{
          feuille.className = 'mag-feuille g';
          feuille.innerHTML = `<div class="mag-recto g">${gA != null ? `<img src="${attr(pages[gA])}" alt="">` : ''}</div>
                               <div class="mag-verso d">${dB != null ? `<img src="${attr(pages[dB])}" alt="">` : ''}</div>`;
          scene.querySelector('.mag-demi.g').outerHTML = demi(gB, 'g');
        }

        scene.appendChild(feuille);
        void feuille.offsetWidth;
        feuille.classList.add('tourne');

        await attendre(830);

        pos = cible;
        scene.innerHTML = demi(gB, 'g') + demi(dB, 'd');
      }

      majCompteur();
      precharger();
      occupe = false;
    }

    // ----- Agrandir une page -----
    //
    // L'image est posée à sa taille « ajustée » (toute la page visible) puis déplacée / agrandie par transformation :
    // pincement à deux doigts, molette ou pincement du pavé tactile, glissé pour se déplacer, double clic / double touche,
    // boutons + / − et clavier (+ − 0, flèches). L'image ne sort jamais de l'écran.

    const toile = zoom.querySelector('.mag-toile');
    const pct = zoom.querySelector('.mag-zpct');
    const aide = zoom.querySelector('.mag-zaide');

    const Z = { img: null, bw: 0, bh: 0, W: 0, H: 0, s: 1, x: 0, y: 0, max: 4, pts: new Map(), geste: null, dernierTap: null, minuteurAide: 0 };

    function zBorner(){
      const sw = Z.bw * Z.s, sh = Z.bh * Z.s;
      Z.x = sw <= Z.W ? (Z.W - sw) / 2 : Math.min(0, Math.max(Z.W - sw, Z.x));
      Z.y = sh <= Z.H ? (Z.H - sh) / 2 : Math.min(0, Math.max(Z.H - sh, Z.y));
    }

    function zAppliquer(){
      if(!Z.img) return;
      zBorner();
      Z.img.style.transform = 'translate(' + Z.x.toFixed(2) + 'px,' + Z.y.toFixed(2) + 'px) scale(' + Z.s.toFixed(4) + ')';
      pct.textContent = Math.round(Z.s * 100) + ' %';
      toile.classList.toggle('zoome', Z.s > 1.02);
    }

    // Taille ajustée : la page entière dans l'écran, avec une petite marge ; le zoom maximal laisse lire le plus petit texte
    // (jusqu'à 1,5 fois la taille réelle de l'image, 8 fois l'ajustement au plus).
    function zMesurer(retour){
      if(!Z.img || !Z.img.naturalWidth) return;
      const ancienBw = Z.bw;
      Z.W = zoom.clientWidth;
      Z.H = zoom.clientHeight;
      const margeH = Z.W < 600 ? 8 : 40, margeV = Z.W < 600 ? 64 : 76;
      const r = Z.img.naturalWidth / Z.img.naturalHeight;
      let bw = Z.W - margeH * 2, bh = bw / r;
      if(bh > Z.H - margeV * 2){ bh = Z.H - margeV * 2; bw = bh * r; }
      Z.bw = Math.max(40, bw); Z.bh = Math.max(40, bh);
      Z.img.style.width = Z.bw + 'px';
      Z.img.style.height = Z.bh + 'px';
      Z.max = Math.max(3, Math.min(8, Z.img.naturalWidth * 1.5 / Z.bw));
      if(retour || !ancienBw) Z.s = 1; else Z.s = Math.min(Z.max, Math.max(1, Z.s));
      zAppliquer();
    }

    // Zoome en gardant fixe le point (cx, cy) de l'écran.
    function zVers(s2, cx, cy, avecAnim){
      s2 = Math.min(Z.max, Math.max(1, s2));
      const k = s2 / Z.s;
      Z.x = cx - (cx - Z.x) * k;
      Z.y = cy - (cy - Z.y) * k;
      Z.s = s2;
      if(avecAnim){ toile.classList.add('anim'); clearTimeout(Z.fin); Z.fin = setTimeout(() => toile.classList.remove('anim'), 320); }
      zAppliquer();
    }

    const zCentre = () => ({ x: Z.W / 2, y: Z.H / 2 });

    function zBasculer(cx, cy){
      // Double clic ou double touche : de l'ajustement à 2,6 fois sur le point visé, et retour.
      if(Z.s > 1.05) zVers(1, cx, cy, true); else zVers(Math.min(Z.max, 2.6), cx, cy, true);
    }

    function zPoint(ev){
      const r = toile.getBoundingClientRect();
      return { x: ev.clientX - r.left, y: ev.clientY - r.top };
    }

    toile.addEventListener('pointerdown', (ev) => {
      if(ev.pointerType === 'mouse' && ev.button !== 0) return;
      toile.setPointerCapture(ev.pointerId);
      Z.pts.set(ev.pointerId, { ...zPoint(ev), x0: ev.clientX, y0: ev.clientY, t0: Date.now(), bouge: false });
      toile.classList.remove('anim');
      toile.classList.add('saisi');
      if(Z.pts.size === 2){
        const [a, b] = Array.from(Z.pts.values());
        Z.geste = { d: Math.hypot(a.x - b.x, a.y - b.y) || 1, s: Z.s };
      }
    });

    toile.addEventListener('pointermove', (ev) => {
      const p = Z.pts.get(ev.pointerId);
      if(!p) return;
      const n = zPoint(ev);
      if(Math.hypot(ev.clientX - p.x0, ev.clientY - p.y0) > 6) p.bouge = true;

      if(Z.pts.size === 1){
        Z.x += n.x - p.x; Z.y += n.y - p.y;
        p.x = n.x; p.y = n.y;
        zAppliquer();
        return;
      }

      // Deux doigts : le zoom suit l'écartement, le centre entraîne l'image.
      const ancienne = Array.from(Z.pts.values());
      const cx0 = (ancienne[0].x + ancienne[1].x) / 2, cy0 = (ancienne[0].y + ancienne[1].y) / 2;
      p.x = n.x; p.y = n.y;
      const [a, b] = Array.from(Z.pts.values());
      const cx = (a.x + b.x) / 2, cy = (a.y + b.y) / 2;
      const d = Math.hypot(a.x - b.x, a.y - b.y) || 1;
      Z.x += cx - cx0; Z.y += cy - cy0;
      if(Z.geste) zVers(Z.geste.s * d / Z.geste.d, cx, cy, false); else zAppliquer();
    });

    function zRelacher(ev){

      const p = Z.pts.get(ev.pointerId);
      if(!p) return;

      Z.pts.delete(ev.pointerId);
      Z.geste = null;
      if(!Z.pts.size) toile.classList.remove('saisi');

      // Un doigt qui reste après un pincement reprend la main sans saut.
      Z.pts.forEach(q => { q.x0 = 1e9; q.bouge = true; });

      if(ev.type !== 'pointerup' || p.bouge || Date.now() - p.t0 > 350) return;

      // Un simple contact : double touche = bascule ; un seul, hors de la page et sans zoom, referme.
      const m = Date.now(), n = zPoint(ev);
      if(Z.dernierTap && m - Z.dernierTap.t < 320 && Math.hypot(n.x - Z.dernierTap.x, n.y - Z.dernierTap.y) < 40){
        Z.dernierTap = null;
        zBasculer(n.x, n.y);
        return;
      }
      Z.dernierTap = { t: m, x: n.x, y: n.y };

      const dansPage = Z.img && n.x >= Z.x && n.x <= Z.x + Z.bw * Z.s && n.y >= Z.y && n.y <= Z.y + Z.bh * Z.s;
      if(!dansPage && Z.s <= 1.02){
        const ref = Z.dernierTap;
        setTimeout(() => { if(Z.dernierTap === ref && zoom.classList.contains('ouvert')) desagrandir(); }, 330);
      }
    }

    toile.addEventListener('pointerup', zRelacher);
    toile.addEventListener('pointercancel', zRelacher);

    toile.addEventListener('dblclick', (ev) => { ev.preventDefault(); });

    // Molette : un cran grossit de 12 % ; le pincement du pavé tactile (Ctrl + molette) est plus fin.
    toile.addEventListener('wheel', (ev) => {
      ev.preventDefault();
      const n = zPoint(ev);
      const delta = ev.deltaMode === 1 ? ev.deltaY * 16 : ev.deltaY;
      zVers(Z.s * Math.exp(-delta * (ev.ctrlKey ? 0.012 : 0.0016)), n.x, n.y, false);
    }, { passive: false });

    function zPas(sens){
      const c = zCentre();
      zVers(Z.s * (sens > 0 ? 1.4 : 1 / 1.4), c.x, c.y, true);
    }

    function zReset(){
      const c = zCentre();
      zVers(1, c.x, c.y, true);
    }

    function zTouche(ev){
      if(ev.key === '+' || ev.key === '=' ){ ev.preventDefault(); zPas(1); return true; }
      if(ev.key === '-' || ev.key === '_'){ ev.preventDefault(); zPas(-1); return true; }
      if(ev.key === '0'){ ev.preventDefault(); zReset(); return true; }
      const pas = 70;
      if(ev.key === 'ArrowLeft'){ ev.preventDefault(); Z.x += pas; zAppliquer(); return true; }
      if(ev.key === 'ArrowRight'){ ev.preventDefault(); Z.x -= pas; zAppliquer(); return true; }
      if(ev.key === 'ArrowUp'){ ev.preventDefault(); Z.y += pas; zAppliquer(); return true; }
      if(ev.key === 'ArrowDown'){ ev.preventDefault(); Z.y -= pas; zAppliquer(); return true; }
      return false;
    }

    function agrandir(idx){

      if(idx == null) return;

      const img = document.createElement('img');
      img.alt = 'Page ' + (idx + 1) + ' agrandie';
      img.draggable = false;
      img.decoding = 'async';

      toile.querySelectorAll('img').forEach(i => i.remove());
      toile.appendChild(img);

      Z.img = img; Z.s = 1; Z.x = 0; Z.y = 0; Z.bw = 0; Z.pts.clear(); Z.geste = null; Z.dernierTap = null;
      toile.classList.remove('zoome', 'saisi', 'anim');

      zoom.classList.add('ouvert');

      const pret = () => { if(Z.img === img) zMesurer(true); };
      img.addEventListener('load', pret, { once: true });
      img.src = pages[idx];
      if(img.complete && img.naturalWidth) pret();

      aide.textContent = window.matchMedia('(pointer: coarse)').matches ? 'Pince, glisse ou touche deux fois' : 'Molette ou double clic pour zoomer, glisse pour te déplacer';
      aide.classList.remove('part');
      clearTimeout(Z.minuteurAide);
      Z.minuteurAide = setTimeout(() => aide.classList.add('part'), 2800);

      zoom.querySelector('[data-a="dezoomer"]').focus();
    }

    function desagrandir(){

      zoom.classList.remove('ouvert');
      toile.querySelectorAll('img').forEach(i => i.remove());
      Z.img = null; Z.pts.clear(); Z.geste = null;
      clearTimeout(Z.minuteurAide);

      const b = racine.querySelector('[data-a="suiv"]:not([disabled])') || racine.querySelector('[data-a="fermer"]');
      if(b) b.focus();
    }

    // ----- Fermer -----

    function fermer(){

      if(ferme) return;
      ferme = true;

      document.removeEventListener('keydown', surTouche, true);
      window.removeEventListener('resize', surRedim);

      racine.classList.remove('ouvert');
      document.documentElement.classList.remove('mag-fige');

      if(declencheur) declencheur.classList.remove('parti');

      setTimeout(() => racine.remove(), reduit ? 150 : 380);
      lecteurOuvert = null;

      if(declencheur && declencheur.isConnected && declencheur.focus) declencheur.focus({ preventScroll: true });
    }

    function aller(cible){
      pos = Math.max(0, Math.min(verrou() - 1, cible));
      dessiner();
    }

    function surTouche(ev){

      if(ev.key === 'Escape'){
        ev.preventDefault();
        ev.stopPropagation();
        if(zoom.classList.contains('ouvert')) desagrandir(); else fermer();
        return;
      }

      if(zoom.classList.contains('ouvert')){
        if(zTouche(ev)) return;
        if(ev.key === 'Tab'){
          const bs = Array.from(zoom.querySelectorAll('button'));
          const i = bs.indexOf(document.activeElement);
          ev.preventDefault();
          bs[(i + (ev.shiftKey ? -1 : 1) + bs.length) % bs.length].focus();
        }
        return;
      }

      if(ev.key === 'ArrowRight'){ ev.preventDefault(); tourner(1); return; }
      if(ev.key === 'ArrowLeft'){ ev.preventDefault(); tourner(-1); return; }
      if(ev.key === 'Home' && pos !== 0 && !occupe){ ev.preventDefault(); aller(0); return; }
      if(ev.key === 'End' && pos !== verrou() - 1 && !occupe){ ev.preventDefault(); aller(verrou() - 1); return; }

      // Le focus reste dans la fenêtre.
      if(ev.key === 'Tab'){
        const cibles = Array.from(racine.querySelectorAll('button')).filter(b => !b.disabled && b.offsetParent !== null && !b.closest('.mag-zoom'));
        if(!cibles.length) return;
        const premier = cibles[0], dernier = cibles[cibles.length - 1];
        if(ev.shiftKey && document.activeElement === premier){ ev.preventDefault(); dernier.focus(); }
        else if(!ev.shiftKey && (document.activeElement === dernier || !racine.contains(document.activeElement))){ ev.preventDefault(); premier.focus(); }
      }
    }

    let minuteurRedim = null;

    function surRedim(){
      clearTimeout(minuteurRedim);
      minuteurRedim = setTimeout(() => {
        if(ferme || occupe) return;
        // En passant de la double page à la page seule (ou l'inverse), on reste sur la même page.
        const avant = seule;
        const maintenant = modeSeul();
        if(maintenant !== avant){
          if(avant){
            pos = Math.ceil(pos / 2);
          }else{
            const [g, d] = paire(pos);
            pos = d != null ? d : (g != null ? g : 0);
          }
        }
        dessiner();
        if(zoom.classList.contains('ouvert')) zMesurer(false);
      }, 120);
    }

    // ----- Branchements -----

    racine.addEventListener('click', (ev) => {

      if(ev.target.closest('a.mag-artiste')){ fermer(); return; }

      const b = ev.target.closest('[data-a]');

      if(b){
        const a = b.dataset.a;
        if(a === 'fermer') fermer();
        else if(a === 'prec') tourner(-1);
        else if(a === 'suiv') tourner(1);
        else if(a === 'dezoomer') desagrandir();
        else if(a === 'zplus') zPas(1);
        else if(a === 'zmoins') zPas(-1);
        else if(a === 'zreset') zReset();
        return;
      }

      if(zoom.classList.contains('ouvert')) return;

      const p = ev.target.closest('.mag-demi');

      if(!p){
        // Un clic dans le noir, hors du livre et des boutons, ferme la lecture.
        if(ev.target === racine) fermer();
        return;
      }

      if(p.classList.contains('vide')) return;

      // Le bord extérieur d'une page tourne vers elle, le reste agrandit.
      const r = p.getBoundingClientRect();
      const x = (ev.clientX - r.left) / r.width;
      const idx = Number(p.dataset.p);

      if(seule){
        if(x < 0.22) tourner(-1);
        else if(x > 0.78) tourner(1);
        else agrandir(idx);
      }else if(p.classList.contains('g')){
        if(x < 0.3) tourner(-1); else agrandir(idx);
      }else{
        if(x > 0.7) tourner(1); else agrandir(idx);
      }
    });

    // Glisser du doigt : à gauche pour avancer, à droite pour reculer.
    let depart = null;

    scene.addEventListener('pointerdown', (ev) => {
      if(ev.pointerType === 'mouse' || zoom.classList.contains('ouvert')) return;
      depart = { x: ev.clientX, y: ev.clientY };
    });

    scene.addEventListener('pointerup', (ev) => {

      if(!depart) return;

      const dx = ev.clientX - depart.x, dy = ev.clientY - depart.y;
      depart = null;

      if(Math.abs(dx) > 48 && Math.abs(dy) < 90 && Math.abs(dx) > Math.abs(dy) * 1.4){
        tourner(dx < 0 ? 1 : -1);
        // Un glissé n'est pas un clic : il ne doit pas aussi agrandir la page.
        scene.dataset.glisse = '1';
        setTimeout(() => { delete scene.dataset.glisse; }, 80);
      }
    });

    scene.addEventListener('click', (ev) => {
      if(scene.dataset.glisse){ ev.stopPropagation(); ev.preventDefault(); }
    }, true);

    scene.addEventListener('pointercancel', () => { depart = null; });

    document.addEventListener('keydown', surTouche, true);
    window.addEventListener('resize', surRedim);

    lecteurOuvert = { fermer };

    // ----- Ouverture : le magazine se détache de la rangée, passe au centre, puis s'ouvre -----

    dessiner();

    requestAnimationFrame(() => racine.classList.add('ouvert'));

    const bFermer = racine.querySelector('[data-a="fermer"]');

    const imgRangee = declencheur ? declencheur.querySelector('.mag-face img') : null;
    const depuis = imgRangee ? imgRangee.getBoundingClientRect() : null;
    const cibleDemi = scene.querySelector('.mag-demi.d:not(.vide)');

    if(!reduit && depuis && depuis.width && cibleDemi){

      const vers = cibleDemi.getBoundingClientRect();
      const vol = document.createElement('img');

      vol.className = 'mag-vol';
      vol.src = pages[0];
      vol.alt = '';
      vol.style.left = depuis.left + 'px';
      vol.style.top = depuis.top + 'px';
      vol.style.width = depuis.width + 'px';
      vol.style.height = depuis.height + 'px';
      document.body.appendChild(vol);

      declencheur.classList.add('parti');

      void vol.offsetWidth;

      vol.style.left = vers.left + 'px';
      vol.style.top = vers.top + 'px';
      vol.style.width = vers.width + 'px';
      vol.style.height = vers.height + 'px';

      await attendre(640);

      scene.classList.remove('cache');
      vol.remove();
      bFermer.focus();

      // La couverture s'ouvre d'elle-même sur la première double page.
      if(!ferme && !seule && total > 1){
        await attendre(260);
        tourner(1);
      }

    }else{

      scene.classList.remove('cache');
      bFermer.focus();
    }
  }

  // ---------------------------------------------------------------------
  // Envoi des images (espace équipe)
  // ---------------------------------------------------------------------

  // Réduit l'image à 2800 px de large au plus et la réécrit en WEBP (ou JPEG si le navigateur ne sait pas) à 93 % : les petits
  // textes restent lisibles au zoom. Si le fichier dépasse 7,5 Mo (limite du bucket : 8 Mo), la qualité baisse par paliers.
  // Les métadonnées (position GPS comprise) disparaissent à la réécriture.
  async function compresser(fichier){

    await Fichiers.typeReel(fichier);

    const url = URL.createObjectURL(fichier);

    let image;

    try{
      image = await new Promise((ok, ko) => {
        const i = new Image();
        i.onload = () => ok(i);
        i.onerror = ko;
        i.src = url;
      });
    }catch(e){
      throw new Error('« ' + fichier.name + ' » ne peut pas être lue : essaie avec un autre fichier.');
    }finally{
      URL.revokeObjectURL(url);
    }

    const echelle = Math.min(1, LARGEUR_MAX / image.naturalWidth);
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(image.naturalWidth * echelle));
    canvas.height = Math.max(1, Math.round(image.naturalHeight * echelle));

    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#fff';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(image, 0, 0, canvas.width, canvas.height);

    let ext = 'webp';
    let blob = await new Promise(ok => canvas.toBlob(ok, 'image/webp', QUALITE));

    if(!blob || blob.type !== 'image/webp'){
      ext = 'jpg';
      blob = await new Promise(ok => canvas.toBlob(ok, 'image/jpeg', QUALITE));
    }

    for(let q = QUALITE - 0.06; blob && blob.size > POIDS_MAX && q > 0.5; q -= 0.06){
      blob = await new Promise(ok => canvas.toBlob(ok, ext === 'webp' ? 'image/webp' : 'image/jpeg', q));
    }

    if(!blob) throw new Error('« ' + fichier.name + ' » n\'a pas pu être préparée.');

    return { blob, ext };
  }

  async function envoyer(fichier, dossier, prefixe){

    const { blob, ext } = await compresser(fichier);
    const nom = dossier + '/' + prefixe + '-' + Date.now().toString(36) + '-' + Math.random().toString(36).slice(2, 8) + '.' + ext;

    const { error } = await supabaseClient.storage.from(BUCKET).upload(nom, blob, { contentType: blob.type, upsert: false });

    if(error) throw new Error("Impossible d'envoyer l'image : " + error.message);

    return supabaseClient.storage.from(BUCKET).getPublicUrl(nom).data.publicUrl;
  }

  function cheminDepuisUrl(url){

    const marque = '/object/public/' + BUCKET + '/';
    const i = String(url || '').indexOf(marque);

    return i < 0 ? null : decodeURIComponent(String(url).slice(i + marque.length).split('?')[0]);
  }

  async function retirerFichiers(urls){

    const chemins = (urls || []).map(cheminDepuisUrl).filter(Boolean);

    if(!chemins.length) return;

    try{
      await supabaseClient.storage.from(BUCKET).remove(chemins);
    }catch(e){
      // Des fichiers orphelins ne gênent personne : on ne bloque pas l'équipe pour ça.
    }
  }

  // ---------------------------------------------------------------------
  // Gestion dans l'espace équipe
  // ---------------------------------------------------------------------

  let zoneAdmin = null;
  let magazines = [];
  let edition = null;

  const messageId = 'magazinesAdminMsg';

  function message(texte, type){

    const m = document.getElementById(messageId);
    if(!m) return;

    m.textContent = texte || '';
    m.className = texte ? 'form-msg ' + (type || 'ok') : 'form-msg';
  }

  async function chargerTout(){

    const { data, error } = await supabaseClient
      .from(TABLE)
      .select('*')
      .order('position', { ascending: true })
      .order('release_date', { ascending: false, nullsFirst: false });

    if(error) throw error;

    magazines = data || [];
  }

  function ligneAdminHtml(m, i){

    const id = attr(m.id);

    return `
      <article class="mag-ligne" id="mag-${id}" style="--tranche:${attr(couleurSure(m.spine_color))};">
        <img class="mini" src="${attr(urlSure(m.cover_url))}" alt="" loading="lazy">
        <div>
          <h4>${esc(m.title)} <span class="mag-pastille ${m.is_published ? 'publie' : ''}">${m.is_published ? 'Publié' : 'Masqué'}</span></h4>
          <span class="meta">${esc(m.artist_name || 'Sans artiste')}${m.release_date ? ' · ' + esc(dateLisible(m.release_date)) : ''} · ${(m.page_urls || []).length + 1} pages</span>
        </div>
        <div class="actions">
          <button type="button" class="btn btn-ghost" data-act="monter" data-id="${id}" aria-label="Avancer dans la rangée" ${i === 0 ? 'disabled' : ''}>↑</button>
          <button type="button" class="btn btn-ghost" data-act="descendre" data-id="${id}" aria-label="Reculer dans la rangée" ${i === magazines.length - 1 ? 'disabled' : ''}>↓</button>
          <button type="button" class="btn btn-ghost" data-act="publier" data-id="${id}">${m.is_published ? 'Masquer' : 'Publier'}</button>
          <button type="button" class="btn btn-ghost" data-act="modifier" data-id="${id}">Modifier</button>
          <button type="button" class="btn btn-ghost" data-act="suppr-ouvrir" data-id="${id}">Supprimer</button>
        </div>
        <div class="confirm-panel danger" id="mag-suppr-${id}">
          <p>Supprimer « ${esc(m.title)} » ? Le magazine et toutes ses images disparaissent pour de bon.</p>
          <div class="inline-actions">
            <button type="button" class="btn btn-primary" data-act="supprimer" data-id="${id}">Oui, supprimer</button>
            <button type="button" class="btn btn-ghost" data-act="suppr-fermer" data-id="${id}">Annuler</button>
          </div>
        </div>
      </article>`;
  }

  function lieHtml(){
    return edition && edition.handle
      ? '<span>Lié à la page de <b>@' + esc(edition.handle) + '</b></span><button type="button" data-act="delier">Délier</button>'
      : '';
  }

  function suggestionsArtistes(texte){
    const nu = (t) => typeof texteNu === 'function' ? texteNu(String(t || '')) : String(t || '').toLowerCase();
    const q = nu(texte.trim());
    if(!q || typeof artistsByHandle === 'undefined') return [];
    return Object.values(artistsByHandle || {})
      .filter(p => { const n = nu(p.display_name || p.instagram_handle); return n.startsWith(q) || n.split(/\s+/).some(w => w.startsWith(q)); })
      .sort((a, b) => String(a.display_name || a.instagram_handle).localeCompare(String(b.display_name || b.instagram_handle), 'fr'))
      .slice(0, 6);
  }

  function formulaireHtml(){

    const e = edition;

    return `
      <form class="mag-form" id="magForm" novalidate>
        <h4>${e.id ? 'Modifier le magazine' : 'Nouveau magazine'}</h4>

        <div class="mag-grille">
          <label class="mag-champ large"><span>Titre *</span>
            <input type="text" data-f="titre" maxlength="120" value="${attr(e.titre)}" placeholder="Ex. : Interview de …"></label>
          <label class="mag-champ large"><span>Sous-titre / accroche <i>(facultatif)</i></span>
            <input type="text" data-f="soustitre" maxlength="200" value="${attr(e.soustitre)}"></label>
          <div class="mag-champ mag-artiste-champ"><span>Artiste interviewé <i>(tape pour le lier à un artiste du site)</i></span>
            <input type="text" data-f="artiste" maxlength="120" autocomplete="off" value="${attr(e.artiste)}">
            <div class="mag-sugg" data-r="sugg" hidden></div>
            <div class="mag-lie" data-r="lie"${e.handle ? '' : ' hidden'}>${lieHtml()}</div>
          </div>
          <label class="mag-champ"><span>Date de publication</span>
            <input type="date" data-f="date" value="${attr(e.date)}"></label>
          <label class="mag-champ"><span>Couleur de la tranche</span>
            <input type="color" data-f="couleur" value="${attr(e.couleur)}"></label>
          <label class="mag-coche"><input type="checkbox" data-f="publie" ${e.publie ? 'checked' : ''}> <span>Publié (visible sur la page Contenu)</span></label>
        </div>

        <div class="mag-champ">
          <span>Couverture * <i>(JPG, PNG ou WEBP)</i></span>
          <div class="mag-couv">
            <img class="apercu" data-r="apercu-couv" alt="" ${e.couverture ? `src="${attr(e.couverture.apercu)}"` : 'hidden'}>
            <button type="button" class="btn btn-ghost" data-act="choisir-couv">${e.couverture ? 'Remplacer la couverture' : 'Choisir la couverture'}</button>
            <input type="file" data-r="fichier-couv" accept="image/jpeg,image/png,image/webp" hidden>
          </div>
        </div>

        <div class="mag-champ">
          <span>Pages <i>(dans l'ordre de lecture ; ${PAGES_MAX} au plus)</i></span>
          <div class="mag-depot" data-r="depot" tabindex="0" role="button" aria-label="Ajouter des pages">
            Clique ici ou dépose les images des pages (plusieurs à la fois, triées par nom de fichier)
          </div>
          <input type="file" data-r="fichier-pages" accept="image/jpeg,image/png,image/webp" multiple hidden>
          <div class="mag-pages" data-r="pages"></div>
        </div>

        <div class="mag-actions-form">
          <button type="submit" class="btn btn-primary" data-r="enregistrer">${e.id ? 'Enregistrer' : 'Ajouter le magazine'}</button>
          <button type="button" class="btn btn-ghost" data-act="annuler">Annuler</button>
        </div>
      </form>`;
  }

  function pagesHtml(){

    return edition.pages.map((p, i) => `
      <div class="mag-page" data-k="${i}">
        <span class="num">${i + 1}</span>
        <img src="${attr(p.apercu)}" alt="Page ${i + 1}">
        <div class="rang">
          <button type="button" data-act="page-haut" data-k="${i}" aria-label="Avancer la page ${i + 1}" ${i === 0 ? 'disabled' : ''}>↑</button>
          <button type="button" data-act="page-bas" data-k="${i}" aria-label="Reculer la page ${i + 1}" ${i === edition.pages.length - 1 ? 'disabled' : ''}>↓</button>
          <button type="button" data-act="page-retirer" data-k="${i}" aria-label="Retirer la page ${i + 1}">✕</button>
        </div>
      </div>`).join('');
  }

  function dessinerAdmin(){

    if(!zoneAdmin) return;

    const l = magazines.length
      ? magazines.map(ligneAdminHtml).join('')
      : '<div class="empty-state">Aucun magazine pour l\'instant.</div>';

    zoneAdmin.innerHTML = `
      <div class="mag-admin">
        ${edition ? formulaireHtml() : `<div><button type="button" class="btn btn-primary" data-act="ajouter">Ajouter un magazine</button></div>`}
        <div class="form-msg" id="${messageId}"></div>
        <div class="mag-admin-liste">${edition ? '' : l}</div>
      </div>`;

    if(edition) redessinerPages();
  }

  function vierge(){
    return { id: null, titre: '', soustitre: '', artiste: '', handle: '', artisteLie: '', date: '', couleur: COULEUR_DEFAUT, publie: false, couverture: null, pages: [] };
  }

  function depuisMagazine(m){
    return {
      id: m.id, titre: m.title || '', soustitre: m.subtitle || '', artiste: m.artist_name || '', handle: m.artist_handle || '', artisteLie: (m.artist_name || '').trim(),
      date: m.release_date ? String(m.release_date).slice(0, 10) : '', couleur: couleurSure(m.spine_color), publie: !!m.is_published,
      couverture: { url: m.cover_url, apercu: m.cover_url },
      pages: (m.page_urls || []).map(u => ({ url: u, apercu: u }))
    };
  }

  // Ce qui est saisi dans le formulaire est gardé quand on réaffiche les pages.
  function lireChamps(){

    const f = zoneAdmin && zoneAdmin.querySelector('#magForm');
    if(!f || !edition) return;

    const v = (k) => { const c = f.querySelector('[data-f="' + k + '"]'); return c ? c.value : ''; };

    edition.titre = v('titre');
    edition.soustitre = v('soustitre');
    edition.artiste = v('artiste');
    if(edition.handle && edition.artiste.trim() !== edition.artisteLie) edition.handle = '';
    edition.date = v('date');
    edition.couleur = v('couleur') || COULEUR_DEFAUT;
    edition.publie = !!(f.querySelector('[data-f="publie"]') || {}).checked;
  }

  function redessinerPages(){

    const cible = zoneAdmin.querySelector('[data-r="pages"]');
    if(cible) cible.innerHTML = pagesHtml();
  }

  async function ajouterPages(fichiers){

    const gardes = [];
    const refus = [];

    const tries = Array.from(fichiers).sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }));

    for(const f of tries){
      try{
        await Fichiers.typeReel(f);
        gardes.push(f);
      }catch(e){
        refus.push(f.name);
      }
    }

    const place = PAGES_MAX - edition.pages.length;

    if(gardes.length > place){
      message('Seules ' + place + ' pages de plus rentrent (' + PAGES_MAX + ' au plus) : les autres sont ignorées.', 'err');
      gardes.length = Math.max(0, place);
    }else if(refus.length){
      message('Ignoré (ce ne sont pas des images JPG, PNG ou WEBP) : ' + refus.join(', ') + '.', 'err');
    }else{
      message('');
    }

    gardes.forEach(f => edition.pages.push({ fichier: f, apercu: URL.createObjectURL(f) }));

    redessinerPages();
  }

  async function enregistrer(){

    lireChamps();

    const e = edition;
    const bouton = zoneAdmin.querySelector('[data-r="enregistrer"]');

    if(e.titre.trim().length < 1) return message('Donne un titre au magazine.', 'err');
    if(!e.couverture) return message('Ajoute une couverture.', 'err');
    if(!e.pages.length) return message('Ajoute au moins une page.', 'err');

    bouton.disabled = true;

    const id = e.id || (window.crypto && crypto.randomUUID ? crypto.randomUUID() : null);
    const envoyees = [];

    try{

      if(!id) throw new Error('Ce navigateur ne sait pas créer d\'identifiant : mets-le à jour.');

      const aEnvoyer = (e.couverture.fichier ? 1 : 0) + e.pages.filter(p => p.fichier).length;
      let faits = 0;

      const progres = () => message('Envoi des images : ' + faits + ' / ' + aEnvoyer + '…', 'ok');
      if(aEnvoyer) progres();

      let coverUrl = e.couverture.url;

      if(e.couverture.fichier){
        coverUrl = await envoyer(e.couverture.fichier, id, 'couv');
        envoyees.push(coverUrl);
        faits++;
        progres();
      }

      // Les pages partent trois par trois ; l'ordre de la liste est gardé.
      const urls = e.pages.map(p => p.url || null);
      const aFaire = e.pages.map((p, i) => i).filter(i => e.pages[i].fichier);

      for(let d = 0; d < aFaire.length; d += 3){

        const lot = aFaire.slice(d, d + 3);

        await Promise.all(lot.map(async (i) => {
          const u = await envoyer(e.pages[i].fichier, id, 'p');
          urls[i] = u;
          envoyees.push(u);
          faits++;
          progres();
        }));
      }

      const ligne = {
        title: e.titre.trim(),
        subtitle: e.soustitre.trim() || null,
        artist_name: e.artiste.trim() || null,
        artist_handle: e.handle || null,
        release_date: e.date || null,
        spine_color: couleurSure(e.couleur),
        is_published: !!e.publie,
        cover_url: coverUrl,
        page_urls: urls
      };

      if(e.id){

        // L'ancien état est noté avant l'écriture : ce qui a été remplacé ou retiré quitte le stockage ensuite.
        const ancien = magazines.find(m => m.id === e.id) || {};
        const anciennesUrls = [ancien.cover_url].concat(ancien.page_urls || []).filter(Boolean);

        const { error } = await supabaseClient.from(TABLE).update(ligne).eq('id', e.id);
        if(error) throw error;

        const gardes = new Set([coverUrl].concat(urls));
        await retirerFichiers(anciennesUrls.filter(u => !gardes.has(u)));

      }else{

        const premiere = magazines.length ? Math.min.apply(null, magazines.map(m => m.position || 0)) - 1 : 0;

        const { error } = await supabaseClient.from(TABLE).insert(Object.assign({ id, position: premiere }, ligne));
        if(error) throw error;
      }

      const etaitNouveau = !e.id;

      edition = null;
      await chargerTout();
      dessinerAdmin();
      message(etaitNouveau ? 'Magazine ajouté' + (ligne.is_published ? ' et publié.' : ' (masqué : publie-le quand il est prêt).') : 'Magazine enregistré.', 'ok');

    }catch(err){

      // Un échec en cours de route ne laisse pas d'images orphelines.
      await retirerFichiers(envoyees);
      bouton.disabled = false;
      message('Impossible d\'enregistrer : ' + (err && err.message ? err.message : err), 'err');
    }
  }

  async function reindexer(nouvelOrdre){

    // Les positions deviennent 0, 1, 2… dans l'ordre choisi (seules celles qui changent sont écrites).
    for(let i = 0; i < nouvelOrdre.length; i++){

      const m = nouvelOrdre[i];
      if(m.position === i) continue;

      const { error } = await supabaseClient.from(TABLE).update({ position: i }).eq('id', m.id);
      if(error) throw error;
    }
  }

  async function agirAdmin(act, id, k){

    const m = magazines.find(x => x.id === id);

    try{

      if(act === 'ajouter'){
        edition = vierge();
        dessinerAdmin();
        const t = zoneAdmin.querySelector('[data-f="titre"]');
        if(t) t.focus();
        return;
      }

      if(act === 'annuler'){
        edition = null;
        dessinerAdmin();
        return;
      }

      if(act === 'modifier' && m){
        edition = depuisMagazine(m);
        dessinerAdmin();
        zoneAdmin.scrollIntoView({ block: 'start', behavior: 'smooth' });
        return;
      }

      if(act === 'suppr-ouvrir'){ openConfirmPanel('mag-suppr-' + id); return; }
      if(act === 'suppr-fermer'){ closeConfirmPanel('mag-suppr-' + id); return; }

      if(act === 'supprimer' && m){
        const { error } = await supabaseClient.from(TABLE).delete().eq('id', id);
        if(error) throw error;
        await retirerFichiers([m.cover_url].concat(m.page_urls || []));
        await chargerTout();
        dessinerAdmin();
        message('« ' + m.title + ' » supprimé.', 'ok');
        return;
      }

      if(act === 'publier' && m){
        const publie = !m.is_published;
        const titre = m.title;
        const { error } = await supabaseClient.from(TABLE).update({ is_published: publie }).eq('id', id);
        if(error) throw error;
        await chargerTout();
        dessinerAdmin();
        message(publie ? '« ' + titre + ' » est publié.' : '« ' + titre + ' » est masqué.', 'ok');
        return;
      }

      if((act === 'monter' || act === 'descendre') && m){
        const i = magazines.findIndex(x => x.id === id);
        const j = act === 'monter' ? i - 1 : i + 1;
        if(j < 0 || j >= magazines.length) return;
        const ordre = magazines.slice();
        const t = ordre[i]; ordre[i] = ordre[j]; ordre[j] = t;
        await reindexer(ordre);
        await chargerTout();
        dessinerAdmin();
        return;
      }

      // Dans le formulaire.
      if(act === 'delier'){
        edition.handle = '';
        const l = zoneAdmin.querySelector('[data-r="lie"]');
        if(l){ l.hidden = true; l.innerHTML = ''; }
        return;
      }

      if(act === 'choisir-artiste'){
        const p = typeof artistsByHandle !== 'undefined' && artistsByHandle ? artistsByHandle[k] : null;
        if(!p) return;
        edition.handle = p.instagram_handle;
        edition.artiste = p.display_name || p.instagram_handle;
        edition.artisteLie = edition.artiste.trim();
        const c = zoneAdmin.querySelector('[data-f="artiste"]');
        if(c) c.value = edition.artiste;
        const sg = zoneAdmin.querySelector('[data-r="sugg"]');
        if(sg){ sg.hidden = true; sg.innerHTML = ''; }
        const l = zoneAdmin.querySelector('[data-r="lie"]');
        if(l){ l.innerHTML = lieHtml(); l.hidden = false; }
        return;
      }

      if(act === 'choisir-couv'){
        zoneAdmin.querySelector('[data-r="fichier-couv"]').click();
        return;
      }

      if(act === 'page-haut' || act === 'page-bas'){
        lireChamps();
        const i = Number(k), j = act === 'page-haut' ? i - 1 : i + 1;
        if(j < 0 || j >= edition.pages.length) return;
        const t = edition.pages[i]; edition.pages[i] = edition.pages[j]; edition.pages[j] = t;
        redessinerPages();
        return;
      }

      if(act === 'page-retirer'){
        const [p] = edition.pages.splice(Number(k), 1);
        if(p && p.fichier) URL.revokeObjectURL(p.apercu);
        redessinerPages();
        return;
      }

    }catch(err){
      message('Impossible : ' + (err && err.message ? err.message : err), 'err');
    }
  }

  async function admin(zone){

    if(!zone) return;

    poserStyle();

    zoneAdmin = zone;
    edition = null;

    zone.innerHTML = '<div class="empty-state chargement">Chargement des magazines...</div>';

    try{
      await chargerTout();
    }catch(err){
      zone.innerHTML = /Could not find the table|schema cache|does not exist/i.test(String(err && err.message))
        ? '<div class="empty-state">Les magazines ne sont pas encore activés : le fichier magazines.sql n\'a pas été passé dans Supabase.</div>'
        : '<div class="form-msg err">' + esc(err && err.message ? err.message : err) + '</div>';
      return;
    }

    dessinerAdmin();

    if(zone.dataset.branche) return;
    zone.dataset.branche = '1';

    zone.addEventListener('click', (ev) => {

      const b = ev.target.closest('[data-act]');
      if(b){ ev.preventDefault(); agirAdmin(b.dataset.act, b.dataset.id, b.dataset.k); return; }

      const depot = ev.target.closest('[data-r="depot"]');
      if(depot) zone.querySelector('[data-r="fichier-pages"]').click();
    });

    zone.addEventListener('input', (ev) => {
      const c = ev.target.closest('[data-f="artiste"]');
      if(!c || !edition) return;
      const sg = zone.querySelector('[data-r="sugg"]');
      if(!sg) return;
      if(edition.handle && c.value.trim() !== edition.artisteLie){
        edition.handle = '';
        const l = zone.querySelector('[data-r="lie"]');
        if(l){ l.hidden = true; l.innerHTML = ''; }
      }
      const liste = suggestionsArtistes(c.value);
      sg.innerHTML = liste.map(p => '<button type="button" data-act="choisir-artiste" data-k="' + attr(p.instagram_handle) + '">' + esc(p.display_name || p.instagram_handle) + '<small>@' + esc(p.instagram_handle) + '</small></button>').join('');
      sg.hidden = !liste.length;
    });

    zone.addEventListener('keydown', (ev) => {
      if((ev.key === 'Enter' || ev.key === ' ') && ev.target.closest('[data-r="depot"]')){
        ev.preventDefault();
        zone.querySelector('[data-r="fichier-pages"]').click();
      }
    });

    zone.addEventListener('change', async (ev) => {

      const c = ev.target.closest('[data-r]');
      if(!c || !edition) return;

      try{

        if(c.dataset.r === 'fichier-couv' && c.files && c.files[0]){
          lireChamps();
          await Fichiers.typeReel(c.files[0]);
          if(edition.couverture && edition.couverture.fichier) URL.revokeObjectURL(edition.couverture.apercu);
          edition.couverture = { fichier: c.files[0], apercu: URL.createObjectURL(c.files[0]) };
          const img = zone.querySelector('[data-r="apercu-couv"]');
          img.src = edition.couverture.apercu;
          img.hidden = false;
          message('');
        }

        if(c.dataset.r === 'fichier-pages' && c.files && c.files.length){
          lireChamps();
          await ajouterPages(c.files);
        }

      }catch(err){
        message(err && err.message ? err.message : String(err), 'err');
      }

      c.value = '';
    });

    // Glisser des images sur la zone de dépôt.
    zone.addEventListener('dragover', (ev) => {
      const d = ev.target.closest('[data-r="depot"]');
      if(!d) return;
      ev.preventDefault();
      d.classList.add('survol');
    });

    zone.addEventListener('dragleave', (ev) => {
      const d = ev.target.closest('[data-r="depot"]');
      if(d) d.classList.remove('survol');
    });

    zone.addEventListener('drop', async (ev) => {
      const d = ev.target.closest('[data-r="depot"]');
      if(!d || !edition) return;
      ev.preventDefault();
      d.classList.remove('survol');
      lireChamps();
      if(ev.dataTransfer && ev.dataTransfer.files && ev.dataTransfer.files.length) await ajouterPages(ev.dataTransfer.files);
    });

    zone.addEventListener('submit', (ev) => {
      ev.preventDefault();
      enregistrer();
    });
  }

  window.Magazines = { afficher, admin, lire };

})();
