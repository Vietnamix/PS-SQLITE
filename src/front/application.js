"use strict";
const racine = document.getElementById("racine");
const {h, render} = preact;
const html = htm.bind(h);
const format = n => Number(n).toLocaleString("fr-FR");
let cap, sessions=[], active, schema=[], selection, erreur, attente=false;
let activationSession=0, prochaineLectureSchema=0, derniereLectureSchema=0;
let ouverture=false;
let documents=[], documentActif=null, prochainDocument=0, menu=null;
let dossier, chemin="", nouveau="", ro=false, recents=[];
let choixFichier=null;
const derniersDossiers=new Map();
try {
  const liste = JSON.parse(localStorage.getItem("psql.recents"));
  if (Array.isArray(liste)) recents = liste.filter(p => typeof p === "string").slice(0,10);
} catch {}
function memoriser(liste) {
  recents = liste;
  try { localStorage.setItem("psql.recents",JSON.stringify(recents)); } catch {}
}

async function lireFlux(rep,recevoir) {
  const lecteur=rep.body.getReader(), decodeur=new TextDecoder();
  let reste="",bilan;
  try {
    while (true) {
      const {value,done}=await lecteur.read();
      reste+=decodeur.decode(value,{stream:!done});
      const lignes=reste.split("\n");
      reste=lignes.pop();
      for (const ligne of lignes) {
        const paquet=JSON.parse(ligne);
        if (paquet.messages) bilan=paquet;
        else recevoir(paquet);
      }
      if (done) break;
    }
    if (!bilan || reste.trim()) throw Error(T.inaccessible);
    return bilan;
  } finally { lecteur.cancel().catch(()=>{}); }
}
async function api(route, objet, binaire=false, recevoir) {
  let rep, contenu;
  try {
    rep = await fetch("/api/"+route, objet !== undefined ? {
      method:"POST",
      headers:{"Content-Type":binaire ? "application/octet-stream" : "application/json"},
      body:binaire ? objet : JSON.stringify(objet)
    } : undefined);
    if (rep.ok && recevoir && rep.headers?.get("content-type")?.includes("application/x-ndjson"))
      return await lireFlux(rep,recevoir);
    contenu = await rep.json();
  } catch { throw Error(T.inaccessible); }
  if (!rep.ok) {
    const prefixe=contenu.code ? T.sqlite+" "+contenu.code+" · " : "";
    throw Error(prefixe+(contenu.erreur || T.erreur));
  }
  return contenu;
}
function action(fn) {
  return async e => {
    try { erreur=""; await fn(e); }
    catch (ex) { erreur=ex.message; attente=false; rendre(); }
  };
}

const div = (classe,...enfants) => h("div",{class:classe},...enfants);
// Seuls les noms constants des icônes de la maquette passent par son injecteur.
const ic = nom => html`<span class="picto" data-nom=${nom} aria-hidden="true" />`;
const btn = (nom,texte,fn,classe="btn-discret",bloque=false) =>
  h("button",{class:"btn "+classe,title:texte,"aria-label":texte,onClick:action(fn),disabled:bloque},
    ic(nom),classe.includes("btn-icone") ? null : texte);
const titre = (icone,texte) => html`<div class="carte-entete">${ic(icone)}<h3>${texte}</h3></div>`;
const mode = s => s.lectureSeule ? T.ro : T.rw;
const compte = n => format(n)+" "+(n===1 ? T.ligne : T.lignes);
const joindre = nom => (dossier?.chemin||cap.dossier).replace(/[\\/]?$/,"\\")+nom;

function ouvrirDocument(module, type, options, session) {
  const definition=PSModules.modules().find(([id])=>id===module)?.[1].onglets?.[type];
  if (!definition) throw Error(T.ongletInconnu);
  const cle=options.id ?? type;
  let doc=documents.find(d=>d.module===module && d.type===type && d.cle===cle && !d.avis && d.session?.id===session?.id);
  if (!doc) {
    doc={module,type,cle,session,definition,objet:options.objet,id:++prochainDocument,titre:options.titre ?? definition.titre,donnees:options.donnees};
    documents.push(doc);
  }
  documentActif=doc.id;
  rendre();
  montrerOnglet(doc.id);
  return doc.id;
}
function etatDocument(doc) {
  return doc?.definition.etat?.(doc.donnees) || {};
}
let fermeture=false, arrete=false;
async function signalerPresence() {
  if (arrete) return;
  try { await api("presence",{}); }
  catch { /* La prochaine échéance réessaiera après une coupure. */ }
}
const minuteriePresence=window.setInterval(signalerPresence,30000);
// En arrière-plan, le navigateur peut retarder ou suspendre les minuteries.
document.addEventListener("visibilitychange",signalerPresence);
window.addEventListener?.("pageshow",e=>{ if (e.persisted) signalerPresence(); });

