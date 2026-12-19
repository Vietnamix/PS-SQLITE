"use strict";
const EditeurSQL=(()=>{
  const {h}=preact;
  const mots=new Set(("ABORT ACTION ADD AFTER ALL ALTER ANALYZE AND AS ASC ATTACH AUTOINCREMENT BEFORE BEGIN BETWEEN BY CASCADE CASE CAST CHECK COLLATE COLUMN COMMIT CONFLICT CONSTRAINT CREATE CROSS CURRENT CURRENT_DATE CURRENT_TIME CURRENT_TIMESTAMP DATABASE DEFAULT DEFERRABLE DEFERRED DELETE DESC DETACH DISTINCT DO DROP EACH ELSE END ESCAPE EXCEPT EXCLUDE EXCLUSIVE EXISTS EXPLAIN FAIL FILTER FIRST FOLLOWING FOR FOREIGN FROM FULL GENERATED GLOB GROUP GROUPS HAVING IF IGNORE IMMEDIATE IN INDEX INDEXED INITIALLY INNER INSERT INSTEAD INTERSECT INTO IS ISNULL JOIN KEY LAST LEFT LIKE LIMIT MATCH MATERIALIZED NATURAL NO NOT NOTHING NOTNULL NULL NULLS OF OFFSET ON OR ORDER OTHERS OUTER OVER PARTITION PLAN PRAGMA PRECEDING PRIMARY QUERY RAISE RANGE RECURSIVE REFERENCES REGEXP REINDEX RELEASE RENAME REPLACE RESTRICT RETURNING RIGHT ROLLBACK ROW ROWS SAVEPOINT SELECT SET TABLE TEMP TEMPORARY THEN TIES TO TRANSACTION TRIGGER UNBOUNDED UNION UNIQUE UPDATE USING VACUUM VALUES VIEW VIRTUAL WHEN WHERE WINDOW WITH WITHOUT TRUE FALSE").split(" "));
  const fonctions=new Set(("ABS AVG CHANGES CHAR COALESCE COUNT DATE DATETIME DENSE_RANK FIRST_VALUE FORMAT GLOB GROUP_CONCAT HEX IFNULL IIF INSTR JULIANDAY LAG LAST_INSERT_ROWID LAST_VALUE LEAD LENGTH LIKE LIKELIHOOD LIKELY LOWER LTRIM MAX MIN NTH_VALUE NTILE NULLIF PERCENT_RANK PRINTF QUOTE RANDOM RANDOMBLOB RANK REPLACE ROUND ROW_NUMBER RTRIM SIGN SQLITE_SOURCE_ID SQLITE_VERSION STRFTIME SUBSTR SUBSTRING SUM TIME TOTAL TOTAL_CHANGES TRIM TYPEOF UNICODE UNIXEPOCH UNLIKELY UPPER ZEROBLOB").split(" "));
  function completer(noms=[]) {
    for (const nom of noms) fonctions.add(nom.toUpperCase());
  }

  // Un état suffit pour reprendre une chaîne, un nom cité ou un commentaire multiligne.
  function analyser(ligne,etat="",emettre) {
    const motif=/\s+|--|\/\*|[xX]'|['"\x60\[]|0[xX][\da-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?|[a-zA-Z_$\u0080-\uffff][\w$\u0080-\uffff]*|./gy;
    let i=0;
    while (i<ligne.length) {
      const debut=i;
      let classe="";
      if (!etat) {
        motif.lastIndex=i;
        const brut=motif.exec(ligne)[0];
        i=motif.lastIndex;
        if (brut==="--") { classe="commentaire"; i=ligne.length; }
        else if (brut==="/*") etat="*/";
        else if (/^([xX]?'|"|\x60|\[)$/.test(brut)) etat=brut==="["?"]":brut.at(-1);
        else if (/^[\d.]/.test(brut) && brut!==".") classe="nombre";
        else if (/^[\w$\u0080-\uffff]/.test(brut)) {
          const nom=brut.toUpperCase();
          classe=fonctions.has(nom) && /^\s*\(/.test(ligne.slice(i)) ? "fonction" :
            mots.has(nom) ? "mot" : "identifiant";
        } else if (!/^\s/.test(brut)) classe="operateur";
      }
      if (etat) {
        classe=etat==="*/"?"commentaire":etat==="'"?"chaine":"identifiant";
        while (true) {
          const p=ligne.indexOf(etat,i);
          if (p<0) { i=ligne.length; break; }
          i=p+etat.length;
          if (etat!=="]" && ligne[i]===etat) { i++; continue; }
          etat="";
          break;
        }
      }
      emettre?.(classe,ligne.slice(debut,i));
    }
    return etat;
  }
  function jetons(ligne,etat="") {
    const liste=[];
    analyser(ligne,etat,(classe,texte)=>liste.push({classe,texte}));
    return liste;
  }
  // ---------------------------------------------------------------- Autocomplétion
  let compteurListes=0;
  const caractereNom=/[\w$\u0080-\uffff]/;
  const sansAccent=s=>String(s).normalize("NFD").replace(/[\u0300-\u036f]/g,"").toLowerCase();
  const nomNu=t=>/^["`]/.test(t) ? t.slice(1,-1).replaceAll(t[0]+t[0],t[0]) : /^\[/.test(t) ? t.slice(1,-1) : t;
  const citerNom=n=>/^[A-Za-z_][A-Za-z0-9_]*$/.test(n) && !mots.has(n.toUpperCase()) ? n : '"'+n.replaceAll('"','""')+'"';
  // Mots qui ouvrent une clause : ils terminent une liste de tables.
  const clauses=new Set("SELECT FROM WHERE GROUP ORDER HAVING LIMIT OFFSET ON USING SET VALUES UNION EXCEPT INTERSECT WINDOW RETURNING JOIN INNER LEFT RIGHT FULL CROSS NATURAL OUTER".split(" "));
  const avantTable=new Set(["FROM","JOIN","INTO","UPDATE","TABLE"]);
  // Jetons significatifs du texte, avec leur position absolue.
  function decouper(texte) {
    const liste=[];
    let etat="",decalage=0;
    for (const ligne of texte.split("\n")) {
      let p=decalage;
      etat=analyser(ligne,etat,(classe,t)=>{
        if (classe!=="" && classe!=="commentaire") liste.push({classe,texte:t,debut:p,fin:p+t.length});
        p+=t.length;
      });
      decalage+=ligne.length+1;
    }
    return liste;
  }
  // Propose des noms et des mots pour le curseur, d'après le catalogue des tables et des vues.
  // Retourne null dans une chaîne, un nom cité ou un commentaire.
  function proposer(texte,position,catalogue=[],manuel=false) {
    const lignes=texte.slice(0,position).split("\n");
    let etat="",dernier=null;
    for (const ligne of lignes) { dernier=null; etat=analyser(ligne,etat,(classe,t)=>{ if (classe || t.trim()) dernier={classe,t}; }); }
    if (etat || (dernier?.classe==="commentaire" && dernier.t.startsWith("--"))) return null;
    let debut=position;
    while (debut>0 && caractereNom.test(texte[debut-1])) debut--;
    if (debut<position && /\d/.test(texte[debut]) && !/[A-Za-z_]/.test(texte.slice(debut,position))) return null;
    const prefixe=texte.slice(debut,position);
    const jetons=decouper(texte);
    // Instruction courante : entre les points-virgules qui entourent le curseur.
    let haut=0,bas=texte.length;
    for (const j of jetons) {
      if (j.texte!==";") continue;
      if (j.fin<=debut) haut=j.fin; else if (j.debut>=position) { bas=j.debut; break; }
    }
    const instruction=jetons.filter(j=>j.debut>=haut && j.fin<=bas && (j.fin<=debut || j.debut>=position));
    const objets=new Map(), noms=new Map();
    for (const o of catalogue||[]) noms.set(sansAccent(o.nom),o);
    // Tables citées par FROM, JOIN, UPDATE ou INTO, avec leurs alias.
    for (let i=0;i<instruction.length;i++) {
      const m=instruction[i].texte.toUpperCase();
      if (!avantTable.has(m)) continue;
      let k=i+1;
      while (k<instruction.length) {
        let j=instruction[k];
        if (instruction[k+1]?.texte==="." && instruction[k+2]) { k+=2; j=instruction[k]; }
        if (j.classe!=="identifiant") break;
        const o=noms.get(sansAccent(nomNu(j.texte)));
        k++;
        if (instruction[k]?.texte.toUpperCase()==="AS") k++;
        const alias=instruction[k]?.classe==="identifiant" && !clauses.has(instruction[k].texte.toUpperCase()) ? instruction[k++] : null;
        if (o) {
          objets.set(sansAccent(o.nom),o);
          if (alias) objets.set(sansAccent(nomNu(alias.texte)),o);
        }
        if (m!=="FROM" || instruction[k]?.texte!==",") break;
        k++;
      }
    }
    const precedents=instruction.filter(j=>j.fin<=debut);
    const precedent=precedents.at(-1);
    let qualifiant=null;
    if (precedent?.texte==="." && precedent.fin===debut) {
      const q=precedents.at(-2);
      if (!q || q.classe!=="identifiant") return null;
      qualifiant=sansAccent(nomNu(q.texte));
    }
    const elements=[];
    const ajouter=(libelle,insertion,genre,detail="",rang=0)=>elements.push({libelle,insertion,genre,detail,rang});
    const colonnes=o=>(o.colonnes||[]).forEach(c=>ajouter(c.nom,citerNom(c.nom),"colonne",[c.type,o.nom].filter(Boolean).join(" · "),0));
    if (qualifiant) {
      const o=objets.get(qualifiant) || noms.get(qualifiant);
      if (o) colonnes(o);
      else if (qualifiant==="main") for (const x of catalogue||[]) ajouter(x.nom,citerNom(x.nom),x.type==="view"?"vue":"table","",1);
      else return null;
    } else {
      const derniereClause=[...precedents].reverse().find(j=>clauses.has(j.texte.toUpperCase()) || avantTable.has(j.texte.toUpperCase()));
      const versTable=precedent && (avantTable.has(precedent.texte.toUpperCase()) ||
        (precedent.texte==="," && derniereClause?.texte.toUpperCase()==="FROM"));
      if (versTable) for (const x of catalogue||[]) ajouter(x.nom,citerNom(x.nom),x.type==="view"?"vue":"table","",0);
      else {
        const vus=new Set();
        for (const o of objets.values()) { if (vus.has(o)) continue; vus.add(o); colonnes(o); }
        for (const [cle,o] of objets) if (cle!==sansAccent(o.nom)) ajouter(cle,cle,"alias",o.nom,1);
        for (const x of catalogue||[]) ajouter(x.nom,citerNom(x.nom),x.type==="view"?"vue":"table","",2);
        if (prefixe || manuel) {
          for (const mot of mots) ajouter(mot,mot,"mot","",3);
          for (const f of fonctions) ajouter(f,f+"(","fonction","",4);
        }
      }
    }
    const cle=sansAccent(prefixe);
    const vus=new Set();
    const retenus=elements.filter(e=>{
      const k=e.genre+"\n"+e.libelle;
      if (vus.has(k) || !sansAccent(e.libelle).startsWith(cle)) return false;
      vus.add(k);
      return true;
    }).sort((a,b)=>a.rang-b.rang || a.libelle.localeCompare(b.libelle,"fr",{sensitivity:"base"})).slice(0,100);
    return {debut,fin:position,prefixe,qualifie:!!qualifiant,elements:retenus};
  }

  // ---------------------------------------------------------------- Outils d'édition (fonctions pures)
  const lettreMot="[\\p{L}\\p{N}_$]";
  // Expression de recherche ; une expression invalide est renvoyée comme Error.
  function expression(motif,{casse=false,mot=false,regex=false}={}) {
    if (!motif) return null;
    let source=regex ? motif : motif.replace(/[.*+?^${}()|[\]\\]/g,"\\$&");
    if (mot) source="(?<!"+lettreMot+")(?:"+source+")(?!"+lettreMot+")";
    try { return new RegExp(source,"gu"+(casse?"":"i")); } catch (e) { return e; }
  }
  // Occurrences sans chevauchement, plafonnées ; une correspondance vide est ignorée.
  function occurrences(texte,motif,options={}) {
    const re=expression(motif,options);
    if (re instanceof Error) return {liste:[],erreur:re.message};
    const liste=[];
    if (re) for (const m of texte.matchAll(re)) {
      if (m[0].length) liste.push({debut:m.index,fin:m.index+m[0].length});
      if (liste.length>=100000) break;
    }
    return {liste};
  }
  // Texte de remplacement d'une occurrence : $1, $2… en mode expression régulière.
  function remplacement(extrait,motif,valeur,options={}) {
    if (!options.regex) return valeur;
    const re=expression(motif,{...options,mot:false});
    return re && !(re instanceof Error) ? extrait.replace(new RegExp(re.source,re.flags.replace("g","")),valeur) : valeur;
  }
  function remplacerTout(texte,motif,valeur,options={}) {
    const {liste}=occurrences(texte,motif,options);
    let resultat="",depuis=0;
    for (const o of liste) {
      resultat+=texte.slice(depuis,o.debut)+remplacement(texte.slice(o.debut,o.fin),motif,valeur,options);
      depuis=o.fin;
    }
    return {texte:resultat+texte.slice(depuis),nombre:liste.length};
  }
  // Lignes touchées par la sélection ; une sélection qui finit en début de ligne n'inclut pas celle-ci.
  function plageLignes(texte,debut,fin) {
    const a=texte.lastIndexOf("\n",debut-1)+1;
    const b=fin>debut && texte[fin-1]==="\n" ? fin-1 : fin;
    const z=texte.indexOf("\n",Math.max(a,b));
    return {a,z:z<0?texte.length:z};
  }
  function transformerLignes(texte,debut,fin,transformer) {
    const {a,z}=plageLignes(texte,debut,fin);
    const insertion=transformer(texte.slice(a,z).split("\n")).join("\n");
    return {a,z,insertion,texte:texte.slice(0,a)+insertion+texte.slice(z)};
  }
  // Comme SSMS : « -- » au retrait commun des lignes non vides, retiré avec un éventuel espace.
  function commenter(texte,debut,fin,retirer=false) {
    return transformerLignes(texte,debut,fin,lignes=>{
      if (retirer) return lignes.map(l=>l.replace(/^(\s*)-- ?/,"$1"));
      const pleines=lignes.filter(l=>l.trim());
      if (!pleines.length) return lignes;
      const marge=Math.min(...pleines.map(l=>l.match(/^\s*/)[0].length));
      return lignes.map(l=>l.trim() ? l.slice(0,marge)+"-- "+l.slice(marge) : l);
    });
  }
  const commentees=(texte,debut,fin)=>{
    const {a,z}=plageLignes(texte,debut,fin);
    const pleines=texte.slice(a,z).split("\n").filter(l=>l.trim());
    return pleines.length>0 && pleines.every(l=>/^\s*--/.test(l));
  };
  function indenter(texte,debut,fin,retirer=false) {
    return transformerLignes(texte,debut,fin,lignes=>retirer ?
      lignes.map(l=>l.replace(/^(\t| {1,4})/,"")) : lignes.map(l=>l.length ? "\t"+l : l));
  }
  const positionLigne=(texte,n)=>{
    let p=0;
    for (let i=1;i<n;i++) { const s=texte.indexOf("\n",p); if (s<0) break; p=s+1; }
    return p;
  };
  const outils={expression,occurrences,remplacement,remplacerTout,plageLignes,commenter,commentees,indenter,positionLigne};

  // ---------------------------------------------------------------- Instructions destructrices
  // Découpe comme sqlite3_complete : un point-virgule hors chaîne et hors commentaire termine
  // l'instruction, sauf dans un CREATE TRIGGER, que seul « END ; » termine.
  function instructions(texte) {
    const liste=[];
    let jetonsInstruction=[];
    const declencheur=j=>j[0]?.texte.toUpperCase()==="CREATE" &&
      (j[1]?.texte.toUpperCase()==="TRIGGER" || (/^TEMP(ORARY)?$/i.test(j[1]?.texte||"") && j[2]?.texte.toUpperCase()==="TRIGGER"));
    const clore=fin=>{
      if (jetonsInstruction.length) liste.push({debut:jetonsInstruction[0].debut,fin,jetons:jetonsInstruction});
      jetonsInstruction=[];
    };
    for (const j of decouper(texte)) {
      if (j.texte===";" && !(declencheur(jetonsInstruction) && jetonsInstruction.at(-1)?.texte.toUpperCase()!=="END")) clore(j.fin);
      else if (j.texte!==";" || jetonsInstruction.length) jetonsInstruction.push(j);
    }
    clore(jetonsInstruction.at(-1)?.fin);
    return liste;
  }
  const verbes=new Set(["SELECT","INSERT","REPLACE","UPDATE","DELETE","VALUES"]);
  // Motif de confirmation d'une instruction, ou null.
  function risque(jetons) {
    const u=jetons.map(j=>j.classe==="chaine" ? "" : j.texte.toUpperCase());
    if (u[0]==="EXPLAIN") return null;
    let k=0;
    // Verbe principal d'un WITH : premier verbe hors des parenthèses des expressions de table.
    if (u[0]==="WITH") {
      for (let p=0,i=1;i<u.length;i++) {
        if (u[i]==="(") p++;
        else if (u[i]===")") p--;
        else if (p===0 && verbes.has(u[i])) { k=i; break; }
      }
    }
    const auNiveau=(mot,depuis)=>{
      for (let p=0,i=depuis;i<u.length;i++) {
        if (u[i]==="(") p++;
        else if (u[i]===")") p--;
        else if (p===0 && u[i]===mot) return true;
      }
      return false;
    };
    if (u[k]==="DELETE" || u[k]==="UPDATE") return auNiveau("WHERE",k+1) ? null : u[k]==="DELETE" ? "delete" : "update";
    if (u[k]==="DROP") return "drop";
    if (u[k]==="ALTER" && u[k+1]==="TABLE" && auNiveau("DROP",k+2)) return "colonne";
    if (u[k]==="VACUUM") return "vacuum";
    return null;
  }
  // Instructions à confirmer parmi celles qu'exécuterait F5 (texte ou sélection) ou Ctrl+Entrée
  // (instruction sous le curseur, choisie comme le fait le serveur).
  function destructives(texte,{debut=0,fin=debut,courante=false}={}) {
    let source=texte,decalage=0,liste;
    if (!courante && fin>debut) { source=texte.slice(debut,fin); decalage=debut; }
    liste=instructions(source);
    if (courante) {
      const n=liste.length;
      const i=liste.findIndex((s,k)=>{
        const f=k===n-1 ? texte.length : s.fin;
        return debut<f || (debut===f && (f===texte.length || /\s/.test(texte[f])));
      });
      liste=i<0 ? [] : [liste[i]];
    }
    const resultat=[];
    for (const s of liste) {
      const motif=risque(s.jetons);
      if (!motif) continue;
      const a=s.debut+decalage, z=s.fin+decalage;
      resultat.push({debut:a,fin:z,motif,ligne:texte.slice(0,a).split("\n").length,
        extrait:texte.slice(a,z).replace(/\s+/g," ").trim().slice(0,90)});
    }
    return {instructions:liste.length,liste:resultat,
      validation:liste.some(s=>/^(COMMIT|END)$/i.test(s.jetons[0].texte))};
  }

  // Pour les courts extraits, conserver la sélection native du texte affiché.
  function extrait(texte,premiere=1) {
    let etat="";
    return h("span",{class:"sql-extrait sql-couleurs"},texte.split(/\r\n?|\n/).map((ligne,i)=>{
      const enfants=[];
      etat=analyser(ligne,etat,(classe,texte)=>enfants.push(h("span",{class:"sql-"+classe},texte)));
      return h("span",{class:"sql-ligne"},h("span",{class:"sql-numero","aria-hidden":true},premiere+i),
        h("span",null,enfants));
    }));
  }
  function creerEditeur(initial="",changer=()=>{},options={}) {
    let zone,miroir,numeros,observateur,texte=initial.replace(/\r\n?/g,"\n");
    let lignes=[],etats=[""],departs=[0],dernierDebut=0,derniereFin=0;
    // Plages surlignées dans le miroir : occurrences, occurrence courante, erreur.
    let trouvees=[],courante=null,erreurMarquee=null;
    const recherche={mode:null,motif:"",valeur:"",casse:false,mot:false,regex:false,erreur:"",info:""};
    let barre=null,accord=0;
    function indexer() {
      const suite=texte.split("\n");
      let i=0;
      while (i<suite.length && suite[i]===lignes[i]) i++;
      etats.length=Math.min(etats.length,i+1);
      lignes=suite;
      departs=new Array(lignes.length);
      for (let k=0,p=0;k<lignes.length;k++) { departs[k]=p; p+=lignes[k].length+1; }
      zone?.parentNode?.parentNode?.style.setProperty("--chiffres",Math.max(3,String(lignes.length).length));
    }
    indexer();
    // Marques qui recoupent [a, z), triées ; recherche dichotomique dans les occurrences.
    function marquesEntre(a,z) {
      const liste=[];
      let g=0,d=trouvees.length;
      while (g<d) { const m=(g+d)>>1; if (trouvees[m].fin<=a) g=m+1; else d=m; }
      for (let k=g;k<trouvees.length && trouvees[k].debut<z;k++) liste.push({...trouvees[k],classe:"sql-occurrence"});
      if (courante && courante.fin>a && courante.debut<z) liste.push({...courante,classe:"sql-trouve"});
      if (erreurMarquee && erreurMarquee.fin>a && erreurMarquee.debut<z) liste.push({...erreurMarquee,classe:"sql-erreur-trait"});
      return liste;
    }
    function peindre() {
      if (!zone || !miroir || !numeros) return;
      const hauteur=parseFloat(getComputedStyle(zone).lineHeight)||21;
      const debut=Math.max(0,Math.min(lignes.length-1,Math.floor(zone.scrollTop/hauteur)-2));
      const fin=Math.min(lignes.length,debut+Math.ceil(zone.clientHeight/hauteur)+5);
      const haut=(debut*hauteur-zone.scrollTop)+"px";
      numeros.style.top=miroir.style.top=haut;
      miroir.style.left=-(zone.scrollLeft||0)+"px";
      numeros.textContent=Array.from({length:fin-debut},(_,i)=>i+debut+1).join("\n");
      const enfants=[];
      for (let i=etats.length-1;i<debut;i++) etats[i+1]=analyser(lignes[i],etats[i]);
      for (let i=debut;i<fin;i++) {
        const ligne=document.createElement("div");
        const origine=departs[i]||0;
        const marques=marquesEntre(origine,origine+lignes[i].length+1);
        let colonne=0;
        etats[i+1]=analyser(lignes[i],etats[i],(classe,texte)=>{
          // Découper le jeton aux limites des marques qui le recoupent.
          const coupes=[0,texte.length];
          for (const m of marques) for (const x of [m.debut-origine-colonne,m.fin-origine-colonne]) if (x>0 && x<texte.length) coupes.push(x);
          coupes.sort((x,y)=>x-y);
          for (let k=0;k+1<coupes.length;k++) {
            if (coupes[k]===coupes[k+1]) continue;
            const p=origine+colonne+coupes[k];
            const jeton=document.createElement("span");
            jeton.className=["sql-"+classe,...marques.filter(m=>m.debut<=p && p<m.fin).map(m=>m.classe)].join(" ");
            jeton.textContent=texte.slice(coupes[k],coupes[k+1]);
            ligne.append(jeton);
          }
          colonne+=texte.length;
        });
        enfants.push(ligne);
      }
      miroir.replaceChildren(...enfants);
    }
    const attacherNumeros=el=>numeros=el, attacherMiroir=el=>miroir=el;
    function attacher(element) {
      observateur?.disconnect();
      zone=element;
      if (!zone) return;
      observateur=new ResizeObserver(peindre);
      observateur.observe(zone);
      peindre();
    }
    const selection=()=>({debut:zone?.selectionStart||0,fin:zone?.selectionEnd||0});
    function suivre() {
      const {debut,fin}=selection();
      if (debut===dernierDebut && fin===derniereFin) return;
      dernierDebut=debut;
      derniereFin=fin;
      options.selection?.({debut,fin});
    }
    function definir(valeur) {
      const ancien=texte;
      texte=valeur.replace(/\r\n?/g,"\n");
      if (zone && zone.value!==texte) zone.value=texte;
      // Un texte modifié rend caduques la position d'erreur et les occurrences.
      if (texte!==ancien) { erreurMarquee=null; if (recherche.mode) { recherche.info=""; actualiserOccurrences(); } }
      indexer();
      peindre();
      suivre();
    }
    // ---------------------------------------------------------------- Modifications du texte
    // Remplace [a, z) en gardant l'annulation native (insertText), puis place la sélection.
    function remplacerPlage(a,z,valeur,selDebut=a,selFin=a+valeur.length) {
      if (!zone || zone.readOnly) return false;
      zone.focus();
      zone.setSelectionRange(a,z);
      insertion=true;
      let fait=false;
      try { fait=!!document.execCommand?.("insertText",false,valeur); } catch (e) { fait=false; } finally { insertion=false; }
      if (!fait) zone.setRangeText(valeur,a,z,"end");
      if (!fait || zone.value!==texte) { definir(zone.value); changer(); }
      zone.setSelectionRange(selDebut,selFin);
      suivre();
      return true;
    }
    function transformer(r) { return remplacerPlage(r.a,r.z,r.insertion,r.a,r.a+r.insertion.length); }
    function basculerCommentaire(retirer) {
      const {debut,fin}=selection();
      transformer(outils.commenter(texte,debut,fin,retirer ?? outils.commentees(texte,debut,fin)));
    }
    function changerCasse(majuscules) {
      const {debut,fin}=selection();
      if (fin<=debut) return;
      const extrait=texte.slice(debut,fin);
      remplacerPlage(debut,fin,majuscules ? extrait.toUpperCase() : extrait.toLowerCase(),debut,fin);
    }
    // L'éditeur marque la position d'une erreur jusqu'à la prochaine modification du texte.
    function marquerErreur(position) {
      if (position==null || position<0 || position>texte.length) { erreurMarquee=null; peindre(); return; }
      let fin=position;
      while (fin<texte.length && caractereNom.test(texte[fin])) fin++;
      if (fin===position) fin=Math.min(texte.length,position+1);
      if (fin===position && position>0) position--;
      erreurMarquee={debut:position,fin};
      peindre();
    }

    // ---------------------------------------------------------------- Rechercher, remplacer, atteindre
    function actualiserOccurrences() {
      const r=outils.occurrences(texte,recherche.motif,recherche);
      trouvees=r.liste;
      recherche.erreur=r.erreur||"";
      if (courante && !trouvees.some(o=>o.debut===courante.debut && o.fin===courante.fin)) courante=null;
      majCompteur();
    }
    function majCompteur() {
      const compteur=barre?.querySelector?.(".sqlr-compteur");
      if (!compteur) return;
      const rang=courante ? trouvees.findIndex(o=>o.debut===courante.debut) : -1;
      compteur.textContent=recherche.erreur ? "Expression invalide" : recherche.info ||
        (!recherche.motif ? "" : !trouvees.length ? "Aucun résultat" :
          (rang>=0 ? (rang+1)+" sur " : "")+trouvees.length.toLocaleString("fr-FR")+(trouvees.length>1?" résultats":" résultat"));
      compteur.title=recherche.erreur;
      compteur.classList.toggle("sqlr-vide",!!recherche.motif && !trouvees.length);
    }
    function montrer(o,focaliser) {
      courante=o;
      if (!zone) return;
      zone.setSelectionRange(o.debut,o.fin);
      const avant=texte.slice(0,o.debut).split("\n");
      const ligne=avant.length-1;
      const hauteur=parseFloat(getComputedStyle(zone).lineHeight)||21;
      if (ligne*hauteur<zone.scrollTop || (ligne+1)*hauteur>zone.scrollTop+zone.clientHeight-hauteur)
        zone.scrollTop=Math.max(0,ligne*hauteur-zone.clientHeight/3);
      // Défilement horizontal : colonne visuelle, tabulations comprises (tab-size 4).
      let colonne=0;
      for (const c of avant[ligne]) colonne=c==="\t" ? colonne+4-colonne%4 : colonne+1;
      const x=colonne*largeurCaractere(), l=(o.fin-o.debut)*largeurCaractere();
      if (x<zone.scrollLeft || x+l>zone.scrollLeft+zone.clientWidth-24) zone.scrollLeft=Math.max(0,x-zone.clientWidth/3);
      if (focaliser) zone.focus();
      peindre();
      suivre();
      majCompteur();
    }
    // Occurrence suivante (sens 1) ou précédente (-1), en reprenant au début ou à la fin.
    function chercher(sens=1,depuis) {
      recherche.info="";
      actualiserOccurrences();
      if (!trouvees.length) { courante=null; peindre(); return false; }
      const p=depuis ?? (courante ? (sens>0 ? courante.fin : courante.debut) : zone?.selectionStart||0);
      // Après la dernière occurrence, reprendre au début (et inversement).
      const o=(sens>0 ? trouvees.find(x=>x.debut>=p) : trouvees.findLast(x=>x.fin<=p)) ?? (sens>0 ? trouvees[0] : trouvees.at(-1));
      montrer(o,false);
      return true;
    }
    function remplacerCourante() {
      if (!zone || zone.readOnly) return;
      actualiserOccurrences();
      const o=courante && trouvees.find(x=>x.debut===courante.debut && x.fin===courante.fin);
      if (!o) { chercher(1); return; }
      const valeur=outils.remplacement(texte.slice(o.debut,o.fin),recherche.motif,recherche.valeur,recherche);
      remplacerPlage(o.debut,o.fin,valeur);
      courante=null;
      chercher(1,o.debut+valeur.length);
      barre?.querySelector?.(".sqlr-remplacement")?.focus();
    }
    function remplacerToutes() {
      if (!zone || zone.readOnly || !recherche.motif) return;
      const r=outils.remplacerTout(texte,recherche.motif,recherche.valeur,recherche);
      // Une seule étape d'annulation pour tout le texte ; la vue garde sa position.
      const haut=zone.scrollTop, gauche=zone.scrollLeft, curseur=Math.min(zone.selectionStart,r.texte.length);
      if (r.nombre) { remplacerPlage(0,texte.length,r.texte,curseur,curseur); zone.scrollTop=haut; zone.scrollLeft=gauche; }
      barre?.querySelector?.(".sqlr-remplacement")?.focus();
      courante=null;
      actualiserOccurrences();
      recherche.info=r.nombre ? r.nombre.toLocaleString("fr-FR")+(r.nombre>1?" remplacements":" remplacement") : "Aucun résultat";
      majCompteur();
      peindre();
    }
    function atteindre(n) {
      if (!Number.isFinite(n)) return;
      const ligne=Math.max(1,Math.min(lignes.length,Math.trunc(n)));
      fermerBarre();
      const p=departs[ligne-1]||0;
      zone.focus();
      zone.setSelectionRange(p,p);
      const hauteur=parseFloat(getComputedStyle(zone).lineHeight)||21;
      zone.scrollTop=Math.max(0,(ligne-1)*hauteur-zone.clientHeight/3);
      peindre();
      suivre();
    }
    function fermerBarre() {
      recherche.mode=null;
      trouvees=[];
      courante=null;
      construireBarre();
      peindre();
      zone?.focus();
    }
    function ouvrirBarre(mode) {
      if (mode==="remplacer" && zone?.readOnly) mode="rechercher";
      const {debut,fin}=selection();
      // Le texte choisi devient le motif seulement si l'appel vient de l'éditeur (pas de la barre).
      const choisi=document.activeElement===zone ? texte.slice(debut,fin) : "";
      if (mode!=="ligne" && choisi && !choisi.includes("\n")) { recherche.motif=choisi; if (recherche.regex) recherche.regex=false; }
      recherche.mode=mode;
      recherche.info="";
      construireBarre();
      if (mode!=="ligne") { actualiserOccurrences(); courante=choisi && trouvees.find(o=>o.debut===debut && o.fin===fin) || null; peindre(); majCompteur(); }
    }
    // Barre construite hors de Preact, dans un conteneur sans enfants virtuels (comme le miroir).
    function construireBarre(focaliser=true) {
      if (!barre) return;
      if (!recherche.mode) { barre.hidden=true; barre.replaceChildren(); return; }
      barre.hidden=false;
      const el=(tag,props={},...enfants)=>{
        const e=document.createElement(tag);
        for (const [k,v] of Object.entries(props)) if (k.startsWith("aria-") || k==="role") e.setAttribute(k,v); else e[k]=v;
        e.append(...enfants);
        return e;
      };
      const bouton=(texte,titre,action,classe="")=>{
        const b=el("button",{type:"button",className:"sqlr-bouton "+classe,title:titre,"aria-label":titre},texte);
        b.onmousedown=e=>e.preventDefault();
        b.onclick=action;
        return b;
      };
      const echap=e=>{ if (e.key==="Escape") { e.preventDefault(); e.stopPropagation(); fermerBarre(); return true; } return false; };
      if (recherche.mode==="ligne") {
        const {debut}=selection();
        const champ=el("input",{type:"number",className:"saisie sqlr-ligne",min:1,max:lignes.length,
          value:String(texte.slice(0,debut).split("\n").length),"aria-label":"Numéro de ligne, de 1 à "+lignes.length});
        champ.onkeydown=e=>{ if (echap(e)) return; if (e.key==="Enter") { e.preventDefault(); e.stopPropagation(); atteindre(Number(champ.value)); } };
        barre.replaceChildren(el("div",{className:"sqlr-rangee"},
          el("label",{className:"sqlr-libelle"},"Atteindre la ligne (1 à "+lignes.length.toLocaleString("fr-FR")+")",champ),
          bouton("Aller","Aller à la ligne (Entrée)",()=>atteindre(Number(champ.value))),bouton("×","Fermer (Échap)",fermerBarre,"sqlr-fermer")));
        if (focaliser) { champ.focus(); champ.select(); }
        return;
      }
      const motif=el("input",{type:"text",className:"saisie sqlr-motif",value:recherche.motif,placeholder:"Rechercher",
        spellcheck:false,"aria-label":"Rechercher"});
      motif.oninput=()=>{ recherche.motif=motif.value; courante=null; chercher(1,zone?.selectionStart||0); };
      motif.onkeydown=e=>{
        if (echap(e)) return;
        if (e.key==="Enter") { e.preventDefault(); e.stopPropagation(); chercher(e.shiftKey?-1:1); }
        else if (e.key==="F3") { e.preventDefault(); e.stopPropagation(); chercher(e.shiftKey?-1:1); }
      };
      const option=(cle,texte,titre)=>{
        const c=el("input",{type:"checkbox",checked:!!recherche[cle]});
        c.onchange=()=>{ recherche[cle]=c.checked; courante=null; chercher(1,zone?.selectionStart||0); motif.focus(); };
        return el("label",{className:"sqlr-option",title:titre},c,texte);
      };
      const ligneRecherche=el("div",{className:"sqlr-rangee"},motif,
        option("casse","Aa","Respecter la casse"),option("mot","Mot","Mot entier"),option("regex",".*","Expression régulière"),
        el("span",{className:"sqlr-compteur",role:"status"}),
        bouton("↑","Précédent (Maj+Entrée, Maj+F3)",()=>chercher(-1)),bouton("↓","Suivant (Entrée, F3)",()=>chercher(1)),
        bouton("×","Fermer (Échap)",fermerBarre,"sqlr-fermer"));
      const rangees=[ligneRecherche];
      if (recherche.mode==="remplacer") {
        const valeur=el("input",{type:"text",className:"saisie sqlr-remplacement",value:recherche.valeur,placeholder:"Remplacer par",
          spellcheck:false,"aria-label":"Remplacer par"});
        valeur.oninput=()=>{ recherche.valeur=valeur.value; };
        valeur.onkeydown=e=>{ if (echap(e)) return; if (e.key==="Enter") { e.preventDefault(); e.stopPropagation(); remplacerCourante(); } };
        rangees.push(el("div",{className:"sqlr-rangee"},valeur,
          bouton("Remplacer","Remplacer l'occurrence courante (Entrée)",remplacerCourante),
          bouton("Tout remplacer","Remplacer toutes les occurrences",remplacerToutes)));
      }
      barre.replaceChildren(...rangees);
      majCompteur();
      if (focaliser) { motif.focus(); motif.select(); }
    }
    const attacherBarre=el=>{
      barre=el;
      if (!barre) return;
      // Raccourcis valables aussi quand le focus est dans la barre.
      barre.onkeydown=e=>{
        const t=(e.key||"").toLowerCase();
        if (!e.ctrlKey || e.altKey || e.shiftKey || !["f","h","g"].includes(t)) return;
        e.preventDefault(); e.stopPropagation();
        ouvrirBarre(t==="f" ? "rechercher" : t==="h" ? "remplacer" : "ligne");
      };
      // Remontage (changement d'onglet) : rendre la barre sans prendre le focus.
      construireBarre(false);
    };

    // Liste de propositions : hors de l'arbre Preact, en position fixe pour déborder de l'éditeur.
    const catalogue=options.catalogue;
    const identifiantListe="sql-propositions-"+(++compteurListes);
    let liste=null,propositions=null,insertion=false,largeur=0;
    const genres={colonne:"col",table:"tab",vue:"vue",alias:"alias",mot:"mot",fonction:"fn"};
    function largeurCaractere() {
      if (largeur) return largeur;
      try {
        const c=document.createElement("canvas").getContext?.("2d");
        // Le raccourci font calculé peut être vide (font-variant-ligatures) : le recomposer.
        const s=c && zone ? getComputedStyle(zone) : null;
        if (s) { c.font=s.fontStyle+" "+s.fontWeight+" "+s.fontSize+" "+s.fontFamily; largeur=c.measureText("MMMMMMMMMM").width/10; }
      } catch (e) { largeur=0; }
      return largeur || 8.4;
    }
    function fermerPropositions() {
      propositions=null;
      if (liste) { liste.remove(); liste=null; }
      if (zone && catalogue) {
        zone.setAttribute("aria-expanded","false");
        zone.removeAttribute("aria-activedescendant");
        zone.removeAttribute("aria-controls");
      }
    }
    function placer() {
      const r=zone.getBoundingClientRect?.();
      if (!liste || !r || r.top==null) return;
      const s=getComputedStyle(zone), hauteur=parseFloat(s.lineHeight)||21;
      const avant=texte.slice(0,propositions.debut).split("\n");
      let colonne=0;
      for (const c of avant.at(-1)) colonne=c==="\t" ? colonne+4-colonne%4 : colonne+1;
      const x=r.left+(parseFloat(s.paddingLeft)||12)+colonne*largeurCaractere()-(zone.scrollLeft||0);
      const bas=r.top+(parseFloat(s.paddingTop)||10)+avant.length*hauteur-(zone.scrollTop||0);
      const haut=Math.min(liste.scrollHeight||240,240);
      liste.style.left=Math.max(4,Math.min(x,innerWidth-(liste.offsetWidth||260)-4))+"px";
      liste.style.top=(bas+haut>innerHeight-4 && bas-hauteur-haut>4 ? bas-hauteur-haut : bas)+"px";
    }
    function dessinerPropositions() {
      if (!liste) {
        liste=document.createElement("ul");
        liste.className="sql-couleurs sql-propositions";
        liste.id=identifiantListe;
        liste.setAttribute("role","listbox");
        liste.setAttribute("aria-label","Propositions");
        // Garder le focus dans l'éditeur pendant un clic dans la liste.
        liste.onmousedown=e=>e.preventDefault();
        document.body.appendChild(liste);
      }
      liste.replaceChildren(...propositions.elements.map((e,i)=>{
        const li=document.createElement("li");
        li.id=identifiantListe+"-"+i;
        li.setAttribute("role","option");
        li.setAttribute("aria-selected",String(i===propositions.actif));
        if (i===propositions.actif) li.className="actif";
        const genre=document.createElement("span");
        genre.className="sqlp-genre sqlp-"+e.genre;
        genre.textContent=genres[e.genre]||e.genre;
        const nom=document.createElement("span");
        nom.className="sqlp-nom";
        nom.textContent=e.libelle;
        li.append(genre,nom);
        if (e.detail) {
          const detail=document.createElement("span");
          detail.className="sqlp-detail";
          detail.textContent=e.detail;
          li.append(detail);
        }
        li.onclick=()=>{ propositions.actif=i; accepter(); };
        return li;
      }));
      zone.setAttribute("aria-expanded","true");
      zone.setAttribute("aria-controls",identifiantListe);
      zone.setAttribute("aria-activedescendant",identifiantListe+"-"+propositions.actif);
      placer();
      liste.children[propositions.actif]?.scrollIntoView?.({block:"nearest"});
    }
    function ouvrirPropositions(manuel) {
      if (!catalogue || !zone || zone.readOnly || zone.selectionStart!==zone.selectionEnd) return fermerPropositions();
      const p=proposer(texte,zone.selectionStart,catalogue()||[],manuel || !!propositions?.manuel);
      if (!p || !p.elements.length) return fermerPropositions();
      // Ouverture automatique après un point ou dès deux caractères ; Ctrl+Espace ouvre toujours.
      if (!manuel && !propositions && !p.qualifie && p.prefixe.length<2) return fermerPropositions();
      if (!manuel && propositions && !propositions.manuel && !p.qualifie && !p.prefixe) return fermerPropositions();
      if (!manuel && p.elements.length===1 && p.elements[0].libelle===p.prefixe) return fermerPropositions();
      p.manuel=manuel || !!propositions?.manuel;
      p.actif=0;
      propositions=p;
      dessinerPropositions();
    }
    function accepter() {
      const p=propositions, e=p?.elements[p.actif];
      fermerPropositions();
      if (!e) return;
      zone.focus();
      zone.setSelectionRange(p.debut,p.fin);
      insertion=true;
      let fait=false;
      try { fait=!!document.execCommand?.("insertText",false,e.insertion); } finally { insertion=false; }
      if (!fait || zone.value!==texte) {
        if (!fait) zone.setRangeText(e.insertion,p.debut,p.fin,"end");
        definir(zone.value);
        changer();
      }
    }
    function suggerer(e) {
      if (!catalogue || insertion) return;
      const type=e.inputType||"";
      if (type==="insertText" && e.data?.length===1 && /[\w$\u0080-\uffff.]/.test(e.data)) return ouvrirPropositions(false);
      if (type.startsWith("delete") && propositions) return ouvrirPropositions(false);
      fermerPropositions();
    }
    function touche(e) {
      if (propositions && !e.isComposing) {
        const n=propositions.elements.length;
        const aller=i=>{ e.preventDefault(); e.stopPropagation(); propositions.actif=Math.max(0,Math.min(n-1,i)); dessinerPropositions(); };
        if (e.key==="ArrowDown") return aller(propositions.actif+1<n ? propositions.actif+1 : 0);
        if (e.key==="ArrowUp") return aller(propositions.actif>0 ? propositions.actif-1 : n-1);
        if (e.key==="PageDown") return aller(propositions.actif+8);
        if (e.key==="PageUp") return aller(propositions.actif-8);
        if ((e.key==="Enter" || e.key==="Tab") && !e.shiftKey && !e.ctrlKey && !e.altKey) {
          e.preventDefault(); e.stopPropagation();
          return accepter();
        }
        if (e.key==="Escape") { e.preventDefault(); e.stopPropagation(); return fermerPropositions(); }
        if (["ArrowLeft","ArrowRight","Home","End"].includes(e.key)) fermerPropositions();
      }
      if (catalogue && e.ctrlKey && !e.altKey && !e.shiftKey && (e.key===" " || e.code==="Space")) {
        e.preventDefault(); e.stopPropagation();
        return ouvrirPropositions(true);
      }
      if (raccourci(e)) { e.preventDefault(); e.stopPropagation(); return; }
      tabuler(e);
    }
    // Raccourcis de SSMS : Ctrl+F, Ctrl+H, Ctrl+G, F3 ; Ctrl+K puis Ctrl+C ou Ctrl+U ; Ctrl+Maj+U ou L.
    function raccourci(e) {
      if (e.isComposing) return false;
      const touche=(e.key||"").toLowerCase(), ctrl=e.ctrlKey && !e.altKey && !e.metaKey;
      const enAccord=accord && Date.now()-accord<2000;
      accord=0;
      if (enAccord && ctrl && !e.shiftKey && (touche==="c" || touche==="u")) {
        if (!zone.readOnly) basculerCommentaire(touche==="u");
        return true;
      }
      if (ctrl && !e.shiftKey && touche==="k") { accord=Date.now(); return true; }
      // Ctrl+/ ; Ctrl+: sur un clavier AZERTY, où / demande la touche Maj.
      if (ctrl && !e.shiftKey && (touche==="/" || touche===":" || e.code==="Slash" || e.code==="NumpadDivide")) { if (!zone.readOnly) basculerCommentaire(); return true; }
      if (ctrl && !e.shiftKey && touche==="f") { ouvrirBarre("rechercher"); return true; }
      if (ctrl && !e.shiftKey && touche==="h") { ouvrirBarre("remplacer"); return true; }
      if (ctrl && !e.shiftKey && touche==="g") { ouvrirBarre("ligne"); return true; }
      if (e.key==="F3" && !e.ctrlKey && !e.altKey) {
        if (recherche.motif) chercher(e.shiftKey?-1:1); else ouvrirBarre("rechercher");
        return true;
      }
      if (ctrl && e.shiftKey && (touche==="u" || touche==="l")) { if (!zone.readOnly) changerCasse(touche==="u"); return true; }
      if (e.key==="Escape" && recherche.mode && !propositions) { fermerBarre(); return true; }
      // Tab et Maj+Tab sur plusieurs lignes : retrait ; sinon Maj+Tab quitte la zone.
      if (e.key==="Tab" && !e.ctrlKey && !e.altKey && !zone.readOnly) {
        const {debut,fin}=selection();
        if (fin>debut && texte.slice(debut,fin).includes("\n")) { transformer(outils.indenter(texte,debut,fin,e.shiftKey)); return true; }
      }
      return false;
    }
    function tabuler(e) {
      if (zone.readOnly || e.key!=="Tab" || e.shiftKey || e.ctrlKey || e.altKey || e.isComposing) return;
      e.preventDefault();
      // insertText ajoute la tabulation à l’historique natif du navigateur.
      if (!document.execCommand?.("insertText",false,"\t")) {
        zone.setRangeText("\t",zone.selectionStart,zone.selectionEnd,"end");
        definir(zone.value);
        changer();
      }
    }
    return {
      texte:()=>texte,definir,selection,
      position:()=>zone.selectionDirection==="backward"?zone.selectionStart:zone.selectionEnd,
      aller(position,fin=position) {
        if (!zone) return;
        zone.focus();
        zone.setSelectionRange(position,fin);
        const ligne=texte.slice(0,position).split("\n").length-1;
        zone.scrollTop=Math.max(0,ligne*parseFloat(getComputedStyle(zone).lineHeight)-zone.clientHeight/2);
        peindre();
        suivre();
      },
      rendre:(lecture,libelle=options.libelle||"SQL")=>h("div",{class:"sql-editeur sql-couleurs",style:{"--chiffres":Math.max(3,String(lignes.length).length)}},
        h("div",{class:"sql-gouttiere","aria-hidden":true},h("div",{ref:attacherNumeros})),
        h("div",{class:"sql-texte"},
          h("div",{class:"sql-miroir","aria-hidden":true,ref:attacherMiroir}),
          h("textarea",{ref:attacher,class:"req-sql",value:texte,readOnly:!!lecture,
            wrap:"off",spellcheck:false,"aria-label":libelle,placeholder:options.aide||"",
            ...(catalogue ? {"aria-autocomplete":"list","aria-haspopup":"listbox"} : {}),
            onInput:e=>{ definir(e.currentTarget.value); changer(); suggerer(e); },
            // La saisie fait défiler la zone pour suivre le curseur : la liste suit au lieu de se fermer.
            onScroll:()=>{ peindre(); if (propositions) placer(); },onBlur:fermerPropositions,onPointerDown:fermerPropositions,
            onSelect:suivre,onSelectionChange:suivre,onKeyUp:suivre,onPointerUp:suivre,onKeyDown:touche}),
          // Après la zone de texte, pour rester au-dessus d'elle.
          h("div",{class:"sql-recherche",role:"search",ref:attacherBarre}))),
      propositions:()=>propositions,fermerPropositions,marquerErreur,ouvrirBarre,fermerBarre,
      recherche:()=>({...recherche,occurrences:trouvees.length,courante})
    };
  }
  return {creerEditeur,completer,jetons,extrait,proposer,outils,instructions,destructives};
})();
const creerEditeur=EditeurSQL.creerEditeur;
