"use strict";
{
  const t=PSModules.textes("concepteur-table");
  const citer=n=>'"'+String(n).replace(/"/g,'""')+'"';
  const meme=(a,b)=>a!=null && b!=null && ascii(a)===ascii(b);
  const ascii=n=>n.replace(/[A-Z]/g,x=>x.toLowerCase());
  const liste=noms=>"("+noms.map(citer).join(", ")+")";
  const clause=(x,g)=>x.clauses.find(a=>a.genre===g);
  const calcul=x=>clause(x,"VIRTUAL") || clause(x,"STORED");
  const toutes=d=>[...d.colonnes.flatMap(x=>x.clauses),...d.contraintes];
  const cle=d=>toutes(d).find(a=>a.genre==="PRIMARY KEY");
  const nouvelle=(genre,colonnes=[])=>({genre,colonnes,nom:"",auto:false,valeur:"",parente:"",vers:[],
    suppression:"NO ACTION",maj:"NO ACTION",differee:false});
  const colonne=()=>({nom:"",type:"TEXT",source:null,clauses:[]});
  const retirer=(liste,x)=>liste.splice(liste.indexOf(x),1);
  function sqlClause(a,table) {
    const prefixe=a.nom ? "CONSTRAINT "+citer(a.nom)+" " : "";
    switch (a.genre) {
      case "CHECK": return prefixe+"CHECK ("+a.valeur.trim()+")";
      case "DEFAULT": return prefixe+"DEFAULT "+a.valeur.trim();
      case "COLLATE": return prefixe+"COLLATE "+citer(a.valeur);
      case "VIRTUAL": case "STORED": return prefixe+"GENERATED ALWAYS AS ("+a.valeur.trim()+") "+a.genre;
      case "FOREIGN KEY":
        return prefixe+(table ? "FOREIGN KEY "+liste(a.colonnes)+" " : "")+"REFERENCES "+citer(a.parente)+
          (a.vers.length ? " "+liste(a.vers) : "")+" ON DELETE "+a.suppression+" ON UPDATE "+a.maj+
          (a.differee ? " DEFERRABLE INITIALLY DEFERRED" : "");
      default: return prefixe+a.genre+(table ? " "+liste(a.colonnes) : "")+(a.auto ? " AUTOINCREMENT" : "");
    }
  }
  function sqlTable(schema,d) {
    const lignes=d.colonnes.map(x=>[citer(x.nom),x.type.trim(),...x.clauses.map(a=>sqlClause(a,false))].filter(Boolean).join(" "));
    lignes.push(...d.contraintes.map(a=>sqlClause(a,true)));
    const options=[d.strict && "STRICT",d.sansRowid && "WITHOUT ROWID"].filter(Boolean);
    return "CREATE TABLE "+citer(schema)+"."+citer(d.nom)+" (\n  "+lignes.join(",\n  ")+"\n)"+
      (options.length ? " "+options.join(", ") : "")+";";
  }

  let compteur=0;
  const chemin="modules/concepteur-table/";
  const titre=d=>d.table ? t.modification+" · "+d.schema+"."+d.table : t.creation+" · "+d.schema;
  const redessiner=d=>{ if (!d.ferme) d.c.actualiserDocument(); };
  const nouveau=()=>({nom:"",strict:false,sansRowid:false,colonnes:[colonne()],contraintes:[]});
  function ouvrir(c,table) {
    const d={c,uid:++compteur,table,schema:c.objet?.schema || c.nomSchema || "main",chargement:true,
      session:c.session,revision:0,onglet:"grille",modele:nouveau()};
    d.editeur=creerEditeur("",()=>changer(d,true),{libelle:t.sql});
    d.id=c.ouvrirDocument("table",{id:"table-"+d.uid,titre:titre(d),donnees:d,objet:null});
    return charger(d);
  }
  async function charger(d) {
    d.chargement=true;
    const revision=++d.revision;
    clearTimeout(d.delai);
    d.echec=d.erreur=d.validation=d.plan=d.verrou=null;
    redessiner(d);
    try {
      const r=await d.c.api(chemin+"charger",{id:d.session.id,schema:d.schema,table:d.table});
      if (revision!==d.revision || d.ferme) return;
      d.info=r;
      if (r.refus) { d.echec=r.refus; return; }
      if (r.definition) d.modele=r.definition;
      d.sources=r.definition ? r.definition.colonnes.map(x=>x.nom) : [];
      d.editeur.definir(sqlTable(d.schema,d.modele));
      d.manuel=false;
      d.c.titreDocument?.(d.id,titre(d));
    } catch (e) { d.echec=e.message; }
    finally { if (d.revision===revision) { d.chargement=false; redessiner(d); } }
    if (!d.echec && d.modele.nom) return valider(d);
  }
  function changer(d,manuel=false) {
    d.revision++;
    d.modifie=true;
    d.manuel=manuel;
    d.verrou=manuel;
    d.erreur=d.validation=d.plan=d.succes=null;
    if (!manuel) d.editeur.definir(sqlTable(d.schema,d.modele));
    clearTimeout(d.delai);
    d.delai=setTimeout(()=>valider(d),300);
    redessiner(d);
  }
  async function valider(d) {
    clearTimeout(d.delai);
    const revision=++d.revision;
    const actuel=()=>d.revision===revision && !d.ferme;
    d.validation=d.plan=d.erreur=null;
    const corps={id:d.session.id,schema:d.schema,table:d.table,ancienSql:d.info.ancienSql,sql:d.editeur.texte()};
    if (d.table && !d.manuel) corps.sources=d.modele.colonnes.map(x=>x.source);
    redessiner(d);
    try {
      let v=await d.c.api(chemin+"valider",corps);
      if (!actuel()) return;
      if (d.manuel && d.table) {
        // Garder les associations déjà décidées dans la grille quand le SQL
        // change seulement les contraintes. Ne jamais deviner un renommage.
        corps.sources=v.definition.colonnes.map(x=>{
          const avant=d.modele.colonnes.find(y=>meme(y.nom,x.nom));
          return avant ? avant.source : x.source;
        });
        if (corps.sources.some((n,i)=>n!==v.definition.colonnes[i].source))
          v=await d.c.api(chemin+"valider",corps);
        if (!actuel()) return;
      }
      if (d.manuel) d.modele=v.definition;
      else if (v.sql && sqlTable(d.schema,v.definition)!==v.sql) {
        // Une clause saisie dans un champ libre ne doit pas créer une colonne
        // ou une contrainte que la grille n’affiche pas.
        throw Error(t.ecart);
      }
      d.verrou=false;
      d.info.foreignKeys=v.foreignKeys;
      d.validation=v;
      d.demande=corps;
      if (v.reconstruction) {
        redessiner(d);
        const plan=await d.c.api("modules/reconstruction/plan",{id:d.session.id,...v.reconstruction});
        if (!actuel()) return;
        d.plan=plan;
      }
    } catch (e) {
      if (actuel()) d.erreur=(d.validation?.reconstruction ? t.indisponible+" " : "")+e.message;
    } finally { if (actuel()) redessiner(d); }
  }
  function apercu(d) {
    return d.plan ? d.plan.etapes.map(x=>x.numero+". "+x.explication+"\n"+x.sql).join("\n\n") :
      d.validation?.instructions.join("\n") || "";
  }
  const pertes=d=>d.validation?.supprimees?.length ? t.pertes+" "+d.validation.supprimees.map(citer).join(", ") : "";
  const possible=d=>!d.session.lectureSeule && !d.occupe && !d.verrou && !!d.validation &&
    (d.validation.reconstruction ? !!d.plan : d.validation.instructions.length>0);
  async function appliquer(d) {
    if (!possible(d)) return;
    const c=d.c,v=d.validation;
    const nom=v.definition.nom;
    const question=[d.table ? t.confirmerModification : t.confirmerCreation,pertes(d),v.motif,
      ...(d.plan?.avertissements || []),apercu(d)].filter(Boolean).join("\n\n");
    if (!window.confirm(question)) return;
    const sansCopie=d.plan && d.plan.copie.possible===false;
    if (sansCopie && !window.confirm(t.sansCopie)) return;
    d.occupe=true;
    d.erreur=null;
    redessiner(d);
    try {
      const r=v.reconstruction ?
        await c.api("modules/reconstruction/executer",{id:d.session.id,...v.reconstruction,confirme:true,...(sansCopie ? {sansCopie:true} : {})}) :
        await c.api(chemin+"appliquer",{...d.demande,confirme:true});
      if (!r.ok) throw Error((r.etape ? t.etape+" "+r.etape+". " : "")+r.erreur+
        (r.verificationCles?.length ? "\n"+JSON.stringify(r.verificationCles) : ""));
      d.succes=(d.table ? t.modifiee : t.creee)+" « "+nom+" »."+(r.copie ? " "+t.copie+" "+r.copie : "");
      if (d.table && d.table!==nom && d.schema==="main") c.signalerObjet?.({type:"table",nom:d.table},nom);
      d.table=nom;
      d.modifie=false;
      d.onglet="grille";
      await charger(d);
      try { await c.actualiserSchema(); } catch (e) { d.erreur=t.actualisation+" "+e.message; }
    } catch (e) { d.erreur=e.message; }
    finally { d.occupe=false; redessiner(d); }
  }

  function renommer(m,x,nom) {
    for (const a of toutes(m)) {
      a.colonnes=a.colonnes.map(n=>meme(n,x.nom) ? nom : n);
      if (m.nom && meme(a.parente,m.nom)) a.vers=a.vers.map(n=>meme(n,x.nom) ? nom : n);
    }
    x.nom=nom;
  }
  function primaire(m,x,actif) {
    const pk=cle(m);
    if (!pk) { x.clauses.push(nouvelle("PRIMARY KEY",[x.nom])); return; }
    const proprietaire=m.colonnes.find(y=>y.clauses.includes(pk));
    if (actif) {
      if (proprietaire) { retirer(proprietaire.clauses,pk); m.contraintes.push(pk); }
      pk.colonnes.push(x.nom);
    } else {
      pk.colonnes=pk.colonnes.filter(n=>!meme(n,x.nom));
      if (!pk.colonnes.length) retirer(proprietaire ? proprietaire.clauses : m.contraintes,pk);
    }
  }
  function deplacer(d,i,j) {
    const lignes=d.modele.colonnes;
    if (d.occupe || i==null || i===j || j<0 || j>=lignes.length) return;
    lignes.splice(j,0,...lignes.splice(i,1));
    changer(d);
    setTimeout(()=>document.getElementById("ct-"+d.uid+"-"+j)?.focus(),0);
  }
  function controles(d) {
    const {h}=d.c;
    const modifier=fn=>v=>{ fn(v); changer(d); };
    const bouton=(texte,fn,bloque=false,libelle=texte)=>h("button",{type:"button",class:"btn btn-petit",
      title:libelle,"aria-label":libelle,disabled:!!(d.occupe || bloque),onClick:fn},texte);
    const champ=(libelle,valeur,fn,options={})=>h("input",{class:"saisie mono",value:valeur,spellcheck:false,
      "aria-label":libelle,title:libelle,placeholder:libelle,onInput:e=>modifier(fn)(e.currentTarget.value),...options});
    const choix=(libelle,valeur,liste,fn,bloque=false,vide="")=>h("select",{class:"liste","aria-label":libelle,title:libelle,
      disabled:bloque,value:valeur,onChange:e=>modifier(fn)(e.currentTarget.value)},
      [...new Set([...liste,valeur])].map(n=>h("option",{value:n},n || vide)));
    const caseCocher=(libelle,actif,fn,bloque=false,texte=libelle)=>h("label",{class:"case",title:libelle},
      h("input",{type:"checkbox",checked:!!actif,"aria-label":libelle,disabled:!!bloque,
        onChange:e=>modifier(fn)(e.currentTarget.checked)}),texte);
    return {h,bouton,champ,choix,caseCocher,modifier};
  }
  function ligne(d,x,i) {
    const {h,bouton,champ,choix,caseCocher}=controles(d), m=d.modele;
    const n=" "+(i+1), pk=cle(m), membre=pk?.colonnes.some(k=>meme(k,x.nom)), g=calcul(x);
    const limite=d.info.version<3031000;
    const col=clause(x,"COLLATE");
    const definir=(genre,v)=>{
      const a=clause(x,genre);
      if (!v && a) retirer(x.clauses,a);
      if (v && !a) x.clauses.push({...nouvelle(genre,[x.nom]),valeur:v===true ? "" : v});
      if (v && a) a.valeur=v;
    };
    const cocher=genre=>caseCocher(genre+n,clause(x,genre),v=>definir(genre,v),false,"");
    const cases=x.clauses.filter(a=>a.genre==="CHECK");
    const cellule=(...contenu)=>h("td",null,...contenu);
    const supprimer=()=>{
      if (membre) primaire(m,x,false);
      retirer(m.colonnes,x);
      changer(d);
    };
    const clavier=e=>{
      if (e.altKey && ["ArrowUp","ArrowDown"].includes(e.key)) {
        e.preventDefault();
        deplacer(d,i,i+(e.key==="ArrowUp" ? -1 : 1));
      }
    };
    return h("tr",{onKeyDown:clavier,onDragOver:e=>{if (d.glisse!=null) e.preventDefault();},
        onDrop:e=>{e.preventDefault(); deplacer(d,d.glisse,i); d.glisse=null;}},
      cellule(h("span",{class:"ct-poignee",draggable:true,title:t.glisser,
        onDragStart:e=>{ d.glisse=i; e.dataTransfer.setData("text/plain",String(i)); e.dataTransfer.effectAllowed="move"; },
        onDragEnd:()=>{d.glisse=null;}}, "⠿ "+(i+1))),
      cellule(champ(t.colonne+n,x.nom,v=>renommer(m,x,v),{id:"ct-"+d.uid+"-"+i})),
      d.table && cellule(choix(t.source+n,x.source || "",["",...d.sources],v=>x.source=v || null,false,t.ajout)),
      cellule(m.strict ? choix(t.type+n,x.type,["INT","INTEGER","REAL","TEXT","BLOB","ANY"],v=>x.type=v) :
        champ(t.type+n,x.type,v=>x.type=v,{list:"ct-types-"+d.uid})),
      cellule(caseCocher(t.primaire+n,membre,v=>primaire(m,x,v),!!g || (!!pk?.auto && !membre),""),
        membre && pk.colonnes.length>1 && (pk.colonnes.findIndex(k=>meme(k,x.nom))+1)),
      cellule(cocher("NOT NULL")),
      cellule(champ("DEFAULT"+n,clause(x,"DEFAULT")?.valeur || "",v=>definir("DEFAULT",v),{disabled:!!g})),
      cellule(cocher("UNIQUE")),
      cellule(cases.length ? cases.map(a=>champ("CHECK"+n,a.valeur,v=>v ? a.valeur=v : retirer(x.clauses,a))) :
        champ("CHECK"+n,"",v=>definir("CHECK",v))),
      cellule(choix("COLLATE"+n,col?.valeur || "",["",...d.info.collations],v=>definir("COLLATE",v),false,t.defaut)),
      cellule(choix(t.stockage+n,g?.genre || "",["","VIRTUAL","STORED"],v=>{
        if (!v) retirer(x.clauses,g);
        else if (g) g.genre=v;
        else x.clauses.push(nouvelle(v));
      },limite || !!membre || !!clause(x,"DEFAULT"),t.ordinaire),
      g && champ(t.expression+n,g.valeur,v=>g.valeur=v)),
      cellule(bouton("↑",()=>deplacer(d,i,i-1),!i,t.monter+n),
        bouton("↓",()=>deplacer(d,i,i+1),i===m.colonnes.length-1,t.descendre+n),
        bouton("×",supprimer,m.colonnes.length===1,t.retirer+n)));
  }

  function listeColonnes(d,a,parent=false) {
    const {h,bouton,champ,choix,modifier}=controles(d);
    const noms=d.modele.colonnes.map(x=>x.nom);
    const valeurs=parent ? a.vers : a.colonnes;
    return h("div",{class:"ct-ligne"},
      valeurs.map((n,i)=>h("span",{class:"ct-duo"},parent ?
        champ(t.parenteCol+" "+(i+1),n,v=>valeurs[i]=v) :
        choix(t.locale+" "+(i+1),n,noms,v=>valeurs[i]=v),
        bouton("×",modifier(()=>valeurs.splice(i,1)),false,t.enlever+" "+n))),
      bouton(parent ? t.plusParente : t.plusLocale,modifier(()=>valeurs.push(parent ? "" : noms.find(n=>!valeurs.includes(n)) || "")),
        !parent && valeurs.length>=noms.length));
  }
  function relations(d) {
    const {h,bouton,champ,choix,caseCocher,modifier}=controles(d), m=d.modele;
    const actions=["NO ACTION","RESTRICT","CASCADE","SET NULL","SET DEFAULT"];
    const liste=toutes(m).filter(a=>a.genre==="FOREIGN KEY");
    return h("dialog",{class:"carte ct-dialogue","aria-label":t.relations,ref:e=>{if (e && !e.open) e.showModal();},
      onCancel:()=>{d.relations=false;redessiner(d);}},
      h("h3",null,t.relations),
      h("p",{class:"champ-aide"},t.aideRelations),
      !d.info.foreignKeys && h("div",{class:"bandeau bandeau-info"},t.inactives),
      h("datalist",{id:"ct-parents-"+d.uid},[...d.info.tables,m.nom].map(n=>h("option",{value:n}))),
      liste.map((a,i)=>{
        const x=m.colonnes.find(y=>y.clauses.includes(a));
        return h("fieldset",{class:"ct-panneau"},
          h("legend",null,t.relation+" "+(i+1)),
          h("div",{class:"ct-ligne"},champ(t.nomContrainte,a.nom,v=>a.nom=v),
            bouton(t.supprimer,modifier(()=>retirer(x ? x.clauses : m.contraintes,a)))),
          x ? h("strong",null,t.locale+" "+x.nom) : listeColonnes(d,a),
          caseCocher(t.surColonne,!!x,actif=>{
            if (actif) {
              const locale=m.colonnes.find(y=>meme(y.nom,a.colonnes[0]));
              retirer(m.contraintes,a);
              locale.clauses.push(a);
            } else {
              retirer(x.clauses,a);
              m.contraintes.push(a);
            }
          },!x && (a.colonnes.length!==1 || !m.colonnes.some(y=>meme(y.nom,a.colonnes[0])))),
          h("label",{class:"ct-ligne"},t.parente,champ(t.parente,a.parente,v=>a.parente=v,{list:"ct-parents-"+d.uid})),
          listeColonnes(d,a,true),
          h("div",{class:"ct-ligne"},
            h("label",null,"ON DELETE ",choix("ON DELETE",a.suppression,actions,v=>a.suppression=v)),
            h("label",null,"ON UPDATE ",choix("ON UPDATE",a.maj,actions,v=>a.maj=v)),
            caseCocher("DEFERRABLE INITIALLY DEFERRED",a.differee,v=>a.differee=v)));
      }),
      h("div",{class:"ct-ligne"},
        bouton(t.plusRelation,modifier(()=>m.contraintes.push(nouvelle("FOREIGN KEY",[m.colonnes[0].nom])))),
        bouton(t.fermer,()=>{d.relations=false;redessiner(d);})));
  }

  function grille(d) {
    const {h,bouton,champ,caseCocher,modifier}=controles(d), m=d.modele;
    const pk=cle(m), proprietaire=m.colonnes.find(x=>x.clauses.includes(pk));
    const auto=pk && !m.sansRowid && pk.colonnes.length===1 && m.colonnes.find(x=>meme(x.nom,pk.colonnes[0]) && meme(x.type,"INTEGER"));
    const noms=m.colonnes.map(x=>x.nom);
    const titres=["",t.colonne,...(d.table ? [t.source] : []),t.type,t.primaire,"NOT NULL","DEFAULT","UNIQUE","CHECK","COLLATE",t.stockage,t.actions];
    return h("fieldset",{class:"ct-grille",disabled:!!(d.occupe || d.verrou)},
      h("div",{class:"ct-ligne"},
        h("label",{class:"champ ct-nom"},t.nom,champ(t.nom,m.nom,v=>{
          if (m.nom) for (const a of toutes(m)) if (meme(a.parente,m.nom)) a.parente=v;
          m.nom=v;
        })),
        caseCocher("STRICT",m.strict,v=>m.strict=v,d.info.version<3037000),
        caseCocher("WITHOUT ROWID",m.sansRowid,v=>m.sansRowid=v,!!pk?.auto),
        caseCocher("AUTOINCREMENT",pk?.auto,v=>{
          if (!proprietaire) { retirer(m.contraintes,pk); auto.clauses.push(pk); }
          pk.auto=v;
        },!auto && !pk?.auto),
        bouton(t.relations+" ("+toutes(m).filter(a=>a.genre==="FOREIGN KEY").length+")",()=>{d.relations=true;redessiner(d);})),
      h("div",{class:"champ-aide"},t.aideOptions," ",t.aideCalcul),
      d.info.version<3037000 && h("div",{class:"texte-2"},t.strictAncien," ",d.info.version<3031000 && t.calculAncien),
      h("datalist",{id:"ct-types-"+d.uid},["INTEGER","TEXT","REAL","BLOB","NUMERIC"].map(n=>h("option",{value:n}))),
      h("div",{class:"ct-defilement"},h("table",{class:"tableau tableau-edition"},
        h("thead",null,h("tr",null,titres.map(n=>h("th",null,n)))),
        h("tbody",null,m.colonnes.map((x,i)=>ligne(d,x,i))))),
      h("div",{class:"ct-ligne"},bouton(t.ajouter,modifier(()=>{
        m.colonnes.push(colonne());
        setTimeout(()=>document.getElementById("ct-"+d.uid+"-"+(m.colonnes.length-1))?.focus(),0);
      })),h("span",{class:"champ-aide"},t.aideColonnes)),
      d.table && h("span",{class:"champ-aide"},t.aideSource),
      h("div",{class:"ct-ligne"},h("strong",null,t.contraintes),
        bouton(t.plusUnique,modifier(()=>m.contraintes.push(nouvelle("UNIQUE",[noms[0]])))),
        bouton(t.plusCheck,modifier(()=>m.contraintes.push(nouvelle("CHECK"))))),
      m.contraintes.filter(a=>a.genre!=="FOREIGN KEY").map(a=>h("div",{class:"ct-ligne ct-contrainte"},
        h("strong",null,a.genre),champ(t.nomContrainte,a.nom,v=>a.nom=v),
        a.genre==="CHECK" ? champ(t.expression,a.valeur,v=>a.valeur=v) :
          a.genre==="PRIMARY KEY" ? liste(a.colonnes) : listeColonnes(d,a),
        bouton(t.supprimer,modifier(()=>retirer(m.contraintes,a))))),
      d.relations && relations(d));
  }

  function rendre({contexte:c,donnees:d}) {
    d.c=c;
    const {h,bouton}=controles(d), v=d.validation;
    const bandeau=(texte,genre="info")=>texte && h("div",{class:"bandeau bandeau-"+genre,role:genre==="erreur" ? "alert" : "status"},texte);
    const bloc=texte=>h("pre",{class:"code-bloc ct-code"},texte);
    const onglet=(nom,libelle)=>h("button",{type:"button",class:"btn","aria-pressed":d.onglet===nom,
      onClick:()=>{d.onglet=nom;redessiner(d);}},libelle);
    return h("article",{class:"carte ct-document"},
      h("header",{class:"ct-ligne"},h("h2",null,titre(d)),
        !d.table && !d.chargement && d.info && h("label",null,t.schema+" ",h("select",{class:"liste",value:d.schema,
          "aria-label":t.schema,disabled:!!(d.occupe || d.verrou),onChange:e=>{
            d.schema=e.currentTarget.value; d.modifie=true; return charger(d);
          }},d.info.schemas.map(n=>h("option",{value:n},n))))),
      bandeau(d.succes,"succes"),
      d.chargement ? t.chargement : d.echec ? [bandeau(d.echec,"erreur"),d.info?.script && bloc(d.info.script)] : [
        d.session.lectureSeule && bandeau(t.lectureSeule),
        !d.info.foreignKeys && bandeau(t.inactives),
        h("div",{class:"ct-ligne"},onglet("grille",t.grille),onglet("sql","SQL"),
          bouton(t.verifier,()=>valider(d)),
          h("button",{class:"btn btn-principal",type:"button",disabled:!possible(d),onClick:()=>appliquer(d)},
            d.occupe ? t.application : d.table ? t.appliquer : t.creer),
          v && h("span",{class:"texte-succes",role:"status"},t.valide)),
        d.verrou && bandeau(d.erreur ? t.verrou : t.lecture),
        bandeau(d.erreur,"erreur"),
        d.onglet==="grille" ? grille(d) : h("div",{class:"ct-editeur"},d.editeur.rendre(d.occupe,t.sql)),
        d.onglet==="grille" && [h("strong",null,t.sql),bloc(d.editeur.texte())],
        bandeau(pertes(d),"erreur"),
        v?.motif && bandeau(t.reconstruction+" "+v.motif),
        d.plan && [d.plan.avertissements.map(a=>bandeau(a)),
          bandeau(d.plan.copie.possible ? t.dossier+" "+d.plan.copie.dossier : t.copieImpossible)],
        d.table && v && [h("strong",null,t.plan),apercu(d) ? bloc(apercu(d)) : !v.motif && t.aucun]
      ]);
  }
  function ordinaire(c) {
    const o=c.objet;
    if (!c.session || c.colonne || o?.type!=="table" || o.virtuelle || o.systeme || o.auxiliaire || /^sqlite_/i.test(o.nom)) return false;
    // Le socle courant distingue ces tables dans les compléments de l’explorateur.
    const infos=c.complements || (typeof complements!=="undefined" ? complements : null);
    if (typeof complements!=="undefined" && (!infos || infos.erreur)) return false;
    return !infos?.virtuelles?.some(v=>v.nom===o.nom || v.auxiliaires?.includes(o.nom));
  }
  PSModules.enregistrer("concepteur-table",{
    menuContextuel:[
      {libelle:t.nouvelle,groupe:20,ordre:10,icone:"table",visible:c=>!!c.session && !c.colonne &&
        (!c.objet || c.objet.type==="tables" || (c.objet.type==="dossier" && c.objet.nom==="tables")),
        desactive:c=>!c.disponible(),executer:c=>ouvrir(c,null)},
      {libelle:t.modifier,groupe:20,ordre:30,icone:"table",visible:ordinaire,
        desactive:c=>!c.disponible(),executer:c=>ouvrir(c,c.objet.nom)}
    ],
    onglets:{table:{titre:t.creation,icone:"table",rendre,
      etat:d=>({modifie:!!d.modifie,avertir:!!(d.modifie || d.occupe),execution:d.occupe ? t.application : undefined}),
      avantFermeture:d=>!d.occupe && (!d.modifie || window.confirm(t.abandon)),
      liberer:d=>{ d.ferme=true; clearTimeout(d.delai); }}},
    outils:{sqlTable}
  });
}
