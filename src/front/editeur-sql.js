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
            onInput:e=>{ definir(e.currentTarget.value); changer(); },
            onScroll:peindre,onSelect:suivre,onSelectionChange:suivre,onKeyUp:suivre,onPointerUp:suivre,onKeyDown:tabuler})))
    };
  }
  return {creerEditeur,completer,jetons,extrait};
})();
const creerEditeur=EditeurSQL.creerEditeur;
