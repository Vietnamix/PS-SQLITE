"use strict";
{
  const t=PSModules.textes("recherche");
  const TYPES=["table","view","index","trigger"], LIEUX=["nom","colonne","sql"];
  const LIBELLES={table:t.typeTable,view:t.typeView,index:t.typeIndex,trigger:t.typeTrigger};
  // Objets rendus par page, lignes d'extrait par objet, largeur d'une ligne avant fenêtrage.
  const PAGE=200, LIGNES=3, LARGEUR=160, MARGE=50;
  const nombre=n=>Number(n).toLocaleString("fr-FR");
  const quantite=(n,un,plusieurs)=>nombre(n)+" "+(n<2 ? un : plusieurs);

  // État lexical au début de chaque ligne (chaîne, nom cité, commentaire multiligne), selon les
  // conventions de EditeurSQL.jetons : un extrait pris au milieu d'un objet garde ses couleurs.
  function etatsLignes(lignes) {
    const etats=[];
    let etat="";
    for (const l of lignes) {
      etats.push(etat);
      let i=0;
      while (i<l.length) {
        if (!etat) {
          const c=l[i];
          if (c==="-" && l[i+1]==="-") break;
          if (c==="/" && l[i+1]==="*") { etat="*/"; i+=2; continue; }
          if (c==="'" || c==='"' || c==="`") etat=c;
          else if (c==="[") etat="]";
          i++;
          continue;
        }
        const p=l.indexOf(etat,i);
        if (p<0) break;
        i=p+etat.length;
        if (etat!=="]" && etat!=="*/" && l[i]===etat) { i++; continue; }
        etat="";
      }
    }
    return etats;
  }

  function surligner(h,texte,marques) {
    const enfants=[];
    let p=0;
    for (const [d,f] of marques) {
      if (d>p) enfants.push(texte.slice(p,d));
      enfants.push(h("mark",{class:"sql-trouve"},texte.slice(d,f)));
      p=f;
    }
    if (p<texte.length) enfants.push(texte.slice(p));
    return enfants;
  }

  // Ligne colorée et numérotée, surlignée, fenêtrée autour de la première occurrence si elle est longue.
  function ligneSql(h,texte,etat,numero,marques) {
    let a=0, z=texte.length;
    if (texte.length>LARGEUR && marques.length) {
      a=Math.max(0,marques[0][0]-MARGE);
      z=Math.min(texte.length,Math.max(marques[0][1]+MARGE,a+LARGEUR));
    }
    const enfants=[];
    if (a>0) enfants.push(h("span",{class:"rs-coupe"},"…"));
    let p=0;
    for (const {classe,texte:jeton} of EditeurSQL.jetons(texte,etat)) {
      const debut=p, fin=p+jeton.length;
      p=fin;
      if (fin<=a || debut>=z) continue;
      const limite=Math.min(fin,z);
      let x=Math.max(debut,a);
      while (x<limite) {
        const m=marques.find(([,f])=>f>x);
        const dedans=!!m && m[0]<=x;
        const y=dedans ? Math.min(m[1],limite) : m && m[0]<limite ? m[0] : limite;
        const morceau=h("span",{class:"sql-"+classe},jeton.slice(x-debut,y-debut));
        enfants.push(dedans ? h("mark",{class:"sql-trouve"},morceau) : morceau);
        x=y;
      }
    }
    if (z<texte.length) enfants.push(h("span",{class:"rs-coupe"},"…"));
    return h("span",{class:"sql-ligne"},h("span",{class:"sql-numero","aria-hidden":true},numero),h("span",null,enfants));
  }

  // Occurrences SQL rangées par ligne ; calculé une fois par objet.
  function preparer(o) {
    if (o.prepare) return o.prepare;
    const lignes=(o.sql ?? "").split("\n").map(l=>l.replace(/\r$/,""));
    const departs=[];
    let p=0;
    for (const l of (o.sql ?? "").split("\n")) { departs.push(p); p+=l.length+1; }
    const parLigne=new Map();
    for (const x of o.occurrences) {
      if (x.lieu!=="sql") continue;
      for (let n=Math.max(0,(x.ligne ?? 1)-1); n<lignes.length && departs[n]<x.fin; n++) {
        const d=Math.max(x.debut,departs[n])-departs[n], f=Math.min(x.fin-departs[n],lignes[n].length);
        if (f<=d) continue;
        if (!parLigne.has(n)) parLigne.set(n,[]);
        parLigne.get(n).push([d,f]);
      }
    }
    const colonnes=new Map();
    for (const x of o.occurrences) {
      if (x.lieu!=="colonne") continue;
      if (!colonnes.has(x.colonne)) colonnes.set(x.colonne,[]);
      colonnes.get(x.colonne).push([x.debut,x.fin]);
    }
    o.prepare={lignes,parLigne,numeros:[...parLigne.keys()].sort((a,b)=>a-b),colonnes,etats:null,
      noms:o.occurrences.filter(x=>x.lieu==="nom").map(x=>[x.debut,x.fin])};
    return o.prepare;
  }

  function extraitSql(h,o,tout) {
    const q=preparer(o);
    if (!q.numeros.length) return null;
    q.etats ??= etatsLignes(q.lignes);
    const visibles=tout ? q.numeros : q.numeros.slice(0,LIGNES);
    return {reste:q.numeros.length-visibles.length,
      element:h("span",{class:"sql-extrait sql-couleurs rs-extrait"},
        visibles.map(n=>ligneSql(h,q.lignes[n],q.etats[n],n+1,q.parLigne.get(n))))};
  }

  function bilan(r) {
    return quantite(r.total,t.occurrence,t.occurrences)+" "+t.dans+" "+quantite(r.objetsTrouves,t.objet,t.objets)+
      " · "+nombre(r.parcourus)+" "+t.parcourus+" · "+t.schemas+" : "+r.schemas.join(", ")+" · "+nombre(r.dureeMs)+" ms";
  }

  function ouvrir(c) {
    const s=c.session;
    c.ouvrirDocument("recherche",{id:"recherche",titre:t.titre+" · "+s.nom,objet:null,
      donnees:{session:s,texte:"",casse:false,accents:false,motEntier:false,expression:false,
        types:new Set(TYPES),lieux:new Set(LIEUX),resultat:null,erreur:null,annonce:null,
        actif:0,page:PAGE,ouverts:new Set(),demande:0,enCours:false,focus:"saisie"}});
    // Document déjà ouvert : ses données sont conservées, le champ reprend le focus.
    setTimeout(()=>document.getElementById("rs-texte-"+s.id)?.focus(),0);
  }

  async function lancer(d) {
    const c=d.contexte;
    d.annonce=null;
    const erreur=!d.texte.trim() ? t.vide : !d.types.size ? t.aucunType : !d.lieux.size ? t.aucunLieu : null;
    if (erreur) { d.erreur=erreur; return c.actualiserDocument(); }
    const demande=++d.demande;
    d.enCours=true;
    d.erreur=null;
    c.actualiserDocument();
    try {
      const r=await c.api("modules/recherche",{id:d.session.id,texte:d.texte,casse:d.casse,accents:d.accents,
        motEntier:d.motEntier,expression:d.expression,types:TYPES.filter(x=>d.types.has(x)),lieux:LIEUX.filter(x=>d.lieux.has(x))});
      if (demande!==d.demande) return;
      d.resultat=r;
      d.actif=0;
      d.page=PAGE;
      d.ouverts=new Set();
    } catch (e) {
      if (demande!==d.demande) return;
      d.erreur=e.message;
      d.resultat=null;
    } finally {
      if (demande===d.demande) {
        d.enCours=false;
        c.actualiserDocument();
      }
    }
  }

  async function ecrire(texte) {
    if (navigator.clipboard?.writeText) return navigator.clipboard.writeText(texte);
    let fait=false;
    const ecouteur=e=>{ e.clipboardData.setData("text/plain",texte); e.preventDefault(); fait=true; };
    document.addEventListener("copy",ecouteur,true);
    try { document.execCommand("copy"); }
    finally { document.removeEventListener("copy",ecouteur,true); }
    if (!fait) throw Error(t.copieRefusee);
  }
  async function copier(d,quoi) {
    const o=d.resultat?.objets[d.actif];
    if (!o) return;
    const texte=quoi==="sql" ? o.sql : o.nom;
    if (texte==null) d.annonce=t.sansSql;
    else {
      try { await ecrire(texte); d.annonce=(quoi==="sql" ? t.sqlCopie : t.nomCopie)+" : "+o.nom; }
      catch { d.annonce=t.copieRefusee; }
    }
    d.contexte.actualiserDocument();
  }

  // Point d'extension attendu du socle : contexte.selectionnerObjet({schema,type,nom,table}).
  const explorateurDisponible=c=>typeof c?.selectionnerObjet==="function";
  function selectionner(d,i) {
    const o=d.resultat?.objets[i];
    if (o && explorateurDisponible(d.contexte)) d.contexte.selectionnerObjet({schema:o.schema,type:o.type,nom:o.nom,table:o.table});
  }
  function choisir(d,i,explorateur=false) {
    if (d.actif!==i) d.annonce=null;
    d.actif=i;
    if (explorateur) selectionner(d,i);
    d.contexte.actualiserDocument();
  }
  function basculer(d,i) {
    if (d.ouverts.has(i)) d.ouverts.delete(i);
    else d.ouverts.add(i);
    d.contexte.actualiserDocument();
  }
  function menu(e,d,i) {
    const o=d.resultat?.objets[i];
    if (!o || !globalThis.PSMenu) return;
    choisir(d,i);
    // Au clavier, le menu s'ancre sur la rangée choisie, qui reprend le focus à sa fermeture.
    const rangee=e.type==="contextmenu" ? null : document.getElementById("rs-objet-"+d.session.id+"-"+i);
    const evenement=rangee ? {preventDefault:()=>e.preventDefault(),currentTarget:rangee,clientX:0,clientY:0} : e;
    PSMenu.afficher(evenement,[
      {libelle:t.copierNom+" (Ctrl+C)",icone:"copier",groupe:1,executer:()=>copier(d,"nom")},
      {libelle:t.copierSql+" (Ctrl+Maj+C)",icone:"copier",groupe:1,desactive:()=>o.sql==null,executer:()=>copier(d,"sql")},
      ...(explorateurDisponible(d.contexte) ? [{libelle:t.explorateur,icone:"panneau-gauche",groupe:2,executer:()=>selectionner(d,i)}] : [])]);
  }

  function clavier(e,d) {
    const objets=d.resultat?.objets || [];
    if (!objets.length || e.altKey) return;
    const ctrl=e.ctrlKey || e.metaKey, lettre=e.key?.length===1 ? e.key.toLowerCase() : "";
    const visibles=Math.min(objets.length,d.page);
    let i=d.actif;
    if (ctrl && (lettre==="c" || e.code==="KeyC")) {
      // Un texte choisi à la souris dans un extrait garde la copie native.
      if (globalThis.getSelection?.()?.toString()) return;
      copier(d,e.shiftKey ? "sql" : "nom");
    }
    else if (ctrl) return;
    else if (e.key==="ArrowDown") i++;
    else if (e.key==="ArrowUp") i--;
    else if (e.key==="PageDown") i+=10;
    else if (e.key==="PageUp") i-=10;
    else if (e.key==="Home") i=0;
    else if (e.key==="End") i=visibles-1;
    else if (e.key==="Enter") selectionner(d,i);
    else if (e.key===" ") basculer(d,i);
    else if (e.key==="Escape") { d.focus="saisie"; d.contexte.actualiserDocument(); }
    else if (e.key==="ContextMenu" || (e.shiftKey && e.key==="F10")) { menu(e,d,i); return; }
    else return;
    e.preventDefault();
    e.stopPropagation();
    if (i===d.actif) return;
    // Descendre au-delà de la page affichée charge la suivante.
    if (i>=visibles && visibles<objets.length) d.page+=PAGE;
    i=Math.max(0,Math.min(i,Math.min(objets.length,d.page)-1));
    d.focus="liste";
    choisir(d,i);
  }

  function rangee(h,d,o,i) {
    const actif=i===d.actif, q=preparer(o), sql=extraitSql(h,o,d.ouverts.has(i));
    return h("div",{id:"rs-objet-"+d.session.id+"-"+i,key:o.schema+"\n"+o.type+"\n"+o.nom,role:"option",
      class:"rs-objet"+(actif ? " actif" : ""),tabIndex:actif ? 0 : -1,"aria-selected":actif ? "true" : "false",
      title:explorateurDisponible(d.contexte) ? t.explorateur : t.sansExplorateur,
      ref:el=>{ if (el && actif && d.focus==="liste") { d.focus=null; el.focus(); el.scrollIntoView?.({block:"nearest"}); } },
      onClick:()=>choisir(d,i,true),onContextMenu:e=>menu(e,d,i)},
      h("div",{class:"rs-ligne-objet"},
        h("span",{class:"badge badge-mono rs-type"},LIBELLES[o.type] || o.type),
        h("strong",{class:"rs-nom"},surligner(h,o.nom,q.noms)),
        (o.type==="index" || o.type==="trigger") && o.table!=null && h("span",{class:"texte-2"},t.sur+" "+o.table),
        h("span",{class:"badge rs-schema"},o.schema),
        h("span",{class:"rs-nombre texte-2"},quantite(o.nombre,t.occurrence,t.occurrences))),
      q.colonnes.size>0 && h("div",{class:"rs-colonnes"},[...q.colonnes].map(([nom,marques])=>
        h("span",{class:"rs-colonne"},t.lieuColonne+" ",h("code",null,surligner(h,nom,marques))))),
      sql && sql.element,
      sql && (sql.reste>0 || d.ouverts.has(i)) && h("button",{type:"button",class:"btn btn-discret btn-petit rs-suite",tabIndex:-1,
        onClick:e=>{ e.stopPropagation(); choisir(d,i); basculer(d,i); }},
        d.ouverts.has(i) ? t.moins : t.toutes+" (+"+nombre(sql.reste)+")"),
      o.partiel && h("div",{class:"texte-3"},nombre(o.occurrences.length)+" "+t.partiel+" "+nombre(o.nombre)));
  }

  function rendre({contexte:c,donnees:d}) {
    const {h}=c;
    d.contexte=c;
    const id=n=>"rs-"+n+"-"+d.session.id;
    const r=d.resultat, objets=r?.objets || [], visibles=objets.slice(0,d.page), o=objets[d.actif];
    const relancer=()=>{ if (d.resultat || d.erreur) lancer(d); else c.actualiserDocument(); };
    const option=cle=>h("label",{class:"case"},h("input",{type:"checkbox",checked:d[cle],
      onChange:e=>{ d[cle]=e.currentTarget.checked; relancer(); }}),t[cle]);
    const filtre=(ensemble,cle)=>h("label",{class:"case"},h("input",{type:"checkbox",checked:ensemble.has(cle),
      onChange:e=>{ if (e.currentTarget.checked) ensemble.add(cle); else ensemble.delete(cle); relancer(); }}),t[cle]);
    return h("article",{class:"carte corps-recherche"},
      h("header",{class:"rs-entete"},h("h2",null,t.titre+" · "+d.session.nom),h("p",{class:"texte-2"},t.explication)),
      h("div",{class:"rs-formulaire",role:"search"},
        h("label",{for:id("texte"),class:"etiquette"},t.texte),
        h("div",{class:"saisie-groupe"},
          h("input",{id:id("texte"),class:"saisie mono rs-texte",type:"search",value:d.texte,placeholder:t.aide,
            spellcheck:false,autocomplete:"off",
            ref:el=>{ if (el && d.focus==="saisie") { d.focus=null; el.focus(); } },
            onInput:e=>{ d.texte=e.currentTarget.value; },
            onKeyDown:e=>{
              if (e.key==="Enter") { e.preventDefault(); lancer(d); }
              else if (e.key==="ArrowDown" && objets.length) { e.preventDefault(); d.focus="liste"; c.actualiserDocument(); }
            }}),
          h("button",{type:"button",class:"btn btn-principal",disabled:d.enCours,onClick:()=>lancer(d)},t.rechercher)),
        h("div",{class:"rs-filtres"},
          h("fieldset",{class:"rs-groupe"},h("legend",null,t.options),["casse","accents","motEntier","expression"].map(option)),
          h("fieldset",{class:"rs-groupe"},h("legend",null,t.types),TYPES.map(x=>filtre(d.types,x))),
          h("fieldset",{class:"rs-groupe"},h("legend",null,t.lieux),LIEUX.map(x=>filtre(d.lieux,x))))),
      d.erreur && h("div",{class:"bandeau bandeau-erreur",role:"alert"},d.erreur),
      h("div",{class:"rs-bilan",role:"status","aria-live":"polite"},d.enCours ? t.enCours : r ? (r.total ? bilan(r) : t.aucun+" "+bilan(r)) : ""),
      r?.tronque && h("div",{class:"bandeau bandeau-avert",role:"status"},t.tronque),
      r?.avertissements?.length>0 && h("details",{class:"rs-avertissements"},
        h("summary",null,t.avertissements+" ("+nombre(r.avertissements.length)+")"),
        h("ul",null,r.avertissements.map(a=>h("li",null,h("code",null,a.schema+"."+a.nom)," : "+a.erreur)))),
      objets.length>0 && h("div",{class:"rs-actions"},
        h("button",{type:"button",class:"btn",disabled:!o,onClick:()=>copier(d,"nom")},t.copierNom),
        h("button",{type:"button",class:"btn",disabled:!o || o.sql==null,onClick:()=>copier(d,"sql")},t.copierSql),
        explorateurDisponible(c) && h("button",{type:"button",class:"btn",disabled:!o,onClick:()=>selectionner(d,d.actif)},t.explorateur),
        d.annonce && h("span",{class:"rs-annonce texte-2",role:"status"},d.annonce)),
      objets.length>0 && h("div",{class:"rs-liste",role:"listbox","aria-label":t.resultats,onKeyDown:e=>clavier(e,d)},
        visibles.map((x,i)=>rangee(h,d,x,i))),
      objets.length>0 && h("p",{class:"texte-3 rs-aide"},t.clavier),
      objets.length>visibles.length && h("button",{type:"button",class:"btn rs-plus",
        onClick:()=>{ d.page+=PAGE; c.actualiserDocument(); }},t.plus+" ("+nombre(objets.length-visibles.length)+")"));
  }

  PSModules.enregistrer("recherche",{
    barreOutils:[{icone:"rechercher",libelle:t.bouton,visible:c=>!!c.session,desactive:c=>!c.disponible(),executer:ouvrir}],
    menuContextuel:[{groupe:40,ordre:20,icone:"rechercher",libelle:t.menu,visible:c=>!!c.session && !c.objet,
      desactive:c=>!c.disponible(),executer:ouvrir}],
    onglets:{recherche:{titre:t.titre,icone:"rechercher",rendre,
      etat:d=>({execution:d.enCours ? t.enCours : undefined,
        statut:d.resultat ? quantite(d.resultat.total,t.occurrence,t.occurrences) : undefined,
        duree:d.resultat?.dureeMs})}}
  });
}
