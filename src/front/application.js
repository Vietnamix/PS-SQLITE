"use strict";
const racine = document.getElementById("racine");
const {h, render} = preact;
const html = htm.bind(h);
const format = n => Number(n).toLocaleString("fr-FR");
let cap, sessions=[], active, schema=[], selection, resultat, erreur, attente=false;
let ouverture=false;
let dossier, chemin="", nouveau="", ro=false, recents=[];
try {
  const liste = JSON.parse(localStorage.getItem("psql.recents"));
  if (Array.isArray(liste)) recents = liste.filter(p => typeof p === "string").slice(0,10);
} catch {}
function memoriser(liste) {
  recents = liste;
  try { localStorage.setItem("psql.recents",JSON.stringify(recents)); } catch {}
}

async function api(route, objet) {
  let rep, contenu;
  try {
    rep = await fetch("/api/"+route, objet && {
      method:"POST", headers:{"Content-Type":"application/json"}, body:JSON.stringify(objet)
    });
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
const duree = () => resultat.dureeMs+" "+T.ms;
const joindre = nom => (dossier?.chemin||cap.dossier).replace(/[\\/]?$/,"\\")+nom;

async function naviguer(p) {
  dossier=await api("dossier?chemin="+encodeURIComponent(p));
  chemin="";
  rendre();
}
async function accueil() {
  if (attente || ouverture) return;
  active=selection=resultat=null;
  schema=[];
  rendre();
  if (!dossier) await naviguer(cap.dossier);
}
async function choisir(s) {
  if (attente || ouverture) return;
  active=s; schema=[]; selection=resultat=null; attente=true; rendre();
  schema=await api("schema?id="+s.id);
  attente=false; rendre();
}
async function ouvrir(p, creer=false) {
  if (ouverture || attente || (creer && cap.lectureSeule)) return;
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
async function fermer() {
  if (attente) return;
  attente=true; rendre();
  const id=active.id;
  await api("fermer",{id});
  attente=false;
  sessions=sessions.filter(s => s.id!==id);
  await (sessions.length ? choisir(sessions[0]) : accueil());
}
async function lire(objet) {
  if (attente) return;
  selection=objet; resultat=null; attente=true; rendre();
  const sql='SELECT * FROM main."'+objet.nom.replaceAll('"','""')+'"';
  resultat=await api("executer",{id:active.id,sql,plafond:1000});
  attente=false; rendre();
}

function Explorateur() {
  function noeud(niveau,icone,nom,info,fn,sel=false,aide=nom) {
    return div("noeud "+(sel?"selectionne ":"")+(niveau===0?"base":""),
      h(fn?"button":"div",{class:"noeud-ligne",style:"--niveau:"+niveau,title:aide,
        ...(fn ? {onClick:action(fn),disabled:attente} : {})},ic(icone),
        h("span",{class:"noeud-nom"},nom),h("span",{class:niveau===3?"noeud-type":"noeud-info"},info)));
  }
  function groupe(type) {
    const liste=schema.filter(o=>o.type===type);
    return [noeud(1,"dossier-ouvert",type==="table"?T.tables:T.vues,liste.length),
      liste.map(o=>[noeud(2,type==="table"?"table":"vue",o.nom,o.nombre==null?"?":format(o.nombre),
        ()=>lire(o),o===selection,o.erreur || o.nom+" · "+T.premier),
        o===selection && o.colonnes.map(c=>{
          const fk=o.cles.find(k=>k.de.toLowerCase()===c.nom.toLowerCase());
          const cle=[c.primaire ? T.pk+" "+c.primaire : "",fk ? T.fk+" → "+fk.table+"."+(fk.vers||T.pk) : ""].filter(Boolean).join(" · ");
          return noeud(3,c.primaire?"cle-primaire":fk?"cle-etrangere":"colonne",c.nom,
            [c.type||T.inconnu,c.primaire?T.pkCourt:"",fk?T.fkCourt:""].filter(Boolean).join(", "),
            null,false,[c.nom, c.type, cle].filter(Boolean).join(" · "));
        })])];
  }
  return h("aside",{class:"panneau gauche"},
    div("panneau-entete",h("span",{class:"titre"},T.objets),
      btn("ouvrir",T.ouvrir,accueil,"btn-icone btn-petit",attente),
      btn("actualiser",T.actualiser,()=>choisir(active),"btn-icone btn-petit",!active||attente)),
    div("panneau-corps",sessions.length ? div("arbre",sessions.map(s=>[
      noeud(0,"base",s.nom,s.lectureSeule?T.ro:"",()=>choisir(s),active===s,s.chemin),
      active===s && [groupe("table"),groupe("view")]])) :
      div("vide",ic("base"),h("strong",null,T.aucune),T.aide)));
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
  const entrees=(dossier?.entrees||[]).slice().sort((a,b)=>b.dossier-a.dossier||a.nom.localeCompare(b.nom,"fr"));
  return div("accueil",
    div("accueil-entete",ic("marque"),div("titres",h("h1",null,T.titre),
      h("span",{class:"texte-2"},T.moteur+" · "+T.sqlite+" "+cap.sqlite+" · "+T.dll))),
    div("accueil-grille",
      h("section",{class:"carte zone-ouvrir"},titre("ouvrir",T.ouvrir),
        div("carte-corps",h("label",{for:"chemin"},T.fichier),
          div("ligne",champ("chemin",chemin,T.chemin,p=>chemin=p,()=>ouvrir(chemin)),btn("dossier-ouvert",T.parcourir,explorer,"")),
          div("parcours",div("ligne",btn("chevron-haut",T.dossier,()=>naviguer(dossier.parent),"btn-icone",!dossier?.parent),
            h("span",{class:"tronque mono",title:dossier?.chemin},dossier?.chemin)),
            div("defile",entrees.length ? entrees.map(f=>h("button",{class:"entree"+(chemin===f.chemin?" choisie":""),title:f.chemin,onClick:action(()=>{
              if(f.dossier) return naviguer(f.chemin);
              chemin=f.chemin; rendre();
            }),onDblClick:action(()=>!f.dossier && ouvrir(f.chemin))},ic(f.dossier?"dossier":"base"),h("span",{class:"tronque"},f.nom))) :
              div("vide",T.aucunFichier))),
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
  if(resultat) {
    const jeu=resultat.jeux[0];
    return html`<${Grille} jeu=${jeu} />
      <div class="grille-pied">
        ${ic("succes")} <span>${compte(jeu.nombre)}</span>
        <span>${jeu.plafondAtteint?T.plafond:T.fin}</span>
        <span class="pousse">${duree()}</span>
      </div>`;
  }
  if(!schema.length) return div("vide",ic("base"),T.vide);
  return div("defile",h("table",{class:"catalogue"},
    h("thead",null,h("tr",null,[T.objet,T.type,T.colonnes,T.taille].map(t=>h("th",null,t)))),
    h("tbody",null,schema.map(o=>h("tr",null,
      h("td",null,h("button",{title:T.premier,onClick:action(()=>lire(o))},ic(o.type==="table"?"table":"vue"),o.nom)),
      h("td",null,T[o.type]),h("td",null,o.colonnes.length),h("td",null,o.erreur||format(o.nombre)))))),
    div("vide",T.choisir));
}

function rendre() {
  if (!cap) { racine.textContent=erreur||T.charger; return; }
  const stat=(s,classe="")=>h("span",{class:"etat-segment "+classe,title:s},s);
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
      active ? [btn("fermer",T.fermer,fermer,"btn-discret",attente),h("span",{class:"separateur-outils"}),
        btn("executer",T.premier,()=>lire(selection||schema[0]),"btn-principal",attente||!schema.length),
        attente && btn("arreter",T.arreter,()=>api("interrompre",{id:active.id}),"btn-arreter")] :
        btn("nouvelle-base",T.creer,()=>document.getElementById("nouveau").focus(),"btn-discret",cap.lectureSeule)),
    h("main",{class:"zone-principale j0"},Explorateur(),div("doc",
      div("onglets-docs",div("onglet-doc actif",ic(active?"grille":"accueil"),h("span",{class:"nom"},active?selection?.nom||T.espace:T.accueil))),
      active?Travail():Accueil())),
    h("footer",{class:"barre-etat"+(erreur?" etat-erreur":active?.lectureSeule?" etat-lecture-seule":"")},
      stat(attente?T.charger:active?T.connecte:T.pret),active&&stat(active.nom,"nom-base tronque"),active&&stat(mode(active)),
      stat(active?.chemin||location.host,"chemin tronque"),stat(T.sqlite+" "+cap.sqlite),
      stat(T.shell+" "+cap.powershell,"secondaire"),resultat&&[stat(duree()),stat(compte(resultat.jeux[0].nombre))]),
    erreur && div("alerte ligne",ic("erreur"),erreur,btn("fermer",T.annuler,()=>{erreur="";rendre();},"btn-icone")));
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
  [cap,sessions]=await Promise.all([api("capacites"),api("sessions")]);
  ro=cap.lectureSeule;
  if (sessions.length) memoriser([...new Set([...sessions.map(s=>s.chemin),...recents])].slice(0,10));
  await (sessions.length ? choisir(sessions[0]) : accueil());
})();
