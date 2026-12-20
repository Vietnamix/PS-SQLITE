"use strict";
{
  const t=PSModules.textes("scripts");
  const categories=["tables","vues","index","declencheurs"];
  const LIGNES_MAX=1000;
  let compteur=0;
  const deux=n=>String(n).padStart(2,"0");
  const horodatage=(d=new Date())=>d.getFullYear()+deux(d.getMonth()+1)+deux(d.getDate())+"_"+
    deux(d.getHours())+deux(d.getMinutes())+deux(d.getSeconds());
  const nombre=n=>Number(n).toLocaleString("fr-FR");
  const quantite=(n,un,plusieurs)=>nombre(n)+" "+(n>1 ? plusieurs : un);
  const duree=ms=>ms<1000 ? nombre(ms)+" ms" : (ms/1000).toLocaleString("fr-FR",{maximumFractionDigits:1})+" s";
  function octets(n) {
    const unites=["octets","Kio","Mio","Gio","Tio"];
    let i=0;
    while (n>=1024 && i<unites.length-1) { n/=1024; i++; }
    return (i ? n.toLocaleString("fr-FR",{maximumFractionDigits:1}) : nombre(n))+" "+unites[i];
  }
  // Noms comparés comme SQLite les compare : casse ignorée pour les seules lettres ASCII.
  const ascii=s=>String(s).replace(/[A-Z]/g,x=>x.toLowerCase());
  const memeNom=(a,b)=>ascii(a)===ascii(b);
  const occupe=d=>!!d.travail;
  const sansInterdits=s=>String(s).replace(/[\x00-\x1f<>:"\/\\|?*]/g,"_").replace(/[. ]+$/,"").slice(0,60) || "script";

  // Même dossier que la base, nom horodaté : ventes.sqlite → ventes_20261220_103000.sql,
  // ou ventes_clients_20261220_103000.sql pour le script complet d'un objet.
  function nomPropose(session,objet) {
    const chemin=session.chemin, nom=chemin.split("\\").pop(), point=nom.lastIndexOf(".");
    const base=point>0 ? nom.slice(0,point) : nom;
    return chemin.slice(0,chemin.length-nom.length)+sansInterdits(base)+(objet ? "_"+sansInterdits(objet.nom) : "")+
      "_"+horodatage()+".sql";
  }

  // Base : tout est coché, schéma et données vers un fichier. Objet (F-065) : l'objet, ses index et
  // ses déclencheurs, schéma seul vers l'aperçu ; chaque option reste modifiable.
  function ouvrir(c,objet) {
    const s=c.session, cible=objet ? {type:objet.type,nom:objet.nom} : null;
    c.ouvrirDocument("scripts",{id:cible ? "scripts:"+cible.type+":"+cible.nom : "scripts",
      titre:t.titre+" · "+(cible ? cible.nom : s.nom),
      donnees:{uid:++compteur,session:s,objet:cible,catalogue:null,coches:null,chargement:false,
        contenu:cible ? "schema" : "les-deux",existants:"aucun",transaction:true,clesEtrangeres:true,sequence:true,
        lignesParInsert:"100",destination:cible ? "apercu" : "fichier",chemin:nomPropose(s,cible),morceaux:[]}});
  }

  function preselection(d,cat,avant) {
    const coches={};
    for (const k of categories) {
      const liste=cat[k];
      let noms;
      if (avant) noms=liste.map(x=>x.nom).filter(n=>avant[k].has(n));
      else if (!d.objet) noms=liste.map(x=>x.nom);
      else if (k==="tables" || k==="vues")
        noms=(d.objet.type==="view")===(k==="vues") ? liste.filter(x=>memeNom(x.nom,d.objet.nom)).map(x=>x.nom) : [];
      else noms=liste.filter(x=>memeNom(x.table,d.objet.nom)).map(x=>x.nom);
      coches[k]=new Set(noms);
    }
    return coches;
  }
  // Actualiser garde les choix des objets toujours présents ; les nouveaux restent décochés.
  async function charger(d) {
    const c=d.contexte;
    d.chargement=true;
    d.erreurCatalogue=null;
    try {
      const cat=await c.api("modules/scripts/objets?id="+encodeURIComponent(d.session.id));
      d.coches=preselection(d,cat,d.catalogue ? d.coches : null);
      d.catalogue=cat;
      d.absent=!!d.objet && !cat[d.objet.type==="view" ? "vues" : "tables"].some(x=>memeNom(x.nom,d.objet.nom));
    } catch (e) { d.erreurCatalogue=e.message; }
    finally {
      d.chargement=false;
      c.actualiserDocument();
    }
  }
  function cocher(d,oui) {
    for (const k of categories) d.coches[k]=new Set(oui ? d.catalogue[k].map(x=>x.nom) : []);
    d.contexte.actualiserDocument();
  }
  function selection(d) {
    const r={};
    for (const k of categories)
      r[k]=k==="tables" || d.contenu!=="donnees" ? d.catalogue[k].map(x=>x.nom).filter(n=>d.coches[k].has(n)) : [];
    return r;
  }
  function probleme(d) {
    const s=selection(d);
    if (!categories.some(k=>s[k].length)) return t.aucuneSelection;
    if (d.contenu==="donnees" && !d.catalogue.tables.some(x=>!x.virtuelle && d.coches.tables.has(x.nom))) return t.donneesSansTable;
    if (d.contenu!=="schema") {
      const n=Number(d.lignesParInsert);
      if (!Number.isInteger(n) || n<1 || n>LIGNES_MAX) return t.lignesInvalides;
    }
    if (d.destination==="fichier") {
      const chemin=d.chemin.trim();
      if (!chemin) return t.vide;
      if (!/\.sql$/i.test(chemin)) return t.extension;
    }
    return null;
  }

  async function parcourir(d) {
    const c=d.contexte, actuel=d.chemin.trim();
    const chemin=await c.choisirFichier({type:"sql",mode:"enregistrer",titre:t.choisir,chemin:actuel,
      nom:actuel.split("\\").pop() || nomPropose(d.session,d.objet).split("\\").pop()});
    if (!chemin) return;
    d.chemin=chemin;
    c.actualiserDocument();
  }
  function recevoir(d,m) {
    if (m.texte) d.morceaux.push(m.texte);
    if (m.etape) {
      d.etape=m.etape;
      d.objetCourant=m.objet ?? null;
      d.objets=m.objets; d.totalObjets=m.totalObjets;
      d.lignes=m.lignes; d.totalLignes=m.totalLignes;
    }
    d.contexte.actualiserDocument();
  }
  async function lancer(d,remplacer=false) {
    const c=d.contexte;
    if (occupe(d) || d.chargement || !d.catalogue) return;
    const fichier=d.destination==="fichier";
    // Après un script enregistré, un nom horodaté reçoit l'heure du nouveau.
    if (d.resultat?.chemin && fichier && !remplacer) d.chemin=d.chemin.trim().replace(/_\d{8}_\d{6}(\.sql)$/i,"_"+horodatage()+"$1");
    d.erreur=d.interrompue=d.resultat=d.tropGrand=d.copie=null;
    d.texte=null;
    const motif=probleme(d);
    if (motif) { d.erreur=motif; return c.actualiserDocument(); }
    d.morceaux=[];
    Object.assign(d,{etape:"lecture",objetCourant:null,objets:0,totalObjets:0,lignes:0,totalLignes:0,versFichier:fichier});
    d.travail=Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>deux(b.toString(16))).join("");
    let terminer;
    d.fin=new Promise(r=>{ terminer=r; });
    c.actualiserDocument();
    const corps={id:d.session.id,travail:d.travail,...selection(d),schema:d.contenu!=="donnees",donnees:d.contenu!=="schema",
      existants:d.existants,transaction:d.transaction,clesEtrangeres:d.clesEtrangeres,sequence:d.sequence,
      lignesParInsert:d.contenu==="schema" ? 100 : Number(d.lignesParInsert)};
    if (fichier) Object.assign(corps,{chemin:d.chemin.trim(),remplacer});
    let relancer=false;
    try {
      const r=await c.api("modules/scripts/generer",corps,false,m=>recevoir(d,m));
      if (r.confirmer) relancer=window.confirm(t.remplacer+" « "+r.chemin+" » ?");
      else if (r.erreur) {
        d.erreur=r.interrompue ? null : r.erreur;
        d.interrompue=!!r.interrompue;
        d.tropGrand=!!r.tropGrand;
      } else if (!r.fin) d.erreur=t.incomplet;
      else if (fichier) d.resultat=r;
      else {
        // Le texte arrive en morceaux ; sa longueur doit égaler celle comptée par le serveur.
        const texte=d.morceaux.join("");
        if (texte.length!==r.caracteres) d.erreur=t.incomplet;
        else {
          d.resultat=r;
          d.texte=texte;
          d.editeur??=creerEditeur("",undefined,{libelle:t.script});
          d.editeur.definir(texte);
        }
      }
    } catch (e) { d.erreur=e.message; }
    finally {
      d.morceaux=[];
      d.travail=null;
      d.etape=null;
      terminer();
      c.actualiserDocument();
    }
    if (relancer) return lancer(d,true);
  }
  async function interrompre(d) {
    if (!d.travail) return;
    try { await d.contexte.api("modules/scripts/interrompre",{travail:d.travail}); }
    catch (e) { d.erreur=e.message; d.contexte.actualiserDocument(); }
  }
  // L'événement copy, déclenché par le geste de l'utilisateur, écrit sans demander d'autorisation.
  function copier(d) {
    const texte=d.texte;
    if (texte==null) return;
    const annoncer=ok=>{ d.copie=ok ? "ok" : "refus"; d.contexte.actualiserDocument(); };
    let fait=false;
    const ecouteur=e=>{ e.clipboardData.setData("text/plain",texte); e.preventDefault(); fait=true; };
    document.addEventListener("copy",ecouteur,true);
    try { document.execCommand("copy"); } catch { fait=false; }
    finally { document.removeEventListener?.("copy",ecouteur,true); }
    if (fait) return annoncer(true);
    if (!navigator.clipboard) return annoncer(false);
    return navigator.clipboard.writeText(texte).then(()=>annoncer(true),()=>annoncer(false));
  }

  function legende(d) {
    const e=d.etape;
    if (e==="donnees") return t.etape_donnees+" « "+d.objetCourant+" » · "+nombre(d.lignes)+" "+t.sur+" "+nombre(d.totalLignes)+" "+t.lignes;
    const libelle=t["etape_"+e] || t.preparation;
    return ["tables","index","vues","declencheurs"].includes(e) && d.objetCourant ? libelle+" « "+d.objetCourant+" »" : libelle;
  }
  function resume(r) {
    return [quantite(r.tables,t.table,t.tablesMin),quantite(r.vues,t.vue,t.vuesMin),nombre(r.index)+" "+t.indexMin,
      quantite(r.declencheurs,t.declencheur,t.declencheursMin)].join(", ")+" · "+quantite(r.lignes,t.ligne,t.lignes);
  }
  function details(k,x) {
    if (k==="tables") return [x.virtuelle && t.virtuelle+(x.module ? " "+x.module : ""),x.sansRowid && "WITHOUT ROWID",
      x.strict && "STRICT",x.autoincrement && t.autoincrement].filter(Boolean).join(" · ");
    if (k==="index") return (x.unique ? t.unique+" · " : "")+t.sur+" "+x.table;
    if (k==="declencheurs") return t.sur+" "+x.table;
    return "";
  }

  function categorie(c,d,k,horsContenu) {
    const {h}=c;
    const liste=d.catalogue[k], coches=d.coches[k];
    const n=liste.filter(x=>coches.has(x.nom)).length;
    const tous=liste.length>0 && n===liste.length, partiel=n>0 && !tous;
    const bloque=occupe(d) || horsContenu;
    // Une case dans la légende échappe au disabled du fieldset : elle porte le sien.
    return h("fieldset",{class:"groupe-champs sc-categorie",disabled:bloque},
      h("legend",null,h("label",{class:"case"+(bloque || !liste.length ? " desactive" : "")},
        h("input",{type:"checkbox",checked:tous,disabled:bloque || !liste.length,ref:e=>{ if (e) e.indeterminate=partiel; },
          onChange:e=>{
            d.coches[k]=new Set(e.currentTarget.checked ? liste.map(x=>x.nom) : []);
            c.actualiserDocument();
          }}),
        t[k]+" ("+nombre(n)+"/"+nombre(liste.length)+")")),
      liste.length ? h("ul",{class:"sc-liste"},liste.map(x=>{
        const info=details(k,x);
        return h("li",{key:x.nom},h("label",{class:"case"+(bloque ? " desactive" : "")},
          h("input",{type:"checkbox",checked:coches.has(x.nom),disabled:bloque,
            onChange:e=>{
              if (e.currentTarget.checked) coches.add(x.nom); else coches.delete(x.nom);
              c.actualiserDocument();
            }}),
          h("span",{class:"sc-nom"},x.nom),info && h("span",{class:"texte-2 sc-info"},info)));
      })) : h("p",{class:"texte-2 sc-vide"},t.aucunObjet));
  }
  function radio(c,d,nom,valeur,libelle,bloque) {
    const {h}=c;
    return h("label",{class:"radio"+(bloque ? " desactive" : "")},
      h("input",{type:"radio",name:"sc-"+nom+"-"+d.uid,value:valeur,checked:d[nom]===valeur,disabled:bloque,
        onChange:()=>{ d[nom]=valeur; c.actualiserDocument(); }}),libelle);
  }
  function option(c,d,nom,libelle,bloque) {
    const {h}=c;
    return h("label",{class:"case"+(bloque ? " desactive" : "")},
      h("input",{type:"checkbox",checked:!!d[nom],disabled:bloque,
        onChange:e=>{ d[nom]=e.currentTarget.checked; c.actualiserDocument(); }}),libelle);
  }

  function rendre({contexte:c,donnees:d}) {
    const {h}=c;
    d.contexte=c;
    if (!d.catalogue && !d.chargement && !d.erreurCatalogue) charger(d);
    const actif=occupe(d), r=d.resultat, cat=d.catalogue;
    const id=n=>"sc-"+n+"-"+d.uid;
    const schemaSeul=d.contenu==="schema", donneesSeules=d.contenu==="donnees";
    const total=(d.totalObjets||0)+(d.totalLignes||0), fait=(d.objets||0)+(d.lignes||0);
    const pourcent=total ? Math.min(100,Math.floor(fait*100/total)) : 0;
    const disponibles=donneesSeules ? ["tables"] : categories;
    const coches=cat ? disponibles.reduce((n,k)=>n+d.coches[k].size,0) : 0;
    const objets=cat ? disponibles.reduce((n,k)=>n+cat[k].length,0) : 0;
    return h("article",{class:"carte corps-scripts"},
      h("header",{class:"sc-entete"},h("h2",null,t.titre+(d.objet ? " · "+d.objet.nom : "")),
        h("p",{class:"texte-2"},t.explication),d.objet && h("p",{class:"texte-2"},t.explicationObjet)),
      h("div",{class:"champ"},h("span",{class:"etiquette"},t.base),h("code",{class:"sc-source"},d.session.chemin)),
      h("section",{class:"sc-objets","aria-labelledby":id("objets")},
        h("div",{class:"sc-objets-entete"},
          h("span",{class:"etiquette",id:id("objets")},t.objets+(cat ? " · "+nombre(coches)+" "+t.cochesSur+" "+nombre(objets) : "")),
          h("div",{class:"sc-boutons"},
            h("button",{type:"button",class:"btn",disabled:!cat || actif,onClick:()=>cocher(d,true)},t.toutCocher),
            h("button",{type:"button",class:"btn",disabled:!cat || actif,onClick:()=>cocher(d,false)},t.toutDecocher),
            h("button",{type:"button",class:"btn",disabled:d.chargement || actif,onClick:()=>charger(d)},t.actualiser))),
        !cat && d.chargement && h("p",{class:"texte-2",role:"status"},t.chargement),
        d.erreurCatalogue && h("div",{class:"bandeau bandeau-erreur",role:"alert"},d.erreurCatalogue),
        d.absent && h("div",{class:"bandeau bandeau-avert",role:"status"},"« "+d.objet.nom+" » "+t.absent),
        cat && h("div",{class:"sc-categories"},categories.map(k=>categorie(c,d,k,donneesSeules && k!=="tables")))),
      h("div",{class:"sc-options"},
        h("fieldset",{class:"groupe-champs",disabled:actif},h("legend",null,t.contenu),
          radio(c,d,"contenu","les-deux",t.lesDeux,actif),radio(c,d,"contenu","schema",t.schema,actif),
          radio(c,d,"contenu","donnees",t.donnees,actif)),
        h("fieldset",{class:"groupe-champs",disabled:actif || donneesSeules},h("legend",null,t.existants),
          radio(c,d,"existants","aucun",t.creer,actif || donneesSeules),
          radio(c,d,"existants","si-absent",t.siAbsent,actif || donneesSeules),
          radio(c,d,"existants","remplacer",t.remplacerObjets,actif || donneesSeules)),
        h("fieldset",{class:"groupe-champs",disabled:actif},h("legend",null,t.options),
          option(c,d,"transaction",t.transaction,actif),
          option(c,d,"clesEtrangeres",t.clesEtrangeres,actif),
          option(c,d,"sequence",t.sequence+(cat && !cat.sequence ? " ("+t.sansSequence+")" : ""),actif || schemaSeul || (!!cat && !cat.sequence)),
          h("div",{class:"champ sc-lignes"},h("label",{for:id("lignes")},t.lignesParInsert),
            h("input",{id:id("lignes"),class:"saisie",type:"number",min:1,max:LIGNES_MAX,step:1,value:d.lignesParInsert,
              disabled:actif || schemaSeul,onInput:e=>{ d.lignesParInsert=e.currentTarget.value; }}))),
        h("fieldset",{class:"groupe-champs",disabled:actif},h("legend",null,t.destination),
          radio(c,d,"destination","fichier",t.fichier,actif),radio(c,d,"destination","apercu",t.apercu,actif),
          d.destination==="fichier" ? h("div",{class:"champ"},
            h("label",{for:id("chemin")},t.chemin),
            h("div",{class:"saisie-groupe"},
              h("input",{id:id("chemin"),class:"saisie mono",value:d.chemin,disabled:actif,spellcheck:false,
                onInput:e=>{ d.chemin=e.currentTarget.value; },
                onKeyDown:e=>{ if (e.key==="Enter" && !actif) lancer(d); }}),
              h("button",{type:"button",class:"btn",disabled:actif,onClick:()=>parcourir(d)},t.parcourir)))
            : h("p",{class:"texte-2 sc-note"},t.limiteApercu))),
      h("div",{class:"sc-actions"},
        actif ? h("button",{type:"button",class:"btn btn-arreter",onClick:()=>interrompre(d)},t.arreter)
          : h("button",{type:"button",class:"btn btn-principal",disabled:!cat || d.chargement,onClick:()=>lancer(d)},r ? t.nouvelle : t.generer)),
      (actif || r) && h("div",{class:"sc-progression"},
        h("div",{class:"progression"+(r ? " succes" : "")+(actif && !total ? " indeterminee" : ""),role:"progressbar",
          "aria-valuemin":0,"aria-valuemax":100,"aria-valuenow":r ? 100 : pourcent,"aria-label":t.titre},
          h("div",{class:"barre",style:{width:(r ? 100 : actif && !total ? 30 : pourcent)+"%"}})),
        h("div",{class:"progression-legende",role:"status"},
          h("span",null,r ? (r.chemin ? t.enregistre : t.genere) : legende(d)),actif && total>0 && h("span",null,pourcent+" %"))),
      r && h("div",{class:"bandeau bandeau-succes",role:"status"},
        h("div",null,h("strong",null,r.chemin ? t.enregistre : t.genere),
          h("dl",{class:"sc-bilan"},
            r.chemin && [h("dt",null,t.fichierBilan),h("dd",null,h("code",null,r.chemin))],
            r.octets!=null && [h("dt",null,t.taille),h("dd",null,octets(r.octets))],
            h("dt",null,t.contenuBilan),h("dd",null,resume(r)),
            h("dt",null,t.instructions),h("dd",null,nombre(r.instructions)+" · "+nombre(r.caracteres)+" "+t.caracteres),
            h("dt",null,t.duree),h("dd",null,duree(r.dureeMs))))),
      r?.avertissements?.length>0 && h("div",{class:"bandeau bandeau-avert",role:"status"},
        h("div",null,h("strong",null,t.avertissements),
          h("ul",{class:"sc-avertissements"},r.avertissements.map((a,i)=>h("li",{key:i},a))))),
      d.interrompue && h("div",{class:"bandeau bandeau-info",role:"status"},d.versFichier ? t.interrompue : t.interrompueApercu),
      d.erreur && h("div",{class:"bandeau bandeau-erreur",role:"alert"},
        h("div",null,h("p",{class:"sc-message"},d.erreur),
          d.tropGrand && h("button",{type:"button",class:"btn",onClick:()=>{
            d.destination="fichier";
            d.erreur=d.tropGrand=null;
            c.actualiserDocument();
          }},t.versFichier))),
      d.texte!=null && d.editeur && h("section",{class:"sc-apercu-bloc","aria-label":t.script},
        h("div",{class:"sc-apercu-entete"},
          h("span",{class:"etiquette"},t.script+" · "+nombre(d.texte.length)+" "+t.caracteres),
          h("button",{type:"button",class:"btn",onClick:()=>copier(d)},t.copier),
          d.copie && h("span",{class:"texte-2",role:"status"},d.copie==="ok" ? t.copie : t.copieRefusee)),
        h("div",{class:"sc-apercu"},d.editeur.rendre(true,t.script))));
  }

  PSModules.enregistrer("scripts",{
    menuContextuel:[
      {groupe:30,ordre:10,icone:"script",libelle:t.menu,visible:c=>!!c.session && !c.objet,
        desactive:c=>!c.disponible(),executer:c=>ouvrir(c,null)},
      {groupe:30,ordre:20,icone:"script",libelle:t.menuObjet,
        visible:c=>!!c.session && !c.colonne && (c.objet?.type==="table" || c.objet?.type==="view"),
        desactive:c=>!c.disponible(),executer:c=>ouvrir(c,c.objet)}],
    onglets:{scripts:{titre:t.titre,icone:"script",rendre,
      etat:d=>occupe(d) ? {execution:t.enCoursEtat,avertir:true,statut:legende(d)} : {},
      // Fermer pendant une génération : l'arrêter, puis attendre sa fin avant de retirer le document.
      avantFermeture:d=>{
        if (!occupe(d)) return true;
        if (!window.confirm(t.enCours)) return false;
        return async()=>{ await interrompre(d); await d.fin; };
      },
      liberer:d=>interrompre(d)}}
  });
}
