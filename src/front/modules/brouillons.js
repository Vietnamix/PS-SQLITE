"use strict";
// Brouillons des fenêtres SQL (F-093). La fenêtre SQL signale chaque changement par le service
// changer(suivi) ; ce module écrit le texte des onglets modifiés sur le serveur, deux secondes
// après la dernière frappe, et propose au chargement suivant ceux d'une page fermée ou d'un
// serveur arrêté. Sans ce module, la fenêtre SQL fonctionne à l'identique.
{
  const t=PSModules.textes("brouillons");
  const route="modules/brouillons";
  const DELAI=2000, PRESENCE=30000, MAXIMUM=1000000, KEEPALIVE=60000;
  const hexa=n=>Array.from(crypto.getRandomValues(new Uint8Array(n)),b=>b.toString(16).padStart(2,"0")).join("");
  // Identifiant de la page, tiré à chaque chargement : tant qu'elle signale sa présence, le
  // serveur ne propose ses brouillons à aucune autre page.
  const page=hexa(16);
  const encodeur=new TextEncoder();
  const octets=texte=>encodeur.encode(texte).length;
  const onglets=new Map();
  let inactif=false, minuteriePresence=null, ecoute=false, api=null;

  // ---------------------------------------------------------------- Écriture des brouillons
  // Contenu que le serveur doit garder pour l'onglet, ou null : onglet intact, vide, oublié,
  // ou texte trop long (corps JSON de plus de 1 000 000 d'octets).
  function voulu(e) {
    const s=e.suivi;
    if (!s || !s.modifie()) return null;
    const texte=String(s.texte());
    if (!texte.trim()) return null;
    const contenu={base:String(s.base()??""),lectureSeule:!!s.lectureSeule(),
      titre:String(s.titre()??""),fichier:String(s.fichier()??""),texte};
    const corps={page,cle:e.cle,numero:e.numero+1,...contenu};
    return octets(JSON.stringify(corps))>MAXIMUM ? null : {contenu,corps};
  }
  const pareil=(a,b)=>!!a && !!b && a.base===b.base && a.lectureSeule===b.lectureSeule &&
    a.titre===b.titre && a.fichier===b.fichier && a.texte===b.texte;
  // Le serveur a déjà ce qu'il faut, sans doute possible (aucune requête perdue ni en cours).
  const accorde=(e,v)=>!e.doute && (v ? pareil(v.contenu,e.serveur) : e.serveur===null);

  async function synchroniser(e) {
    let v;
    try { v=voulu(e); } catch { return false; }
    if (accorde(e,v)) return true;
    // Le numéro, croissant par onglet, laisse le serveur écarter une opération dépassée.
    e.numero++;
    e.doute=true;
    actualiserPresence();
    try {
      if (v) await e.api(route+"/ecrire",v.corps);
      else await e.api(route+"/supprimer",{page,cle:e.cle,numero:e.numero});
      e.serveur=v ? v.contenu : null;
      e.doute=false;
      return true;
    } catch {
      // Erreur réseau ou serveur : nouvel essai au changement suivant.
      return false;
    } finally { actualiserPresence(); }
  }
  // Les opérations d'un même onglet passent l'une après l'autre ; chacune relit le texte du
  // moment, si bien qu'une file chargée se résume à la dernière version.
  function planifier(e) {
    const resultat=e.chaine.then(()=>synchroniser(e));
    e.chaine=resultat;
    return resultat;
  }
  function etat(suivi) {
    let e=onglets.get(suivi.cle);
    if (!e) {
      e={cle:suivi.cle,suivi,api:suivi.api,minuterie:null,chaine:Promise.resolve(true),numero:0,serveur:null,doute:false};
      onglets.set(suivi.cle,e);
    }
    e.suivi=suivi;
    e.api=suivi.api;
    return e;
  }
  // suivi : {cle, api, texte(), modifie(), base(), lectureSeule(), titre(), fichier()}.
  function changer(suivi,immediat=false) {
    if (inactif || !suivi?.cle) return immediat ? Promise.resolve(true) : undefined;
    ecouter();
    const e=etat(suivi);
    clearTimeout(e.minuterie);
    e.minuterie=null;
    if (immediat) return planifier(e);
    e.minuterie=setTimeout(()=>{ e.minuterie=null; planifier(e); },DELAI);
  }
  // L'onglet ferme ou abandonne son texte : son brouillon est supprimé. Ne lève jamais d'erreur.
  function oublier(cle) {
    const e=onglets.get(cle);
    if (!e) return Promise.resolve(true);
    clearTimeout(e.minuterie);
    e.minuterie=null;
    e.suivi=null;
    return planifier(e);
  }

  // ---------------------------------------------------------------- Présence et départ
  function actualiserPresence() {
    const besoin=[...onglets.values()].some(e=>e.doute || e.serveur!==null);
    if (besoin && !minuteriePresence) minuteriePresence=setInterval(signaler,PRESENCE);
    else if (!besoin && minuteriePresence) { clearInterval(minuteriePresence); minuteriePresence=null; }
  }
  function signaler() {
    const appel=api || [...onglets.values()].find(e=>e.api)?.api;
    appel?.(route+"/presence",{page}).catch(()=>{});
  }
  function envoyer(action,corps) {
    try {
      fetch("/api/"+route+"/"+action,{method:"POST",keepalive:true,
        headers:{"Content-Type":"application/json"},body:corps}).catch(()=>{});
    } catch { /* Quota keepalive dépassé : le dernier brouillon écrit reste en place. */ }
  }
  // Départ définitif de la page : derniers changements, puis fin de la présence. Le navigateur
  // limite à 64 Kio l'ensemble des envois keepalive en cours ; ceux de la page restent sous
  // 60 000 octets, après les fermetures de connexions envoyées par la fenêtre SQL.
  function partir(evenement) {
    if (evenement?.persisted || inactif || !onglets.size) return;
    const depart=JSON.stringify({page});
    let reste=KEEPALIVE-octets(depart);
    for (const e of onglets.values()) {
      clearTimeout(e.minuterie);
      e.minuterie=null;
      let v;
      try { v=voulu(e); } catch { continue; }
      if (accorde(e,v)) continue;
      const corps=JSON.stringify(v ? {...v.corps,numero:e.numero+1} : {page,cle:e.cle,numero:e.numero+1});
      const taille=octets(corps);
      if (taille>=reste) continue;
      reste-=taille;
      e.numero++;
      envoyer(v ? "ecrire" : "supprimer",corps);
    }
    envoyer("depart",depart);
  }
  function ecouter() {
    if (ecoute) return;
    ecoute=true;
    window.addEventListener?.("pagehide",partir);
    // Au retour d'arrière-plan ou du cache de navigation, la présence reprend sans attendre.
    window.addEventListener?.("pageshow",e=>{ if (e.persisted && minuteriePresence) signaler(); });
    document.addEventListener?.("visibilitychange",()=>{
      if (document.visibilityState==="visible" && minuteriePresence) signaler();
    });
  }

  // ---------------------------------------------------------------- Récupération
  const service=id=>PSModules.modules().find(([m])=>m===id)?.[1].services;
  const nom=chemin=>String(chemin).split(/[\\/]/).pop();
  function dateLocale(iso) {
    const d=new Date(iso);
    return isNaN(d) ? String(iso??"") : d.toLocaleString("fr-FR",{dateStyle:"short",timeStyle:"medium"});
  }
  function lire(brut) {
    const b={id:String(brut?.id??""),date:brut?.date,contenu:null,occupe:false,restaure:false,fini:false,erreur:"",info:""};
    try {
      const c=JSON.parse(brut.contenu);
      if (typeof c?.base!=="string" || !c.base || typeof c.texte!=="string" || !c.texte) throw Error();
      b.contenu={base:c.base,lectureSeule:c.lectureSeule===true,texte:c.texte,
        titre:typeof c.titre==="string" ? c.titre : "",fichier:typeof c.fichier==="string" ? c.fichier : ""};
    } catch { /* Contenu illisible : signalé, il peut seulement être ignoré. */ }
    return b;
  }
  async function demarrer(c) {
    api=c.api;
    ecouter();
    let r;
    // Liste illisible (dossier inaccessible, serveur injoignable) : l'alerte commune le dit, les
    // brouillons restent sur le disque et les onglets continuent d'écrire les leurs.
    try { r=await c.api(route+"?page="+page); }
    catch (e) { throw Error(t.lectureImpossible+" "+(e?.message || e)); }
    if (r?.actif===false) {
      // -SansHistorique : aucun brouillon n'est écrit, inutile de les envoyer.
      inactif=true;
      for (const e of onglets.values()) { clearTimeout(e.minuterie); e.minuterie=null; }
      return;
    }
    const liste=Array.isArray(r?.brouillons) ? r.brouillons.map(lire) : [];
    if (!liste.length) return;
    const x={liste,contexte:c,actualiser:c.actualiserDocument,occupe:false};
    c.ouvrirDocument("recuperation",{id:"recuperation",titre:t.titre,donnees:x,associerSession:false});
  }
  // Restaurer : ouvrir la base, reprendre le texte dans une fenêtre SQL, attendre l'écriture de
  // son nouveau brouillon, puis seulement retirer l'ancien. Après un échec, l'ancien reste.
  async function restaurer(x,b) {
    if (b.occupe || b.fini || b.restaure || !b.contenu) return false;
    b.occupe=true;
    b.erreur=b.info="";
    x.actualiser();
    try {
      const fenetre=service("requete");
      if (!fenetre?.ouvrirTexte) throw Error(t.sansFenetre);
      const {base,lectureSeule,texte,fichier,titre}=b.contenu;
      let c;
      try { c=await x.contexte.ouvrirBase(base,lectureSeule,"requete"); }
      catch (e) { throw Error(t.baseNonOuverte+" "+(e?.message || e)); }
      const ecrit=await fenetre.ouvrirTexte(c,texte,{brouillon:{fichier,titre}});
      if (ecrit===false) { b.restaure=true; throw Error(t.nonEcrit); }
      if (ecrit!==true) throw Error(t.nonOuvert);
      b.restaure=true;
      try { await x.contexte.api(route+"/retirer",{id:b.id}); }
      catch (e) { throw Error(t.nonRetire+" "+e.message); }
      b.fini=true;
      return true;
    } catch (e) {
      b.erreur=e.message;
      return false;
    } finally {
      b.occupe=false;
      x.actualiser();
    }
  }
  async function ignorer(x,b) {
    if (b.occupe || b.fini) return false;
    b.occupe=true;
    b.erreur=b.info="";
    x.actualiser();
    try {
      await x.contexte.api(route+"/retirer",{id:b.id});
      b.fini=true;
      return true;
    } catch (e) {
      b.erreur=e.message;
      return false;
    } finally {
      b.occupe=false;
      x.actualiser();
    }
  }
  async function copier(x,b) {
    b.erreur=b.info="";
    try {
      await navigator.clipboard.writeText(b.contenu.texte);
      b.info=t.copie;
    } catch { b.erreur=t.copieRefusee; }
    x.actualiser();
  }
  async function tous(x,action) {
    if (x.occupe) return;
    x.occupe=true;
    x.actualiser();
    try { for (const b of x.liste.filter(b=>!b.fini)) await action(x,b); }
    finally {
      x.occupe=false;
      x.actualiser();
    }
  }
  function toutIgnorer(x) {
    const n=x.liste.filter(b=>!b.fini).length;
    if (!n || x.occupe || !window.confirm(n===1 ? t.toutIgnorerUn : t.toutIgnorerConfirmer.replace("{n}",n))) return;
    return tous(x,ignorer);
  }

  function extrait(texte) {
    const lignes=texte.split("\n");
    return EditeurSQL.extrait(lignes.slice(0,6).join("\n")+(lignes.length>6 ? "\n…" : ""));
  }
  // Pendant une restauration ou un retrait, les autres commandes attendent.
  function carte(h,x,b,bloque) {
    const k=b.contenu;
    const bouton=(texte,fn,aide=texte,classe="")=>h("button",{type:"button",class:"btn "+classe,title:aide,disabled:bloque,onClick:fn},texte);
    return h("article",{class:"brl-carte"+(k ? "" : " brl-illisible"),key:b.id,"aria-busy":b.occupe},
      h("div",{class:"brl-tete"},
        h("strong",{class:"brl-titre tronque",title:k ? k.titre || t.sansTitre : t.illisible},k ? k.titre || t.sansTitre : t.illisible),
        k && h("span",{class:"brl-base tronque",title:k.base},nom(k.base)+(k.lectureSeule ? " · "+t.lectureSeule : "")),
        h("span",{class:"brl-date"},dateLocale(b.date)),
        k?.fichier && h("span",{class:"brl-fichier tronque",title:k.fichier},t.fichier+" "+nom(k.fichier)),
        h("span",{class:"brl-boutons"},
          k && !b.restaure && bouton(t.restaurer,()=>restaurer(x,b),t.aideRestaurer,"btn-principal"),
          k && bouton(t.copier,()=>copier(x,b)),
          bouton(t.ignorer,()=>ignorer(x,b),t.aideIgnorer))),
      k ? extrait(k.texte) : h("p",{class:"texte-2"},t.illisibleAide),
      b.restaure && !b.erreur && h("p",{class:"brl-info",role:"status"},t.restaure),
      b.info && h("p",{class:"brl-info",role:"status"},b.info),
      b.erreur && h("p",{class:"brl-erreur",role:"alert"},b.erreur));
  }
  function rendre({contexte:c,donnees:x}) {
    const {h}=c;
    x.contexte=c;
    const restants=x.liste.filter(b=>!b.fini);
    const occupe=x.occupe || restants.some(b=>b.occupe);
    return h("section",{class:"brl-fenetre"},
      h("header",{class:"brl-entete"},
        h("h2",null,t.titre),
        h("p",{class:"texte-2"},t.intro),
        restants.length>0 && h("div",{class:"brl-actions"},
          h("button",{type:"button",class:"btn btn-principal",disabled:occupe || !restants.some(b=>b.contenu && !b.restaure),
            onClick:()=>tous(x,restaurer)},t.toutRestaurer),
          h("button",{type:"button",class:"btn",disabled:occupe,onClick:()=>toutIgnorer(x)},t.toutIgnorer))),
      restants.length ? h("div",{class:"brl-liste"},restants.map(b=>carte(h,x,b,occupe))) :
        h("p",{class:"brl-vide texte-2",role:"status"},t.aucun));
  }

  PSModules.enregistrer("brouillons",{
    demarrer,
    services:{changer,oublier},
    onglets:{recuperation:{titre:t.titre,icone:"historique",rendre}}
  });
}
