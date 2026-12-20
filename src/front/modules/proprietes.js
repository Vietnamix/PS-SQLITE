"use strict";
{
  const t=PSModules.textes("proprietes");
  const TYPES=["table","view","index","trigger","systeme"];
  const nombre=n=>n==null ? "" : Number(n).toLocaleString("fr-FR");
  function octets(n) {
    if (n==null) return "";
    const unites=["octets","Kio","Mio","Gio","Tio"];
    let v=Number(n), i=0;
    while (v>=1024 && i<unites.length-1) { v/=1024; i++; }
    return i ? v.toLocaleString("fr-FR",{maximumFractionDigits:1})+" "+unites[i]+" ("+nombre(n)+" octets)" : nombre(n)+" octets";
  }
  const duree=ms=>ms<1000 ? nombre(ms)+" ms" : (ms/1000).toLocaleString("fr-FR",{maximumFractionDigits:2})+" s";
  const heure=d=>d.toLocaleTimeString("fr-FR");
  const ouiNon=v=>v ? t.oui : t.non;
  const lignes=n=>nombre(n)+" "+(Number(n)===1 ? t.ligneUnite : t.lignesUnite);
  const pourcent=x=>(x*100).toLocaleString("fr-FR",{maximumFractionDigits:2})+" %";
  const nouveauTravail=()=>Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>b.toString(16).padStart(2,"0")).join("");
  const attendre=ms=>new Promise(ok=>setTimeout(ok,ms));

  // Données de chaque document ouvert, par identifiant d'onglet : rouvrir un document déjà
  // présent l'actualise au lieu de charger des données qui ne seraient pas affichées.
  const ouverts=new Map();
  function ouvrir(c,type,cle,titre,d) {
    const id=c.ouvrirDocument(type,{id:cle,titre,donnees:d,...(d.base ? {objet:null} : {})});
    const existant=ouverts.get(id);
    if (existant && existant!==d) charger(existant);
    else ouverts.set(id,d);
    return id;
  }
  const donnees=(c,base,objet)=>({session:c.session,objet,base,generation:0,mesures:{lignes:{},taille:{}},actifs:new Set(),contexte:c});
  function ouvrirObjet(c) {
    const o=c.objet;
    return ouvrir(c,"objet","objet:"+o.type+":"+o.nom,t.titre+" · "+o.nom,donnees(c,false,{type:o.type,nom:o.nom,table:o.table}));
  }
  function ouvrirBase(c) {
    return ouvrir(c,"base","base",t.titreBase+" · "+c.session.nom,donnees(c,true,null));
  }

  async function charger(d) {
    const c=d.contexte, generation=++d.generation;
    d.chargement=true;
    d.erreur=null;
    c.actualiserDocument();
    try {
      const r=d.base ? await c.api("modules/proprietes/base",{id:d.session.id}) :
        await c.api("modules/proprietes/objet",{id:d.session.id,type:d.objet.type,nom:d.objet.nom});
      if (generation!==d.generation) return;
      d.info=r;
      d.lu=new Date();
      d.disparu=r.disparu ? r.message : null;
    } catch (e) {
      if (generation===d.generation) d.erreur=e.message;
    } finally {
      if (generation===d.generation) d.chargement=false;
      c.actualiserDocument();
    }
    // La taille se calcule d'elle-même, sur une connexion à part : elle ne retient pas l'explorateur.
    const i=d.info;
    if (generation===d.generation && !d.base && i && !d.disparu && i.stockage && i.dbstat) mesurer(d,"taille");
  }

  async function mesurer(d,mesure) {
    const c=d.contexte, m=d.mesures[mesure];
    if (m.travail) interrompre(d,mesure);
    const travail=nouveauTravail();
    Object.assign(m,{travail,erreur:null,interrompu:false});
    d.actifs.add(travail);
    c.actualiserDocument();
    try {
      const r=await c.api("modules/proprietes/mesurer",{id:d.session.id,type:d.objet.type,nom:d.objet.nom,mesure,travail});
      if (m.travail!==travail) return;
      if (r.disparu) d.disparu=r.message;
      else if (r.interrompu) m.interrompu=true;
      else { m.resultat=r; m.date=new Date(); }
    } catch (e) {
      if (m.travail===travail) m.erreur=e.message;
    } finally {
      d.actifs.delete(travail);
      if (m.travail===travail) { m.travail=null; c.actualiserDocument(); }
    }
  }
  // Le serveur peut ne pas avoir encore inscrit la mesure : on réessaie brièvement, tant que
  // sa réponse n'est pas arrivée, même si une nouvelle mesure l'a remplacée dans le document.
  async function interrompre(d,mesure) {
    const travail=d.mesures[mesure].travail;
    for (let essai=0; travail && essai<20; essai++) {
      let r;
      try { r=await d.contexte.api("modules/proprietes/interrompre",{travail}); }
      catch { return; }
      if (r.interrompu || !d.actifs.has(travail)) return;
      await attendre(100);
    }
  }
  function liberer(d) {
    d.generation++;
    for (const [id,x] of ouverts) if (x===d) ouverts.delete(id);
    return Promise.all(["lignes","taille"].map(m=>interrompre(d,m)));
  }
  async function copier(d,texte) {
    try { await navigator.clipboard.writeText(texte); d.annonce=t.copie; }
    catch { d.annonce=t.copieRefusee; }
    d.contexte.actualiserDocument();
  }

  // Modèle commun au rendu et à la copie : sections de lignes « libellé, texte ».
  const L=(libelle,texte,code=false)=>texte==null || texte==="" ? null : {libelle,texte:String(texte),code};
  function fichier(f) { return f?.present ? t.present+" · "+octets(f.octets) : t.absent; }
  function sectionsBase(i) {
    const o=i.options || {};
    const lecture=[i.lectureSeule && t.lectureSession,i.fichierLectureSeule && t.lectureFichier].filter(Boolean);
    return [
      {id:"general",titre:t.general,lignes:[L(t.chemin,i.chemin,true),L(t.tailleFichier,i.fichier?.present ? octets(i.fichier.octets) : t.absent),
        L(t.wal,fichier(i.wal)),L(t.shm,fichier(i.shm)),L(t.journal,fichier(i.journal)),L(t.version,i.sqlite),
        L(t.lectureSeule,lecture.length ? t.oui+" : "+lecture.join(", ") : t.lectureEcriture)]},
      {id:"options",titre:t.optionsBase,note:t.lectureSeuleStricte,lignes:[
        ...["page_size","page_count","freelist_count"].map(p=>L(p,nombre(o[p])+" · "+t.pragmas[p],true)),
        L(t.tailleCalculee,octets(o.tailleCalculee)),
        ...["encoding","journal_mode","auto_vacuum","user_version","application_id","schema_version","data_version",
          "foreign_keys","synchronous","cache_size"].map(p=>L(p,(o[p]==null ? t.inconnu : String(o[p]))+" · "+t.pragmas[p],true))]}
    ];
  }
  function texteEstimation(e) {
    if (!e || !e.applicable) return t.estimationNon;
    if (!e.analyse) return t.sansAnalyse;
    if (e.estimation==null) return t.sansEntree;
    return t.environ+" "+lignes(e.estimation)+(e.index ? " ("+t.parIndex+" "+e.index+")" : " ("+t.parTable+")");
  }
  function sectionsObjet(i,d) {
    const nature=t.natures[i.nature] || i.nature;
    const sections=[{id:"general",titre:t.general,lignes:[L(t.nom,i.nom,true),
      L(t.type,nature+(i.options?.module ? " ("+t.module+" "+i.options.module+")" : "")),L(t.schema,i.schema,true),
      L(t.tableAssociee,i.table,true),L(t.parent,i.parent,true)]}];
    const o=i.options;
    if (o) sections.push({id:"options",titre:t.options,lignes:[L(t.strict,ouiNon(o.strict)),L(t.sansRowid,ouiNon(o.sansRowid)),
      L(t.autoincrement,ouiNon(o.autoincrement)+(o.sequence!=null ? " · "+t.sequence+" : "+nombre(o.sequence) : "")),
      L(t.virtuelle,o.virtuelle ? t.oui+(o.module ? " · "+t.module+" "+o.module : "") : t.non),
      L(t.source,o.source==="liste" ? t.sourceListe : t.sourceCreate)]});
    const ml=d.mesures.lignes, r=ml.resultat;
    sections.push({id:"lignes",titre:t.lignes,mesure:i.comptable ? "lignes" : null,
      note:i.lignes?.estimation!=null ? t.dateAnalyse : null,lignes:[L(t.estimation,texteEstimation(i.lignes)),
      L(t.comptage,!i.comptable ? t.nonComptable : ml.travail ? t.enCours : ml.interrompu ? t.interrompu : ml.erreur ? ml.erreur :
        r ? lignes(r.nombre)+" · "+t.compte+" "+duree(r.dureeMs)+" · "+t.compteA+" "+heure(ml.date) : null)]});
    const mt=d.mesures.taille, s=mt.resultat;
    const taille={id:"taille",titre:t.taille,mesure:i.stockage && i.dbstat ? "taille" : null,lignes:[]};
    if (!i.stockage) taille.lignes.push(L(t.taille,t.sansStockage));
    else if (!i.dbstat) taille.lignes.push(L(t.taille,t.sansDbstat));
    else if (mt.travail) taille.lignes.push(L(t.taille,t.calcul));
    else if (mt.interrompu) taille.lignes.push(L(t.taille,t.tailleInterrompue));
    else if (mt.erreur) taille.lignes.push(L(t.taille,mt.erreur));
    else if (s) {
      taille.lignes.push(L(t.pages,nombre(s.pages)),L(t.octets,octets(s.octets)),L(t.debordement,nombre(s.debordement)),
        L(t.part,pourcent(s.part)+" ("+nombre(s.pages)+" / "+nombre(s.pagesBase)+")"),L(t.utile,octets(s.utile)),
        L(t.libre,octets(s.libre)),L(t.mesureEn,duree(s.dureeMs)+" · "+heure(mt.date)));
      taille.arbres=s.arbres;
    }
    sections.push(taille);
    const st=i.structure || {};
    const structure={id:"structure",titre:t.structure,lignes:[]};
    if (st.erreur) structure.lignes.push(L(t.structure,st.erreur));
    else if (i.typeSqlite==="index") structure.lignes.push(L(t.colonnes,nombre(st.colonnes)),L(t.unique,ouiNon(st.unique)),
      L(t.partiel,ouiNon(st.partiel)),L(t.automatique,ouiNon(st.automatique)));
    else if (i.typeSqlite==="trigger") structure.lignes.push(L(t.moment,st.moment),L(t.evenement,st.evenement));
    else {
      structure.lignes.push(L(t.colonnes,nombre(st.colonnes)+(st.generees ? " ("+t.generees+" : "+nombre(st.generees)+")" : "")+
        (st.cachees ? " · "+nombre(st.cachees)+" "+t.cachees : "")));
      if (st.index!=null) structure.lignes.push(L(t.index,nombre(st.index)+(st.indexAutomatiques ? " ("+t.automatiques+" : "+nombre(st.indexAutomatiques)+")" : "")),
        L(t.clesEtrangeres,nombre(st.clesEtrangeres)));
      structure.lignes.push(L(t.declencheurs,nombre(st.declencheurs)));
    }
    sections.push(structure);
    sections.push({id:"sql",titre:t.sql,sql:i.sql ?? null,lignes:[]});
    return sections;
  }
  function sections(d) {
    if (!d.info || d.disparu) return [];
    const liste=d.base ? sectionsBase(d.info) : sectionsObjet(d.info,d);
    for (const s of liste) s.lignes=s.lignes.filter(Boolean);
    return liste;
  }
  function texte(d) {
    return [d.titre,...sections(d).flatMap(s=>["",s.titre,...s.lignes.map(l=>l.libelle+"\t"+l.texte),
      ...(s.id==="sql" ? [s.sql || t.sansSql] : [])])].join("\r\n");
  }

  function rendre({contexte:c,donnees:d}) {
    const {h}=c;
    d.contexte=c;
    // Première lecture au premier rendu, une fois le document monté.
    if (!d.demarre) { d.demarre=true; Promise.resolve().then(()=>charger(d)); }
    const titre=d.base ? t.titreBase+" · "+d.session.nom : t.titre+" · "+d.objet.nom;
    d.titre=titre;
    const bouton=(libelle,fn,classe="btn",attributs={})=>h("button",{type:"button",class:classe,onClick:fn,...attributs},libelle);
    const ligne=l=>h("div",{class:"pr-ligne"},h("dt",null,l.libelle),
      h("dd",null,h(l.code ? "code" : "span",{class:"pr-valeur"},l.texte),
        bouton(h("span",{class:"picto","data-nom":"copier","aria-hidden":"true"}),()=>copier(d,l.texte),"btn btn-icone btn-petit pr-copier",{title:t.copierValeur+" : "+l.libelle,"aria-label":t.copierValeur+" : "+l.libelle})));
    const actionMesure=s=>{
      if (!s.mesure) return null;
      const m=d.mesures[s.mesure];
      return h("div",{class:"pr-actions"},m.travail ?
        bouton(t.arreter,()=>interrompre(d,s.mesure),"btn btn-arreter") :
        bouton(s.mesure==="lignes" ? t.compter : t.relancer,()=>mesurer(d,s.mesure),"btn"+(s.mesure==="lignes" ? " btn-principal" : ""),
          {disabled:!!d.disparu}));
    };
    const arbres=liste=>liste?.length>0 && h("table",{class:"pr-arbres"},
      h("thead",null,h("tr",null,h("th",null,t.nom),h("th",null,t.role),h("th",null,t.pages),h("th",null,t.octets),h("th",null,t.debordement))),
      h("tbody",null,liste.map(a=>h("tr",{key:a.nom},h("td",null,h("code",null,a.nom)),h("td",null,t.roles[a.role] || a.role),
        h("td",{class:"nombre"},nombre(a.pages)),h("td",{class:"nombre"},nombre(a.octets)),h("td",{class:"nombre"},nombre(a.debordement))))));
    const section=s=>h("section",{class:"pr-section pr-"+s.id,key:s.id},
      h("h3",null,s.titre),
      s.lignes.length>0 && h("dl",null,s.lignes.map(ligne)),
      s.note && h("p",{class:"texte-2 pr-note"},s.note),
      arbres(s.arbres),
      s.id==="sql" && (s.sql ? h("div",{class:"pr-sql"},h("pre",null,h("code",null,s.sql)),
        h("div",{class:"pr-actions"},bouton(t.copier,()=>copier(d,s.sql)))) : h("p",{class:"texte-2"},t.sansSql)),
      actionMesure(s));
    const i=d.info;
    return h("article",{class:"carte corps-proprietes","aria-busy":d.chargement ? "true" : "false"},
      h("header",{class:"pr-entete"},
        h("h2",null,titre),
        h("div",{class:"pr-actions"},
          bouton(t.actualiser,()=>charger(d),"btn",{disabled:!!d.chargement}),
          bouton(t.copierTout,()=>copier(d,texte(d)),"btn",{disabled:!i || !!d.disparu})),
        h("p",{class:"texte-2",role:"status"},d.chargement ? t.chargement :
          d.lu && i?.dureeMs!=null ? t.luEn+" "+duree(i.dureeMs)+" "+t.a+" "+heure(d.lu) : "")),
      d.disparu && h("div",{class:"bandeau bandeau-avert",role:"alert"},h("strong",null,t.disparu),h("p",null,d.disparu)),
      d.erreur && h("div",{class:"bandeau bandeau-erreur",role:"alert"},d.erreur),
      sections(d).map(section),
      d.annonce && h("p",{class:"pr-annonce texte-2",role:"status"},d.annonce));
  }

  PSModules.enregistrer("proprietes",{
    menuContextuel:[
      {groupe:90,ordre:10,icone:"info",libelle:t.menu,
        visible:c=>!!c.session && !!c.objet && !c.colonne && TYPES.includes(c.objet.type),
        desactive:c=>!c.disponible(),executer:ouvrirObjet},
      {groupe:90,ordre:10,icone:"info",libelle:t.menuBase,visible:c=>!!c.session && !c.objet,
        desactive:c=>!c.disponible(),executer:ouvrirBase}],
    onglets:{
      objet:{titre:t.titre,icone:"info",rendre,liberer},
      base:{titre:t.titreBase,icone:"base",rendre,liberer}}
  });
}