async function fermerDocuments(liste,quitter=false) {
  if (fermeture) return false;
  fermeture=true;
  rendre();
  try {
    const confirmations=[];
    for (const d of liste) {
      if (!d.definition.avantFermeture) continue;
      const decision=await d.definition.avantFermeture(d.donnees);
      if (!decision) return false;
      if (typeof decision==="function") confirmations.push(decision);
    }
    // Une annulation sur le dernier document préserve aussi les premiers.
    for (const confirmer of confirmations) await confirmer();
    if (quitter) {
      // Préserver les connexions et le texte des documents en cas de refus.
      await api("arret",{});
      arrete=true;
      window.clearInterval(minuteriePresence);
      documents=[];
      sessions=[];
      active=null;
      return true;
    }
    for (const d of liste) {
      if (d.definition.liberer) await d.definition.liberer(d.donnees);
      retirerDocument(d.id);
    }
    return true;
  } finally { fermeture=false; rendre(); }
}
function fermerDocument(id) {
  const d=documents.find(d=>d.id===id);
  if (!d || fermeture) return;
  if (d.definition.avantFermeture || d.definition.liberer) return fermerDocuments([d]);
  retirerDocument(id);
  rendre();
}
function retirerDocument(id) {
  const index=documents.findIndex(d=>d.id===id);
  if (index<0) return;
  documents.splice(index,1);
  if (documentActif===id) {
    const voisin=documents[index] || documents[index-1];
    documentActif=voisin?.session && voisin.session!==active ? null : voisin?.id ?? null;
  }
}
function contexteModule(module, cible={session:active}, doc, depuisMenu=false) {
  const {session}=cible;
  const id=session?.id;
  return {capacites:cap,schema:session?.id===active?.id ? schema : [],...cible,
    h,html,Grille,api,choisirFichier,actualiserDocument:rendre,
    signalerObjet:(objet,nouveau)=>{
      for (const d of documents) {
        if (d.session?.id!==id || d.objet?.nom!==objet.nom || d.objet.type!==objet.type) continue;
        d.avis=(nouveau?T.objetRenomme:T.objetSupprime)+" « "+objet.nom+" »"+(nouveau?" → « "+nouveau+" »":"")+". "+T.verifierObjet;
      }
      rendre();
    },
    titreDocument:(id,titre)=>{
      const cible=documents.find(d=>d.id===id && d.module===module);
      if (cible && !cible.renomme) { cible.titre=titre; rendre(); }
    },
    activerSession:async()=>{ if (active!==session) await choisir(session); },
    estActive:()=>active===session,
    disponible:()=>!fermeture && !attente && sessions.includes(session),
    textes:PSModules.textes(module),
    actualiserSchema: async () => {
      if (id==null || id!==active?.id) return;
      const activation=activationSession;
      const lecture=++prochaineLectureSchema;
      let nouveauSchema, erreurLecture;
      try { nouveauSchema=await api("schema?id="+encodeURIComponent(id)); }
      catch (ex) { erreurLecture=ex; }
      if (id!==active?.id || activation!==activationSession) return;
      if (lecture<derniereLectureSchema) return schema;
      if (erreurLecture) throw erreurLecture;
      derniereLectureSchema=lecture;
      schema=nouveauSchema;
      if (selection) selection=schema.find(o=>o.nom===selection.nom && o.type===selection.type) ?? null;
      rendre();
      return schema;
    },
    televerser: (fichier,id=session?.id)=>api("televerser?id="+encodeURIComponent(id || ""),fichier,true),
    ouvrirDocument: (type,options={})=>ouvrirDocument(module,type,{objet:depuisMenu?cible.objet:null,...options},options.associerSession===false ? null : session),
    fermerDocument: (id=doc?.id)=>fermerDocument(id)
  };
}
function actionsModules(emplacement,cible) {
  return PSModules.modules().flatMap(([module,definition])=>{
    const contexte=contexteModule(module,cible,null,emplacement==="menuContextuel");
    return (definition[emplacement] || []).filter(a=>!a.visible || a.visible(contexte))
      .map(a=>({a,contexte}));
  });
}
function trierMenu(actions) {
  return actions.sort(({a},{a:b})=>(a.groupe??100)-(b.groupe??100) ||
    (a.ordre??0)-(b.ordre??0) || a.libelle.localeCompare(b.libelle,"fr"));
}
function ouvrirMenu(e,cible) {
  afficherMenu(e,trierMenu(actionsModules("menuContextuel",cible)));
}
function placerMenu(element,x,y) {
  element.style.left=Math.max(0,Math.min(x,innerWidth-element.offsetWidth))+"px";
  element.style.top=Math.max(0,Math.min(y,innerHeight-element.offsetHeight))+"px";
}
function boutonsMenu(element) {
  return [...element.querySelectorAll("button")].filter(b=>!b.disabled);
}
function afficherMenu(e,actions) {
  if (!actions.length) return;
  e.preventDefault();
  const ancre=e.currentTarget, limites=ancre.getBoundingClientRect();
  menu={actions,ancre};
  rendre();
  const element=document.getElementById("menu-modules");
  placerMenu(element,e.clientX || limites.left,e.clientY || limites.bottom);
  boutonsMenu(element)[0]?.focus();
}
function sousMenu(item,bouton,focus) {
  if (menu.parent!==bouton) {
    menu.declencheur=item;
    menu.parent=bouton;
    menu.enfants=trierMenu(item.a.sousMenu.filter(a=>!a.visible || a.visible(item.contexte))
      .map(a=>({a,contexte:item.contexte})));
    rendre();
  }
  const enfant=document.getElementById("sous-menu-modules");
  const rect=bouton.getBoundingClientRect();
  placerMenu(enfant,rect.right+enfant.offsetWidth<=innerWidth ? rect.right : rect.left-enfant.offsetWidth,rect.top);
  if (focus) boutonsMenu(enfant)[0]?.focus();
}
function replierMenu(focus) {
  if (!menu.parent) return;
  const parent=menu.parent;
  menu.parent=menu.enfants=menu.declencheur=null;
  rendre();
  if (focus) parent.focus();
}
function rendreMenu(actions,enfant=false) {
  return h("div",{id:enfant?"sous-menu-modules":"menu-modules",class:"menu-modules",role:"menu",
    "aria-label":enfant?menu.parent.title:T.actionsObjet},
    actions.flatMap((item,i)=>{
      const {a,contexte}=item;
      const disabled=!!a.desactive?.(contexte);
      const titre=disabled ? a.raison?.(contexte) ||
        (contexte?.session?.lectureSeule || contexte?.capacites?.lectureSeule ? T.baseLecture : T.indisponible) : a.libelle;
      return [i>0 && (a.groupe??100)!==(actions[i-1].a.groupe??100) && h("div",{role:"separator"}),
        h("button",{type:"button",class:"btn btn-discret",role:"menuitem",tabIndex:-1,disabled,title:titre,
          "aria-label":a.libelle,"aria-haspopup":a.sousMenu?"menu":undefined,
          "aria-expanded":a.sousMenu?menu.declencheur===item:undefined,
          onMouseEnter:enfant?undefined:e=>{
            if (a.sousMenu && !disabled) sousMenu(item,e.currentTarget,false);
            else replierMenu(false);
          },
          onClick:action(e=>{
            if (disabled) return;
            if (a.sousMenu) return sousMenu(item,e.currentTarget,true);
            fermerMenu(true);
            return a.executer(contexte);
          })},ic(a.icone || "grille"),a.libelle)];
    }));
}
function clavierMenu(e) {
  if (!["ArrowDown","ArrowUp","ArrowLeft","ArrowRight","Home","End","Enter"," ","Escape","Tab"].includes(e.key)) return;
  e.preventDefault();
  const enfant=menu.enfants && document.getElementById("sous-menu-modules");
  const dansEnfant=enfant && boutonsMenu(enfant).includes(document.activeElement);
  const boutons=boutonsMenu(dansEnfant?enfant:document.getElementById("menu-modules"));
  const i=boutons.indexOf(document.activeElement), n=boutons.length;
  if (e.key==="Tab") return fermerMenu(true);
  if (e.key==="Escape") return enfant?replierMenu(true):fermerMenu(true);
  if (e.key==="ArrowLeft") return replierMenu(true);
  if (e.key==="ArrowRight") {
    if (boutons[i]?.getAttribute("aria-haspopup")==="menu") boutons[i].click();
    return;
  }
  if (e.key==="Enter" || e.key===" ") return boutons[i]?.click();
  if (!dansEnfant) replierMenu(false);
  const j={Home:0,End:n-1,ArrowDown:(i+1)%n,ArrowUp:(i+n-1)%n}[e.key];
  boutons[j]?.focus();
}
function fermerMenu(rendreFocus=false) {
  if (!menu) return;
  const {ancre}=menu;
  menu=null;
  rendre();
  if (rendreFocus) ancre.focus();
}
document.addEventListener("pointerdown",e=>{
  const reglages=document.querySelector?.(".reglages-onglets[open]");
  if (reglages && !reglages.contains(e.target)) reglages.open=false;
  if (menu && !e.target.closest(".menu-modules")) fermerMenu();
});
document.addEventListener("keydown",e=>{
  if (menu) return clavierMenu(e);
  if (arrete || e.defaultPrevented || choixFichier || fermeture || document.querySelector?.("dialog[open]")) return;
  const doc=documents.find(d=>d.id===documentActif);
  if (doc?.definition.clavier?.(e,doc.donnees)) { e.preventDefault(); return; }
  for (const {a,contexte} of actionsModules("barreOutils",{session:active,objet:selection,schema})) {
    if (a.raccourci?.(e) && !a.desactive?.(contexte)) {
      e.preventDefault();
      action(()=>a.executer(contexte))();
      return;
    }
  }
});

