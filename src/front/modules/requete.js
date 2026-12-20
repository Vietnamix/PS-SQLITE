"use strict";
const LectureSQL={
  ajouter(jeux,paquet) {
    const jeu=jeux[paquet.jeu]??={colonnes:paquet.colonnes,lignes:[],nombre:0};
    jeu.lignes.push(...paquet.lignes);
    jeu.nombre=jeu.lignes.length;
  },
  terminer(recus,bilan) {
    bilan.jeux.forEach((j,i)=>{
      if (recus[i]) Object.assign(recus[i],{plafondAtteint:j.plafondAtteint,nombre:j.nombre},j.suite ? {suite:j.suite} : {});
      else recus[i]=j;
    });
    if (recus.length>bilan.jeux.length) recus.at(-1).partiel=true;
    return {...bilan,jeux:recus};
  },
  // Bilan d'une lecture de suite (F-101) : le jeu suit l'état du curseur. Renvoie l'erreur éventuelle.
  finirSuite(jeu,r) {
    jeu.nombre=jeu.lignes.length;
    const erreur=r.messages.find(m=>m.erreur);
    if (erreur) Object.assign(jeu,{suite:"fermee",motifSuite:erreur.code===9 ? "interruption" : "erreur"});
    else if (!r.suite.reste) Object.assign(jeu,r.curseurFerme==="fin" ? {suite:"complete"} : {suite:"fermee",motifSuite:r.curseurFerme});
    return erreur;
  },
  async interrompre(encours,demander,fin) {
    // Un clic peut précéder l’admission de la requête sur le thread SQLite.
    while (encours()) {
      if ((await demander()).interrompu) break;
      await Promise.race([fin,new Promise(ok=>setTimeout(ok,80))]);
    }
    await fin;
  }
};
// Plan d’exécution estimé (F-145) : catégorie de chaque étape et arbre construit par id et parent.
const PlanSQL={
  categorie(detail) {
    const d=String(detail??"").toUpperCase();
    if (/\bAUTOMATIC\b.*\bINDEX\b/.test(d)) return "automatique";
    // SCAN CONSTANT ROW ne parcourt aucune table ; « SCAN TABLE » est la forme d’avant 3.36.
    if (/^SCAN\b/.test(d)) return /^SCAN (TABLE )?CONSTANT ROW\b/.test(d) ? "autre" : "scan";
    if (/^SEARCH\b/.test(d)) return "search";
    if (/\bTEMP B-TREE\b/.test(d)) return "tri";
    return "autre";
  },
  // Format « arbre » (depuis 3.24) : un nœud se rattache à la ligne précédente dont l’id vaut son
  // parent, sinon à la racine. Format « plat » (avant 3.24) : toutes les lignes à la racine.
  arbre(lignes,format="arbre") {
    const noeuds=lignes.map(l=>({...l,enfants:[]})), indices=new Map(), racines=[];
    noeuds.forEach((n,i)=>{
      const p=format==="arbre" ? indices.get(n.parent) : undefined;
      if (p!==undefined) noeuds[p].enfants.push(n); else racines.push(n);
      if (format==="arbre" && !indices.has(n.id)) indices.set(n.id,i);
    });
    return racines;
  }
};
{
  const t=PSModules.textes("requete");
  const {h}=preact;
  const route="modules/requete/";
  const citer=nom=>'"'+nom.replaceAll('"','""')+'"';
  const nombre=n=>Number(n).toLocaleString("fr-FR");
  const modifie=d=>d.editeur.texte()!==d.initial;
  // Brouillons : service du module facultatif, lu au moment de l'appel ; sans lui, rien ne change.
  const brouillons=()=>PSModules.modules().find(([id])=>id==="brouillons")?.[1].services;
  const cleAleatoire=()=>Array.from(crypto.getRandomValues(new Uint8Array(8)),b=>b.toString(16).padStart(2,"0")).join("");
  let numero=0;

  function transaction(d) {
    if (!d.transaction) return "";
    const mode=[null,t.lecture,t.ecriture][d.acces];
    return t.transaction+(mode ? " ("+mode+")" : "");
  }
  function etat(d) {
    const statut=d.incertain?t.incertain:transaction(d)||t.automatique;
    return {modifie:modifie(d),execution:d.occupe?t.execution:"",transaction:transaction(d),
      avertir:modifie(d)||d.transaction||d.occupe||d.incertain,
      statut:d.curseur && !d.incertain ? statut+" · "+t.curseurOuvert : statut,
      duree:d.bilan?.dureeMs,lignes:d.bilan?.jeux.reduce((n,j)=>n+j.nombre,0)};
  }
  function appel(d,action,options) {
    return d.contexte.api(route+action,{...d.identifiants,...options});
  }
  function actualiserEtat(d,r) {
    d.transaction=r.transaction;
    d.acces=r.acces;
    d.incertain=false;
    if ("curseur" in r) suivreCurseur(d,r.curseur,r.curseurFerme);
  }
  // F-101 : curseur gardé par le serveur pour le dernier jeu plafonné. La page vérifie sa fermeture
  // automatique à l'échéance annoncée ; un jeu dont le curseur a disparu n'offre plus de suite.
  function suivreCurseur(d,curseur,motif) {
    const jeu=d.curseur && d.bilan?.jeux[d.curseur.jeu];
    clearTimeout(d.minuterieCurseur);
    d.curseur=curseur || null;
    if (d.curseur) d.minuterieCurseur=setTimeout(()=>controlerCurseur(d),d.curseur.delaiMs+250);
    else if (jeu?.suite==="ouverte") Object.assign(jeu,{suite:"fermee",motifSuite:motif || "inconnu"});
  }
  function controlerCurseur(d) {
    if (!d.curseur) return;
    // Une lecture ou une opération en cours renseignera l'état à sa fin.
    if (d.occupe || d.operation) d.minuterieCurseur=setTimeout(()=>controlerCurseur(d),1000);
    else verifier(d);
  }
  async function verifier(d) {
    try { actualiserEtat(d,await appel(d,"etat")); }
    catch (e) { d.incertain=true; d.erreur=e.message; }
    d.actualiser();
  }
  async function arreter(d) {
    if (!d.occupe) return;
    if (!d.arret) d.arret=(async()=>{
      try {
        await LectureSQL.interrompre(()=>d.occupe,()=>appel(d,"interrompre"),d.fin);
      } catch (e) { d.erreur=e.message; d.actualiser(); }
    })();
    await d.arret;
    if (d.occupe && d.erreur) d.arret=null;
  }
  function lot(d,paquet) {
    LectureSQL.ajouter(d.bilan.jeux,paquet);
    if (!d.rappel) d.rappel=setTimeout(()=>{ d.rappel=null; d.actualiser(); },50);
  }
  async function executer(d,courante=false,commande="") {
    if (d.occupe && !commande && !d.commande && !d.arret) await arreter(d);
    if (d.occupe || d.operation || (!commande && (!d.contexte.disponible() || d.incertain))) return false;
    let essai;
    if (d.vue && !commande) {
      d.operation=true;
      d.actualiser();
      try { essai=await objetApi(d.contexte,d.vue,"tester",d.editeur.texte()); }
      catch (e) { d.erreur=e.message; return false; }
      finally { d.operation=false; d.actualiser(); }
      courante=false;
    }
    const position=essai ? {debut:essai.debut,fin:essai.debut+essai.sql.length} :
      commande ? {} : courante ? {debut:d.editeur.position(),courante} : d.editeur.selection();
    const selection=!courante && !commande && position.fin>position.debut;
    const sql=commande || essai?.sql || (selection ? d.editeur.texte().slice(position.debut,position.fin) : d.editeur.texte());
    const plafond=commande ? 1 : d.plafond==="" ? undefined : Number(d.plafond);
    if ((plafond!==undefined && (!Number.isInteger(plafond) || plafond<1 || plafond>100000)) || !sql.trim()) {
      d.erreur=sql.trim()?t.horsLimites:t.vide;
      d.actualiser();
      return false;
    }
    if (d.drop && !commande && !window.confirm(t.executerDrop+" « "+d.drop.nom+" » ?")) return false;
    // DELETE ou UPDATE sans WHERE, DROP, DROP COLUMN, VACUUM : confirmation, sauf dans une
    // transaction déjà ouverte que le lot ne valide pas (ROLLBACK reste possible).
    if (!commande && !d.drop && !essai && confirmationActive()) {
      const analyse=EditeurSQL.destructives(d.editeur.texte(),courante ? {debut:position.debut,courante:true} : selection ? position : {});
      if (analyse.liste.length && !(d.transaction && !analyse.validation)) {
        d.operation=true;
        let accord=false;
        try { accord=await confirmerDestructions(d,analyse.liste); }
        finally { d.operation=false; }
        if (!accord) return false;
      }
    }
    let terminer;
    d.fin=new Promise(ok=>terminer=ok);
    d.arret=null;
    d.occupe=true;
    d.erreur="";
    d.panneau="resultats";
    d.bilan={jeux:[],messages:[]};
    // Le serveur ferme le curseur gardé avant toute exécution de l'onglet (F-101).
    suivreCurseur(d,null);
    if (!commande) d.pas=plafond;
    d.ecoule=0;
    d.commande=!!commande;
    d.cible=commande || (courante?t.courante:selection?t.fragment:t.entier);
    const depart=performance.now();
    const minuterie=setInterval(()=>{
      d.ecoule=performance.now()-depart;
      if (d.chrono) d.chrono.textContent=duree(d);
    },100);
    d.actualiser();
    try {
      const r=await d.contexte.api(route+"executer",{...d.identifiants,sql,plafond,...position,flux:true},
        false,paquet=>lot(d,paquet));
      actualiserEtat(d,r);
      if (selection) for (const m of r.messages) {
        m.debut+=position.debut;
        if (m.position>=0) m.position+=position.debut;
      }
      let ligne=1,indice=0;
      const source=commande || d.editeur.texte();
      for (const m of r.messages) {
        while (indice<m.debut) if (source[indice++]==="\n") ligne++;
        m.ligne=ligne;
      }
      d.bilan=LectureSQL.terminer(d.bilan.jeux,r);
      // SQL envoyé et décalage de ses positions : la grille retrouve l'instruction de chaque jeu.
      d.bilan.envoi={sql,decalage:selection?position.debut:0};
      // Un Arrêter tardif peut avoir fermé le curseur après l'envoi du jeu.
      d.bilan.jeux.forEach((j,i)=>{
        if (j.suite==="ouverte" && d.curseur?.jeu!==i) Object.assign(j,{suite:"fermee",motifSuite:"interruption"});
      });
      const echec=r.messages.some(m=>m.erreur);
      d.panneau=echec || !d.bilan.jeux.length ? "messages" : "resultats";
      for (const m of r.messages) deduirePosition(m);
      // Souligner l'erreur dans l'éditeur jusqu'à la prochaine modification du texte.
      const fautive=!commande && r.messages.find(m=>m.erreur && m.position>=0);
      d.editeur.marquerErreur?.(fautive ? fautive.position : null);
      if (!echec && d.drop && !commande && sql===d.drop.sql && !r.transaction) {
        d.contexte.signalerObjet(d.drop);
        try { await d.contexte.actualiserSchema(); }
        catch (e) { d.erreur=e.message; }
      } else if (!commande && r.messages.some(m=>!m.incident && /^\s*(CREATE|DROP|ALTER)\b/i.test(m.texte||""))) {
        // Un CREATE, DROP ou ALTER exécuté ici change l'explorateur : le relire.
        try { await d.contexte.actualiserSchema(); }
        catch (e) { d.erreur=e.message; }
      }
      return !echec;
    } catch (e) {
      d.erreur=e.message;
      if (d.bilan.jeux.length) d.bilan.jeux.at(-1).partiel=true;
      // Jamais de résultat vide silencieux : l’échec va aussi dans l’onglet Messages, affiché.
      const texte=commande || d.editeur.texte(), debut=position.debut||0;
      d.bilan.messages.push({incident:true,erreur:e.message,position:-1,debut,
        ligne:texte.slice(0,debut).split("\n").length,texte:sql.trim().slice(0,120),
        modifications:0,dureeMs:Math.round(performance.now()-depart),fin:new Date().toISOString()});
      d.panneau="messages";
      d.incertain=true;
      await verifier(d);
      // Bilan perdu : le jeu n'offre pas de suite, un curseur gardé ne ferait que retenir son verrou.
      if (d.curseur) await abandonnerCurseur(d);
      return false;
    } finally {
      clearInterval(minuterie);
      clearTimeout(d.rappel);
      d.rappel=null;
      d.occupe=false;
      d.actualiser();
      terminer();
      // Le serveur vient de noter l'exécution : relire les historiques ouverts.
      if (historiques.size) rafraichirHistoriques();
    }
  }
  // F-101 : lit la suite du jeu dont le curseur est resté ouvert, sans réexécuter la requête. Les lignes
  // s'ajoutent à la grille existante. « Tout lire » enchaîne les lectures et demande confirmation avant
  // que la grille dépasse 100 000 lignes. Arrêter interrompt la lecture comme une exécution.
  const seuilToutLire=100000, maximumSuite=100000;
  async function lireSuite(d,tout=false) {
    const k=d.curseur?.jeu, jeu=d.bilan?.jeux[k];
    if (!jeu || jeu.suite!=="ouverte" || d.occupe || d.operation || d.incertain || !d.contexte.disponible()) return false;
    let terminer, accord=false;
    d.fin=new Promise(ok=>terminer=ok);
    d.arret=null;
    d.occupe=true;
    d.commande=false;
    d.erreur="";
    d.lecture={jeu:k,tout};
    d.cible=t.lectureSuite+" · "+t.jeu+" "+(k+1);
    d.ecoule=0;
    const depart=performance.now();
    const minuterie=setInterval(()=>{
      d.ecoule=performance.now()-depart;
      if (d.chrono) d.chrono.textContent=duree(d);
    },100);
    d.actualiser();
    try {
      while (true) {
        let quantite=tout ? maximumSuite : Math.min(maximumSuite,d.pas || 1000);
        if (tout && !accord) {
          if (jeu.nombre>=seuilToutLire) {
            if (!window.confirm(t.toutLireConfirmer.replace("{n}",nombre(jeu.nombre)))) break;
            accord=true;
          } else quantite=Math.min(quantite,seuilToutLire-jeu.nombre);
        }
        const r=await d.contexte.api(route+"suite",{...d.identifiants,nombre:quantite},false,paquet=>lot(d,paquet));
        const erreur=LectureSQL.finirSuite(jeu,r);
        actualiserEtat(d,r);
        if (erreur) {
          // Comme après une exécution en échec ou interrompue, l'onglet Messages s'affiche.
          const origine=d.bilan.messages.findLast(m=>!m.suite);
          d.bilan.messages.push({...erreur,texte:origine?.texte || "",ligne:origine?.ligne || 1,debut:origine?.debut || 0});
          d.panneau="messages";
          return false;
        }
        // Un Arrêter entre deux lectures de « Tout lire » laisse le curseur ouvert.
        if (!tout || jeu.suite!=="ouverte" || d.arret) return true;
      }
      return true;
    } catch (e) {
      d.erreur=e.message;
      // Le curseur a pu se fermer pendant l'échange : relire l'état de l'onglet.
      await verifier(d);
      // Lignes comptées par le serveur mais absentes de la grille : la suite laisserait un trou.
      if (d.curseur?.jeu===k && d.curseur.lignes!==jeu.lignes.length) await abandonnerCurseur(d,jeu);
      return false;
    } finally {
      clearInterval(minuterie);
      clearTimeout(d.rappel);
      d.rappel=null;
      d.occupe=false;
      d.lecture=null;
      d.actualiser();
      terminer();
    }
  }
  // Flux coupé côté page : fermer le curseur plutôt que de risquer des lignes perdues ou doublées.
  async function abandonnerCurseur(d,jeu) {
    try { actualiserEtat(d,await appel(d,"fermer-curseur")); }
    catch { d.incertain=true; }
    if (jeu && !d.curseur) Object.assign(jeu,{suite:"fermee",motifSuite:"erreur"});
  }
  async function fermerCurseur(d) {
    if (!d.curseur || d.occupe || d.operation) return;
    const jeu=d.bilan?.jeux[d.curseur.jeu];
    d.operation=true;
    d.erreur="";
    d.actualiser();
    try {
      const r=await appel(d,"fermer-curseur");
      if (jeu?.suite==="ouverte") Object.assign(jeu,{suite:"fermee",motifSuite:"demande"});
      actualiserEtat(d,r);
    } catch (e) {
      d.erreur=e.message;
      await verifier(d);
    } finally {
      d.operation=false;
      d.actualiser();
    }
  }
  // SQLite ne situe pas « no such table » ni « no such column » : retrouver le nom dans
  // l'instruction, en le signalant comme emplacement déduit.
  function deduirePosition(m) {
    if (!m.erreur || m.position>=0 || !m.texte) return;
    const nom=/^no such (?:table|column|function|index|view|collation sequence): (.+)$/i.exec(m.erreur)?.[1];
    const trouve=nom && EditeurSQL.outils.occurrences(m.texte,nom.split(".").at(-1),{mot:true}).liste[0];
    if (trouve) { m.position=m.debut+trouve.debut; m.deduite=true; }
  }
  // Plan estimé (Ctrl+L) : même portée que F5, sans exécution, sans confirmation des instructions
  // destructrices et sans historique. Le serveur prépare seulement EXPLAIN QUERY PLAN.
  async function planifier(d) {
    if (d.occupe || d.operation || !d.contexte.disponible() || d.incertain) return false;
    d.operation=true;
    d.erreur="";
    d.actualiser();
    try {
      let sql,decalage=0,cible;
      if (d.vue) {
        const essai=await objetApi(d.contexte,d.vue,"tester",d.editeur.texte());
        sql=essai.sql; decalage=essai.debut; cible=t.selectVue;
      } else {
        const {debut,fin}=d.editeur.selection(), selection=fin>debut;
        sql=selection ? d.editeur.texte().slice(debut,fin) : d.editeur.texte();
        decalage=selection ? debut : 0;
        cible=selection ? t.fragment : t.entier;
      }
      if (!sql.trim()) { d.erreur=t.vide; return false; }
      const r=await appel(d,"plan",{sql});
      actualiserEtat(d,r);
      const source=d.editeur.texte();
      let ligne=1,indice=0;
      for (const x of r.instructions) {
        x.debut+=decalage;
        x.fin+=decalage;
        if (x.position>=0) x.position+=decalage;
        while (indice<x.debut) if (source[indice++]==="\n") ligne++;
        x.ligne=ligne;
        deduirePosition(x);
      }
      d.plan={...r,cible,heure:new Date(),replies:new Set()};
      d.panneau="plan";
      return true;
    } catch (e) { d.erreur=e.message; return false; }
    finally { d.operation=false; d.actualiser(); }
  }
  const duree=d=>(d.ecoule/1000).toFixed(1).replace(".",",")+" "+t.seconde;
  function clavier(e,d) {
    if (e.ctrlKey && !e.altKey && e.key.toLowerCase()==="s") {
      if (!e.repeat) fichier(d,d.vue?"modifier":e.shiftKey?"sous":"enregistrer");
      return true;
    }
    if (e.ctrlKey && !e.altKey && !e.shiftKey && e.key.toLowerCase()==="l") {
      if (!e.repeat) planifier(d);
      return true;
    }
    const courante=e.ctrlKey && e.key==="Enter";
    if (e.altKey || e.shiftKey || !(courante || e.key==="F5" || (e.ctrlKey && e.key.toLowerCase()==="e"))) return false;
    if (!e.repeat) executer(d,courante);
    return true;
  }

  // Réglage du navigateur, modifiable dans ⚙ : confirmer les instructions destructrices.
  const cleConfirmation="psql.requete.confirmerDestructions";
  function confirmationActive() {
    try { return localStorage.getItem(cleConfirmation)!=="non"; } catch { return true; }
  }
  function reglerConfirmation(actif) {
    try { if (actif) localStorage.removeItem(cleConfirmation); else localStorage.setItem(cleConfirmation,"non"); } catch {}
  }
  function confirmerDestructions(d,liste) {
    return new Promise(resoudre=>{
      const dialogue=document.createElement("dialog");
      dialogue.className="modale req-destructions";
      dialogue.setAttribute("aria-labelledby","req-destructions-titre");
      const ajouter=(parent,balise,texte="",classe="")=>{
        const element=document.createElement(balise);
        element.textContent=texte;
        if (classe) element.className=classe;
        parent.append(element);
        return element;
      };
      const entete=ajouter(dialogue,"div","","modale-entete");
      ajouter(entete,"h2",t.destructionsTitre).id="req-destructions-titre";
      const corps=ajouter(dialogue,"div","","modale-corps");
      ajouter(corps,"p",t.destructionsIntro);
      const ul=ajouter(corps,"ul","","req-destructions-liste");
      for (const x of liste.slice(0,8)) {
        const li=ajouter(ul,"li");
        ajouter(li,"strong",t.ligneMajuscule+" "+x.ligne+" · "+t.motifs[x.motif]);
        ajouter(li,"code",x.extrait);
      }
      if (liste.length>8) ajouter(corps,"p",t.destructionsAutres.replace("{n}",liste.length-8),"texte-2");
      ajouter(corps,"p",t.destructionsAstuce,"texte-2");
      const pied=ajouter(dialogue,"div","","modale-pied");
      const option=ajouter(pied,"label","","gauche case");
      const caseOption=document.createElement("input");
      caseOption.type="checkbox";
      option.prepend(caseOption);
      ajouter(option,"span",t.nePlusDemander);
      const finir=accord=>{
        if (accord && caseOption.checked) reglerConfirmation(false);
        dialogue.close();
        dialogue.remove();
        d.editeur.focus?.();
        resoudre(accord);
      };
      dialogue.oncancel=e=>{ e.preventDefault(); finir(false); };
      ajouter(pied,"button",t.executerQuandMeme,"btn btn-danger").onclick=()=>finir(true);
      const refus=ajouter(pied,"button",t.nePasExecuter,"btn btn-principal");
      refus.onclick=()=>finir(false);
      document.body.append(dialogue);
      dialogue.showModal();
      refus.focus();
    });
  }
  function demander(d) {
    return new Promise(resoudre=>{
      const dialogue=document.createElement("dialog");
      dialogue.className="modale etroite req-fermeture";
      dialogue.setAttribute("aria-label",d.titre);
      const ajouter=(parent,balise,texte,classe)=>{
        const element=document.createElement(balise);
        element.textContent=texte;
        element.className=classe;
        parent.append(element);
        return element;
      };
      ajouter(dialogue,"h2",d.titre,"modale-entete");
      const corps=ajouter(dialogue,"div","","modale-corps");
      if (modifie(d)) ajouter(corps,"p",t.modifie,"");
      if (d.transaction) ajouter(corps,"p",transaction(d)+". "+t.decision,"");
      const pied=ajouter(dialogue,"div","","modale-pied");
      const finir=choix=>{ dialogue.close(); dialogue.remove(); resoudre(choix); };
      dialogue.oncancel=e=>{ e.preventDefault(); finir(null); };
      const choix=(texte,valeur)=>{ ajouter(pied,"button",texte,"btn").onclick=()=>finir(valeur); };
      if (d.transaction) { choix(t.valider,"COMMIT"); choix(t.annuler,"ROLLBACK"); }
      else choix(t.fermer,"");
      choix(t.garder,null);
      document.body.append(dialogue);
      dialogue.showModal();
      pied.lastElementChild.focus();
    });
  }
  async function avantFermeture(d) {
    if (d.occupe && !d.commande) await arreter(d);
    if (d.occupe || d.operation) throw Error(d.titre+" · "+t.travail);
    if (d.incertain) await verifier(d);
    if (d.incertain) throw Error(d.titre+" · "+t.incertain);
    // Le brouillon n'est oublié qu'après accord de tous les documents : une fermeture annulée
    // par un autre onglet le conserve.
    const service=brouillons(), oublier=()=>service.oublier(d.suivi.cle);
    if (!modifie(d) && !d.transaction) return service ? oublier : true;
    const choix=await demander(d);
    if (choix===null) return false;
    if (!choix) return service ? oublier : true;
    return async ()=>{
      if (!await executer(d,false,choix) || d.transaction) throw Error(d.titre+" · "+(d.erreur||t.echec));
      if (service) await oublier();
    };
  }
  function depart(d) {
    fetch("/api/"+route+"fermer",{method:"POST",keepalive:true,headers:{"Content-Type":"application/json"},
      body:JSON.stringify(d.identifiants)}).catch(()=>{});
  }

  function emplacement(d,m) {
    if (m.position<0) return t.inconnue;
    const lignes=d.editeur.texte().slice(0,m.position).split("\n");
    return t.ligne+" "+lignes.length+", "+t.colonne+" "+(Array.from(lignes.at(-1)).length+1)+(m.deduite?" "+t.deduit:"");
  }
  function message(d,m) {
    const fin=new Date(m.fin).toLocaleTimeString("fr-FR");
    const diagnostic=m.erreur && (m.incident ? [t.incident,m.erreur] :
      [t.erreur+" "+m.code,t.etendu+" "+m.codeEtendu,m.erreur]).join(" · ");
    return h("li",{class:m.erreur?"req-echec":""},
      EditeurSQL.extrait(m.texte,m.ligne),
      h("div",{class:"texte-2"},m.incident ? t.sansResultat :
        m.suite ? t.suiteLue.replace("{jeu}",m.jeu+1).replace("{n}",nombre(m.lues)) :
        nombre(m.modifications)+" "+(m.modifications===1?t.affectee:t.affectees),
        " · "+m.dureeMs+" "+T.ms+" · "+t.fin+" "+fin),
      diagnostic && (d.commande ? h("span",null,diagnostic) :
        h("button",{type:"button",onClick:()=>d.editeur.aller(m.position<0?m.debut:m.position)},
          diagnostic+" · "+emplacement(d,m))));
  }
  // ---------------------------------------------------------------- Plan estimé
  const categoriesPlan=["scan","search","tri","automatique","autre"];
  function noeudPlan(d,i,n) {
    const cle=i+":"+n.id, replie=d.plan.replies.has(cle), enfants=n.enfants.length>0;
    const categorie=PlanSQL.categorie(n.detail), info=t.planCategories[categorie];
    const basculer=()=>{ if (replie) d.plan.replies.delete(cle); else d.plan.replies.add(cle); d.actualiser(); };
    return h("li",{role:"treeitem","aria-expanded":enfants ? !replie : undefined,class:"req-plan-element"},
      h("div",{class:"req-plan-noeud req-plan-"+categorie,title:info.aide},
        enfants ? h("button",{type:"button",class:"req-plan-basculer","aria-label":replie?t.planDeplier:t.planReplier,
          title:replie?t.planDeplier:t.planReplier,onClick:basculer},replie?"▸":"▾") : h("span",{class:"req-plan-feuille"}),
        h("span",{class:"req-plan-badge"},info.badge),
        h("span",{class:"req-plan-detail"},n.detail),
        n.from!=null && h("span",{class:"req-plan-ancien texte-2"},"selectid "+n.selectid+" · order "+n.order+" · from "+n.from)),
      enfants && !replie && h("ul",{role:"group"},n.enfants.map(e=>noeudPlan(d,i,e))));
  }
  function instructionPlan(d,x,i) {
    const diagnostic=x.erreur && [t.erreur+" "+x.code,t.etendu+" "+x.codeEtendu,x.erreur].join(" · ");
    const contenu=x.erreur ? h("div",{class:"req-echec"},
        h("button",{type:"button",onClick:()=>d.editeur.aller(x.position<0?x.debut:x.position)},diagnostic+" · "+emplacement(d,x))) :
      x.sansPlan ? h("p",{class:"req-plan-vide texte-2"},x.sansPlan==="pragma" ? t.planPragma : t.planVide) :
      [x.format==="plat" && h("p",{class:"req-plan-vide texte-2"},t.planPlat),
        h("ul",{role:"tree",class:"req-plan-arbre","aria-label":t.planArbre+" "+(i+1)},
          PlanSQL.arbre(x.lignes,x.format).map(n=>noeudPlan(d,i,n))),
        x.lignesTronquees && h("p",{class:"req-plan-vide texte-2"},t.planTronque)];
    return h("section",{class:"req-plan-instruction"+(x.erreur?" req-plan-echec":""),key:i},
      h("div",{class:"req-legende"},t.instruction+" "+(i+1)+" · "+t.ligne+" "+x.ligne,x.tronque && h("strong",null,t.tronqueExtrait)),
      EditeurSQL.extrait(x.texte,x.ligne),contenu);
  }
  function plan(d) {
    if (!d.plan) return h("p",{class:"req-aide"},t.planAucun);
    const p=d.plan;
    return [
      h("div",{class:"req-plan-entete"},
        h("span",{class:"texte-2"},t.planTitre+" · "+p.cible+" · "+p.heure.toLocaleTimeString("fr-FR")+" · "+t.planSansExecution),
        h("ul",{class:"req-plan-legende","aria-label":t.planLegende},categoriesPlan.map(c=>
          h("li",{class:"req-plan-noeud req-plan-"+c,title:t.planCategories[c].aide},
            h("span",{class:"req-plan-badge"},t.planCategories[c].badge),t.planCategories[c].libelle)))),
      p.instructions.length ? p.instructions.map((x,i)=>instructionPlan(d,x,i)) : h("p",{class:"req-aide"},t.aucun),
      p.instructionsTronquees && h("p",{class:"req-plan-vide texte-2"},t.planInstructionsTronquees)
    ];
  }
  function resultats(d) {
    const {jeux,messages,dureeMs}=d.bilan || {jeux:[],messages:[]};
    const panneau=d.panneau || "resultats";
    const onglet=(texte,cle)=>h("button",{type:"button",class:"onglet-res"+(panneau===cle?" actif":""),
      "aria-pressed":panneau===cle,onClick:()=>{ d.panneau=cle; d.actualiser(); },disabled:panneau===cle},texte);
    const temps=panneau==="plan" ? d.plan?.dureeMs : dureeMs;
    return [
      h("div",{class:"onglets-res"},onglet(T.resultats,"resultats"),onglet(t.messages,"messages"),onglet(t.plan,"plan"),
        d.occupe ? h("span",{class:"infos req-execution"},h("span",{class:"rotation-sql"}),t.execution+" · "+d.cible,
          h("span",{role:"timer",ref:el=>d.chrono=el},duree(d))) : h("span",{class:"infos"},temps==null?"":temps+" "+T.ms)),
      h("div",{class:"req-jeux",hidden:panneau!=="resultats"},jeux.map((j,i)=>
        h("section",{class:"req-jeu",key:i},
          h("div",{class:"req-legende"},t.jeu+" "+(i+1)+" · "+nombre(j.nombre)+" "+(j.nombre===1?T.ligne:T.lignes),
            j.partiel && h("strong",null,t.partiel),j.plafondAtteint && j.suite!=="complete" && h("strong",null,T.plafond),
            legendeSuite(d,j,i)),
          commandesSuite(d,j,i),
          h(d.contexte.Grille,{jeu:j,nombre:j.nombre,enCours:d.occupe,bilan:d.bilan,indice:i,
            reecrire:texte=>ouvrir(d.contexte,null,{texte}).catch(e=>{ d.erreur=e.message; d.actualiser(); })})))),
      h("ol",{class:"req-messages",hidden:panneau!=="messages"},messages.length ? messages.map(m=>message(d,m)) : t.aucun),
      h("div",{class:"req-plan",hidden:panneau!=="plan"},plan(d))
    ];
  }
  // F-101 : état de la suite d'un jeu plafonné, affiché dans sa légende.
  function legendeSuite(d,j,i) {
    if (j.suite==="ouverte" && d.curseur?.jeu===i)
      return h("strong",{class:"req-curseur",title:t.verrouCurseur},d.lecture?.jeu===i ? t.lectureSuite+"…" : t.curseurOuvert);
    const motif=t.motifsCurseur[j.motifSuite];
    const texte={complete:t.suiteComplete,nonFinal:t.suiteNonFinale,ecriture:t.suiteEcriture,
      fermee:t.curseurFerme+(motif ? " "+motif : "")}[j.suite];
    return texte ? h("span",{class:"req-suite-etat"},texte) : null;
  }
  // Commandes placées sous la légende du seul jeu dont le curseur est ouvert.
  function commandesSuite(d,j,i) {
    if (j.suite!=="ouverte" || d.curseur?.jeu!==i) return null;
    const bloque=d.occupe || d.operation || d.incertain || !d.contexte.disponible();
    const pas=Math.min(maximumSuite,d.pas || 1000);
    const bouton=(texte,fn,aide,classe="")=>h("button",{type:"button",class:"btn btn-petit"+classe,title:aide,disabled:bloque,onClick:fn},texte);
    return h("div",{class:"req-suite",role:"group","aria-label":t.suiteGroupe+" "+(i+1)},
      bouton(t.lireSuite,()=>lireSuite(d),t.lireSuiteAide.replace("{n}",nombre(pas))),
      bouton(t.toutLire,()=>lireSuite(d,true),t.toutLireAide),
      bouton(t.fermerCurseur,()=>fermerCurseur(d),t.fermerCurseurAide," btn-discret"),
      h("span",{class:"texte-2"},t.verrouCurseur));
  }
  function reglerPlafond(d,valeur) {
    d.plafond=valeur;
    const n=Number(valeur);
    if (!d.genere || modifie(d) || !Number.isInteger(n) || n<1 || n>100000) return;
    // Seul le SQL généré encore intact peut suivre le plafond.
    d.initial=d.initial.replace(/LIMIT \d+;$/,"LIMIT "+n+";");
    d.editeur.definir(d.initial);
  }
  function objetApi(c,objet,action,argument,accord) {
    return c.api(route+"objet",{id:c.session.id,type:objet.type,nom:objet.nom,action,argument,accord});
  }
  function dependances(r) {
    return r.dependances.length ? "\n\n"+t.dependances+"\n"+r.dependances.join("\n") : "";
  }
  async function creerVue(c,sql) {
    const nom=window.prompt(t.nomVue,"")?.trim();
    if (!nom) return;
    let version;
    while (true) {
      const r=await c.api(route+"vue",{id:c.session.id,nom,sql,version});
      if (!r.confirmer) break;
      if (!window.confirm(t.remplacerVue+" « "+nom+" » ?"+dependances(r)+"\n\n"+t.references)) return;
      version=r.version;
    }
    await c.actualiserSchema();
  }
  async function modifierObjet(c,objet,action,argument) {
    if (c.session.lectureSeule || !c.disponible()) return false;
    const {nom,type}=objet;
    const renommer=action==="renommer", supprimer=action==="supprimer";
    if (renommer) {
      argument=window.prompt(t.nomObjet,nom)?.trim();
      if (!argument || argument===nom) return false;
    }
    let accord;
    while (true) {
      const r=await objetApi(c,objet,action,argument,accord);
      if (!r.confirmer) break;
      const libelle=renommer?t.renommerObjet:supprimer?t.supprimerObjet:t.remplacerVue;
      const cible="« "+nom+" »"+(renommer?" "+t.en+" « "+argument+" »":"");
      const lignes=r.lignes==null?"":"\n"+nombre(r.lignes)+" "+(r.lignes===1?T.ligne:T.lignes);
      const suite=supprimer?(type==="table"?t.perte:type==="view"?t.perteVue:""):type==="view"?t.references:"";
      if (!window.confirm((renommer||supprimer?libelle+" ("+T[type]+")":libelle)+" "+cible+" ?"+lignes+dependances(r)+(suite?"\n\n"+suite:""))) return false;
      accord=r.accord;
    }
    if (renommer || supprimer) c.signalerObjet(objet,renommer?argument:null);
    await c.actualiserSchema();
    return true;
  }
  async function fichier(d,mode) {
    if (d.operation || d.occupe || !d.contexte.disponible()) return;
    d.operation=true;
    d.erreur="";
    d.actualiser();
    try {
      if (d.vue) {
        const sql=d.editeur.texte();
        if (await modifierObjet(d.contexte,d.vue,"modifier",sql)) {
          d.initial=sql;
          d.precedent=false;
          brouillons()?.changer(d.suivi);
        }
        return;
      }
      if (mode==="vue") return await creerVue(d.contexte,d.editeur.texte());
      const ouvrir=mode==="ouvrir";
      const chemin=mode==="enregistrer" && d.chemin || await d.contexte.choisirFichier({
        type:"sql",mode:ouvrir?"ouvrir":"enregistrer",titre:ouvrir?t.ouvrirSql:t.sous,
        chemin:d.chemin,nom:d.chemin?.split("\\").pop()||"Requête.sql"
      });
      if (!chemin) return;
      let r;
      if (ouvrir) {
        if (modifie(d) && !window.confirm(t.abandonner)) return;
        r=await appel(d,"lire-fichier",{chemin});
        // Les résultats affichés disparaissent : le curseur de leur suite aussi (F-101).
        if (d.curseur) actualiserEtat(d,await appel(d,"fermer-curseur"));
        d.editeur.definir(r.texte);
        d.editeur.aller(0);
        d.drop=null;
        d.bilan=null;
        d.plan=null;
        d.plafond="";
      } else {
        const texte=d.editeur.texte();
        r=await appel(d,"enregistrer",{chemin,texte});
        if (r.confirmer) {
          if (!window.confirm(t.remplacerFichier+" « "+r.chemin+" » ?")) return;
          r=await appel(d,"enregistrer",{chemin,texte,remplacer:true});
        }
      }
      d.initial=d.editeur.texte();
      d.precedent=false;
      d.genere=false;
      d.chemin=r.chemin;
      if (!d.renomme) d.titre=r.nom;
      d.contexte.titreDocument(d.doc,r.nom);
      brouillons()?.changer(d.suivi);
    } catch (e) { d.erreur=e.message; }
    finally { d.operation=false; d.actualiser(); }
  }

  function separateur(d) {
    const regler=n=>{ d.hauteur=Math.max(15,Math.min(85,Math.round(n))); d.actualiser(); };
    return h("div",{role:"separator",tabIndex:0,class:"req-separateur",title:t.separateur,
      "aria-label":t.separateur,"aria-orientation":"horizontal","aria-valuenow":d.hauteur,"aria-valuemin":15,"aria-valuemax":85,
      onKeyDown:e=>{
        const n={ArrowUp:d.hauteur-5,ArrowDown:d.hauteur+5,Home:15,End:85}[e.key];
        if (n!==undefined) { e.preventDefault(); regler(n); }
      },
      onPointerDown:e=>{
        if (e.button!==0) return;
        const el=e.currentTarget,zone=el.parentNode.getBoundingClientRect();
        el.setPointerCapture(e.pointerId);
        el.onpointermove=m=>regler((m.clientY-zone.top)*100/zone.height);
        el.onlostpointercapture=()=>{ el.onpointermove=null; };
      }});
  }
  function rendre({contexte,donnees:d}) {
    // Catalogue de la base pour l'autocomplétion, repris à chaque rendu.
    if (contexte?.schema?.length) d.schemaVu=contexte.schema;
    const bloque=d.occupe || d.operation || !d.contexte.disponible();
    const bouton=(texte,fn,classe="",aide=texte,disabled=bloque)=>h("button",{
      type:"button",class:"btn "+classe,title:aide,disabled:!!disabled,onClick:fn},texte);
    const lecture=d.contexte.session.lectureSeule;
    return h("section",{class:"req-fenetre"},
      h("div",{class:"req-outils req-fichiers"},
        d.vue ? bouton(t.enregistrerVue,()=>fichier(d,"modifier"),"",lecture?t.lectureSeule:t.aideVue,bloque||lecture) : [
        bouton(T.ouvrirAction,()=>fichier(d,"ouvrir"),"",t.ouvrirSql),
        bouton(T.enregistrer,()=>fichier(d,"enregistrer"),"",t.sauver),
        bouton(t.sous,()=>fichier(d,"sous")),
        bouton(t.vue,()=>fichier(d,"vue"),"",lecture?t.lectureSeule:t.vue,bloque||lecture)],
        lecture && h("span",{class:"texte-2"},t.lectureSeule),
        d.chemin && h("span",{class:"tronque",title:d.chemin},d.chemin)),
      h("div",{class:"req-outils"},
        d.vue ? bouton(t.tester,()=>executer(d),"btn-principal",t.aideVue,bloque||d.incertain) : [
        bouton(t.executer,()=>executer(d),"btn-principal",t.selection,bloque||d.incertain),
        bouton(t.executerSelection,()=>{ const {debut,fin}=d.editeur.selection(); if (fin>debut) executer(d); },"",t.selection,bloque||d.incertain||!d.selection),
        bouton(t.courante,()=>executer(d,true),"",t.sousCurseur,bloque||d.incertain)],
        bouton(t.planEstime,()=>planifier(d),"",d.vue?t.planAideVue:t.planAide,bloque||d.incertain),
        d.occupe && bouton(t.arreter,()=>arreter(d),"btn-arreter",t.arreter,false),
        d.transaction && !d.incertain && [
          bouton(t.valider,()=>executer(d,false,"COMMIT")),
          bouton(t.annuler,()=>executer(d,false,"ROLLBACK"),"btn-danger")],
        d.incertain && bouton(t.verifier,()=>verifier(d)),
        h("span",{class:"req-portee"},"F5 · "+(d.vue?t.tester:d.selection?t.fragment:t.entier)),
        h("label",null,t.plafond,h("input",{class:"saisie",type:"number",min:1,max:100000,value:d.plafond,
          placeholder:t.illimite,disabled:!!bloque,onInput:e=>reglerPlafond(d,e.currentTarget.value)}))),
      d.erreur && h("div",{role:"alert",class:"req-echec"},d.erreur),
      h("div",{class:"req-zones",style:{"--hauteur-sql":d.hauteur+"%"}},
        d.editeur.rendre(bloque),separateur(d),
        h("div",{class:"req-sortie"},d.bilan || d.plan ? resultats(d) : h("div",{class:"req-aide"},d.vue?t.aideVue:t.disposition))));
  }

  // brouillon:{fichier,titre} : texte restauré, compté comme modifié, rattaché à son fichier et
  // titré par le nom de ce fichier, sinon par l'ancien titre de l'onglet.
  async function ouvrir(contexte,objet,{limite=1000,compter=false,script,vue=false,texte,brouillon}={}) {
    if (!contexte.disponible()) return;
    const lecture=objet && !script && !vue;
    // Une table système (sqlite_master…) n’a pas de colonnes au catalogue : lecture par *.
    if (lecture && !compter && !objet.colonnes.length && objet.type!=="systeme") throw Error(objet.erreur||t.colonnes);
    await contexte.activerSession();
    if (!contexte.disponible()) return;
    let initial="";
    if (lecture) {
      const projection=compter?"count(*)":objet.colonnes.length?objet.colonnes.map(c=>citer(c.nom)).join(", "):"*";
      initial="SELECT "+projection+'\nFROM "main".'+citer(objet.nom)+(limite && !compter?"\nLIMIT "+limite:"")+";";
    } else if (script || vue) {
      const r=await objetApi(contexte,objet,vue?"definition":"script",script);
      initial=r.sql.replace(/\r\n?/g,"\n");
    } else if (texte!=null) initial=String(texte).replace(/\r\n?/g,"\n");
    const id=contexte.session.id;
    const onglet=await contexte.api(route+"ouvrir",{id});
    const identifiants={id,onglet:onglet.id};
    if (!contexte.disponible() || !contexte.estActive()) {
      await contexte.api(route+"fermer",identifiants);
      return;
    }
    const fichierBrouillon=brouillon?.fichier || undefined;
    const titre=vue?T.view+" · "+objet.nom:fichierBrouillon?fichierBrouillon.split("\\").pop():
      brouillon?.titre || t.titre+" "+(++numero)+" · "+onglet.nom;
    const d={contexte,actualiser:contexte.actualiserDocument,identifiants,titre,initial:brouillon?"":initial,plafond:"",
      drop:script==="DROP"?{nom:objet.nom,type:objet.type,sql:initial}:null,chemin:fichierBrouillon,
      vue:vue?objet:null,genere:!!(lecture && limite && !compter),hauteur:40};
    d.suivi={cle:cleAleatoire(),api:contexte.api,texte:()=>d.editeur.texte(),modifie:()=>modifie(d),
      base:()=>d.contexte.session.chemin,lectureSeule:()=>!!d.contexte.session.lectureSeule,
      titre:()=>d.titre,fichier:()=>d.chemin||""};
    d.editeur=creerEditeur(initial,()=>{
      // Ne pas reconstruire l’explorateur et les grilles à chaque frappe.
      const changement=modifie(d);
      if (changement!==d.precedent || d.erreur) {
        d.precedent=changement;
        d.erreur="";
        d.actualiser();
      }
      brouillons()?.changer(d.suivi);
    },{libelle:t.editeur,aide:t.aide,catalogue:()=>d.schemaVu||d.contexte.schema||[],selection:({debut,fin})=>{
      const active=fin>debut;
      if (active!==d.selection) { d.selection=active; d.actualiser(); }
    }});
    d.doc=contexte.ouvrirDocument("sql",{id:onglet.id,titre,donnees:d,objet:objet??null});
    d.editeur.aller(0);
    if (lecture) await executer(d);
    // Texte restauré : son nouveau brouillon est écrit tout de suite ; la promesse dit s'il l'est.
    if (brouillon) return brouillons()?.changer(d.suivi,true);
  }
  // ---------------------------------------------------------------- Historique
  // Le serveur note chaque exécution de la fenêtre SQL ; ce document la relit et la filtre.
  const historiques=new Map();
  const affichage=300;
  const dateLocale=iso=>{ const x=new Date(iso); return isNaN(x) ? String(iso) : x.toLocaleString("fr-FR",{dateStyle:"short",timeStyle:"medium"}); };
  async function chargerHistorique(x) {
    x.chargement=true;
    x.actualiser();
    try {
      const r=await x.contexte.api("modules/historique?n=5000");
      Object.assign(x,{entrees:r.entrees||[],actif:r.actif,fichier:r.fichier,maximum:r.maximum,alerte:r.erreur||"",erreur:""});
    } catch (e) { x.erreur=e.message; }
    finally { x.chargement=false; x.actualiser(); }
  }
  function rafraichirHistoriques() {
    for (const x of historiques.values()) if (!x.chargement) chargerHistorique(x);
  }
  function ouvrirHistorique(contexte) {
    const cle=contexte.session.id;
    let x=historiques.get(cle);
    if (!x) {
      x={contexte,actualiser:contexte.actualiserDocument,filtre:"",toutes:false,entrees:[],chargement:false,erreur:"",cle};
      historiques.set(cle,x);
    }
    contexte.ouvrirDocument("historique",{id:"historique",titre:t.historique,donnees:x});
    return chargerHistorique(x);
  }
  async function viderHistorique(x) {
    if (!window.confirm(t.viderConfirmer)) return;
    try { await x.contexte.api("modules/historique/vider",{}); }
    catch (e) { x.erreur=e.message; }
    await chargerHistorique(x);
  }
  function rendreHistorique({contexte,donnees:x}) {
    const motif=x.filtre.trim().toLowerCase();
    const chemin=contexte.session?.chemin;
    const retenues=x.entrees.filter(e=>(x.toutes || !chemin || e.base===chemin) && (!motif || String(e.sql).toLowerCase().includes(motif)));
    const reprendre=e=>ouvrir(contexte,null,{texte:e.sql}).catch(err=>{ x.erreur=err.message; x.actualiser(); });
    const bouton=(texte,fn,aide=texte,disabled=false)=>h("button",{type:"button",class:"btn",title:aide,disabled,onClick:fn},texte);
    return h("section",{class:"hist-fenetre"},
      h("div",{class:"req-outils"},
        h("input",{class:"saisie hist-filtre",type:"search",placeholder:t.filtrerHistorique,"aria-label":t.filtrerHistorique,
          value:x.filtre,onInput:e=>{ x.filtre=e.currentTarget.value; x.actualiser(); }}),
        h("label",{class:"hist-toutes"},h("input",{type:"checkbox",checked:x.toutes,
          onChange:e=>{ x.toutes=e.currentTarget.checked; x.actualiser(); }}),t.toutesBases),
        bouton(T.actualiser,()=>chargerHistorique(x),T.actualiser,x.chargement),
        bouton(t.vider,()=>viderHistorique(x),t.vider,x.chargement || !x.entrees.length || x.actif===false)),
      x.erreur && h("div",{role:"alert",class:"req-echec"},x.erreur),
      x.alerte && h("div",{role:"status",class:"req-echec"},t.historiqueEchec+" "+x.alerte),
      h("p",{class:"hist-resume texte-2"},
        x.actif===false ? t.historiqueInactif :
        x.chargement && !x.entrees.length ? T.chargement :
        [retenues.length.toLocaleString("fr-FR")+" "+(retenues.length>1?t.requetes:t.requeteUne),
          retenues.length>affichage ? " · "+t.premieres.replace("{n}",affichage) : "",
          x.fichier ? h("span",{class:"hist-fichier",title:x.fichier}," · "+x.fichier) : ""]),
      h("div",{class:"hist-liste"},
        !retenues.length && x.actif!==false && !x.chargement ? h("p",{class:"hist-vide texte-2"},t.aucunHistorique) :
        retenues.slice(0,affichage).map(e=>h("article",{class:"hist-entree"+(e.erreur?" hist-erreur":""),
            onDblClick:()=>reprendre(e)},
          h("div",{class:"hist-tete"},
            h("span",{class:"hist-date"},dateLocale(e.date)),
            h("span",{class:"hist-base tronque",title:e.base},String(e.base||"").split(/[\\/]/).pop()),
            h("span",null,nombre(e.dureeMs)+" ms"),
            e.erreur ? h("span",{class:"hist-message",title:e.erreur},e.erreur) :
              h("span",null,nombre(e.lignes)+" "+(e.lignes>1?t.lignesLues:t.ligneLue)),
            e.tronque && h("span",{class:"hist-message"},t.tronque),
            h("span",{class:"hist-actions"},
              bouton(t.rouvrir,()=>reprendre(e),t.rouvrirAide,!contexte.disponible?.()),
              bouton(t.copier,()=>navigator.clipboard.writeText(e.sql)))),
          EditeurSQL.extrait(String(e.sql).split("\n").slice(0,6).join("\n")+(String(e.sql).split("\n").length>6?"\n…":""))))));
  }
  const nouvelle={libelle:t.nouvelle,icone:"requete",desactive:c=>!c.disponible(),
    raccourci:e=>e.ctrlKey && !e.repeat && !e.shiftKey && (e.key.toLowerCase()==="n" || e.code==="KeyN"),executer:c=>ouvrir(c)};
  const premieres={libelle:T.premier,icone:"executer",premieresLignes:true,
    desactive:c=>!c.disponible() || !(c.objet||c.schema.length),executer:c=>ouvrir(c,c.objet||c.schema[0])};
  const cible=c=>!c.colonne && ["table","view"].includes(c.objet?.type);
  const ecriture=c=>c.session.lectureSeule || !c.disponible();
  const scripts=["CREATE","SELECT","INSERT","UPDATE","DELETE","DROP"].map((script,ordre)=>({
    libelle:script,icone:"script",ordre,visible:c=>c.objet.type==="table" || ["CREATE","SELECT","DROP"].includes(script),
    executer:c=>ouvrir(c,c.objet,{script})
  }));
  // Index et déclencheurs de l’explorateur, tables système, colonnes.
  const annexe=c=>!c.colonne && ["index","trigger"].includes(c.objet?.type);
  const systeme=c=>!c.colonne && c.objet?.type==="systeme";
  const scriptsAnnexe=["CREATE","DROP"].map((script,ordre)=>({libelle:script,icone:"script",ordre,
    executer:c=>ouvrir(c,c.objet,{script})}));
  PSModules.enregistrer("requete",{
    barreOutils:[nouvelle,{...premieres,visible:c=>!!c.session},
      {libelle:t.historique,icone:"historique",visible:c=>!!c.session,desactive:c=>!c.disponible(),executer:c=>ouvrirHistorique(c)}],
    menuContextuel:[
      {...nouvelle,groupe:10,ordre:10,visible:c=>!!c.session && !c.objet},
      {...premieres,premieresLignes:false,groupe:10,ordre:10,visible:cible,libelle:t.deuxCents,executer:c=>ouvrir(c,c.objet,{limite:200})},
      {...premieres,groupe:10,ordre:20,visible:cible},
      {...premieres,premieresLignes:false,groupe:10,ordre:30,visible:cible,libelle:t.toutes,executer:c=>ouvrir(c,c.objet,{limite:null})},
      {groupe:10,ordre:40,visible:cible,libelle:t.compter,icone:"grille",executer:c=>ouvrir(c,c.objet,{compter:true})},
      {groupe:20,ordre:10,libelle:t.modifierVue,icone:"vue",visible:c=>cible(c) && c.objet.type==="view",
        executer:c=>ouvrir(c,c.objet,{vue:true})},
      {groupe:30,ordre:10,visible:cible,libelle:t.scripts,icone:"script",sousMenu:scripts},
      {groupe:50,ordre:10,visible:cible,libelle:T.renommer,icone:"modifier",desactive:ecriture,executer:c=>modifierObjet(c,c.objet,"renommer")},
      {groupe:50,ordre:20,visible:cible,libelle:t.supprimer,icone:"supprimer",desactive:ecriture,executer:c=>modifierObjet(c,c.objet,"supprimer")},
      {groupe:60,ordre:10,visible:cible,libelle:T.actualiser,icone:"actualiser",executer:c=>c.actualiserSchema()},
      {...premieres,premieresLignes:false,groupe:10,ordre:10,visible:systeme,libelle:t.deuxCents,executer:c=>ouvrir(c,c.objet,{limite:200})},
      {...premieres,groupe:10,ordre:20,visible:systeme},
      {...premieres,premieresLignes:false,groupe:10,ordre:30,visible:systeme,libelle:t.toutes,executer:c=>ouvrir(c,c.objet,{limite:null})},
      {groupe:10,ordre:40,visible:systeme,libelle:t.compter,icone:"grille",executer:c=>ouvrir(c,c.objet,{compter:true})},
      {groupe:30,ordre:10,visible:annexe,libelle:t.scripts,icone:"script",sousMenu:scriptsAnnexe},
      {groupe:50,ordre:20,visible:annexe,libelle:t.supprimer,icone:"supprimer",desactive:ecriture,executer:c=>modifierObjet(c,c.objet,"supprimer")},
      {groupe:60,ordre:10,visible:c=>annexe(c) || systeme(c),libelle:T.actualiser,icone:"actualiser",executer:c=>c.actualiserSchema()},
      {groupe:10,ordre:10,visible:c=>!!c.colonne,libelle:t.copierNom,icone:"copier",
        executer:c=>navigator.clipboard.writeText(c.colonne.nom)}],
    reglages:[{groupe:t.titreReglages,libelle:t.reglageDestructions,valeur:confirmationActive,changer:reglerConfirmation}],
    // Pour les autres modules : reprendre un texte dans une nouvelle fenêtre SQL de la base du contexte.
    services:{ouvrirTexte:(contexte,texte,{brouillon}={})=>ouvrir(contexte,null,{texte,brouillon})},
    onglets:{sql:{titre:t.titre,icone:"requete",rendre,etat,clavier,avantFermeture,
      renommer:(d,titre)=>{ d.renomme=true; d.titre=titre; },
      liberer:d=>{ clearTimeout(d.minuterieCurseur); d.curseur=null; brouillons()?.oublier(d.suivi.cle); return appel(d,"fermer"); },depart},
      historique:{titre:t.historique,icone:"historique",rendre:rendreHistorique,liberer:x=>{ historiques.delete(x.cle); }}}
  });
}
