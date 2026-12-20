BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    # Définition C# construite comme le fait la route du module.
    function New-DefinitionIndex([hashtable]$Source) {
        $d=[PsSqlite.DefinitionIndex]::new()
        $d.Table=$Source.table; $d.Nom=$Source.nom; $d.Unique=[bool]$Source.unique; $d.Where=$Source.where
        foreach ($t in $Source.termes) {
            $x=[PsSqlite.TermeIndex]::new()
            $x.Colonne=$t.colonne; $x.Expression=$t.expression; $x.Collation=$t.collation; $x.Desc=[bool]$t.desc
            $d.Termes.Add($x)
        }
        return ,$d
    }
}

Describe 'Concepteur d''index et rapport dans un DOM simulé' {
    It 'produit le même SQL que le serveur, exerce le concepteur, le clavier, la souris et le rapport' {
        $ressources=[ordered]@{}
        foreach ($route in '/textes.js','/registre.js','/editeur-sql.js','/textes/index.js','/modules/index.js') {
            $ressources[$route]=$fichiers[$route].Texte
        }
        $cas=@(
            @{table='t'; nom='ix'; termes=@(@{colonne='a'})}
            @{table='t'; nom='ux_t_a_b'; unique=$true; where="  where  b > 0 "; termes=@(@{colonne='a'; collation='NOCASE'; desc=$true},@{colonne='b'})}
            @{table='ventes "été"'; nom='ix "x" é'; termes=@(@{colonne='qté"x'; collation='RTRIM'},@{expression='  lower("Élément")  '; desc=$true})}
            @{table='t'; nom='ix'; where='   '; termes=@(@{expression='a + 1'; collation='ma collation'})}
            @{table='t'; nom='ix'; where='WHEREx > 0'; termes=@(@{colonne='a'})}
            @{table='t'; nom='ix'; where='WHERE(a > 0)'; termes=@(@{colonne='a'})}
            @{table='t'; nom='ix'; where='whereé > 0'; termes=@(@{colonne='a'})}
            @{table='t'; nom=''; termes=@(@{colonne='a'},@{colonne='b'},@{colonne='c'})}
        )
        $comparaisons=@(foreach ($c in $cas) { @{def=$c; attendu=[PsSqlite.ConcepteurIndex]::Sql((New-DefinitionIndex $c))} })
        $json=Join-Path $TestDrive 'index.json'
        $fichierCas=Join-Path $TestDrive 'cas.json'
        $fichier=Join-Path $TestDrive 'index.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText($fichierCas,(ConvertTo-Json -InputObject $comparaisons -Compress -Depth 8),[Text.UTF8Encoding]::new($false))
        $test=@'
"use strict";
const assert=require("node:assert/strict"), vm=require("node:vm"), fs=require("node:fs");
const ressources=JSON.parse(fs.readFileSync(process.argv[2],"utf8"));
const comparaisons=JSON.parse(fs.readFileSync(process.argv[3],"utf8"));
const h=(tag,props,...enfants)=>({tag,props:props || {},enfants});
class Component { constructor(props) { this.props=props; } }
const focalises=[], confirmations=[];
let reponseConfirmation=true;
const bac=vm.createContext({preact:{Component,h},console,setTimeout,clearTimeout,setInterval,clearInterval,
  document:{getElementById:id=>({focus:()=>focalises.push(id)})},
  window:{confirm:texte=>{ confirmations.push(texte); return reponseConfirmation; }},navigator:{}});
for (const [route,texte] of Object.entries(ressources)) vm.runInContext(texte,bac,{filename:route});
const lire=code=>vm.runInContext(code,bac);
const definition=new Map(lire("PSModules.modules()")).get("index");
const t=lire("PSModules.textes('index')");
const {sqlIndex,nomPropose,erreurNom}=definition.outils;
const pause=ms=>new Promise(ok=>setTimeout(ok,ms));
// Les objets créés dans le bac vm ont d’autres prototypes : comparer leur copie JSON.
const simple=x=>JSON.parse(JSON.stringify(x));

// Arbre virtuel : recherche de nœuds et texte affiché.
const noeuds=racine=>{ const r=[]; const v=x=>{ if (Array.isArray(x)) x.forEach(v); else if (x && typeof x==="object" && "tag" in x) { r.push(x); v(x.enfants); } }; v(racine); return r; };
const texteDe=n=>n==null || n===false || n===true ? "" : typeof n!=="object" ? String(n) : Array.isArray(n) ? n.map(texteDe).join("") : texteDe(n.enfants);
const parId=(vue,id)=>noeuds(vue).find(n=>n.props.id===id);
const parClasse=(vue,classe)=>noeuds(vue).filter(n=>String(n.props.class || "").split(" ").includes(classe));
const bouton=(vue,texte)=>noeuds(vue).find(n=>n.tag==="button" && texteDe(n).includes(texte));
const valeur=v=>({currentTarget:{value:v,checked:v}});

async function verifier() {
  // 1. Même SQL que ConcepteurIndex.Sql pour chaque cas.
  for (const {def,attendu} of comparaisons) assert.equal(sqlIndex(def),attendu,JSON.stringify(def));

  // 2. Menus contextuels.
  const [menuNouvel,menuModifier,menuRapport]=definition.menuContextuel;
  const session={id:"s1",nom:"ventes.sqlite",lectureSeule:false};
  const cible=(objet,extra={})=>({session,objet,disponible:()=>true,...extra});
  assert.equal(menuNouvel.libelle,t.menuNouvel);
  assert.equal(menuNouvel.visible(cible({type:"table",nom:"clients"})),true);
  assert.equal(menuNouvel.visible(cible({type:"table",nom:"clients"},{colonne:{nom:"id"}})),false);
  assert.equal(menuNouvel.visible(cible({type:"view",nom:"v"})),false);
  assert.equal(menuNouvel.visible(cible({type:"table",nom:"sqlite_stat1"})),false);
  assert.equal(menuNouvel.visible({objet:{type:"table",nom:"t"}}),false);
  assert.equal(menuModifier.visible(cible({type:"index",nom:"ix_ville",table:"clients"})),true);
  assert.equal(menuModifier.visible(cible({type:"index",nom:"sqlite_autoindex_clients_1",table:"clients"})),false);
  assert.equal(menuModifier.visible(cible({type:"table",nom:"clients"})),false);
  assert.equal(menuRapport.visible(cible(undefined)),true);
  assert.equal(menuRapport.visible(cible({type:"table",nom:"clients"})),false);
  assert.equal(menuNouvel.desactive(cible({type:"table",nom:"t"},{disponible:()=>false})),true);

  // 3. Contexte simulé et serveur fictif.
  const appels=[], documents=[], signales=[];
  let schemaLu=0, appliquerEnAttente=null;
  const colonnes=[{nom:"id",type:"INTEGER",primaire:1},{nom:"nom",type:"TEXT",primaire:0},{nom:"ville",type:"TEXT",primaire:0}];
  const serveur={
    "modules/index/charger":c=>({table:"clients",colonnes,collations:["BINARY","NOCASE","RTRIM"],
      noms:["clients","ix_clients_nom","ix_ville"],
      ...(c.index ? {index:{nom:"ix_ville",table:"clients",unique:false,where:null,sql:"CREATE INDEX ix_ville ON clients(ville)",
        termes:[{colonne:"ville",expression:null,desc:false,collation:null}]}} : {})}),
    "modules/index/valider":c=>/inconnue/.test(JSON.stringify(c.definition)) ?
      {valide:false,sql:sqlIndex(c.definition),erreur:"Colonne inconnue : inconnue.",position:61} : {valide:true,sql:sqlIndex(c.definition)},
    "modules/index/appliquer":c=>appliquerEnAttente ? appliquerEnAttente.promesse :
      {sql:sqlIndex(c.definition),nom:c.definition.nom,table:"clients",modification:!!c.ancien,dureeMs:42,
        stocke:"CREATE INDEX \""+c.definition.nom+"\" ON \"clients\" (…)"},
    "modules/index/interrompre":()=>({interrompu:true}),
    "modules/index/redondances":()=>({analyse:false,tables:2,index:4,dureeMs:3,constats:[
      {type:"doublon",table:"clients",index:"ix_b",autre:"ix_a",unique:false,partiel:false,automatique:false,colonnes:"(nom)",
        colonnesAutre:"(nom)",sql:"CREATE INDEX ix_b ON clients(nom)",explication:"Mêmes colonnes.",suppression:"DROP INDEX \"main\".\"ix_b\";",conseil:null},
      {type:"prefixe",table:"clients",index:"ix_c",autre:"ix_cd",unique:false,partiel:true,automatique:false,colonnes:"(ville)",
        colonnesAutre:"(ville, nom)",sql:"CREATE INDEX ix_c ON clients(ville) WHERE nom > 0",explication:"Préfixe.",suppression:"DROP INDEX \"main\".\"ix_c\";",conseil:null},
      {type:"statistiques",table:"clients",index:"sqlite_autoindex_clients_1",autre:null,unique:true,partiel:false,automatique:true,
        colonnes:"(id)",sql:null,explication:"Sans statistiques.",suppression:null,conseil:"ANALYZE \"main\".\"sqlite_autoindex_clients_1\";"}]}),
    "modules/index/supprimer":c=>({supprime:true,sql:"DROP INDEX \"main\".\""+c.nom+"\";"})
  };
  const contexte=(objet,s=session)=>({h,session:s,objet,schema:[{type:"table",nom:"clients",nombre:250000}],
    disponible:()=>true,actualiserDocument:()=>{},actualiserSchema:async()=>{ schemaLu++; },
    signalerObjet:(o,nouveau)=>signales.push([o.type,o.nom,nouveau]),
    ouvrirDocument:(type,options)=>{ documents.push({type,...options}); return documents.length; },
    api:async(route,corps)=>{ appels.push({route,corps:JSON.parse(JSON.stringify(corps))}); return serveur[route](corps); }});
  const nombreAppels=route=>appels.filter(a=>a.route===route).length;
  const rendre=(c,d)=>definition.onglets.concepteur.rendre({contexte:c,donnees:d});

  // 4. Nouvel index : nom proposé, unique dans la base, aperçu et validation.
  const c1=contexte({type:"table",nom:"clients",nombre:250000});
  await menuNouvel.executer(c1);
  const doc=documents.at(-1), d=doc.donnees;
  assert.equal(doc.type,"concepteur");
  assert.equal(doc.titre,t.titre+" · clients");
  assert.equal(appels[0].route,"modules/index/charger");
  assert.deepEqual(appels[0].corps,{id:"s1",table:"clients",index:null});
  assert.equal(d.nom,"ix_clients_nom_2");
  assert.deepEqual(simple(d.termes.map(x=>x.colonne)),["nom"]);
  assert.equal(appels.at(-1).route,"modules/index/valider");
  assert.equal(appels.at(-1).corps.definition.nom,"ix_clients_nom_2");
  let vue=rendre(c1,d);
  const id=n=>"ix-"+d.uid+"-"+n;
  assert.match(texteDe(parClasse(vue,"ix-sql")),/CREATE INDEX "main"\."ix_clients_nom_2" ON "clients" \("nom" ASC\);/);
  assert.equal(texteDe(parClasse(vue,"ix-validation")).includes(t.valide),true);
  assert.equal(parId(vue,id("appliquer")).props.disabled,false);

  // Ajout de deux termes : colonne choisie, ordre, collation, puis expression.
  parId(vue,id("ajouter")).props.onClick();
  vue=rendre(c1,d);
  const lignes=()=>noeuds(rendre(c1,d)).filter(n=>n.tag==="tr" && String(n.props.class).includes("ix-terme"));
  const champ=(i,nom)=>noeuds(lignes()[i]).find(n=>n.props.id===id(d.termes[i].cle+"-"+nom));
  champ(1,"source").props.onChange(valeur("c:ville"));
  champ(1,"ordre").props.onChange(valeur("DESC"));
  champ(0,"collation").props.onChange(valeur("NOCASE"));
  parId(rendre(c1,d),id("ajouter")).props.onClick();
  champ(2,"source").props.onChange(valeur("e"));
  champ(2,"expression").props.onInput(valeur("lower(ville)"));
  assert.equal(d.nom,"ix_clients_nom_ville_expr");
  assert.match(texteDe(parClasse(rendre(c1,d),"ix-sql")),
    /CREATE INDEX "main"\."ix_clients_nom_ville_expr" ON "clients" \("nom" COLLATE NOCASE ASC, "ville" DESC, lower\(ville\) ASC\);/);

  // Réordonner au clavier (Alt+Haut), le focus revient sur le champ déplacé.
  const ordre=()=>d.termes.map(x=>x.mode==="colonne" ? x.colonne : x.expression).join(",");
  let empeche=0;
  lignes()[2].props.onKeyDown({altKey:true,key:"ArrowUp",preventDefault:()=>empeche++,target:{id:"champ-deplace"}});
  assert.equal(ordre(),"nom,lower(ville),ville");
  assert.equal(empeche,1);
  lignes()[0].props.onKeyDown({altKey:false,key:"ArrowDown",preventDefault:()=>empeche++,target:{}});
  lignes()[0].props.onKeyDown({altKey:true,key:"ArrowUp",preventDefault:()=>empeche++,target:{}});
  assert.equal(ordre(),"nom,lower(ville),ville");
  await pause(5);
  assert.equal(focalises.includes("champ-deplace"),true);
  // Boutons Monter et Descendre.
  champ(0,"descendre").props.onClick();
  assert.equal(ordre(),"lower(ville),nom,ville");
  assert.equal(champ(0,"monter").props.disabled,true);
  assert.equal(champ(2,"descendre").props.disabled,true);
  champ(2,"monter").props.onClick();
  assert.equal(ordre(),"lower(ville),ville,nom");
  // Glisser-déposer par la poignée.
  const poignee=i=>noeuds(lignes()[i]).find(n=>n.tag==="span" && n.props.draggable===true);
  const transfert={donnees:null,setData(type,v) { this.donnees=[type,v]; }};
  poignee(2).props.onDragStart({dataTransfer:transfert});
  assert.deepEqual(transfert.donnees,["text/plain","2"]);
  let survol=0;
  lignes()[0].props.onDragOver({preventDefault:()=>survol++});
  assert.equal(survol,1);
  assert.match(String(lignes()[0].props.class),/ix-cible/);
  lignes()[0].props.onDrop({preventDefault(){}});
  assert.equal(ordre(),"nom,lower(ville),ville");
  assert.equal(d.glisse,null);
  assert.match(texteDe(parClasse(rendre(c1,d),"ix-sql")),/\("nom" COLLATE NOCASE ASC, lower\(ville\) ASC, "ville" DESC\)/);
  // Retirer un terme, UNIQUE et clause WHERE.
  champ(1,"retirer").props.onClick();
  assert.equal(ordre(),"nom,ville");
  parId(rendre(c1,d),id("unique")).props.onChange(valeur(true));
  parId(rendre(c1,d),id("where")).props.onInput(valeur("where ville IS NOT NULL"));
  assert.equal(d.nom,"ux_clients_nom_ville");
  assert.match(texteDe(parClasse(rendre(c1,d),"ix-sql")),/CREATE UNIQUE INDEX "main"\."ux_clients_nom_ville" ON "clients" \("nom" COLLATE NOCASE ASC, "ville" DESC\)(?:\n|2)WHERE ville IS NOT NULL;/);

  // Contrôle du nom : vide, réservé, espaces, déjà pris ; aucune requête de validation pour ces cas.
  const saisirNom=v=>parId(rendre(c1,d),id("nom")).props.onInput(valeur(v));
  const avant=nombreAppels("modules/index/valider");
  for (const [nom,message] of [["",t.nomVide],["sqlite_x",t.nomReserve],[" ix",t.nomEspaces],["CLIENTS",t.nomPris],["ix_Ville",t.nomPris]]) {
    saisirNom(nom);
    assert.equal(erreurNom(d),message,nom);
    vue=rendre(c1,d);
    assert.equal(texteDe(parClasse(vue,"champ-erreur")),message);
    assert.equal(parId(vue,id("nom")).props["aria-invalid"],"true");
    await parId(vue,id("verifier")).props.onClick();
    assert.equal(parId(rendre(c1,d),id("appliquer")).props.disabled,true);
  }
  assert.equal(nombreAppels("modules/index/valider"),avant);
  assert.equal(d.nomAuto,false);
  parId(rendre(c1,d),id("proposer")).props.onClick();
  assert.equal(d.nom,"ux_clients_nom_ville");
  // Erreur rapportée par la préparation côté serveur.
  champ(1,"source").props.onChange(valeur("e"));
  champ(1,"expression").props.onInput(valeur("upper(inconnue)"));
  await parId(rendre(c1,d),id("verifier")).props.onClick();
  vue=rendre(c1,d);
  assert.match(texteDe(parClasse(vue,"ix-validation")),/Colonne inconnue : inconnue\./);
  assert.equal(parId(vue,id("appliquer")).props.disabled,true);
  champ(1,"expression").props.onInput(valeur("upper(ville)"));
  await parId(rendre(c1,d),id("verifier")).props.onClick();

  // Application : refus puis accord, grosse table signalée, explorateur rafraîchi.
  reponseConfirmation=false;
  await parId(rendre(c1,d),id("appliquer")).props.onClick();
  assert.equal(nombreAppels("modules/index/appliquer"),0);
  assert.match(confirmations.at(-1),/CREATE UNIQUE INDEX "main"\."ux_clients_nom_expr"/);
  assert.equal(confirmations.at(-1).includes("La table compte 250"),true);
  reponseConfirmation=true;
  await parId(rendre(c1,d),id("appliquer")).props.onClick();
  const application=appels.filter(a=>a.route==="modules/index/appliquer").at(-1).corps;
  assert.equal(application.ancien,null);
  assert.match(application.travail,/^[0-9a-f]{32}$/);
  assert.equal(application.definition.unique,true);
  assert.deepEqual(application.definition.termes,[{colonne:"nom",desc:false,collation:"NOCASE"},{expression:"upper(ville)",desc:true,collation:null}]);
  assert.equal(schemaLu,1);
  assert.deepEqual(simple(d.ancien),{nom:"ux_clients_nom_expr",sql:"CREATE INDEX \"ux_clients_nom_expr\" ON \"clients\" (…)"});
  vue=rendre(c1,d);
  assert.equal(texteDe(parClasse(vue,"bandeau-succes")),t.cree+" « ux_clients_nom_expr » "+t.en+" 42 ms.");
  assert.equal(parId(vue,id("appliquer")).props.disabled,true);
  assert.equal(texteDe(vue).includes(t.sansChangement),true);
  assert.equal(definition.onglets.concepteur.etat(d).modifie,false);

  // 5. Modification : DROP puis CREATE, application longue interrompue.
  const c2=contexte({type:"index",nom:"ix_ville",table:"clients"});
  await menuModifier.executer(c2);
  const m=documents.at(-1).donnees;
  assert.equal(documents.at(-1).id,"s1|index:ix_ville");
  // Le document suit la table de l’index.
  assert.equal(documents.at(-1).objet.type,"table");
  assert.equal(documents.at(-1).objet.nom,"clients");
  assert.equal(m.nom,"ix_ville");
  assert.equal(m.nomAuto,false);
  const idm=n=>"ix-"+m.uid+"-"+n;
  vue=rendre(c2,m);
  assert.equal(texteDe(vue.enfants[0]).includes(t.modifierTitre+" « ix_ville »"),true);
  assert.equal(parId(vue,idm("appliquer")).props.disabled,true);
  parId(vue,idm("unique")).props.onChange(valeur(true));
  assert.equal(m.nom,"ix_ville");
  assert.equal(definition.onglets.concepteur.etat(m).modifie,true);
  await parId(rendre(c2,m),idm("verifier")).props.onClick();
  let terminer;
  appliquerEnAttente={promesse:new Promise((_,echec)=>{ terminer=echec; })};
  const enCours=parId(rendre(c2,m),idm("appliquer")).props.onClick();
  await pause(5);
  assert.match(confirmations.at(-1),/« ix_ville »/);
  assert.match(confirmations.at(-1),/DROP INDEX "main"\."ix_ville";\nCREATE UNIQUE INDEX "main"\."ix_ville" ON "clients" \("ville" ASC\);/);
  const corps=appels.filter(a=>a.route==="modules/index/appliquer").at(-1).corps;
  assert.equal(corps.ancien,"ix_ville");
  assert.equal(corps.ancienSql,"CREATE INDEX ix_ville ON clients(ville)");
  assert.equal(definition.onglets.concepteur.etat(m).execution,t.application);
  vue=rendre(c2,m);
  assert.equal(parId(vue,idm("appliquer")),undefined);
  assert.equal(texteDe(vue).includes(t.enCours),true);
  reponseConfirmation=false;
  assert.equal(await definition.onglets.concepteur.avantFermeture(m),false);
  assert.equal(confirmations.at(-1),t.fermerEnCours);
  reponseConfirmation=true;
  await parId(vue,idm("arreter")).props.onClick();
  assert.deepEqual(appels.at(-1),{route:"modules/index/interrompre",corps:{travail:corps.travail}});
  terminer(Error("SQLite 9 · Application interrompue : la base n’a pas été modifiée."));
  await enCours;
  appliquerEnAttente=null;
  vue=rendre(c2,m);
  assert.equal(texteDe(parClasse(vue,"bandeau-info")),t.interrompu);
  assert.equal(parClasse(vue,"bandeau-erreur").length,0,parClasse(vue,"bandeau-erreur").map(texteDe).join(" | "));
  assert.equal(m.travail,null);
  assert.equal(m.ancien.nom,"ix_ville");
  assert.equal(schemaLu,1);
  // Réouverture : même document, sans relire la table ; après libération, nouvelle lecture.
  const lectures=nombreAppels("modules/index/charger");
  await menuModifier.executer(c2);
  assert.equal(documents.at(-1).donnees,m);
  assert.equal(nombreAppels("modules/index/charger"),lectures);
  await definition.onglets.concepteur.liberer(m);
  await menuModifier.executer(c2);
  assert.notEqual(documents.at(-1).donnees,m);
  assert.equal(nombreAppels("modules/index/charger"),lectures+1);

  // 6. Lecture seule : conception permise, application impossible.
  // Une base ouverte en lecture seule est une autre session, avec son propre identifiant.
  const ro={...session,id:"s2",lectureSeule:true};
  const c3=contexte({type:"table",nom:"clients"},ro);
  await menuNouvel.executer(c3);
  const r3=documents.at(-1).donnees;
  vue=rendre(c3,r3);
  assert.equal(texteDe(parClasse(vue,"bandeau-info")),t.lectureSeule);
  assert.equal(parId(vue,"ix-"+r3.uid+"-appliquer").props.disabled,true);
  const avantRo=nombreAppels("modules/index/appliquer");
  await parId(vue,"ix-"+r3.uid+"-appliquer").props.onClick();
  assert.equal(nombreAppels("modules/index/appliquer"),avantRo);

  // 7. Rapport des index redondants.
  const c4=contexte(undefined);
  await menuRapport.executer(c4);
  const r=documents.at(-1);
  assert.equal(r.type,"redondances");
  assert.equal(r.titre,t.titreRapport+" · ventes.sqlite");
  const rendreRapport=(c,donnees)=>definition.onglets.redondances.rendre({contexte:c,donnees});
  vue=rendreRapport(c4,r.donnees);
  const groupes=noeuds(vue).filter(n=>n.tag==="h3").map(texteDe);
  assert.deepEqual(groupes,[t.doublon+" (1)",t.prefixe+" (1)",t.statistiques+" (1)"]);
  const constats=parClasse(vue,"ix-constat");
  assert.equal(constats.length,3);
  assert.equal(texteDe(constats[2]).includes(t.aucuneSuppression),true);
  assert.equal(bouton(constats[2],t.supprimer),undefined);
  assert.equal(texteDe(constats[2]).includes("ANALYZE"),true);
  reponseConfirmation=false;
  await bouton(constats[0],t.supprimer).props.onClick();
  assert.equal(nombreAppels("modules/index/supprimer"),0);
  assert.match(confirmations.at(-1),/« ix_b »[\s\S]*DROP INDEX "main"\."ix_b";/);
  reponseConfirmation=true;
  const analyses=nombreAppels("modules/index/redondances");
  await bouton(constats[0],t.supprimer).props.onClick();
  assert.deepEqual(appels.filter(a=>a.route==="modules/index/supprimer").at(-1).corps,
    {id:"s1",nom:"ix_b",sql:"CREATE INDEX ix_b ON clients(nom)"});
  assert.equal(schemaLu,2);
  assert.deepEqual(signales,[["index","ix_b",null]]);
  assert.equal(nombreAppels("modules/index/redondances"),analyses+1);
  assert.equal(texteDe(parClasse(rendreRapport(c4,r.donnees),"bandeau-succes")).includes(t.supprime),true);
  // En lecture seule, aucun bouton de suppression.
  const c5=contexte(undefined,ro);
  await menuRapport.executer(c5);
  vue=rendreRapport(c5,documents.at(-1).donnees);
  assert.equal(noeuds(vue).filter(n=>n.tag==="button" && texteDe(n).includes(t.supprimer)).length,0);
  assert.equal(parClasse(vue,"ix-constat").length,3);
}
verifier().then(()=>process.exit(0),e=>{ console.error(e); process.exit(1); });
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        $sortie=& node.exe $fichier $json $fichierCas 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($sortie -join [Environment]::NewLine)
    }
}