window.addEventListener?.("beforeunload",e=>{
  if (documents.some(d=>etatDocument(d).avertir)) {
    e.preventDefault();
    e.returnValue=true;
  }
});
window.addEventListener?.("pagehide",e=>{
  if (!e.persisted) for (const d of documents) d.definition.depart?.(d.donnees);
});

function lireDossier(p,type,parentSiFichier=false) {
  let route="dossier?chemin="+encodeURIComponent(p);
  if (type !== undefined) route+="&type="+encodeURIComponent(type);
  if (parentSiFichier) route+="&parentSiFichier=1";
  return api(route);
}
async function naviguer(p) {
  dossier=await lireDossier(p);
  chemin="";
  rendre();
}
function choisirFichier({type="bases",titre=T.choisirFichier,chemin="",mode="ouvrir",nom=""}={}) {
  if (choixFichier) return Promise.resolve(null);
  return new Promise(resoudre=>{
    const choix={type,titre,resoudre,nom,enregistrer:mode==="enregistrer",ancre:document.activeElement};
    choixFichier=choix;
    rendre();
    document.getElementById("choix-fichier").showModal();
    const depart=chemin.trim();
    const destinations=[];
    if (depart) destinations.push({chemin:depart,parentSiFichier:true});
    for (const p of new Set([derniersDossiers.get(type),cap.dossier])) {
      if (p && p!==depart) destinations.push({chemin:p});
    }
    naviguerChoix(choix,destinations);
  });
}
async function naviguerChoix(choix,destinations,ancre) {
  if (choix.attente) return;
  choix.attente=true;
  choix.erreur="";
  rendre();
  for (const {chemin,parentSiFichier} of destinations) {
    try {
      const dossier=await lireDossier(chemin,choix.type,parentSiFichier);
      if (choixFichier!==choix) return;
      choix.dossier=dossier;
      choix.selection=null;
      choix.erreur="";
      derniersDossiers.set(choix.type,dossier.chemin);
      break;
    } catch (e) {
      if (choixFichier!==choix) return;
      choix.erreur=e.message;
    }
  }
  choix.attente=false;
  const replacerFocus=ancre && document.activeElement===ancre;
  rendre();
  if (replacerFocus && !choix.erreur) {
    const modale=document.getElementById("choix-fichier");
    (modale.querySelector(".entree") || modale.querySelector(".parcours .btn:not(:disabled)") ||
      modale.querySelector(".modale-pied button")).focus();
  }
}
function terminerChoix(chemin=null) {
  const {ancre,resoudre}=choixFichier;
  choixFichier=null;
  document.getElementById("choix-fichier").close();
  rendre();
  if (ancre?.isConnected) ancre.focus();
  resoudre(chemin);
}
async function accueil() {
  if (attente || ouverture || fermeture) return;
  documentActif=null;
  active=selection=null;
  schema=[];
  rendre();
  if (!dossier) await naviguer(cap.dossier);
}
async function choisir(s) {
  if (attente || ouverture || fermeture) return;
  activationSession++;
  documentActif=null;
  const lecture=++prochaineLectureSchema;
  active=s; schema=[]; selection=null; attente=true; rendre();
  const nouveauSchema=await api("schema?id="+encodeURIComponent(s.id));
  if (lecture>derniereLectureSchema) {
    derniereLectureSchema=lecture;
    schema=nouveauSchema;
  }
  attente=false; rendre();
}
async function ouvrir(p, creer=false) {
  if (ouverture || attente || fermeture || (creer && cap.lectureSeule)) return;
  if (!p.trim()) throw Error(creer ? T.nomRequis : T.cheminRequis);
  ouverture=true;
  let s;
  try {
    const cible=/^[a-z]:|^[\\/]/i.test(p) ? p : joindre(p);
    s=await api(creer?"creer":"ouvrir",{chemin:cible,lectureSeule:!creer && ro});
  } finally { ouverture=false; }
  sessions.push(s);
  memoriser([s.chemin,...recents.filter(x => x!==s.chemin)].slice(0,10));
  if (creer) nouveau="";
  await choisir(s);
}
async function fermer(quitter=false) {
  if (attente || fermeture || ouverture) return;
  attente=true;
  try {
    if (quitter) {
      await fermerDocuments([...documents],true);
      return;
    }
    if (!await fermerDocuments(documents.filter(d=>d.session===active))) return;
    await api("fermer",{id:active.id});
    sessions=sessions.filter(base=>base!==active);
  } finally { attente=false; rendre(); }
  await (sessions.length ? choisir(sessions[0]) : accueil());
}
function lire(objet) {
  if (attente || fermeture) return;
  selection=objet;
  rendre();
  const lecture=actionsModules("menuContextuel",{session:active,objet}).find(({a})=>a.premieresLignes);
  if (lecture) return lecture.a.executer(lecture.contexte);
}

