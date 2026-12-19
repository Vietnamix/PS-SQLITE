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
    let lignes=[],etats=[""],dernierDebut=0,derniereFin=0;
    function indexer() {
      const suite=texte.split("\n");
      let i=0;
      while (i<suite.length && suite[i]===lignes[i]) i++;
      etats.length=Math.min(etats.length,i+1);
      lignes=suite;
      zone?.parentNode?.parentNode?.style.setProperty("--chiffres",Math.max(3,String(lignes.length).length));
    }
    indexer();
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
        etats[i+1]=analyser(lignes[i],etats[i],(classe,texte)=>{
          const jeton=document.createElement("span");
          jeton.className="sql-"+classe;
          jeton.textContent=texte;
          ligne.append(jeton);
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
      texte=valeur.replace(/\r\n?/g,"\n");
      if (zone && zone.value!==texte) zone.value=texte;
      indexer();
      peindre();
      suivre();
    }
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
      tabuler(e);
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
            onSelect:suivre,onSelectionChange:suivre,onKeyUp:suivre,onPointerUp:suivre,onKeyDown:touche}))),
      propositions:()=>propositions,fermerPropositions
    };
  }
  return {creerEditeur,completer,jetons,extrait,proposer};
})();
const creerEditeur=EditeurSQL.creerEditeur;
