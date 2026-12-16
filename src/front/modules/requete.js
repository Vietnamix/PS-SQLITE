"use strict";
{
  const t=PSModules.textes("requete");
  const {h}=preact;
  const route="modules/requete/";
  const citer=nom=>'"'+nom.replaceAll('"','""')+'"';
  const nombre=n=>Number(n).toLocaleString("fr-FR");
  const modifie=d=>d.editeur.texte()!==d.initial;
  let numero=0;

  // Toute dépendance à la zone de texte reste dans cet adaptateur.
  function creerEditeur(initial,changer) {
    let zone, texte=initial;
    const attacher=element=>{ zone=element; };
    return {
      texte:()=>texte,
      definir:valeur=>{ texte=valeur; zone.value=valeur; },
      selection:()=>({debut:zone.selectionStart,fin:zone.selectionEnd}),
      position:()=>zone.selectionDirection==="backward" ? zone.selectionStart : zone.selectionEnd,
      aller(position) {
        zone.focus();
        zone.setSelectionRange(position,position);
        const ligne=texte.slice(0,position).split("\n").length-1;
        zone.scrollTop=Math.max(0,ligne*parseFloat(getComputedStyle(zone).lineHeight)-zone.clientHeight/2);
      },
      rendre:lecture=>h("textarea",{ref:attacher,class:"req-sql",value:texte,readOnly:lecture,
        wrap:"off",spellcheck:false,"aria-label":t.editeur,placeholder:t.aide,
        onInput:e=>{ texte=e.currentTarget.value; changer(); }})
    };
  }

  function transaction(d) {
    if (!d.transaction) return "";
    const mode=[null,t.lecture,t.ecriture][d.acces];
    return t.transaction+(mode ? " ("+mode+")" : "");
  }
  function etat(d) {
    return {modifie:modifie(d),transaction:transaction(d),
      avertir:modifie(d)||d.transaction||d.occupe||d.incertain,
      statut:d.incertain?t.incertain:transaction(d)||t.automatique,
      duree:d.bilan?.dureeMs,lignes:d.bilan?.jeux.reduce((n,j)=>n+j.nombre,0)};
  }
  function appel(d,action,options) {
    return d.contexte.api(route+action,{...d.identifiants,...options});
  }
  function actualiserEtat(d,r) {
    d.transaction=r.transaction;
    d.acces=r.acces;
    d.incertain=false;
  }
  async function verifier(d) {
    try { actualiserEtat(d,await appel(d,"etat")); }
    catch (e) { d.incertain=true; d.erreur=e.message; }
    d.actualiser();
  }
  async function arreter(d) {
    try { await appel(d,"interrompre"); }
    catch (e) { d.erreur=e.message; d.actualiser(); }
  }

  async function executer(d,courante=false,commande="") {
    if (d.occupe || (!commande && (!d.contexte.disponible() || d.incertain))) return false;
    const sql=commande || d.editeur.texte();
    const plafond=commande ? 1 : Number(d.plafond);
    if (!Number.isInteger(plafond) || plafond<1 || plafond>100000 || !sql.trim()) {
      d.erreur=sql.trim()?t.horsLimites:t.vide;
      d.actualiser();
      return false;
    }
    const position=commande ? {} : courante ? {debut:d.editeur.position(),courante} : d.editeur.selection();
    d.occupe=true;
    d.erreur="";
    d.bilan=null;
    d.ecoule=0;
    d.commande=!!commande;
    const depart=performance.now();
    const minuterie=setInterval(()=>{
      d.ecoule=performance.now()-depart;
      if (d.chrono) d.chrono.textContent=duree(d);
    },100);
    d.actualiser();
    try {
      const r=await appel(d,"executer",{sql,plafond,...position});
      actualiserEtat(d,r);
      d.bilan=r;
      const echec=r.messages.some(m=>m.erreur);
      d.messages=echec || !r.jeux.length;
      return !echec;
    } catch (e) {
      // La réponse peut avoir été perdue après l’exécution sur le serveur.
      d.erreur=e.message;
      d.incertain=true;
      await verifier(d);
      return false;
    } finally {
      clearInterval(minuterie);
      d.occupe=false;
      d.actualiser();
    }
  }
  const duree=d=>(d.ecoule/1000).toFixed(1).replace(".",",")+" "+t.seconde;
  function clavier(e,d) {
    const courante=e.ctrlKey && e.key==="Enter";
    if (e.altKey || e.shiftKey || !(courante || e.key==="F5" || (e.ctrlKey && e.key.toLowerCase()==="e"))) return false;
    if (!e.repeat) executer(d,courante);
    return true;
  }

  function demander(d) {
    return new Promise(resoudre=>{
      const dialogue=document.createElement("dialog");
      dialogue.className="modale etroite req-fermeture";
      dialogue.setAttribute("aria-label",d.titre);
      const ajouter=(parent,balise,texte,classe)=>{
        const element=document.createElement(balise);
        element.textContent=texte;
        element.className=classe;
        parent.append(element);
        return element;
      };
      ajouter(dialogue,"h2",d.titre,"modale-entete");
      const corps=ajouter(dialogue,"div","","modale-corps");
      if (modifie(d)) ajouter(corps,"p",t.modifie,"");
      if (d.transaction) ajouter(corps,"p",transaction(d)+". "+t.decision,"");
      const pied=ajouter(dialogue,"div","","modale-pied");
      const finir=choix=>{ dialogue.close(); dialogue.remove(); resoudre(choix); };
      dialogue.oncancel=e=>{ e.preventDefault(); finir(null); };
      const choix=(texte,valeur)=>{ ajouter(pied,"button",texte,"btn").onclick=()=>finir(valeur); };
      if (d.transaction) { choix(t.valider,"COMMIT"); choix(t.annuler,"ROLLBACK"); }
      else choix(t.fermer,"");
      choix(t.garder,null);
      document.body.append(dialogue);
      dialogue.showModal();
      pied.lastElementChild.focus();
    });
  }
  async function avantFermeture(d) {
    if (d.occupe) throw Error(d.titre+" · "+t.travail);
    if (d.incertain) await verifier(d);
    if (d.incertain) throw Error(d.titre+" · "+t.incertain);
    if (!modifie(d) && !d.transaction) return true;
    const choix=await demander(d);
    if (choix===null) return false;
    if (!choix) return true;
    return async ()=>{
      if (!await executer(d,false,choix) || d.transaction) throw Error(d.titre+" · "+(d.erreur||t.echec));
    };
  }
  function depart(d) {
    fetch("/api/"+route+"fermer",{method:"POST",keepalive:true,headers:{"Content-Type":"application/json"},
      body:JSON.stringify(d.identifiants)}).catch(()=>{});
  }

  function emplacement(d,m) {
    if (m.position<0) return t.inconnue;
    const lignes=d.editeur.texte().slice(0,m.position).split("\n");
    return t.ligne+" "+lignes.length+", "+t.colonne+" "+(Array.from(lignes.at(-1)).length+1);
  }
  function message(d,m) {
    const fin=new Date(m.fin).toLocaleTimeString("fr-FR");
    const diagnostic=m.erreur && [t.erreur+" "+m.code,t.etendu+" "+m.codeEtendu,m.erreur].join(" · ");
    return h("li",{class:m.erreur?"req-echec":""},
      h("code",null,m.texte),
      h("div",{class:"texte-2"},nombre(m.modifications)+" "+(m.modifications===1?t.affectee:t.affectees),
        " · "+m.dureeMs+" "+T.ms+" · "+t.fin+" "+fin),
      diagnostic && (d.commande ? h("span",null,diagnostic) :
        h("button",{type:"button",onClick:()=>d.editeur.aller(m.position<0?m.debut:m.position)},
          diagnostic+" · "+emplacement(d,m))));
  }
  function resultats(d) {
    const {jeux,messages}=d.bilan;
    const onglet=(texte,actif)=>h("button",{type:"button",class:"onglet-res"+(actif?" actif":""),
      "aria-pressed":actif,onClick:()=>{ d.messages=!d.messages; d.actualiser(); },disabled:actif},texte);
    return [
      h("div",{class:"onglets-res"},onglet(T.resultats,!d.messages),onglet(t.messages,d.messages),
        h("span",{class:"infos"},d.bilan.dureeMs+" "+T.ms)),
      h("div",{class:"req-jeux",hidden:d.messages},jeux.map((j,i)=>
        h("section",{class:"req-jeu",key:i},
          h("div",{class:"req-legende"},t.jeu+" "+(i+1)+" · "+nombre(j.nombre)+" "+(j.nombre===1?T.ligne:T.lignes),
            j.plafondAtteint && h("strong",null,T.plafond)),
          h(d.contexte.Grille,{jeu:j})))),
      h("ol",{class:"req-messages",hidden:!d.messages},messages.length ? messages.map(m=>message(d,m)) : t.aucun)
    ];
  }
  function reglerPlafond(d,valeur) {
    d.plafond=valeur;
    const n=Number(valeur);
    if (!d.initial || modifie(d) || !Number.isInteger(n) || n<1 || n>100000) return;
    // Seul le SQL généré encore intact peut suivre le plafond.
    d.initial=d.initial.replace(/LIMIT \d+;$/,"LIMIT "+n+";");
    d.editeur.definir(d.initial);
  }
  function rendre({donnees:d}) {
    const bloque=d.occupe || !d.contexte.disponible();
    const bouton=(texte,fn,classe="",aide=texte,disabled=bloque)=>h("button",{
      type:"button",class:"btn "+classe,title:aide,disabled,onClick:fn},texte);
    return h("section",{class:"req-fenetre"},
      h("div",{class:"req-outils"},
        bouton(t.executer,()=>executer(d),"btn-principal",t.selection,bloque||d.incertain),
        bouton(t.courante,()=>executer(d,true),"",t.sousCurseur,bloque||d.incertain),
        d.occupe && [bouton(t.arreter,()=>arreter(d),"btn-arreter",t.arreter,false),
          h("span",{role:"timer",ref:el=>d.chrono=el,title:t.execution},duree(d))],
        d.transaction && !d.incertain && [
          bouton(t.valider,()=>executer(d,false,"COMMIT")),
          bouton(t.annuler,()=>executer(d,false,"ROLLBACK"),"btn-danger")],
        d.incertain && bouton(t.verifier,()=>verifier(d)),
        h("label",null,t.plafond,h("input",{class:"saisie",type:"number",min:1,max:100000,value:d.plafond,
          disabled:bloque,onInput:e=>reglerPlafond(d,e.currentTarget.value)}))),
      d.editeur.rendre(bloque),
      d.erreur && h("div",{role:"alert",class:"req-echec"},d.erreur),
      d.bilan ? resultats(d) : h("div",{class:"req-aide"},d.occupe?t.execution:t.disposition));
  }

  async function ouvrir(contexte,objet) {
    if (!contexte.disponible()) return;
    if (objet && !objet.colonnes.length) throw Error(objet.erreur||t.colonnes);
    await contexte.activerSession();
    if (!contexte.disponible()) return;
    const id=contexte.session.id;
    const onglet=await contexte.api(route+"ouvrir",{id});
    const identifiants={id,onglet:onglet.id};
    if (!contexte.disponible() || !contexte.estActive()) {
      await contexte.api(route+"fermer",identifiants);
      return;
    }
    const titre=t.titre+" "+(++numero)+" · "+onglet.nom;
    const initial=objet ? "SELECT "+objet.colonnes.map(c=>citer(c.nom)).join(", ")+'\nFROM "main".'+citer(objet.nom)+"\nLIMIT 1000;" : "";
    const d={contexte,actualiser:contexte.actualiserDocument,identifiants,titre,initial,plafond:1000};
    let precedent=false;
    d.editeur=creerEditeur(initial,()=>{
      // Ne pas reconstruire l’explorateur et les grilles à chaque frappe.
      const changement=modifie(d);
      if (changement!==precedent || d.erreur) {
        precedent=changement;
        d.erreur="";
        d.actualiser();
      }
    });
    const doc=contexte.ouvrirDocument("sql",{id:onglet.id,titre,donnees:d});
    document.getElementById("onglet-"+doc)?.scrollIntoView?.({block:"nearest",inline:"nearest"});
    d.editeur.aller(0);
    if (objet) await executer(d);
  }
  const nouvelle={libelle:t.nouvelle,icone:"requete",desactive:c=>!c.disponible(),
    raccourci:e=>e.ctrlKey && !e.repeat && !e.shiftKey && (e.key.toLowerCase()==="n" || e.code==="KeyN"),executer:c=>ouvrir(c)};
  const premieres={libelle:T.premier,icone:"executer",premieresLignes:true,
    desactive:c=>!c.disponible() || !(c.objet||c.schema.length),executer:c=>ouvrir(c,c.objet||c.schema[0])};
  PSModules.enregistrer("requete",{
    barreOutils:[nouvelle,{...premieres,visible:c=>!!c.session}],
    menuContextuel:[{...nouvelle,visible:c=>!!c.session && !c.objet},
      {...premieres,visible:c=>!c.colonne && ["table","view"].includes(c.objet?.type)}],
    onglets:{sql:{titre:t.titre,icone:"requete",rendre,etat,clavier,avantFermeture,
      liberer:d=>appel(d,"fermer"),depart}}
  });
}
