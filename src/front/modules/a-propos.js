"use strict";
{
  const textes=PSModules.textes("a-propos");
  async function ouvrir(contexte) {
    const infos=await contexte.api("modules/a-propos");
    contexte.ouvrirDocument("infos",{associerSession:false,donnees:infos});
  }
  PSModules.enregistrer("a-propos",{
    barreOutils:[{icone:"info",libelle:textes.titre,executer:ouvrir}],
    menuContextuel:[{icone:"info",libelle:textes.contexte,executer:ouvrir}],
    onglets:{infos:{
      titre:textes.titre,icone:"info",
      rendre:({contexte:{h},donnees})=>h("section",{class:"carte corps-a-propos"},
        h("h2",null,donnees.produit),h("p",null,textes.moteur+" "+donnees.sqlite))
    }}
  });
}
