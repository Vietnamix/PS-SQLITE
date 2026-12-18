"use strict";
{
  const t=PSModules.textes("a-propos");
  async function ouvrir(contexte) {
    const infos=await contexte.api("modules/a-propos");
    contexte.ouvrirDocument("infos",{associerSession:false,donnees:{...infos,capacites:contexte.capacites}});
  }
  // Fiche « À propos » dans l’esprit des scripts d’Eric Guiffault : nom, version, auteur, société,
  // puis le moteur réellement chargé et l’environnement d’exécution.
  function rendre({contexte:{h},donnees:d}) {
    const cap=d.capacites || {};
    const ligne=(libelle,valeur)=>valeur==null || valeur==="" ? null :
      h("div",{class:"ap-ligne"},h("dt",null,libelle),h("dd",null,valeur));
    const section=(titre,...lignes)=>h("section",{class:"ap-section"},h("h3",null,titre),h("dl",null,lignes));
    return h("article",{class:"carte corps-a-propos"},
      h("header",{class:"ap-entete"},
        h("div",{class:"ap-titre"},
          h("h2",null,"PS",h("span",{class:"ap-tiret"},"-"),"SQLITE"),
          h("span",{class:"marque-edition"},"v"+d.version)),
        h("p",{class:"ap-description"},d.description),
        h("p",{class:"texte-2"},t.monolithique)),
      section(t.titre,
        ligne(t.version,d.version),ligne(t.date,d.date),
        ligne(t.auteur,h("span",null,d.auteur," · ",h("a",{href:"mailto:"+d.courriel},d.courriel))),
        ligne(t.societe,d.societe)),
      section(t.sectionMoteur,
        ligne(t.moteur,d.sqlite),ligne(t.dll,h("code",null,d.dll)),ligne(t.versionDll,d.versionDll),
        d.simulee && ligne(t.simulee,d.sqlite),
        ligne(t.limitations,d.limitations?.length ?
          h("ul",{class:"ap-limites"},d.limitations.map(l=>h("li",null,l))) : t.completes)),
      section(t.sectionHote,
        ligne(t.powershell,cap.powershell),ligne(t.windows,d.windows),ligne(t.clr,d.clr),
        ligne(t.lecture,cap.lectureSeule ? t.lectureSeule : t.lectureEcriture),
        ligne(t.dossier,cap.dossier && h("code",null,cap.dossier))),
      section(t.sectionComposants,
        (d.composants||[]).map(c=>ligne(c.nom,c.version+" · "+t.licence+" "+c.licence))),
      h("footer",{class:"ap-pied"},d.auteur+" · "+d.courriel+" · "+d.produit+" v"+d.version));
  }
  PSModules.enregistrer("a-propos",{
    barreOutils:[{icone:"info",libelle:t.titre,executer:ouvrir}],
    menuContextuel:[{icone:"info",libelle:t.contexte,executer:ouvrir}],
    onglets:{infos:{titre:t.titre,icone:"info",rendre}}
  });
}