function Explorateur() {
  function noeud(niveau,icone,nom,info,fn,sel=false,aide=nom,cible) {
    return div("noeud "+(sel?"selectionne ":"")+(niveau===0?"base":""),
      h(fn?"button":"div",{class:"noeud-ligne",style:"--niveau:"+niveau,title:aide,
        ...(fn ? {onClick:action(fn),disabled:attente} : {}),
        ...(cible ? {tabIndex:fn ? undefined : 0,onContextMenu:e=>ouvrirMenu(e,cible),
          ...(cible.objet && !cible.colonne ? {draggable:true,onDragStart:e=>{
            e.dataTransfer.effectAllowed="copy";
            e.dataTransfer.setData("application/x-ps-sqlite-objet",JSON.stringify({id:cible.session.id,nom:cible.objet.nom,type:cible.objet.type}));
          }} : {}),
          onKeyDown:e=>{if(e.key==="ContextMenu" || (e.shiftKey && e.key==="F10")) ouvrirMenu(e,cible);}} : {})},ic(icone),
        h("span",{class:"noeud-nom"},nom),h("span",{class:niveau===3?"noeud-type":"noeud-info"},info)));
  }
  function groupe(type) {
    const liste=schema.filter(o=>o.type===type);
    return [noeud(1,"dossier-ouvert",type==="table"?T.tables:T.vues,liste.length),
      liste.map(o=>[noeud(2,type==="table"?"table":"vue",o.nom,o.nombre==null?"?":format(o.nombre),
        ()=>lire(o),o===selection,o.erreur || o.nom+" · "+T.premier,{session:active,objet:o}),
        o===selection && o.colonnes.map(c=>{
          const fk=o.cles.find(k=>k.de.toLowerCase()===c.nom.toLowerCase());
          const cle=[c.primaire ? T.pk+" "+c.primaire : "",fk ? T.fk+" → "+fk.table+"."+(fk.vers||T.pk) : ""].filter(Boolean).join(" · ");
          return noeud(3,c.primaire?"cle-primaire":fk?"cle-etrangere":"colonne",c.nom,
            [c.type||T.inconnu,c.primaire?T.pkCourt:"",fk?T.fkCourt:""].filter(Boolean).join(", "),
            null,false,[c.nom, c.type, cle].filter(Boolean).join(" · "),{session:active,objet:o,colonne:c});
        })])];
  }
  return h("aside",{class:"panneau gauche"},
    div("panneau-entete",h("span",{class:"titre"},T.objets),
      btn("ouvrir",T.ouvrir,accueil,"btn-icone btn-petit",attente),
      btn("actualiser",T.actualiser,()=>choisir(active),"btn-icone btn-petit",!active||attente)),
    div("panneau-corps",sessions.length ? div("arbre",sessions.map(s=>[
      noeud(0,"base",s.nom,s.lectureSeule?T.ro:"",()=>choisir(s),active===s,s.chemin,{session:s}),
      active===s && [groupe("table"),groupe("view")]])) :
      div("vide",ic("base"),h("strong",null,T.aucune),T.aide)));
}

