"use strict";
{
  const t=PSModules.textes("maintenance");
  // Données du document ouvert pour chaque base : un menu d’objet retrouve le document de sa base.
  const documents=new Map();
  const nombre=n=>Number(n).toLocaleString("fr-FR");
  function octets(n) {
    if (n==null) return t.inconnu;
    const unites=[t.octetsMot,"Kio","Mio","Gio","Tio"];
    let i=0;
    while (Math.abs(n)>=1024 && i<unites.length-1) { n/=1024; i++; }
    return (i ? n.toLocaleString("fr-FR",{maximumFractionDigits:1}) : nombre(n))+" "+unites[i];
  }
  const duree=ms=>ms==null ? "" : ms<1000 ? nombre(ms)+" ms" : (ms/1000).toLocaleString("fr-FR",{maximumFractionDigits:1})+" s";
  const deux=n=>String(n).padStart(2,"0");
  const horodatage=(d=new Date())=>d.getFullYear()+deux(d.getMonth()+1)+deux(d.getDate())+"_"+deux(d.getHours())+deux(d.getMinutes())+deux(d.getSeconds());
  const identifiant=()=>Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>deux(b.toString(16))).join("");
  const lectureSeule=c=>!!(c.session?.lectureSeule || c.capacites?.lectureSeule);
  const cibleObjet=c=>!!c.session && !!c.objet && !c.colonne && (c.objet.type==="table" || c.objet.type==="index");
  const majuscules=s=>s ? String(s).toUpperCase() : t.inconnu;
  // En WAL, des pages validées peuvent être présentes uniquement dans le journal.
  const tailleVacuum=e=>Math.max(e.octets || 0,(e.pages || 0)*(e.taillePage || 0));
  function borner(valeur,min,max,defaut) {
    const n=Math.floor(Number(valeur));
    return Number.isFinite(n) ? Math.min(max,Math.max(min,n)) : defaut;
  }
  const stat=(nom,n)=>n==null ? nom+" "+t.absente : nom+" : "+nombre(n)+" "+(n===1 ? t.ligne : t.lignes);

  // Copie compacte proposée à côté de la base : ventes.sqlite → ventes_compacte_20261220_103000.sqlite.
  function nomCopie(chemin) {
    const nom=chemin.split("\\").pop(), point=nom.lastIndexOf(".");
    const racine=point>0 ? nom.slice(0,point) : nom, ext=point>0 ? nom.slice(point).toLowerCase() : "";
    return chemin.slice(0,chemin.length-nom.length)+racine+"_compacte_"+horodatage()+
      ([".sqlite",".sqlite3",".db",".db3"].includes(ext) ? nom.slice(point) : ".sqlite");
  }

  function donnees(c) {
    let d=documents.get(c.session.id);
    if (!d) {
      d={session:c.session,etat:null,maximum:100,autoVacuum:"",pages:0,destination:nomCopie(c.session.chemin),
        resultats:{},messages:{},op:null,dernier:null};
      documents.set(c.session.id,d);
    }
    if (!d.contexte) d.contexte=c;
    return d;
  }
  function ouvrir(c) {
    const d=donnees(c);
    c.ouvrirDocument("maintenance",{id:"maintenance",titre:t.titre+" · "+c.session.nom,donnees:d,objet:null});
    if (!d.op) actualiserEtat(d);
    return d;
  }

  async function actualiserEtat(d) {
    const c=d.contexte, demande={};
    d.chargement=demande;
    c.actualiserDocument();
    try {
      const etat=await c.api("modules/maintenance/etat",{id:d.session.id});
      if (d.chargement!==demande) return;
      d.etat=etat;
      d.erreurEtat=null;
    } catch (e) { if (d.chargement===demande) d.erreurEtat=e.message; }
    finally {
      if (d.chargement===demande) {
        d.chargement=null;
        c.actualiserDocument();
      }
    }
  }

  // Une opération à la fois par document. La route répond en NDJSON : {etape, ecouleMs} chaque
  // seconde, puis le bilan ; la confirmation d’un remplacement (VACUUM INTO) arrive en JSON simple.
  async function lancer(d,section,route,corps,libelle) {
    if (d.op) return null;
    const c=d.contexte, travail=identifiant();
    d.messages[section]=null;
    d.resultats[section]=null;
    d.op={section,libelle,travail,ecouleMs:0};
    c.actualiserDocument();
    let r=null;
    try {
      r=await c.api("modules/maintenance/"+route,{id:d.session.id,travail,...corps},false,m=>{
        if (d.op?.travail!==travail || m.ecouleMs==null) return;
        d.op.ecouleMs=m.ecouleMs;
        // Un clic immédiat peut précéder l'enregistrement du travail par le serveur.
        if (d.op.relancerArret) interrompre(d);
        c.actualiserDocument();
      });
      if (r.erreur) d.messages[section]={texte:r.erreur,info:!!r.interrompue};
      else if (!r.confirmer) {
        d.resultats[section]={...r,libelle};
        if (r.arretTardif) d.messages[section]={texte:t.arretTardif,info:true};
      }
    } catch (e) { d.messages[section]={texte:e.message}; }
    finally {
      d.op=null;
      if (!r?.confirmer) d.dernier={libelle,dureeMs:r?.dureeMs,echec:!r?.fin};
      c.actualiserDocument();
    }
    if (r && !r.confirmer) {
      await actualiserEtat(d);
      // ANALYZE peut créer sqlite_stat1 et sqlite_stat4, visibles dans l’explorateur.
      if (r.statCreees) await c.actualiserSchema?.().catch(()=>{});
    }
    return r;
  }
  async function interrompre(d) {
    const op=d.op;
    if (!op) return;
    op.relancerArret=false;
    try {
      const r=await d.contexte.api("modules/maintenance/interrompre",{travail:op.travail});
      op.relancerArret=!r.interrompu;
    }
    catch (e) {
      d.messages[op.section]={texte:e.message};
      d.contexte.actualiserDocument();
    }
  }

  const integrite=(d,controle)=>lancer(d,"integrite","integrite",{controle,maximum:d.maximum},controle);
  function statistiques(d,action,objet) {
    const nom={analyze:"ANALYZE",optimize:"PRAGMA optimize",reindex:"REINDEX"}[action];
    const libelle=objet ? nom+" "+(objet.type==="index" ? t.surIndex : t.surTable)+" « "+objet.nom+" »" :
      action==="optimize" ? nom : nom+" "+t.surBase;
    return lancer(d,"statistiques","statistiques",objet ? {action,type:objet.type,nom:objet.nom} : {action},libelle);
  }
  async function vacuum(d) {
    const e=d.etat || {};
    let texte=t.confirmerVacuum+" « "+d.session.nom+" »"+(e.octets!=null ? " ("+octets(tailleVacuum(e))+")" : "")+". "+t.confirmerVacuum2;
    if (d.autoVacuum && d.autoVacuum!==e.autoVacuum) texte+=" "+t.confirmerAuto+" "+majuscules(e.autoVacuum)+" à "+majuscules(d.autoVacuum)+".";
    if (!window.confirm(texte+"\n\n"+t.confirmerVacuum3)) return null;
    const corps={accord:true};
    if (d.autoVacuum) corps.autoVacuum=d.autoVacuum;
    return lancer(d,"compactage","vacuum",corps,"VACUUM");
  }
  async function vacuumInto(d,remplacer=false) {
    // Après une copie réussie, un nom horodaté reçoit l’heure de la nouvelle copie.
    if (!remplacer && d.resultats.compactage?.copie) d.destination=d.destination.trim().replace(/_\d{8}_\d{6}(\.[^.\\]+)$/,"_"+horodatage()+"$1");
    const chemin=d.destination.trim();
    if (!chemin) {
      d.messages.compactage={texte:t.destinationVide};
      return d.contexte.actualiserDocument();
    }
    const r=await lancer(d,"compactage","vacuum-into",{chemin,remplacer},"VACUUM INTO");
    if (r?.confirmer && window.confirm(t.remplacer+" « "+r.chemin+" » ?")) return vacuumInto(d,true);
    return r;
  }
  async function parcourir(d) {
    const c=d.contexte, actuel=d.destination.trim();
    const chemin=await c.choisirFichier({type:"bases",mode:"enregistrer",titre:t.choisir,chemin:actuel,
      nom:actuel.split("\\").pop() || nomCopie(d.session.chemin).split("\\").pop()});
    if (!chemin) return;
    d.destination=chemin;
    c.actualiserDocument();
  }
  const incremental=d=>lancer(d,"compactage","vacuum-incremental",{pages:d.pages},"incremental_vacuum("+d.pages+")");
  const checkpoint=(d,mode)=>lancer(d,"wal","checkpoint",{mode},"wal_checkpoint("+mode+")");

  // REINDEX et ANALYZE d’une table ou d’un index (F-070) : le résultat s’affiche dans le document
  // de maintenance de la base, ouvert au besoin.
  async function surObjet(c,action) {
    const d=ouvrir(c);
    if (d.op) {
      d.messages.statistiques={texte:t.dejaEnCours+" ("+d.op.libelle+").",info:true};
      d.contexte.actualiserDocument();
      return null;
    }
    return statistiques(d,action,{type:c.objet.type,nom:c.objet.nom});
  }

  // ---- Rapports ----

  function valeurSql(v) {
    if (v===null || v===undefined) return "NULL";
    if (typeof v==="object") return v.base64!=null ? "BLOB" : JSON.stringify(v);
    return typeof v==="string" ? "'"+v.replace(/'/g,"''")+"'" : String(v);
  }
  function objetProbleme(p) {
    if (!p.objet) return t.baseEntiere;
    let texte=(p.type==="index" ? t.index : t.table)+" "+p.objet;
    if (p.table && p.table!==p.objet) texte+=" ("+t.table+" "+p.table+")";
    if (p.colonne) texte+=", "+t.colonne+" "+p.colonne;
    return texte;
  }
  function cleProbleme(p) {
    if (!p.colonnes) return "→ "+p.parent;
    const refs=(p.references || []).map(v=>v ?? t.clePrimaire);
    return "("+p.colonnes.join(", ")+") → "+p.parent+(refs.length ? " ("+refs.join(", ")+")" : "");
  }
  const valeursProbleme=p=>p.valeurs && p.colonnes ? p.colonnes.map((col,i)=>col+" = "+valeurSql(p.valeurs[i])).join(", ") : "";

  function rapportIntegrite(h,r) {
    if (!r) return null;
    const entete=r.libelle+" · "+duree(r.dureeMs);
    if (!r.nombre) return h("div",{class:"bandeau bandeau-succes mt-resultat",role:"status"},
      h("div",null,h("strong",null,t.aucunProbleme)," · "+entete));
    const cles=r.problemes.some(p=>p.nature==="cle");
    const entetes=cles ? [t.colTable,t.colLigne,t.colCle,t.colValeurs] : [t.colNature,t.colObjet,t.colDetail];
    return h("div",{class:"mt-rapport"},
      h("div",{class:"bandeau bandeau-avert mt-resultat",role:"status"},
        h("div",null,h("strong",null,nombre(r.nombre)+" "+(r.nombre===1 ? t.probleme : t.problemes)),
          " · "+entete+(r.tronque ? " · "+t.tronque+" "+nombre(r.maximum)+" "+t.tronque2 : ""))),
      h("div",{class:"mt-defile"},h("table",{class:"tableau mt-tableau"},
        h("thead",null,h("tr",null,entetes.map(x=>h("th",{scope:"col"},x)))),
        h("tbody",null,r.problemes.map(p=>p.nature==="cle" ?
          h("tr",null,h("td",null,p.table),h("td",{class:"nombre"},p.rowid==null ? t.sansRowid : String(p.rowid)),
            h("td",null,cleProbleme(p)),h("td",{class:"mono"},valeursProbleme(p))) :
          cles ? h("tr",null,h("td",{colSpan:4},(t.natures[p.nature] || p.nature)+" : "+p.message)) :
          h("tr",null,h("td",null,t.natures[p.nature] || p.nature),h("td",null,objetProbleme(p)),
            h("td",{class:"mono"},p.message)))))));
  }

  function rapportStatistiques(h,r) {
    if (!r) return null;
    const lignes=[];
    if (r.action==="reindex") lignes.push(nombre(r.index)+" "+(r.index===1 ? t.indexReconstruit : t.indexReconstruits));
    if (r.action==="optimize") {
      lignes.push(r.analyses.length ? t.reanalysees+" : "+r.analyses.map(a=>a.replace(/^ANALYZE /i,"")).join(", ") : t.rienAReanalyser);
      if (r.indexExamines!=null) lignes.push(t.indexExamines+" : "+nombre(r.indexExamines));
    }
    if (r.lignesStat1!=null) lignes.push(t.lignesObjet+" sqlite_stat1 : "+nombre(r.lignesStat1)+
      (r.lignesStat4!=null ? " · sqlite_stat4 : "+nombre(r.lignesStat4) : ""));
    lignes.push(stat("sqlite_stat1",r.stat1)+(r.statCreees ? " ("+t.creee+")" : "")+" · "+stat("sqlite_stat4",r.stat4));
    return h("div",{class:"bandeau bandeau-succes mt-resultat",role:"status"},h("div",null,
      h("strong",null,r.libelle+" "+t.termine+" · "+duree(r.dureeMs)),
      h("ul",{class:"mt-liste"},lignes.map(l=>h("li",null,l)))));
  }

  function tableauTailles(h,d,e) {
    const r=d.resultats.compactage;
    const colonnes=r?.avant ? [[t.avant,r.avant],[t.apres,r.apres]] :
      r?.copie ? [[t.base,r.source],[t.copieCompacte,r.copie]] : [[t.actuellement,e]];
    const lignes=[[t.taille,m=>octets(m.octets)],
      [t.lignePages,m=>m.pages==null ? t.inconnu : nombre(m.pages)+(m.taillePage ? " × "+nombre(m.taillePage)+" "+t.octetsMot : "")],
      [t.pagesLibres,m=>m.pagesLibres==null ? t.inconnu : nombre(m.pagesLibres)]];
    return h("table",{class:"tableau mt-tableau mt-tailles"},
      h("thead",null,h("tr",null,h("th",null,""),colonnes.map(([titre])=>h("th",{scope:"col",class:"nombre"},titre)))),
      h("tbody",null,lignes.map(([titre,valeur])=>h("tr",null,h("th",{scope:"row"},titre),
        colonnes.map(([,m])=>h("td",{class:"nombre"},m ? valeur(m) : t.inconnu))))));
  }

  function rapportCompactage(h,r) {
    if (!r) return null;
    const lignes=[];
    if (r.avant && r.apres) {
      if (r.avant.octets!=null && r.apres.octets!=null) {
        const gain=r.avant.octets-r.apres.octets;
        lignes.push(t.taille+" : "+octets(r.avant.octets)+" → "+octets(r.apres.octets)+
          (gain>0 && r.avant.octets ? " ("+t.gain+" "+octets(gain)+", "+Math.round(gain*100/r.avant.octets)+" %)" : ""));
      }
      lignes.push(t.pagesLibres+" : "+nombre(r.avant.pagesLibres)+" → "+nombre(r.apres.pagesLibres));
      if (r.pagesDemandees!=null) lignes.push(nombre(Math.max(0,r.avant.pages-r.apres.pages))+" "+t.pagesLiberees);
      if (r.avant.autoVacuum!==r.apres.autoVacuum) lignes.push(t.autoVacuum+" : "+majuscules(r.avant.autoVacuum)+" → "+majuscules(r.apres.autoVacuum));
      if (r.journal==="wal") lignes.push(t.walApresVacuum);
    }
    if (r.copie) lignes.push(t.copieCreee+" : "+r.copie.chemin+" · "+octets(r.copie.octets)+" · "+nombre(r.copie.pages)+" "+t.pagesMot);
    return h("div",{class:"bandeau bandeau-succes mt-resultat",role:"status"},h("div",null,
      h("strong",null,r.libelle+" "+t.termine+" · "+duree(r.dureeMs)),
      h("ul",{class:"mt-liste"},lignes.map(l=>h("li",null,l)))));
  }

  function rapportWal(h,r) {
    if (!r) return null;
    const chiffre=(titre,valeur,aide)=>[h("dt",null,titre),h("dd",{class:"nombre"},String(valeur)),h("dd",{class:"texte-2"},aide)];
    return h("div",{class:"bandeau "+(r.bloque ? "bandeau-avert" : "bandeau-succes")+" mt-resultat",role:"status"},h("div",null,
      h("strong",null,r.libelle+" "+t.termine+" · "+duree(r.dureeMs)),
      h("dl",{class:"mt-chiffres"},
        chiffre(t.bloque,r.bloque,t.bloqueAide),
        chiffre(t.trames,r.trames,t.tramesAide),
        chiffre(t.recopiees,r.recopiees,t.recopieesAide),
        h("dt",null,t.fichierWalAvantApres),h("dd",{class:"nombre"},octets(r.octetsWalAvant)+" → "+octets(r.octetsWalApres)),h("dd",null,"")),
      r.mode==="TRUNCATE" && !r.bloque && h("p",{class:"texte-2"},t.tronqueWal)));
  }

  function rendre({contexte:c,donnees:d}) {
    const {h}=c;
    d.contexte=c;
    const e=d.etat || {};
    const ro=lectureSeule(c) || !!e.lectureSeule;
    const occupe=!!d.op;
    const id=n=>"mt-"+n+"-"+d.session.id;
    const bouton=(texte,fn,{titre,principal=false,desactive=false}={})=>h("button",{type:"button",
      class:"btn"+(principal ? " btn-principal" : ""),title:titre,disabled:occupe || desactive,onClick:fn},texte);
    const ecriture=aide=>ro ? t.lectureSeuleBouton : aide;
    const message=cle=>{
      const m=d.messages[cle];
      return m && h("div",{class:"bandeau "+(m.info ? "bandeau-info" : "bandeau-erreur"),role:m.info ? "status" : "alert"},m.texte);
    };
    const progression=cle=>d.op?.section===cle && h("div",{class:"mt-progression"},
      h("div",{class:"progression indeterminee",role:"progressbar","aria-label":d.op.libelle},h("div",{class:"barre"})),
      h("div",{class:"mt-progression-ligne",role:"status"},
        h("span",null,d.op.libelle+" "+t.enCours+(d.op.ecouleMs ? " · "+duree(d.op.ecouleMs) : "")),
        h("button",{type:"button",class:"btn btn-arreter",onClick:()=>interrompre(d)},t.arreter)));
    const section=(cle,titre,explication,...contenu)=>h("section",{class:"carte mt-section mt-"+cle,"aria-labelledby":id(cle)},
      h("h3",{id:id(cle)},titre),explication && h("p",{class:"texte-2"},explication),...contenu,progression(cle),message(cle));

    const etat=[
      [t.fichier,h("code",null,d.session.chemin)],
      [t.taille,e.octets==null ? t.inconnu : octets(e.octets)+(e.pages!=null ?
        " · "+nombre(e.pages)+" "+t.pagesMot+" × "+nombre(e.taillePage)+" "+t.octetsMot : "")],
      [t.pagesLibres,e.pagesLibres==null ? t.inconnu : nombre(e.pagesLibres)+(e.taillePage ? " ("+octets(e.pagesLibres*e.taillePage)+")" : "")],
      [t.journal,majuscules(e.journal)+(e.octetsWal!=null ? " · "+t.fichierWal+" "+octets(e.octetsWal) : "")],
      [t.autoVacuum,majuscules(e.autoVacuum)],
      [t.statistiques,e.journal ? stat("sqlite_stat1",e.stat1)+" · "+stat("sqlite_stat4",e.stat4) : t.inconnu],
      [t.moteur,"SQLite "+(e.version || c.capacites?.sqlite || "")]];
    const entete=h("header",{class:"carte mt-section mt-entete"},
      h("div",{class:"mt-titre"},h("h2",null,t.titre+" · "+d.session.nom),
        h("button",{type:"button",class:"btn",disabled:!!d.chargement,onClick:()=>actualiserEtat(d)},d.chargement ? t.lecture : t.actualiser)),
      h("p",{class:"texte-2"},t.explication),
      h("dl",{class:"mt-etat"},etat.map(([titre,valeur])=>[h("dt",null,titre),h("dd",null,valeur)])),
      ro && h("div",{class:"bandeau bandeau-info",role:"status"},t.lectureSeule),
      e.transaction && h("div",{class:"bandeau bandeau-avert",role:"status"},e.transaction),
      e.erreur && h("div",{class:"bandeau bandeau-erreur",role:"alert"},e.erreur),
      d.erreurEtat && h("div",{class:"bandeau bandeau-erreur",role:"alert"},t.etatIndisponible+" : "+d.erreurEtat));

    const integriteSection=section("integrite",t.integrite,t.integriteExplication,
      h("div",{class:"mt-actions"},
        bouton(t.quickCheck,()=>integrite(d,"quick_check")),
        bouton(t.integrityCheck,()=>integrite(d,"integrity_check")),
        bouton(t.foreignKeyCheck,()=>integrite(d,"foreign_key_check")),
        h("label",{class:"mt-champ"},t.maximum,
          h("input",{class:"saisie mt-nombre",type:"number",min:1,max:10000,step:1,value:d.maximum,disabled:occupe,
            onChange:ev=>{ d.maximum=borner(ev.currentTarget.value,1,10000,100); c.actualiserDocument(); }}))),
      rapportIntegrite(h,d.resultats.integrite));

    const statistiquesSection=section("statistiques",t.statistiquesTitre,t.statistiquesExplication,
      h("div",{class:"mt-actions"},
        bouton("ANALYZE",()=>statistiques(d,"analyze"),{titre:ecriture(t.analyzeAide),desactive:ro}),
        bouton("PRAGMA optimize",()=>statistiques(d,"optimize"),{titre:ecriture(t.optimizeAide),desactive:ro}),
        bouton("REINDEX",()=>statistiques(d,"reindex"),{titre:ecriture(t.reindexAide),desactive:ro})),
      rapportStatistiques(h,d.resultats.statistiques));

    const espace=e.octets==null ? "" : " "+t.espaceNecessaire+" "+octets(tailleVacuum(e))+" "+t.espaceTemporaire+
      (e.dossierTemporaire ? " ("+e.dossierTemporaire+(e.espaceTemporaire!=null ? ", "+octets(e.espaceTemporaire)+" "+t.libres : "")+")" : "")+
      " "+t.espaceBase+(e.espaceLibre!=null ? " ("+octets(e.espaceLibre)+" "+t.libres+")" : "")+".";
    const sansInto=e.vacuumInto!==true;
    const compactageSection=section("compactage",t.compactage,null,
      tableauTailles(h,d,e),
      h("div",{class:"mt-bloc"},
        h("h4",null,"VACUUM"),
        h("p",{class:"texte-2"},t.vacuumExplication+espace),
        h("div",{class:"mt-actions"},
          h("label",{class:"mt-champ"},t.autoVacuumApres,
            h("select",{class:"liste",value:d.autoVacuum,disabled:occupe || ro,
              onChange:ev=>{ d.autoVacuum=ev.currentTarget.value; c.actualiserDocument(); }},
              [["",t.inchange],["none","NONE"],["full","FULL"],["incremental","INCREMENTAL"]].map(([v,l])=>h("option",{value:v},l)))),
          bouton(t.vacuum,()=>vacuum(d),{principal:true,desactive:ro || !!e.transaction,
            titre:ro ? t.lectureSeuleBouton : e.transaction || t.vacuumAide}))),
      h("div",{class:"mt-bloc"},
        h("h4",null,t.vacuumIntoTitre),
        h("p",{class:"texte-2"},t.vacuumIntoExplication),
        e.motifVacuumInto && h("div",{class:"bandeau bandeau-info",role:"status"},e.motifVacuumInto),
        h("div",{class:"saisie-groupe mt-destination"},
          h("input",{class:"saisie mono",value:d.destination,disabled:occupe || ro || sansInto,spellcheck:false,"aria-label":t.destination,
            onInput:ev=>{ d.destination=ev.currentTarget.value; }}),
          h("button",{type:"button",class:"btn",disabled:occupe || ro || sansInto,onClick:()=>parcourir(d)},t.parcourir)),
        h("div",{class:"mt-actions"},bouton(t.creerCopie,()=>vacuumInto(d),{desactive:ro || sansInto,
          titre:ro ? t.lectureSeuleBouton : sansInto ? e.motifVacuumInto : t.vacuumIntoExplication}))),
      h("div",{class:"mt-bloc"},
        h("h4",null,t.incrementalTitre),
        e.autoVacuum==="incremental" ? h("div",{class:"mt-actions"},
          h("label",{class:"mt-champ"},t.pagesALiberer,
            h("input",{class:"saisie mt-nombre",type:"number",min:0,step:1,value:d.pages,disabled:occupe || ro,
              onChange:ev=>{ d.pages=borner(ev.currentTarget.value,0,2147483647,0); c.actualiserDocument(); }})),
          bouton(t.liberer,()=>incremental(d),{desactive:ro,titre:ecriture(t.incrementalAide)})) :
          h("p",{class:"texte-2"},t.incrementalIndisponible+" "+majuscules(e.autoVacuum)+t.incrementalIndisponible2)),
      rapportCompactage(h,d.resultats.compactage));

    const walSection=section("wal",t.wal,null,
      e.journal==="wal" ? [
        h("p",{class:"texte-2"},t.walExplication+(e.octetsWal!=null ? " "+t.walTaille+" "+octets(e.octetsWal)+"." : "")),
        h("div",{class:"mt-actions"},["PASSIVE","FULL","RESTART","TRUNCATE"].map(m=>
          bouton(m,()=>checkpoint(d,m),{desactive:ro,titre:ecriture(m+" : "+t.modes[m])}))),
        h("ul",{class:"mt-modes"},["PASSIVE","FULL","RESTART","TRUNCATE"].map(m=>h("li",null,h("strong",null,m)," : "+t.modes[m]))),
        rapportWal(h,d.resultats.wal)] :
        h("p",{class:"texte-2"},e.journal ? t.pasWal+" "+majuscules(e.journal)+t.pasWal2 : t.inconnu));

    return h("article",{class:"corps-maintenance"},entete,integriteSection,statistiquesSection,compactageSection,walSection);
  }

  PSModules.enregistrer("maintenance",{
    menuContextuel:[
      {groupe:70,ordre:20,icone:"parametres",libelle:t.menu,visible:c=>!!c.session && !c.objet,
        desactive:c=>!c.disponible(),executer:ouvrir},
      {groupe:40,ordre:50,icone:"index",libelle:t.menuReindex,visible:cibleObjet,
        desactive:c=>!c.disponible() || lectureSeule(c),executer:c=>surObjet(c,"reindex")},
      {groupe:40,ordre:60,icone:"graphique",libelle:t.menuAnalyze,visible:cibleObjet,
        desactive:c=>!c.disponible() || lectureSeule(c),executer:c=>surObjet(c,"analyze")}],
    onglets:{maintenance:{titre:t.titre,icone:"parametres",rendre,
      etat:d=>d.op ? {execution:d.op.libelle+" "+t.enCours,statut:d.op.libelle+" "+t.enCours,avertir:true} :
        d.dernier ? {statut:d.dernier.libelle+" "+(d.dernier.echec ? t.echoue : t.termine),duree:d.dernier.dureeMs} : {},
      avantFermeture:d=>!d.op || window.confirm(t.fermerEnCours),
      liberer:async d=>{
        if (documents.get(d.session.id)===d) documents.delete(d.session.id);
        await interrompre(d);
      }}}
  });
}
