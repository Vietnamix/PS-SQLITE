"use strict";
{
  const t=PSModules.textes("sauvegarde");
  const bases=[".sqlite",".sqlite3",".db",".db3",".bak"];
  const deux=n=>String(n).padStart(2,"0");
  const horodatage=(d=new Date())=>d.getFullYear()+deux(d.getMonth()+1)+deux(d.getDate())+"_"+deux(d.getHours())+deux(d.getMinutes())+deux(d.getSeconds());
  const nombre=n=>Number(n).toLocaleString("fr-FR");
  function extensionSource(chemin) {
    const nom=chemin.split("\\").pop(), point=nom.lastIndexOf(".");
    const ext=point>0 ? nom.slice(point).toLowerCase() : "";
    return bases.includes(ext) ? ext : ".sqlite";
  }
  // Même dossier que la base, nom horodaté : ventes.sqlite → ventes_20261219_103000.sqlite.
  function nomPropose(chemin,compresser) {
    const nom=chemin.split("\\").pop(), point=nom.lastIndexOf(".");
    const base=point>0 ? nom.slice(0,point) : nom;
    return chemin.slice(0,chemin.length-nom.length)+base+"_"+horodatage()+(compresser ? ".zip" : extensionSource(chemin));
  }
  function octets(n) {
    const unites=["octets","Kio","Mio","Gio","Tio"];
    let i=0;
    while (n>=1024 && i<unites.length-1) { n/=1024; i++; }
    return (i ? n.toLocaleString("fr-FR",{maximumFractionDigits:1}) : nombre(n))+" "+unites[i];
  }
  const duree=ms=>ms<1000 ? nombre(ms)+" ms" : (ms/1000).toLocaleString("fr-FR",{maximumFractionDigits:1})+" s";
  const occupe=d=>!!d.travail;

  function ouvrir(c) {
    const s=c.session;
    c.ouvrirDocument("sauvegarde",{id:"sauvegarde",titre:t.titre+" · "+s.nom,
      donnees:{session:s,chemin:nomPropose(s.chemin,false),verifier:true,compresser:false,pages:0,total:0}});
  }
  function basculerCompression(d,compresser) {
    d.compresser=compresser;
    const chemin=d.chemin.trim(), ext=extensionSource(d.session.chemin);
    if (compresser) d.chemin=/\.(sqlite3?|db3?|bak)$/i.test(chemin) ? chemin.replace(/\.[^.\\]+$/,".zip") : chemin.replace(/(\.zip)?$/i,".zip");
    else if (/\.zip$/i.test(chemin)) d.chemin=chemin.replace(/\.zip$/i,ext);
    d.contexte.actualiserDocument();
  }
  async function parcourir(d) {
    const c=d.contexte, actuel=d.chemin.trim();
    const chemin=await c.choisirFichier({type:"bases",mode:"enregistrer",titre:t.choisir,chemin:actuel,
      nom:actuel.split("\\").pop() || nomPropose(d.session.chemin,d.compresser).split("\\").pop()});
    if (!chemin) return;
    d.chemin=chemin;
    c.actualiserDocument();
  }
  function recevoir(d,m) {
    if (m.etape) {
      d.etape=m.etape;
      if (m.total!=null) { d.pages=m.pages; d.total=m.total; }
      d.contexte.actualiserDocument();
    }
  }
  async function lancer(d,remplacer=false) {
    const c=d.contexte;
    // Après une sauvegarde réussie, un nom horodaté reçoit l'heure de la nouvelle.
    if (d.resultat && !remplacer) d.chemin=d.chemin.trim().replace(/_\d{8}_\d{6}(\.[^.\\]+)$/,"_"+horodatage()+"$1");
    const chemin=d.chemin.trim();
    if (!chemin) { d.erreur=t.vide; return c.actualiserDocument(); }
    d.erreur=d.interrompue=d.resultat=null;
    d.pages=d.total=0;
    d.etape="demarrage";
    d.travail=Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>deux(b.toString(16))).join("");
    c.actualiserDocument();
    let relancer=false;
    try {
      const r=await c.api("modules/sauvegarde/lancer",{id:d.session.id,chemin,verifier:d.verifier,
        compresser:d.compresser,remplacer,travail:d.travail},false,m=>recevoir(d,m));
      if (r.confirmer) relancer=window.confirm(t.remplacer+" « "+r.chemin+" » ?");
      else if (r.erreur) { d.erreur=r.interrompue ? null : r.erreur; d.interrompue=!!r.interrompue; }
      else { d.resultat=r; d.pages=d.total; }
    } catch (e) { d.erreur=e.message; }
    finally {
      d.travail=null;
      d.etape=null;
      c.actualiserDocument();
    }
    if (relancer) return lancer(d,true);
  }
  async function interrompre(d) {
    if (!d.travail) return;
    try { await d.contexte.api("modules/sauvegarde/interrompre",{travail:d.travail}); }
    catch (e) { d.erreur=e.message; d.contexte.actualiserDocument(); }
  }

  function rendre({contexte:c,donnees:d}) {
    const {h}=c;
    d.contexte=c;
    const actif=occupe(d), r=d.resultat;
    const id=n=>"sv-"+n+"-"+d.session.id;
    const pourcent=d.total ? Math.floor(d.pages*100/d.total) : 0;
    const legende=d.etape==="copie" ? t.copie+" : "+nombre(d.pages)+" "+t.sur+" "+nombre(d.total)+" "+t.pages+" ("+pourcent+" %)" :
      t[d.etape] || "";
    const anomalie=r?.verification!=null && r.verification!=="ok";
    return h("article",{class:"carte corps-sauvegarde"},
      h("header",{class:"sv-entete"},h("h2",null,t.titre),h("p",{class:"texte-2"},t.explication)),
      h("div",{class:"champ"},h("span",{class:"etiquette"},t.source),h("code",{class:"sv-source"},d.session.chemin)),
      h("div",{class:"champ"},
        h("label",{for:id("destination")},t.destination),
        h("div",{class:"saisie-groupe"},
          h("input",{id:id("destination"),class:"saisie mono",value:d.chemin,disabled:actif,spellcheck:false,
            onInput:e=>{ d.chemin=e.currentTarget.value; },
            onKeyDown:e=>{ if (e.key==="Enter" && !actif) lancer(d); }}),
          h("button",{type:"button",class:"btn",disabled:actif,onClick:()=>parcourir(d)},t.parcourir))),
      h("div",{class:"sv-options"},
        h("label",{class:"case"+(actif?" desactive":"")},h("input",{type:"checkbox",checked:d.verifier,disabled:actif,
          onChange:e=>{ d.verifier=e.currentTarget.checked; c.actualiserDocument(); }}),t.verifier),
        h("label",{class:"case"+(actif?" desactive":"")},h("input",{type:"checkbox",checked:d.compresser,disabled:actif,
          onChange:e=>basculerCompression(d,e.currentTarget.checked)}),t.compresser)),
      h("div",{class:"sv-actions"},
        actif ? h("button",{type:"button",class:"btn btn-arreter",onClick:()=>interrompre(d)},t.arreter)
          : h("button",{type:"button",class:"btn btn-principal",onClick:()=>lancer(d)},r ? t.nouvelle : t.sauvegarder)),
      (actif || r) && h("div",{class:"sv-progression"},
        h("div",{class:"progression"+(r?" succes":"")+(actif && !d.total?" indeterminee":""),role:"progressbar",
          "aria-valuemin":0,"aria-valuemax":100,"aria-valuenow":r ? 100 : pourcent,"aria-label":t.titre},
          h("div",{class:"barre",style:{width:(r?100:actif && !d.total?30:pourcent)+"%"}})),
        h("div",{class:"progression-legende",role:"status"},h("span",null,r ? t.terminee : legende))),
      r && h("div",{class:"bandeau "+(anomalie?"bandeau-avert":"bandeau-succes"),role:"status"},
        h("div",null,
          h("strong",null,t.terminee+(r.verification==null ? " · "+t.nonVerifiee : anomalie ? "" : " · "+t.verifiee)),
          h("dl",{class:"sv-bilan"},
            h("dt",null,t.chemin),h("dd",null,h("code",null,r.chemin)),
            h("dt",null,t.taille),h("dd",null,octets(r.octets)+" · "+nombre(r.pages)+" "+t.pages+" × "+nombre(r.taillePage)+" octets"),
            h("dt",null,t.duree),h("dd",null,duree(r.dureeMs))),
          anomalie && h("p",null,t.anomalie+" : "+r.verification))),
      d.interrompue && h("div",{class:"bandeau bandeau-info",role:"status"},t.interrompue),
      d.erreur && h("div",{class:"bandeau bandeau-erreur",role:"alert"},d.erreur));
  }

  PSModules.enregistrer("sauvegarde",{
    menuContextuel:[{groupe:70,ordre:10,icone:"sauvegarde",libelle:t.menu,visible:c=>!!c.session && !c.objet,
      desactive:c=>!c.disponible(),executer:ouvrir}],
    onglets:{sauvegarde:{titre:t.titre,icone:"sauvegarde",rendre,
      avantFermeture:d=>!occupe(d) || window.confirm(t.enCours),
      liberer:d=>interrompre(d)}}
  });
}
