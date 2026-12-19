/* =====================================================================
   La Wave — Wave Manager (jeu de gestion de label, Unity WebGL)

   Chargé à la demande par index.html (chargerManager) quand on ouvre #manager.
   Le jeu vit dans un iframe d'un autre site (voir ORIGINE_JEU ci-dessous) ; l'origine est vérifiée dans les deux sens. Cette page lui confie la session du membre
   (jeton Supabase) par postMessage ; le jeu appelle ensuite lui-même les fonctions SQL « wm_* » (sql/wave-manager-socle.sql).

   Messages (toujours { wm: true, charge: {...} }) :
     jeu -> page   { type: 'pret' }     le jeu est lancé et attend la session
                   { type: 'jeton' }    la session a expiré : un jeton neuf, s'il vous plaît
     page -> jeu   { type: 'session', url, cle, jeton, pseudo }
                   { type: 'jeton', jeton }
   Pour l'instant, le jeu n'est ouvert qu'à l'équipe (voir wm_acces dans le SQL ; la page applique la même règle pour l'affichage).
   ===================================================================== */

window.Manager = (function(){

  'use strict';

  // Le jeu est un site à part (dépôt remylcq/wave-manager, GitHub Pages). Changer ORIGINE_JEU quand il aura son sous-domaine.
  const ORIGINE_JEU = 'https://remylcq.github.io';
  const DOSSIER = ORIGINE_JEU + '/wave-manager/';
  let cadre = null;
  let ecoute = false;

  const zone = () => document.getElementById('managerZone');
  const message = (texte) => { const m = document.getElementById('managerMessage'); if(m){ m.textContent = texte; m.hidden = !texte; } };

  function accesAffichage(){
    return typeof currentUser !== 'undefined' && !!currentUser && !!currentUser.isAdmin;
  }

  async function jeton(rafraichir){
    if(rafraichir){
      const { data } = await supabaseClient.auth.refreshSession();
      if(data && data.session) return data.session.access_token;
    }
    const s = await supabaseClient.auth.getSession();
    return s.data && s.data.session ? s.data.session.access_token : null;
  }

  function envoyer(charge){
    if(cadre && cadre.contentWindow) cadre.contentWindow.postMessage({ wm: true, charge }, ORIGINE_JEU);
  }

  async function surMessage(ev){
    if(!cadre || ev.source !== cadre.contentWindow || ev.origin !== ORIGINE_JEU) return;
    const d = ev.data;
    if(!d || !d.wm || !d.charge) return;

    if(d.charge.type === 'pret'){
      const t = await jeton(false);
      if(!t){ message('Connecte-toi pour jouer à Wave Manager.'); return; }
      envoyer({
        type: 'session',
        url: SUPABASE_URL,
        cle: SUPABASE_PUBLISHABLE_KEY,
        jeton: t,
        pseudo: currentUser && currentUser.pseudo ? currentUser.pseudo : ''
      });
    } else if(d.charge.type === 'jeton'){
      const t = await jeton(true);
      if(t) envoyer({ type: 'jeton', jeton: t });
    }
  }

  function ouvrir(){
    const z = zone();
    if(!z) return;

    if(typeof currentUser === 'undefined' || !currentUser){
      fermer();
      message('Connecte-toi pour jouer à Wave Manager.');
      return;
    }
    if(!accesAffichage()){
      fermer();
      message("Wave Manager n'est pas encore ouvert. Reviens bientôt !");
      return;
    }

    message('');
    if(!ecoute){ window.addEventListener('message', surMessage); ecoute = true; }
    if(cadre) return;

    cadre = document.createElement('iframe');
    cadre.title = 'Wave Manager';
    cadre.className = 'manager-cadre';
    cadre.setAttribute('allow', 'fullscreen');
    cadre.src = DOSSIER;
    z.appendChild(cadre);
  }

  // Quitter la page libère la mémoire du jeu (le WebGL en consomme beaucoup).
  function fermer(){
    if(!cadre) return;
    cadre.src = 'about:blank';
    cadre.remove();
    cadre = null;
  }

  function pleinEcran(){
    if(cadre && cadre.requestFullscreen) cadre.requestFullscreen().catch(() => {});
  }

  return { ouvrir, fermer, pleinEcran };
})();