function Parcours({dossier,selection,naviguer,selectionner,valider,entreeValide=false,
    iconeFichier="base",messageVide=T.aucunFichier,attente}) {
  const entrees=(dossier?.entrees||[]).slice().sort((a,b)=>b.dossier-a.dossier||a.nom.localeCompare(b.nom,"fr"));
  return div("parcours",
    div("ligne",btn("chevron-haut",T.dossier,e=>naviguer(dossier.parent,e.currentTarget),"btn-icone",!dossier?.parent),
      h("span",{class:"tronque mono",title:dossier?.chemin},dossier?.chemin)),
    h("div",{class:"defile","aria-busy":attente},
      entrees.length ? entrees.map(f=>h("button",{
        key:f.chemin,type:"button",class:"entree"+(selection===f.chemin?" choisie":""),title:f.chemin,
        "aria-pressed":f.dossier ? undefined : selection===f.chemin,
        onClick:action(e=>f.dossier ? naviguer(f.chemin,e.currentTarget) : selectionner(f.chemin)),
        onDblClick:action(()=>!f.dossier && valider(f.chemin)),
        onKeyDown:entreeValide && !f.dossier ? e=>{
          if (e.key==="Enter") { e.preventDefault(); valider(f.chemin); }
        } : undefined
      },ic(f.dossier?"dossier":iconeFichier),h("span",{class:"tronque"},f.nom))) :
        messageVide && div("vide",messageVide)));
}

