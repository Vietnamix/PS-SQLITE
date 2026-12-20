"use strict";
{
  const t=PSModules.textes("index");
  const GROSSE_TABLE=100000;
  // Documents ouverts, par session et par clé : rouvrir un document l’active sans relire la table.
  const ouverts=new Map();
  let compteur=0;

  const id=n=>"\""+String(n).replace(/"/g,"\"\"")+"\"";
  const minuscules=s=>String(s).replace(/[A-Z]/g,c=>c.toLowerCase());
  // SQLite ignore la casse des noms pour l’ASCII seulement.
  const memeNom=(a,b)=>a!=null && b!=null && minuscules(a)===minuscules(b);
  const nombre=n=>Number(n).toLocaleString("fr-FR");
  const duree=ms=>ms<1000 ? nombre(Math.round(ms))+" ms" :
    (ms/1000).toLocaleString("fr-FR",{minimumFractionDigits:1,maximumFractionDigits:1})+" s";
  const remplacer=(texte,valeurs)=>texte.replace(/\{(\w+)\}/g,(_,k)=>valeurs[k]);
  const travail=()=>Array.from({length:32},()=>Math.floor(Math.random()*16).toString(16)).join("");
  const picto=(h,nom)=>h("span",{class:"picto","data-nom":nom,"aria-hidden":"true"});

  // ---- SQL : même texte que ConcepteurIndex.Sql côté serveur ----------------------------
  function clauseWhere(texte) {
    let w=String(texte ?? "").trim();
    if (/^where(?![\p{L}\p{N}_$\u0080-￿])/iu.test(w)) w=w.slice(5).trim();
    return w || null;
  }
  function terme(x) {
    let s=x.colonne ? id(x.colonne) : String(x.expression ?? "").trim();
    if (x.collation) s+=" COLLATE "+(/^[A-Za-z_][A-Za-z0-9_]*$/.test(x.collation) ? x.collation : id(x.collation));
    return s+(x.desc ? " DESC" : " ASC");
  }
  function sqlIndex(def) {
    const w=clauseWhere(def.where);
    return "CREATE "+(def.unique ? "UNIQUE " : "")+"INDEX \"main\"."+id(def.nom ?? "")+" ON "+id(def.table ?? "")+
      " ("+def.termes.map(terme).join(", ")+")"+(w ? "\nWHERE "+w : "")+";";
  }
  function definition(d) {
    return {table:d.table,nom:d.nom,unique:!!d.unique,where:d.where,
      termes:d.termes.map(x=>x.mode==="colonne" ? {colonne:x.colonne,desc:x.desc,collation:x.collation || null}
        : {expression:x.expression,desc:x.desc,collation:x.collation || null})};
  }
  const script=d=>(d.ancien ? "DROP INDEX \"main\"."+id(d.ancien.nom)+";\n" : "")+sqlIndex(definition(d));
  const modifie=d=>!d.chargement && JSON.stringify(definition(d))!==d.origine;

  // ---- Nom proposé et contrôles locaux ----------------------------------------------------
  function pris(d,nom) {
    return (d.noms || []).some(n=>memeNom(n,nom)) && !(d.ancien && memeNom(d.ancien.nom,nom));
  }
  function nomPropose(d) {
    const parties=d.termes.map(x=>x.mode==="colonne" ? x.colonne : "expr").filter(Boolean);
    const base=((d.unique ? "ux_" : "ix_")+d.table+(parties.length ? "_"+parties.join("_") : ""))
      .replace(/[^\p{L}\p{N}_]+/gu,"_").replace(/_+/g,"_").replace(/_$/,"");
    let nom=base;
    for (let n=2;pris(d,nom);n++) nom=base+"_"+n;
    return nom;
  }
  function erreurNom(d) {
    const nom=d.nom;
    if (!nom.trim()) return t.nomVide;
    if (nom!==nom.trim()) return t.nomEspaces;
    if (/^sqlite_/i.test(nom)) return t.nomReserve;
    if (pris(d,nom)) return t.nomPris;
    return null;
  }
  function erreurLocale(d) {
    const nom=erreurNom(d);
    if (nom) return nom;
    if (!d.termes.length) return t.aucunTerme;
    const k=d.termes.findIndex(x=>x.mode==="colonne" ? !x.colonne : !String(x.expression).trim());
    return k<0 ? null : remplacer(t.termeVide,{n:k+1});
  }

  // ---- Concepteur ------------------------------------------------------------------------
  const nouveauTerme=x=>({cle:++compteur,mode:x.expression ? "expression" : "colonne",colonne:x.colonne || "",
    expression:x.expression || "",desc:!!x.desc,collation:x.collation || ""});

  function ouvrirConcepteur(c,index) {
    const table=index ? index.table : c.objet.nom;
    const cle=c.session.id+"|"+(index ? "index:"+index.nom : "nouvel:"+table+":"+(++compteur));
    const existant=ouverts.get(cle);
    const objet=(c.schema || []).find(o=>o.type==="table" && o.nom===table);
    const d=existant || {cle,session:c.session,table,uid:++compteur,ancien:index ? {nom:index.nom} : null,
      nombre:objet?.nombre ?? null,chargement:true,termes:[],nom:"",nomAuto:!index,unique:false,where:"",noms:[],
      colonnes:[],collations:[]};
    // Le document suit la table : sa suppression ou son renommage ailleurs y est signalé. Un index
    // renommé par le concepteur lui-même ne doit pas l’être.
    c.ouvrirDocument("concepteur",{id:cle,titre:t.titre+" · "+table,donnees:d,objet:objet || {type:"table",nom:table}});
    if (existant) return;
    ouverts.set(cle,d);
    d.contexte=c;
    return charger(d);
  }
  async function charger(d) {
    const c=d.contexte;
    try {
      const r=await c.api("modules/index/charger",{id:d.session.id,table:d.table,index:d.ancien ? d.ancien.nom : null});
      d.table=r.table;
      d.colonnes=r.colonnes;
      d.collations=r.collations;
      d.noms=r.noms;
      if (r.index) {
        d.ancien={nom:r.index.nom,sql:r.index.sql};
        d.nom=r.index.nom;
        d.unique=r.index.unique;
        d.where=r.index.where || "";
        d.termes=r.index.termes.map(nouveauTerme);
      } else {
        const premiere=r.colonnes.find(x=>!x.primaire) || r.colonnes[0];
        d.termes=premiere ? [nouveauTerme({colonne:premiere.nom})] : [];
        d.nom=nomPropose(d);
      }
      d.origine=r.index ? JSON.stringify(definition(d)) : null;
    } catch (e) { d.erreurChargement=e.message; }
    finally { d.chargement=false; }
    c.actualiserDocument();
    if (!d.erreurChargement) return valider(d);
  }
  // Toute modification : nom proposé tenu à jour, vérification différée.
  function changer(d) {
    if (d.nomAuto) d.nom=nomPropose(d);
    d.resultat=null;
    d.erreur=null;
    d.interrompu=false;
    d.contexte.actualiserDocument();
    planifierValidation(d);
  }
  function planifierValidation(d,delai=350) {
    clearTimeout(d.minuterie);
    d.minuterie=setTimeout(()=>valider(d),delai);
  }
  async function valider(d) {
    clearTimeout(d.minuterie);
    if (d.chargement || d.erreurChargement || d.ferme) return null;
    const c=d.contexte, def=definition(d), sql=sqlIndex(def), locale=erreurLocale(d);
    if (locale) {
      d.validation={sql,valide:false,erreur:locale,position:-1};
      c.actualiserDocument();
      return d.validation;
    }
    d.validation={sql,enCours:true};
    c.actualiserDocument();
    let resultat;
    try {
      resultat=await c.api("modules/index/valider",{id:d.session.id,definition:def,ancien:d.ancien ? d.ancien.nom : null});
    } catch (e) { resultat={valide:false,erreur:e.message,position:-1}; }
    // Une réponse arrivée après une autre saisie ne vaut plus pour l’aperçu affiché.
    if (sqlIndex(definition(d))!==sql) return null;
    d.validation={...resultat,sql};
    c.actualiserDocument();
    return d.validation;
  }
  async function appliquer(d) {
    const c=d.contexte;
    if (d.session.lectureSeule || d.travail) return;
    const v=await valider(d);
    if (!v || !v.valide) return;
    const texte=script(d);
    const question=(d.ancien ? remplacer(t.confirmerModification,{nom:d.ancien.nom}) : t.confirmerCreation)+"\n\n"+texte+
      (d.nombre>=GROSSE_TABLE ? "\n\n"+remplacer(t.grosseTable,{n:nombre(d.nombre)}) : "");
    if (!window.confirm(question)) return;
    d.travail=travail();
    d.debut=Date.now();
    d.erreur=d.resultat=null;
    d.interrompu=false;
    d.horloge=setInterval(()=>c.actualiserDocument(),250);
    c.actualiserDocument();
    try {
      const r=await c.api("modules/index/appliquer",{id:d.session.id,definition:definition(d),
        ancien:d.ancien ? d.ancien.nom : null,ancienSql:d.ancien ? d.ancien.sql : null,travail:d.travail});
      // Un index renommé : les documents qui lui sont associés reçoivent l’avis du socle.
      if (d.ancien && d.ancien.nom!==r.nom) c.signalerObjet?.({type:"index",nom:d.ancien.nom,table:d.table},r.nom);
      if (d.ancien) d.noms=d.noms.filter(n=>!memeNom(n,d.ancien.nom));
      d.noms=[...d.noms,r.nom];
      d.ancien={nom:r.nom,sql:r.stocke};
      d.nomAuto=false;
      d.origine=JSON.stringify(definition(d));
      d.resultat=r;
      try { await c.actualiserSchema(); } catch { /* L’explorateur signale lui-même un échec de lecture. */ }
    } catch (e) {
      d.interrompu=/interrompue/i.test(e.message);
      d.erreur=d.interrompu ? null : e.message;
    } finally {
      clearInterval(d.horloge);
      d.travail=null;
      c.actualiserDocument();
    }
  }
  async function interrompre(d) {
    if (!d.travail) return;
    try { await d.contexte.api("modules/index/interrompre",{travail:d.travail}); }
    catch (e) { d.erreur=e.message; d.contexte.actualiserDocument(); }
  }
  function deplacer(d,de,vers,focus) {
    if (de==null || vers<0 || vers>=d.termes.length || de===vers) return;
    const [x]=d.termes.splice(de,1);
    d.termes.splice(vers,0,x);
    changer(d);
    // Le nœud déplacé perd le focus dans certains navigateurs : le rendre après le rendu.
    if (focus) setTimeout(()=>document.getElementById(focus)?.focus(),0);
  }

  function rendreTerme(c,d,x,i,inactif) {
    const {h}=c;
    const ident=n=>"ix-"+d.uid+"-"+x.cle+"-"+n;
    const collations=[...d.collations];
    if (x.collation && !collations.some(n=>memeNom(n,x.collation))) collations.push(x.collation);
    const clavier=e=>{
      if (!e.altKey || (e.key!=="ArrowUp" && e.key!=="ArrowDown")) return;
      e.preventDefault();
      deplacer(d,i,i+(e.key==="ArrowUp" ? -1 : 1),e.target?.id);
    };
    const bouton=(nom,libelle,fn,bloque)=>h("button",{type:"button",id:ident(nom),class:"btn btn-icone btn-petit",
      title:libelle,"aria-label":libelle+" ("+(i+1)+")",disabled:inactif || bloque,onClick:fn},picto(h,nom==="monter" ? "chevron-haut" :
        nom==="descendre" ? "chevron-bas" : "supprimer"));
    return h("tr",{key:x.cle,class:"ix-terme"+(d.cible===i && d.glisse!=null && d.glisse!==i ? " ix-cible" : ""),
        onKeyDown:clavier,
        onDragOver:e=>{ if (d.glisse==null) return; e.preventDefault(); if (d.cible!==i) { d.cible=i; c.actualiserDocument(); } },
        onDrop:e=>{ e.preventDefault(); const de=d.glisse; d.glisse=d.cible=null; deplacer(d,de,i); }},
      h("td",{class:"ix-poignee"},h("span",{draggable:!inactif,title:t.poignee,"aria-hidden":"true",
        onDragStart:e=>{ d.glisse=i; e.dataTransfer.effectAllowed="move"; e.dataTransfer.setData("text/plain",String(i)); },
        onDragEnd:()=>{ d.glisse=d.cible=null; c.actualiserDocument(); }},picto(h,"glisser"))),
      h("td",{class:"num"},String(i+1)),
      h("td",{class:"ix-source"},
        h("select",{id:ident("source"),class:"liste","aria-label":t.source+" "+(i+1),disabled:inactif,
          value:x.mode==="colonne" ? "c:"+x.colonne : "e",
          onChange:e=>{
            const v=e.currentTarget.value;
            if (v==="e") x.mode="expression";
            else { x.mode="colonne"; x.colonne=v.slice(2); }
            changer(d);
          }},
          d.colonnes.map(col=>h("option",{value:"c:"+col.nom},col.nom+(col.type ? " · "+col.type : ""))),
          h("option",{value:"e"},t.expression)),
        x.mode==="expression" && h("input",{id:ident("expression"),class:"saisie mono",value:x.expression,disabled:inactif,
          spellcheck:false,placeholder:t.expressionAide,"aria-label":t.expressionAide,
          onInput:e=>{ x.expression=e.currentTarget.value; changer(d); }})),
      h("td",null,h("select",{id:ident("ordre"),class:"liste","aria-label":t.ordre+" "+(i+1),disabled:inactif,
          value:x.desc ? "DESC" : "ASC",onChange:e=>{ x.desc=e.currentTarget.value==="DESC"; changer(d); }},
        h("option",{value:"ASC"},"ASC"),h("option",{value:"DESC"},"DESC"))),
      h("td",null,h("select",{id:ident("collation"),class:"liste","aria-label":t.collation+" "+(i+1),disabled:inactif,
          value:x.collation,onChange:e=>{ x.collation=e.currentTarget.value; changer(d); }},
        h("option",{value:""},t.parDefaut),collations.map(n=>h("option",{value:n},n)))),
      h("td",{class:"ix-actions"},
        bouton("monter",t.monter,()=>deplacer(d,i,i-1,ident("monter")),i===0),
        bouton("descendre",t.descendre,()=>deplacer(d,i,i+1,ident("descendre")),i===d.termes.length-1),
        bouton("retirer",t.retirer,()=>{ d.termes.splice(i,1); changer(d); },d.termes.length===1)));
  }

  function rendreConcepteur({contexte:c,donnees:d}) {
    const {h}=c;
    d.contexte=c;
    const ident=n=>"ix-"+d.uid+"-"+n;
    if (d.chargement) return h("article",{class:"carte corps-index"},h("p",{class:"texte-2",role:"status"},t.chargement));
    if (d.erreurChargement) return h("article",{class:"carte corps-index"},
      h("div",{class:"bandeau bandeau-erreur",role:"alert"},d.erreurChargement));
    const ro=!!d.session.lectureSeule, actif=!!d.travail, inactif=actif;
    const texte=script(d), sql=sqlIndex(definition(d)), v=d.validation && d.validation.sql===sql ? d.validation : null;
    const nomErreur=erreurNom(d), change=modifie(d) || !d.ancien;
    const r=d.resultat;
    return h("article",{class:"carte corps-index"},
      h("header",{class:"ix-entete"},
        h("h2",null,d.ancien ? t.modifierTitre+" « "+d.ancien.nom+" »" : t.nouveauTitre),
        h("p",{class:"texte-2"},t.table+" « "+d.table+" »"+(d.nombre!=null ? " · "+nombre(d.nombre)+" "+t.lignes : ""))),
      ro && h("div",{class:"bandeau bandeau-info",role:"status"},t.lectureSeule),
      h("div",{class:"ix-ligne"},
        h("div",{class:"champ ix-nom"},
          h("label",{for:ident("nom")},t.nom),
          h("div",{class:"saisie-groupe"},
            h("input",{id:ident("nom"),class:"saisie mono"+(nomErreur ? " invalide" : ""),value:d.nom,disabled:inactif,
              spellcheck:false,"aria-invalid":nomErreur ? "true" : "false",
              onInput:e=>{ d.nom=e.currentTarget.value; d.nomAuto=false; changer(d); }}),
            h("button",{type:"button",id:ident("proposer"),class:"btn",title:t.proposerAide,disabled:inactif || d.nomAuto,
              onClick:()=>{ d.nomAuto=true; changer(d); }},t.proposer)),
          nomErreur && h("span",{class:"champ-erreur",role:"alert"},nomErreur)),
        h("label",{class:"case ix-unique"+(inactif ? " desactive" : "")},
          h("input",{id:ident("unique"),type:"checkbox",checked:d.unique,disabled:inactif,
            onChange:e=>{ d.unique=e.currentTarget.checked; changer(d); }}),t.unique)),
      h("section",{class:"ix-section"},
        h("div",{class:"ix-section-titre"},h("span",{class:"etiquette"},t.termes),h("span",{class:"champ-aide"},t.termesAide)),
        h("table",{class:"tableau tableau-edition ix-termes"},
          h("thead",null,h("tr",null,h("th",{class:"ix-poignee"},h("span",{class:"sr-only"},t.poignee)),h("th",{class:"num"},t.numero),
            h("th",null,t.source),h("th",null,t.ordre),h("th",null,t.collation),h("th",{class:"ix-actions"},t.actions))),
          h("tbody",null,d.termes.map((x,i)=>rendreTerme(c,d,x,i,inactif)))),
        h("div",null,h("button",{type:"button",id:ident("ajouter"),class:"btn",disabled:inactif || !d.colonnes.length,onClick:()=>{
          const libre=d.colonnes.find(col=>!d.termes.some(x=>x.mode==="colonne" && x.colonne===col.nom)) || d.colonnes[0];
          d.termes.push(nouveauTerme({colonne:libre.nom}));
          changer(d);
        }},picto(h,"plus"),t.ajouter))),
      h("div",{class:"champ"},
        h("label",{for:ident("where")},t.where),
        h("textarea",{id:ident("where"),class:"saisie mono ix-where",rows:2,value:d.where,disabled:inactif,spellcheck:false,
          onInput:e=>{ d.where=e.currentTarget.value; changer(d); }}),
        h("span",{class:"champ-aide"},t.whereAide)),
      h("section",{class:"ix-apercu"},
        h("div",{class:"ix-section-titre"},h("span",{class:"etiquette"},t.apercu),
          h("button",{type:"button",class:"btn btn-petit",onClick:()=>navigator.clipboard?.writeText(texte)},picto(h,"copier"),t.copier)),
        h("pre",{class:"code-bloc ix-sql"},typeof EditeurSQL!=="undefined" ? EditeurSQL.extrait(texte) : texte),
        h("div",{class:"ix-validation",role:"status"},
          !v || v.enCours ? h("span",{class:"texte-2"},t.verification) :
          v.valide ? h("span",{class:"texte-succes"},picto(h,"succes")," ",t.valide) :
          h("div",{class:"bandeau bandeau-erreur"},h("div",null,h("strong",null,t.invalide+" : "),v.erreur,
            v.position>=0 && h("div",{class:"ix-position"},t.position+" "+(v.position+1)+" : ",
              h("code",null,sql.slice(v.position,v.position+40).split("\n")[0] || "…")))))),
      h("div",{class:"ix-actions-doc"},
        actif ? [h("button",{type:"button",id:ident("arreter"),class:"btn btn-arreter",onClick:()=>interrompre(d)},t.arreter),
            h("span",{class:"texte-2",role:"status"},t.enCours+" : "+duree(Date.now()-d.debut))] :
          [h("button",{type:"button",id:ident("appliquer"),class:"btn btn-principal",
            disabled:ro || !change || !v || !v.valide,onClick:()=>appliquer(d)},t.appliquer),
            h("button",{type:"button",id:ident("verifier"),class:"btn",onClick:()=>valider(d)},t.verifier),
            !change && h("span",{class:"texte-2"},t.sansChangement)]),
      r && h("div",{class:"bandeau bandeau-succes",role:"status"},
        (r.modification ? t.modifie : t.cree)+" « "+r.nom+" » "+t.en+" "+duree(r.dureeMs)+"."),
      d.interrompu && h("div",{class:"bandeau bandeau-info",role:"status"},t.interrompu),
      d.erreur && h("div",{class:"bandeau bandeau-erreur",role:"alert"},d.erreur));
  }

  const concepteur={titre:t.titre,icone:"index",rendre:rendreConcepteur,
    etat:d=>({modifie:modifie(d) && !!d.ancien,avertir:!!d.travail || (modifie(d) && !!d.ancien),
      execution:d.travail ? t.application : undefined,duree:d.resultat ? d.resultat.dureeMs : undefined}),
    avantFermeture:d=>d.travail ? window.confirm(t.fermerEnCours) :
      !(modifie(d) && d.ancien) || window.confirm(t.fermerModifie),
    liberer:d=>{
      d.ferme=true;
      ouverts.delete(d.cle);
      clearTimeout(d.minuterie);
      return interrompre(d);
    }};

  // ---- Rapport des index redondants -----------------------------------------------------
  function ouvrirRapport(c) {
    const cle=c.session.id+"|redondances";
    const existant=ouverts.get(cle);
    const d=existant || {cle,session:c.session,uid:++compteur,chargement:true};
    c.ouvrirDocument("redondances",{id:cle,titre:t.titreRapport+" · "+c.session.nom,donnees:d});
    if (existant) return;
    ouverts.set(cle,d);
    d.contexte=c;
    return analyser(d);
  }
  async function analyser(d) {
    const c=d.contexte;
    d.chargement=true;
    d.erreur=null;
    c.actualiserDocument();
    try { d.rapport=await c.api("modules/index/redondances",{id:d.session.id}); }
    catch (e) { d.erreur=e.message; }
    finally { d.chargement=false; c.actualiserDocument(); }
  }
  async function supprimer(d,x) {
    const c=d.contexte;
    if (!window.confirm(remplacer(t.confirmerSuppression,{nom:x.index})+"\n\n"+x.suppression)) return;
    d.occupe=true;
    d.message=null;
    c.actualiserDocument();
    try {
      await c.api("modules/index/supprimer",{id:d.session.id,nom:x.index,sql:x.sql});
      d.message=t.supprime+" "+x.suppression;
      c.signalerObjet?.({type:"index",nom:x.index,table:x.table},null);
      try { await c.actualiserSchema(); } catch { /* L’explorateur signale lui-même un échec de lecture. */ }
      await analyser(d);
    } catch (e) { d.erreur=e.message; }
    finally { d.occupe=false; c.actualiserDocument(); }
  }
  const types=["doublon","prefixe","cle","statistiques"];

  function rendreConstat(c,d,x,ro) {
    const {h}=c;
    return h("li",{class:"ix-constat",key:x.type+"|"+x.table+"|"+x.index},
      h("div",{class:"ix-constat-titre"},
        h("strong",{class:"mono"},x.index),h("span",{class:"texte-2"}," · "+x.table+" "+x.colonnes),
        x.unique && h("span",{class:"badge"},"UNIQUE"),x.partiel && h("span",{class:"badge"},t.partiel),
        x.automatique && h("span",{class:"badge badge-info"},t.automatique)),
      x.autre && h("div",{class:"texte-2"},t.autre+" : ",h("span",{class:"mono"},x.autre)," "+(x.colonnesAutre || "")),
      h("p",{class:"ix-explication"},x.explication),
      x.suppression ? h("div",{class:"ix-proposition"},
        h("span",{class:"etiquette"},t.suppressionProposee),
        h("pre",{class:"code-bloc"},typeof EditeurSQL!=="undefined" ? EditeurSQL.extrait(x.suppression) : x.suppression),
        h("div",{class:"ix-boutons"},
          h("button",{type:"button",class:"btn btn-petit",onClick:()=>navigator.clipboard?.writeText(x.suppression)},picto(h,"copier"),t.copier),
          !ro && h("button",{type:"button",class:"btn btn-petit btn-danger",disabled:d.occupe || d.chargement,
            onClick:()=>supprimer(d,x)},picto(h,"supprimer"),t.supprimer)))
        : h("p",{class:"texte-3"},t.aucuneSuppression),
      x.conseil && h("div",{class:"ix-proposition"},h("span",{class:"etiquette"},t.conseil),
        h("pre",{class:"code-bloc"},typeof EditeurSQL!=="undefined" ? EditeurSQL.extrait(x.conseil) : x.conseil)));
  }

  function rendreRapport({contexte:c,donnees:d}) {
    const {h}=c;
    d.contexte=c;
    const r=d.rapport, ro=!!d.session.lectureSeule;
    const principaux=r ? r.constats.filter(x=>x.type!=="statistiques") : [];
    return h("article",{class:"carte corps-index"},
      h("header",{class:"ix-entete"},
        h("h2",null,t.titreRapport+" · "+d.session.nom),
        h("p",{class:"texte-2"},t.rapportExplication)),
      h("div",{class:"ix-actions-doc"},
        h("button",{type:"button",class:"btn",disabled:d.chargement || d.occupe,onClick:()=>analyser(d)},picto(h,"actualiser"),t.actualiser),
        r && h("span",{class:"texte-2",role:"status"},[nombre(r.tables)+" "+t.tables,nombre(r.index)+" "+t.indexCompte,
          r.analyse ? t.avecStatistiques : t.sansStatistiques,t.duree+" "+duree(r.dureeMs)].join(" · "))),
      d.chargement && h("p",{class:"texte-2",role:"status"},t.chargement),
      d.message && h("div",{class:"bandeau bandeau-succes",role:"status"},d.message),
      d.erreur && h("div",{class:"bandeau bandeau-erreur",role:"alert"},d.erreur),
      r && !principaux.length && h("div",{class:"bandeau bandeau-succes",role:"status"},t.aucunConstat),
      r && types.map(type=>{
        const liste=r.constats.filter(x=>x.type===type);
        if (!liste.length) return null;
        return h("section",{class:"ix-groupe",key:type},
          h("h3",null,t[type]+" ("+liste.length+")"),
          h("p",{class:"champ-aide"},t[type+"Aide"]),
          h("ul",{class:"ix-constats"},liste.map(x=>rendreConstat(c,d,x,ro))));
      }),
      h("details",{class:"ix-limites"},h("summary",null,t.limites),
        h("ul",null,[t.limite1,t.limite2,t.limite3,t.limite4].map(l=>h("li",null,l)))));
  }

  PSModules.enregistrer("index",{
    menuContextuel:[
      {groupe:20,ordre:40,icone:"index",libelle:t.menuNouvel,
        visible:c=>!!c.session && c.objet?.type==="table" && !c.colonne && !/^sqlite_/i.test(c.objet.nom),
        desactive:c=>!c.disponible(),executer:c=>ouvrirConcepteur(c,null)},
      {groupe:20,ordre:41,icone:"index",libelle:t.menuModifier,
        visible:c=>!!c.session && c.objet?.type==="index" && !/^sqlite_autoindex_/i.test(c.objet.nom),
        desactive:c=>!c.disponible(),executer:c=>ouvrirConcepteur(c,c.objet)},
      {groupe:40,ordre:50,icone:"rapport",libelle:t.menuRapport,visible:c=>!!c.session && !c.objet,
        desactive:c=>!c.disponible(),executer:ouvrirRapport}],
    onglets:{
      concepteur,
      redondances:{titre:t.titreRapport,icone:"rapport",rendre:rendreRapport,
        avantFermeture:d=>!d.occupe,liberer:d=>{ ouverts.delete(d.cle); }}
    },
    // Fonctions pures exposées aux essais : le serveur doit produire le même SQL.
    outils:{sqlIndex,clauseWhere,nomPropose,erreurNom}
  });
}
