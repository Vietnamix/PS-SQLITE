BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Document Générer des scripts dans un DOM simulé' {
    It 'ouvre depuis les menus, présélectionne, valide, génère, copie, confirme et interrompt' {
        $ressources=[ordered]@{}
        foreach ($route in '/textes.js','/registre.js','/editeur-sql.js','/textes/scripts.js','/modules/scripts.js') {
            $ressources[$route]=$fichiers[$route].Texte
        }
        $json=Join-Path $TestDrive 'scripts.json'
        $fichier=Join-Path $TestDrive 'scripts.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test=@'
"use strict";
const vm=require("node:vm"), assert=require("node:assert/strict");
const ressources=JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
// DOM minimal : écouteurs, execCommand("copy") et presse-papiers.
const ecouteurs={};
let copieAutorisee=true, pressePapiers=null, reponse=true;
const confirmations=[], interruptions=[], choix=[], appels=[];
const document={
  addEventListener:(nom,fn)=>{ (ecouteurs[nom]??=[]).push(fn); },
  removeEventListener:(nom,fn)=>{ ecouteurs[nom]=(ecouteurs[nom]||[]).filter(f=>f!==fn); },
  execCommand:nom=>{
    if (nom!=="copy" || !copieAutorisee) return false;
    const donnees={};
    for (const fn of ecouteurs.copy||[]) fn({clipboardData:{setData:(type,v)=>{ donnees[type]=v; }},preventDefault(){}});
    pressePapiers=donnees["text/plain"];
    return true;
  }
};
const navigator={clipboard:{writeText:async t=>{ pressePapiers="api:"+t; }}};
const h=(tag,props,...enfants)=>({tag,props:props||{},enfants});
const bac=vm.createContext({document,navigator,preact:{h},
  crypto:{getRandomValues:a=>{ for (let i=0;i<a.length;i++) a[i]=Math.floor(Math.random()*256); return a; }},
  window:{confirm:m=>{ confirmations.push(m); return reponse; }},getComputedStyle:()=>({lineHeight:"21px"})});
for (const [route,texte] of Object.entries(ressources)) vm.runInContext(texte,bac,{filename:route});
const lire=code=>vm.runInContext(code,bac);
const tour=()=>new Promise(ok=>setImmediate(ok));
const js=x=>JSON.parse(JSON.stringify(x));
function* noeuds(n) {
  if (Array.isArray(n)) { for (const x of n) yield* noeuds(x); return; }
  if (!n || typeof n!=="object") return;
  yield n;
  yield* noeuds(n.enfants);
}
const texteDe=n=>n==null || typeof n==="boolean" ? "" : typeof n!=="object" ? String(n) :
  Array.isArray(n) ? n.map(texteDe).join("") : texteDe(n.enfants);
const trouver=(arbre,test)=>[...noeuds(arbre)].filter(test);
const bouton=(arbre,libelle)=>trouver(arbre,n=>n.tag==="button" && texteDe(n)===libelle)[0];
const radio=(arbre,valeur)=>trouver(arbre,n=>n.tag==="input" && n.props.type==="radio" && n.props.value===valeur)[0];
const caseDe=(arbre,debut)=>trouver(arbre,n=>n.tag==="label" && texteDe(n).startsWith(debut))[0]
  .enfants.find(e=>e && e.tag==="input");

async function verifier() {
  const [,module]=lire("PSModules.modules()").find(([id])=>id==="scripts");
  const [base,objet]=module.menuContextuel;
  const session={id:"s1",nom:"ventes.sqlite",chemin:"C:\\donnees\\ventes.sqlite"};
  const ouverts=[];
  const cible=(extra={})=>({session,disponible:()=>true,ouvrirDocument:(type,options)=>ouverts.push({type,options}),...extra});
  // Entrées des menus contextuels : base d'un côté, table ou vue de l'autre.
  assert.equal(base.libelle,"Générer des scripts…");
  assert.equal(objet.libelle,"Générer le script complet…");
  assert.equal(base.groupe,30);
  assert.equal(base.visible(cible()),true);
  assert.equal(base.visible(cible({objet:{type:"table",nom:"t"}})),false);
  assert.equal(objet.visible(cible()),false);
  assert.equal(objet.visible(cible({objet:{type:"table",nom:"t"}})),true);
  assert.equal(objet.visible(cible({objet:{type:"view",nom:"v"}})),true);
  for (const type of ["index","trigger","systeme"]) assert.equal(objet.visible(cible({objet:{type,nom:"x"}})),false);
  assert.equal(objet.visible(cible({objet:{type:"table",nom:"t"},colonne:{nom:"x"}})),false);
  assert.equal(base.desactive(cible({disponible:()=>false})),true);
  assert.equal(objet.desactive(cible()),false);
  base.executer(cible());
  objet.executer(cible({objet:{type:"table",nom:"Clients",colonnes:[]}}));
  objet.executer(cible({objet:{type:"view",nom:"a/b:c*?\"<>|. "}}));
  objet.executer(cible({objet:{type:"table",nom:"recherche_data"}}));
  const [docBase,docObjet,docNom,docAbsent]=ouverts;
  assert.equal(docBase.type,"scripts");
  assert.equal(docBase.options.id,"scripts");
  assert.equal(docBase.options.titre,"Générer des scripts · ventes.sqlite");
  assert.match(docBase.options.donnees.chemin,/^C:\\donnees\\ventes_\d{8}_\d{6}\.sql$/);
  assert.equal(docBase.options.donnees.contenu,"les-deux");
  assert.equal(docBase.options.donnees.destination,"fichier");
  assert.equal(docObjet.options.id,"scripts:table:Clients");
  assert.equal(docObjet.options.titre,"Générer des scripts · Clients");
  assert.match(docObjet.options.donnees.chemin,/^C:\\donnees\\ventes_Clients_\d{8}_\d{6}\.sql$/);
  assert.equal(docObjet.options.donnees.contenu,"schema");
  assert.equal(docObjet.options.donnees.destination,"apercu");
  assert.equal(docNom.options.id,"scripts:view:a/b:c*?\"<>|. ");
  assert.match(docNom.options.donnees.chemin,/^C:\\donnees\\ventes_a_b_c______\_\d{8}_\d{6}\.sql$/);

  const catalogue={tables:[{nom:"Clients",virtuelle:false,module:null,sansRowid:false,strict:false,autoincrement:true},
      {nom:"commandes",virtuelle:false,module:null,sansRowid:true,strict:true,autoincrement:false},
      {nom:"recherche",virtuelle:true,module:"fts5",sansRowid:false,strict:false,autoincrement:false}],
    vues:[{nom:"v_clients"}],
    index:[{nom:"ix_clients",table:"CLIENTS",unique:true},{nom:"ix_commandes",table:"commandes",unique:false}],
    declencheurs:[{nom:"tr_clients",table:"clients"},{nom:"tr_v",table:"v_clients"}],sequence:true};
  let generer=null;
  const contexte={h,session,
    api:async(route,corps,binaire,recevoir)=>{
      appels.push(route);
      if (route==="modules/scripts/objets?id=s1") return js(catalogue);
      if (route==="modules/scripts/generer") return generer(corps,recevoir);
      if (route==="modules/scripts/interrompre") { interruptions.push(corps.travail); return {interrompu:true}; }
      throw Error("Route inattendue : "+route);
    },
    actualiserDocument:()=>{},
    choisirFichier:async options=>{ choix.push(js(options)); return "C:\\autre\\choisi.sql"; }};
  const definition=module.onglets.scripts;
  const rendre=d=>definition.rendre({contexte,donnees:d});

  // Catalogue chargé au premier rendu ; tout est coché pour la base.
  const dBase=docBase.options.donnees;
  let arbre=rendre(dBase);
  assert.equal(dBase.chargement,true);
  assert.match(texteDe(arbre),/Lecture de la liste des objets…/);
  await tour();
  assert.deepEqual(appels,["modules/scripts/objets?id=s1"]);
  arbre=rendre(dBase);
  assert.equal(appels.length,1);
  assert.deepEqual([...dBase.coches.tables],["Clients","commandes","recherche"]);
  assert.match(texteDe(arbre),/Objets · 8 cochés sur 8/);
  assert.match(texteDe(arbre),/virtuelle fts5/);
  assert.match(texteDe(arbre),/WITHOUT ROWID · STRICT/);
  assert.match(texteDe(arbre),/unique · sur CLIENTS/);

  // Objet : lui, ses index et ses déclencheurs (casse ASCII ignorée), rien d'autre.
  const dObjet=docObjet.options.donnees;
  rendre(dObjet);
  await tour();
  rendre(dObjet);
  assert.deepEqual([...dObjet.coches.tables],["Clients"]);
  assert.deepEqual([...dObjet.coches.vues],[]);
  assert.deepEqual([...dObjet.coches.index],["ix_clients"]);
  assert.deepEqual([...dObjet.coches.declencheurs],["tr_clients"]);
  assert.equal(dObjet.absent,false);
  objet.executer(cible({objet:{type:"view",nom:"v_clients"}}));
  const dVue=ouverts.at(-1).options.donnees;
  rendre(dVue);
  await tour();
  assert.deepEqual([...dVue.coches.vues],["v_clients"]);
  assert.deepEqual([...dVue.coches.tables],[]);
  assert.deepEqual([...dVue.coches.index],[]);
  assert.deepEqual([...dVue.coches.declencheurs],["tr_v"]);
  const dAbsent=docAbsent.options.donnees;
  rendre(dAbsent);
  await tour();
  assert.equal(dAbsent.absent,true);
  assert.match(texteDe(rendre(dAbsent)),/« recherche_data » ne figure pas parmi les objets scriptables/);

  // Cases d'une catégorie et compteurs.
  arbre=rendre(dBase);
  caseDe(arbre,"ix_commandes").props.onChange({currentTarget:{checked:false}});
  arbre=rendre(dBase);
  assert.match(texteDe(arbre),/Index \(1\/2\)/);
  caseDe(arbre,"Index (1/2)").props.onChange({currentTarget:{checked:true}});
  assert.deepEqual([...dBase.coches.index],["ix_clients","ix_commandes"]);
  bouton(rendre(dBase),"Tout décocher").props.onClick();
  assert.equal(dBase.coches.tables.size+dBase.coches.vues.size+dBase.coches.index.size+dBase.coches.declencheurs.size,0);
  await bouton(rendre(dBase),"Générer le script").props.onClick();
  assert.equal(dBase.erreur,"Cochez au moins un objet.");
  bouton(rendre(dBase),"Tout cocher").props.onClick();
  assert.match(texteDe(rendre(dBase)),/8 cochés sur 8/);

  // Données seules : catégories hors tables et traitement des existants désactivés.
  radio(rendre(dBase),"donnees").props.onChange();
  assert.equal(dBase.contenu,"donnees");
  arbre=rendre(dBase);
  const categories=trouver(arbre,n=>n.tag==="fieldset" && n.props.class.includes("sc-categorie"));
  assert.deepEqual(categories.map(f=>!!f.props.disabled),[false,true,true,true]);
  assert.equal(radio(arbre,"si-absent").props.disabled,true);
  dBase.coches.tables=new Set(["recherche"]);
  await bouton(arbre,"Générer le script").props.onClick();
  assert.equal(dBase.erreur,"Les données seules demandent au moins une table ordinaire cochée.");
  dBase.coches.tables=new Set(["Clients","commandes","recherche"]);
  radio(rendre(dBase),"schema").props.onChange();
  arbre=rendre(dBase);
  assert.equal(trouver(arbre,n=>n.tag==="input" && n.props.type==="number")[0].props.disabled,true);
  assert.equal(caseDe(arbre,"Inclure sqlite_sequence").props.disabled,true);
  radio(arbre,"les-deux").props.onChange();
  for (const [valeur,message] of [["0","Le nombre de lignes par INSERT va de 1 à 1 000."],["1001","Le nombre de lignes par INSERT va de 1 à 1 000."],["2.5","Le nombre de lignes par INSERT va de 1 à 1 000."]]) {
    dBase.lignesParInsert=valeur;
    await bouton(rendre(dBase),"Générer le script").props.onClick();
    assert.equal(dBase.erreur,message);
  }
  dBase.lignesParInsert="250";
  dBase.chemin="  ";
  await bouton(rendre(dBase),"Générer le script").props.onClick();
  assert.equal(dBase.erreur,"Indiquez le fichier du script.");
  dBase.chemin="C:\\donnees\\script.txt";
  await bouton(rendre(dBase),"Générer le script").props.onClick();
  assert.equal(dBase.erreur,"Le script s’enregistre dans un fichier .sql.");
  assert.equal(appels.filter(r=>r==="modules/scripts/generer").length,0);

  // Parcourir propose un fichier .sql à enregistrer.
  await bouton(rendre(dBase),"Parcourir…").props.onClick();
  assert.deepEqual(choix,[{type:"sql",mode:"enregistrer",titre:"Choisir le fichier du script",chemin:"C:\\donnees\\script.txt",nom:"script.txt"}]);
  assert.equal(dBase.chemin,"C:\\autre\\choisi.sql");

  // Fichier existant : confirmation, puis relance avec remplacer.
  const corpsRecus=[];
  generer=async(corps,recevoir)=>{
    corpsRecus.push(js(corps));
    if (!corps.remplacer) return {confirmer:true,chemin:corps.chemin};
    recevoir({etape:"lecture",objets:0,totalObjets:0,lignes:0,totalLignes:0,caracteres:0});
    recevoir({etape:"donnees",objet:"Clients",objets:3,totalObjets:8,lignes:50,totalLignes:100,caracteres:1000});
    const etat=definition.etat(dBase);
    assert.equal(etat.avertir,true);
    assert.equal(etat.execution,"Génération du script en cours");
    assert.match(etat.statut,/^Données de « Clients » · 50 sur 100 lignes$/);
    const vue=rendre(dBase);
    assert.match(texteDe(vue),/49 %/);
    assert.ok(bouton(vue,"Arrêter"));
    assert.equal(bouton(vue,"Parcourir…").props.disabled,true);
    return {fin:true,messages:[],chemin:corps.chemin,octets:2048,tables:3,vues:1,index:2,declencheurs:2,lignes:100,
      instructions:12,caracteres:2000,dureeMs:1500,avertissements:["table virtuelle « recherche » (module fts5) : schéma seul, ses données ne sont pas scriptées."]};
  };
  reponse=true;
  await bouton(rendre(dBase),"Générer le script").props.onClick();
  assert.equal(corpsRecus.length,2);
  assert.equal(confirmations.at(-1),"Remplacer le fichier existant « C:\\autre\\choisi.sql » ?");
  assert.equal(corpsRecus[0].remplacer,false);
  assert.equal(corpsRecus[1].remplacer,true);
  const envoye=corpsRecus[1];
  assert.match(envoye.travail,/^[0-9a-f]{32}$/);
  assert.notEqual(corpsRecus[0].travail,envoye.travail);
  assert.deepEqual({...envoye,travail:null},{id:"s1",travail:null,tables:["Clients","commandes","recherche"],vues:["v_clients"],
    index:["ix_clients","ix_commandes"],declencheurs:["tr_clients","tr_v"],schema:true,donnees:true,existants:"aucun",
    transaction:true,clesEtrangeres:true,sequence:true,lignesParInsert:250,chemin:"C:\\autre\\choisi.sql",remplacer:true});
  arbre=rendre(dBase);
  const lu=texteDe(arbre);
  assert.match(lu,/Script enregistré/);
  assert.match(lu,/2 Kio/);
  assert.match(lu,/3 tables, 1 vue, 2 index, 2 déclencheurs · 100 lignes/);
  assert.match(lu,/12 · 2\s000 caractères/);
  assert.match(lu,/1,5 s/);
  assert.match(lu,/À vérifier dans le script.*table virtuelle « recherche »/);
  assert.equal(dBase.travail,null);
  assert.deepEqual(js(definition.etat(dBase)),{});
  // Refus de remplacer : rien n'est relancé ni affiché comme réussi.
  reponse=false;
  corpsRecus.length=0;
  await bouton(rendre(dBase),"Générer à nouveau").props.onClick();
  assert.equal(corpsRecus.length,1);
  assert.equal(dBase.resultat,null);
  assert.equal(dBase.erreur,null);

  // Aperçu : texte assemblé, éditeur en lecture seule, copie.
  const morceaux=["-- en-tête\n","CREATE TABLE \"Clients\"(id);\n"], apercu=morceaux.join("");
  generer=async(corps,recevoir)=>{
    corpsRecus.push(js(corps));
    recevoir({etape:"tables",objet:"Clients",objets:1,totalObjets:3,lignes:0,totalLignes:0,caracteres:11,texte:morceaux[0]});
    recevoir({etape:"index",objet:"ix_clients",objets:2,totalObjets:3,lignes:0,totalLignes:0,caracteres:apercu.length,texte:morceaux[1]});
    return {fin:true,messages:[],tables:1,vues:0,index:1,declencheurs:1,lignes:0,instructions:3,caracteres:apercu.length,dureeMs:20,avertissements:[]};
  };
  await bouton(rendre(dObjet),"Générer le script").props.onClick();
  assert.equal(corpsRecus.at(-1).chemin,undefined);
  assert.equal(corpsRecus.at(-1).schema,true);
  assert.equal(corpsRecus.at(-1).donnees,false);
  assert.equal(dObjet.texte,apercu);
  arbre=rendre(dObjet);
  const zone=trouver(arbre,n=>n.tag==="textarea")[0];
  assert.equal(zone.props.readOnly,true);
  assert.equal(zone.props.value,dObjet.texte);
  assert.match(texteDe(arbre),/Script généré/);
  assert.equal(texteDe(arbre).includes("Script SQL · "+apercu.length+" caractères"),true);
  bouton(arbre,"Copier dans le presse-papiers").props.onClick();
  assert.equal(pressePapiers,dObjet.texte);
  assert.equal(dObjet.copie,"ok");
  assert.equal((ecouteurs.copy||[]).length,0);
  copieAutorisee=false;
  await bouton(rendre(dObjet),"Copier dans le presse-papiers").props.onClick();
  assert.equal(pressePapiers,"api:"+dObjet.texte);
  navigator.clipboard.writeText=async()=>{ throw Error("refus"); };
  await bouton(rendre(dObjet),"Copier dans le presse-papiers").props.onClick();
  assert.equal(dObjet.copie,"refus");
  assert.match(texteDe(rendre(dObjet)),/Le navigateur a refusé l’accès au presse-papiers/);

  // Texte reçu incomplet, puis aperçu trop grand.
  generer=async(corps,recevoir)=>{ recevoir({etape:"tables",texte:"abc"}); return {fin:true,messages:[],caracteres:10,avertissements:[]}; };
  await bouton(rendre(dObjet),"Générer à nouveau").props.onClick();
  assert.equal(dObjet.erreur,"Le texte reçu est incomplet : relancez la génération.");
  assert.equal(dObjet.texte,null);
  generer=async()=>({messages:[],erreur:"Le script dépasse la limite de l’aperçu (4 194 304 caractères) : choisissez un fichier .sql comme destination.",
    interrompue:false,tropGrand:true});
  await bouton(rendre(dObjet),"Générer le script").props.onClick();
  assert.equal(dObjet.tropGrand,true);
  bouton(rendre(dObjet),"Enregistrer dans un fichier").props.onClick();
  assert.equal(dObjet.destination,"fichier");
  assert.equal(dObjet.erreur,null);
  dObjet.destination="apercu";

  // Fermer pendant une génération : confirmer, interrompre, attendre la fin.
  let finir;
  generer=()=>new Promise(ok=>{ finir=ok; });
  const lancement=bouton(rendre(dObjet),"Générer le script").props.onClick();
  await tour();
  const travail=dObjet.travail;
  assert.match(travail,/^[0-9a-f]{32}$/);
  assert.equal(trouver(rendre(dObjet),n=>n.tag==="fieldset").every(f=>f.props.disabled),true);
  reponse=false;
  assert.equal(await definition.avantFermeture(dObjet),false);
  assert.deepEqual(interruptions,[]);
  reponse=true;
  const decision=await definition.avantFermeture(dObjet);
  assert.equal(typeof decision,"function");
  let fermee=false;
  const fermeture=decision().then(()=>{ fermee=true; });
  await tour();
  assert.deepEqual(interruptions,[travail]);
  assert.equal(fermee,false);
  finir({messages:[],erreur:"Génération interrompue.",interrompue:true});
  await fermeture;
  await lancement;
  assert.equal(fermee,true);
  assert.equal(dObjet.travail,null);
  assert.equal(dObjet.interrompue,true);
  assert.equal(dObjet.erreur,null);
  assert.match(texteDe(rendre(dObjet)),/Génération interrompue\./);
  assert.equal(definition.avantFermeture(dObjet),true);
  await definition.liberer(dObjet);
  assert.equal(interruptions.length,1);

  // Le passage au schéma seul rend sans effet une taille de lot invalide.
  radio(rendre(dVue),"les-deux").props.onChange();
  trouver(rendre(dVue),n=>n.tag==="input" && n.props.type==="number")[0].props.onInput({currentTarget:{value:"0"}});
  radio(rendre(dVue),"schema").props.onChange();
  generer=async corps=>{
    corpsRecus.push(js(corps));
    return {fin:true,messages:[],caracteres:0};
  };
  await bouton(rendre(dVue),"Générer le script").props.onClick();
  assert.equal(corpsRecus.at(-1).lignesParInsert,100);
  assert.deepEqual(corpsRecus.at(-1).declencheurs,["tr_v"]);
  assert.equal(dVue.erreur,null);

  // Actualiser garde les choix ; une nouvelle table reste décochée ; sans AUTOINCREMENT, pas de sqlite_sequence.
  catalogue.tables.push({nom:"nouvelle",virtuelle:false});
  catalogue.sequence=false;
  dBase.coches.tables.delete("commandes");
  await bouton(rendre(dBase),"Actualiser la liste").props.onClick();
  assert.deepEqual([...dBase.coches.tables],["Clients","recherche"]);
  arbre=rendre(dBase);
  assert.equal(caseDe(arbre,"Inclure sqlite_sequence").props.disabled,true);
  assert.match(texteDe(arbre),/aucune table AUTOINCREMENT/);
}
verifier().then(()=>console.log("ok"),e=>{ console.error(e); process.exit(1); });
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        $sortie=& node.exe $fichier $json 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($sortie -join "`n")
        ($sortie -join "`n") | Should -Match 'ok'
    }
}