function ChoixFichier(choix) {
  const valider=p=>{
    if (choix.attente || !choix.dossier) return;
    if (choix.enregistrer && !p) {
      const nom=choix.nom.trim();
      if (!nom || /[\\/:*?"<>|]/.test(nom) || /^\.+$/.test(nom)) {
        choix.erreur=T.nomInvalide;
        rendre();
        return;
      }
      p=choix.dossier.chemin.replace(/[\\/]?$/,"\\")+nom;
    }
    if (p) terminerChoix(p);
  };
  return h("dialog",{id:"choix-fichier",class:"modale choix-fichier","aria-labelledby":"titre-choix-fichier",
    onCancel:e=>{e.preventDefault();terminerChoix();}},
    div("modale-entete",h("h2",{id:"titre-choix-fichier"},choix.titre)),
    div("modale-corps",
      Parcours({dossier:choix.dossier,selection:choix.selection,entreeValide:true,attente:choix.attente,
        iconeFichier:choix.type==="bases" ? "base" : "fichier",
        messageVide:choix.attente ? T.charger : choix.dossier ? T.aucunFichierChoix : "",
        naviguer:(chemin,ancre)=>naviguerChoix(choix,[{chemin}],ancre),
        selectionner:p=>{ if (!choix.attente) { choix.selection=p; choix.nom=p.split("\\").pop(); rendre(); } },valider}),
      choix.enregistrer && h("label",{class:"ligne"},T.nomFichier,
        h("input",{class:"saisie",value:choix.nom,onInput:e=>{ choix.nom=e.currentTarget.value; rendre(); },
          onKeyDown:e=>{ if (e.key==="Enter") { e.preventDefault(); valider(); } }})),
      choix.erreur && h("div",{role:"alert"},choix.erreur)),
    div("modale-pied",
      h("button",{type:"button",class:"btn",autoFocus:true,onClick:()=>terminerChoix()},T.annulerChoix),
      h("button",{type:"button",class:"btn btn-principal",disabled:!(choix.enregistrer?choix.nom.trim():choix.selection)||choix.attente,
        onClick:()=>valider(choix.enregistrer?null:choix.selection)},choix.enregistrer?T.enregistrer:T.ouvrirAction)));
}

function Accueil() {
  const champ = (id,valeur,texte,modifier,entree) => h("input",{id,class:"saisie mono",value:valeur,placeholder:texte,
    disabled:id==="nouveau" && cap.lectureSeule,
    onInput:e=>modifier(e.target.value),onKeyDown:action(e=>{if(e.key==="Enter") return entree();})});
  const creer=()=>ouvrir(nouveau,true);
  const explorer=()=>{
    const parent=chemin.replace(/[^\\/]+\.(sqlite3?|db3?)$/i,"");
    return naviguer(/^[a-z]:|^[\\/]/i.test(parent) ? parent : joindre(parent));
  };
  return div("accueil",
    div("accueil-entete",ic("marque"),div("titres",h("h1",null,T.titre),
      h("span",{class:"texte-2"},T.moteur+" · "+T.sqlite+" "+cap.sqlite+" · "+T.dll))),
    div("accueil-grille",
      h("section",{class:"carte zone-ouvrir"},titre("ouvrir",T.ouvrir),
        div("carte-corps",h("label",{for:"chemin"},T.fichier),
          div("ligne",champ("chemin",chemin,T.chemin,p=>chemin=p,()=>ouvrir(chemin)),btn("dossier-ouvert",T.parcourir,explorer,"")),
          Parcours({dossier,selection:chemin,naviguer,selectionner:p=>{chemin=p;rendre();},valider:ouvrir}),
          h("label",{class:"ligne"},h("input",{type:"checkbox",checked:ro,disabled:cap.lectureSeule,onChange:e=>ro=e.target.checked}),T.ro)),
        div("carte-pied",btn("ouvrir",T.ouvrirAction,()=>ouvrir(chemin),"btn-principal"))),
      h("section",{class:"carte"},titre("nouvelle-base",T.creer),div("carte-corps",
        h("label",{for:"nouveau"},T.nom),champ("nouveau",nouveau,T.exemple,p=>nouveau=p,creer),
        h("span",{class:"texte-2"},cap.lectureSeule?T.ro:T.creation),
        h("span",{class:"mono tronque",title:dossier?.chemin},dossier?.chemin)),
        div("carte-pied",btn("nouvelle-base",T.creerAction,creer,"",cap.lectureSeule||!dossier))),
      h("section",{class:"carte"},titre("historique",T.recents),
        div("carte-corps sans-marge",recents.length ? recents.map(p=>h("button",{class:"entree",title:p,onClick:action(()=>ouvrir(p))},
          ic("base"),h("span",{class:"tronque"},p.split("\\").pop(),h("small",{class:"tronque"},p)))) :
          div("vide",ic("historique"),T.aucunRecent)),
        recents.length>0 && div("carte-pied",btn("supprimer",T.oublier,()=>{memoriser([]);rendre();}))),
      h("section",{class:"carte zone-env"},titre("moniteur",T.environnement),
        div("carte-corps",div("statistiques",[[T.options,cap.compile_options],[T.fonctions,cap.function_list],[T.modules,cap.module_list]]
          .map(([nom,liste])=>h("span",{class:liste.length?"":"texte-3",title:liste.length?liste.join(", "):T.nonExpose},
            h("strong",null,liste.length||T.indisponible),nom))),
        h("span",{class:"texte-2"},T.sqlite+" "+cap.sqlite+" · "+T.shell+" "+cap.powershell)))));
}

function Travail() {
  if(attente) return div("vide",ic("horloge"),T.charger);
  if(!schema.length) return div("vide",ic("base"),T.vide);
  return div("defile",h("table",{class:"catalogue"},
    h("thead",null,h("tr",null,[T.objet,T.type,T.colonnes,T.taille].map(t=>h("th",null,t)))),
    h("tbody",null,schema.map(o=>h("tr",null,
      h("td",null,h("button",{title:T.premier,onClick:action(()=>lire(o))},ic(o.type==="table"?"table":"vue"),o.nom)),
      h("td",null,T[o.type]),h("td",null,o.colonnes.length),h("td",null,o.erreur||format(o.nombre)))))),
    div("vide",T.choisir));
}

const preferences={compact:false,largeur:215,gauche:false};
try {
  const p=JSON.parse(localStorage.getItem("psql.onglets"));
  if (p) {
    preferences.compact=p.compact===true;
    preferences.gauche=p.gauche===true;
    if (Number.isInteger(p.largeur) && p.largeur>=120 && p.largeur<=420) preferences.largeur=p.largeur;
  }
} catch {}
function montrerOnglet(id) {
  document.getElementById("onglet-"+(id??"socle"))?.scrollIntoView?.({block:"nearest",inline:"nearest"});
}
function reglerOnglets(cle,valeur) {
  preferences[cle]=valeur;
  try { localStorage.setItem("psql.onglets",JSON.stringify(preferences)); } catch {}
  rendre();
  montrerOnglet(documentActif);
}
function renommerOnglet(doc) {
  if (fermeture) return;
  const titre=window.prompt(T.titreOnglet,doc.titre)?.trim();
  if (!titre) return;
  doc.titre=titre;
  doc.renomme=true;
  doc.definition.renommer?.(doc.donnees,titre);
  rendre();
}
function menuOnglet(e,doc) {
  const autres=documents.filter(d=>d!==doc);
  const droite=documents.slice(documents.indexOf(doc)+1);
  const item=(libelle,executer,bloque=false)=>({a:{libelle,executer,desactive:()=>fermeture||bloque}});
  afficherMenu(e,[item(T.renommer,()=>renommerOnglet(doc)),
    item(T.fermerTab,()=>fermerDocument(doc.id)),
    item(T.autres,()=>fermerDocuments(autres),!autres.length),
    item(T.droite,()=>fermerDocuments(droite),!droite.length)]);
}
let deplace=null;
function gestesOnglet(doc) {
  return {
    draggable:true,
    onContextMenu:e=>menuOnglet(e,doc),
    onAuxClick:action(e=>{ if (e.button===1) { e.preventDefault(); return fermerDocument(doc.id); } }),
    onMouseDown:e=>{ if (e.button===1) e.preventDefault(); },
    onDragStart:e=>{
      deplace=doc;
      e.dataTransfer.effectAllowed="move";
      e.dataTransfer.setData("application/x-ps-sqlite-onglet",String(doc.id));
    },
    onDragEnd:()=>{ deplace=null; },
    onDragOver:e=>{ if (deplace && !fermeture) { e.preventDefault(); e.dataTransfer.dropEffect="move"; } },
    onDrop:e=>{
      if (!deplace || fermeture || !documents.includes(deplace)) return;
      e.preventDefault();
      const indice=documents.indexOf(doc);
      documents.splice(documents.indexOf(deplace),1);
      documents.splice(indice,0,deplace);
      deplace=null;
      rendre();
      montrerOnglet(doc.id);
    }
  };
}
function Onglets() {
  const onglet=(id,icone,nom,doc,etat={})=>h("div",{key:id ?? "socle",
    class:"onglet-doc"+(id===documentActif?" actif":"")+(preferences.gauche?" croix-gauche":""),
    ...(doc?gestesOnglet(doc):{})},
    h("button",{type:"button",role:"tab",id:"onglet-"+(id ?? "socle"),"aria-selected":id===documentActif,
      "aria-controls":"document-"+(id ?? "socle"),class:"onglet-selection",
      title:doc?.avis||nom,onClick:action(async()=>{
        if (attente || fermeture) return;
        if (doc?.session && doc.session!==active) await choisir(doc.session);
        documentActif=id;
        rendre();
        montrerOnglet(id);
      })},etat.execution?h("span",{key:"execution",class:"rotation-sql",title:etat.execution,"aria-label":etat.execution}):ic(icone),
      etat.transaction && h("span",{class:"pastille-transaction",title:etat.transaction,"aria-label":etat.transaction}),
      doc?.avis && h("strong",{title:doc.avis},"!"),
      h("span",{class:"nom",onDblClick:doc?()=>renommerOnglet(doc):undefined},nom),etat.modifie && "*"),
    doc && btn("fermer",T.fermerOnglet+" "+nom,()=>fermerDocument(id),"btn-icone btn-petit"));
  const choix=(libelle,cle,a,b)=>h("label",null,libelle,
    h("select",{class:"saisie",value:preferences[cle]?"1":"0",onChange:e=>reglerOnglets(cle,e.currentTarget.value==="1")},
      h("option",{value:"0"},a),h("option",{value:"1"},b)));
  return div("barre-documents",
    h("div",{class:"onglets-docs"+(preferences.compact?" compacts":""),role:"tablist","aria-label":T.documents,
      style:{"--largeur-onglet":preferences.largeur+"px"}},
      onglet(null,active?"grille":"accueil",active?T.espace:T.accueil,false),
      documents.map(d=>onglet(d.id,d.definition.icone || "grille",d.titre,d,etatDocument(d)))),
    h("details",{class:"reglages-onglets"},
      h("summary",{title:T.reglagesOnglets,"aria-label":T.reglagesOnglets},"⚙"),
      div("reglages-contenu",h("strong",null,T.reglagesOnglets),
        choix(T.tailleOnglets,"compact",T.normale,T.compacte),
        h("label",null,T.largeur,h("input",{class:"saisie",type:"number",min:120,max:420,value:preferences.largeur,
          onChange:e=>reglerOnglets("largeur",Math.min(420,Math.max(120,Math.round(Number(e.currentTarget.value)))))})),
        choix(T.croix,"gauche",T.aDroite,T.aGauche))));
}

function rendre() {
  if (arrete) {
    render(h("main",{class:"arret",role:"status"},T.arret),racine);
    return;
  }
  if (!cap) { racine.textContent=erreur||T.charger; return; }
  const stat=(s,classe="")=>h("span",{class:"etat-segment "+classe,title:s},s);
  const doc=documents.find(d=>d.id===documentActif);
  const etat=etatDocument(doc);
  const base=doc?.session || active;
  const app=div("app",
    h("header",{class:"barre-haut"},
      div("marque",ic("marque"),h("span",{class:"marque-nom"},T.marque,h("span",null,T.produit))),
      btn("accueil",T.accueil,accueil,"btn-discret",attente),
      div("centre",ic("base"),h("span",{class:"tronque",title:active?.chemin},active?.nom||(sessions.length?T.choixBase:T.aucune)),
        active && h("span",{class:"indicateur "+(active.lectureSeule?"actif indicateur-lecture-seule":"")},mode(active))),
      div("actions-execution",btn("theme",T.theme,()=>{
        const d=document.documentElement.dataset; d.theme=d.theme==="sombre"?"clair":"sombre";
      },"btn-icone"))),
    div("barre-outils",btn("ouvrir",T.ouvrir,async()=>{await accueil();document.getElementById("chemin")?.focus();},"btn-discret",attente),
      active ? [btn("fermer",T.fermer,()=>fermer(),"btn-discret",attente||fermeture),h("span",{class:"separateur-outils"}),
        attente && btn("arreter",T.arreter,()=>api("interrompre",{id:active.id}),"btn-arreter")] :
        btn("nouvelle-base",T.creer,async()=>{await accueil();document.getElementById("nouveau").focus();},"btn-discret",cap.lectureSeule),
      actionsModules("barreOutils",{session:active,objet:selection,schema}).map(({a,contexte})=>
        btn(a.icone || "grille",a.libelle,()=>a.executer(contexte),"btn-discret",a.desactive?.(contexte))),
      btn("fermer",T.quitter,()=>fermer(true),"btn-discret",attente||fermeture)),
    h("main",{class:"zone-principale j0"},Explorateur(),div("doc",
      Onglets(),
      h("div",{id:"document-socle",role:"tabpanel","aria-labelledby":"onglet-socle",class:"document-contenu",hidden:documentActif!==null},
        active?Travail():Accueil()),
      documents.map(d=>h("div",{id:"document-"+d.id,key:d.id,role:"tabpanel","aria-labelledby":"onglet-"+d.id,
        class:"document-contenu",hidden:documentActif!==d.id},
        d.avis && h("div",{class:"avis-objet",role:"alert"},d.avis),
        h(d.definition.rendre,{contexte:contexteModule(d.module,{session:d.session,schema:active===d.session?schema:[]},d),donnees:d.donnees}))))),
    menu && rendreMenu(menu.actions),
    menu?.enfants && rendreMenu(menu.enfants,true),
    h("footer",{class:"barre-etat"+(etat.transaction?" etat-transaction":erreur?" etat-erreur":base?.lectureSeule?" etat-lecture-seule":"")},
      stat(attente?T.charger:base?T.connecte:T.pret),base&&stat(base.nom,"nom-base tronque"),base&&stat(mode(base)),
      etat.statut && stat(etat.statut,"fort"),stat(base?.chemin||location.host,"chemin tronque"),stat(T.sqlite+" "+cap.sqlite),
      stat(T.shell+" "+cap.powershell,"secondaire"),etat.duree!=null&&stat(etat.duree+" "+T.ms),
      etat.lignes!=null&&stat(compte(etat.lignes))),
    erreur && div("alerte ligne",ic("erreur"),erreur,btn("fermer",T.annuler,()=>{erreur="";rendre();},"btn-icone")),
    choixFichier && ChoixFichier(choixFichier));
  render(app,racine);
  for (const p of racine.querySelectorAll(".picto")) {
    const nom=p.dataset.nom;
    if(p.dataset.affiche===nom) continue;
    const i=document.createElement("i");
    i.dataset.icone=nom; i.className="ic-"+nom;
    p.replaceChildren(i); PSIcones.injecter(p); p.dataset.affiche=nom;
  }
}

action(async()=>{
  signalerPresence();
  [cap,sessions]=await Promise.all([api("capacites"),api("sessions")]);
  ro=cap.lectureSeule;
  if (typeof EditeurSQL!=="undefined") EditeurSQL.completer(cap.function_list);
  if (sessions.length) memoriser([...new Set([...sessions.map(s=>s.chemin),...recents])].slice(0,10));
  await (sessions.length ? choisir(sessions[0]) : accueil());
})();
