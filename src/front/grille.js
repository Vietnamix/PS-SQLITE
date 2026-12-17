// La hauteur des lignes et les largeurs restent stables entre deux fenêtres de rendu.
class Grille extends preact.Component {
  componentDidMount() {
    this.grille = creerGrille(this.props.jeu, this.props.edition);
    this.base.replaceChildren(this.grille.element);
  }
  componentDidUpdate(avant) {
    if (avant.jeu !== this.props.jeu || avant.edition !== this.props.edition) {
      this.grille.liberer();
      this.componentDidMount();
    } else if (avant.nombre !== this.props.nombre) this.grille.afficher();
  }
  componentWillUnmount() { this.grille.liberer(); }
  render() { return preact.h("div", {class:"grille-hote"}); }
}

function creerGrille({colonnes, lignes}, edition) {
  const conteneur = document.createElement("div");
  conteneur.className = "grille-conteneur";
  conteneur.tabIndex = 0;
  const table = document.createElement("table");
  table.className = "grille";
  conteneur.append(table);
  const groupe = document.createElement("colgroup");
  table.append(groupe);
  const entete = table.createTHead().insertRow();
  const corps = table.createTBody();
  const hauteur = parseInt(getComputedStyle(document.documentElement).getPropertyValue("--h-ligne-grille"),10) || 22;
  const largeurs = [48, ...colonnes.map((nom, i) => {
    const taille = Math.max(nom.length, ...lignes.slice(0, 40).map(r => String(r[i] ?? "").length));
    return Math.max(84, Math.min(290, taille * 7.5 + 28));
  })];
  function ajuster(i, n) {
    largeurs[i] = Math.round(n);
    groupe.children[i].style.width = largeurs[i] + "px";
    table.style.width = largeurs.reduce((a,b) => a+b) + "px";
  }
  [T.numero,...colonnes].forEach((nom,i) => {
    const th = document.createElement("th");
    th.textContent = th.title = nom;
    entete.append(th);
    groupe.append(document.createElement("col"));
    ajuster(i,largeurs[i]);
    if (!i) { th.className = "num"; return; }
    const prise = document.createElement("span");
    prise.title = T.redimensionner;
    prise.className = "prise";
    th.append(prise);
    prise.onpointerdown = e => {
      e.preventDefault();
      prise.setPointerCapture(e.pointerId);
      const x = e.clientX, largeur = largeurs[i];
      prise.onpointermove = m => ajuster(i, Math.max(48, largeur + m.clientX - x));
      prise.onlostpointercapture = () => { prise.onpointermove = null; };
    };
  });

  function espace(n) {
    if (!n) return;
    const c = corps.insertRow().insertCell();
    c.colSpan = colonnes.length+1;
    c.style.cssText = "border:0;padding:0;height:" + n*hauteur + "px";
    c.setAttribute("aria-hidden","true");
  }
  const controle = edition && !edition.lectureSeule ? editerCellules(conteneur, colonnes, lignes, hauteur, edition, () => {
    precedent = "";
    afficher();
  }) : null;
  let precedent = "";
  function afficher() {
    const premiere = Math.floor(conteneur.scrollTop/hauteur);
    const debut = Math.max(0,premiere-6);
    const fin = Math.min(lignes.length,debut+Math.ceil(conteneur.clientHeight/hauteur)+14);
    if (precedent === debut+"/"+fin+"/"+lignes.length) return;
    precedent = debut+"/"+fin+"/"+lignes.length;
    controle?.avantRendu();
    corps.replaceChildren();
    espace(debut);
    for (let i=debut; i<fin; i++) {
      const r = corps.insertRow();
      const numero = r.insertCell();
      numero.className = "num";
      numero.textContent = i+1;
      controle?.ligne(r, numero, i);
      let j = 0;
      for (const valeur of lignes[i]) {
        const c = r.insertCell();
        if (controle && valeur === undefined) {
          c.textContent = edition.defaut(j);
        } else if (valeur === null) {
          c.className = "null";
          c.textContent = T.nul;
        } else if (typeof valeur === "object") {
          c.className = "blob";
          c.textContent = edition ? edition.hex(valeur) : T.blob+" ("+atob(valeur.base64).length+" "+T.octets+")";
        } else {
          if (typeof valeur === "number") c.className = "nombre";
          c.textContent = valeur;
        }
        c.title = c.textContent;
        controle?.cellule(c,i,j++);
      }
    }
    espace(lignes.length-fin);
  }
  conteneur.onscroll = afficher;
  const observateur = new ResizeObserver(afficher);
  observateur.observe(conteneur);
  afficher();
  return {element:conteneur, afficher, liberer:() => { observateur.disconnect(); controle?.liberer(); }};
}

// Option explicite. Le document conserve les valeurs et décide si une ligne peut être quittée.
function editerCellules(zone, colonnes, lignes, hauteur, edition, rendre) {
  let i = 0, j = 0, champ, cellule, ferme = false;
  const derniere = () => lignes.length-1;
  const focus = () => zone.focus({preventScroll:true});
  const visible = () => cellule?.scrollIntoView({block:"nearest",inline:"nearest"});
  function terminer(annuler = false) {
    if (!champ) return;
    const ancien = champ;
    champ = null;
    if (document.activeElement === ancien) focus();
    if (!annuler && ancien.modifie) edition.modifier(i,j,ancien.value);
  }
  function commencer(texte) {
    if (champ || !cellule || edition.occupe() || !edition.modifiable(i,j)) return;
    const saisie = document.createElement("textarea");
    saisie.setAttribute("aria-label",colonnes[j]);
    saisie.rows = 1;
    saisie.spellcheck = false;
    saisie.value = texte ?? lignes[i][j] ?? "";
    saisie.modifie = texte !== undefined;
    saisie.oninput = () => { saisie.modifie = true; };
    cellule.classList.add("edition");
    cellule.replaceChildren(saisie);
    champ = saisie;
    saisie.focus();
    if (texte === undefined) saisie.select();
    else saisie.setSelectionRange(texte.length,texte.length);
  }
  function placer(l,c) {
    i = Math.max(0,Math.min(l,derniere()));
    j = Math.max(0,Math.min(c,colonnes.length-1));
    focus();
    rendre();
    if (!cellule) {
      zone.scrollTop = i * hauteur;
      rendre();
    }
    visible();
  }
  async function aller(l,c,evenement,numero=false) {
    if (edition.occupe() || ferme) return;
    if (!champ && !numero && l === i && c === j && evenement?.detail >= 2) {
      commencer();
      return;
    }
    terminer();
    l = Math.max(0,l);
    if (l !== i && edition.enAttente() && !await edition.enregistrer(i)) {
      if (!ferme) placer(i,j);
      return;
    }
    if (ferme) return;
    edition.selectionner(l,numero,evenement);
    placer(l,c);
    if (!numero && evenement?.detail >= 2) commencer();
  }
  async function enregistrer() {
    if (edition.occupe()) return false;
    terminer();
    const ok = await edition.enregistrer(i);
    if (!ferme) { i = Math.min(i,derniere()); rendre(); }
    return ok;
  }
  function annuler() {
    if (edition.occupe()) return;
    if (champ) terminer(true);
    else edition.annuler(i);
    placer(i,j);
  }
  async function appliquer(action) {
    if (edition.occupe()) return;
    terminer(true);
    const cible = await action(i);
    if (!ferme) placer(cible ?? i,j);
  }
  const commandes = {enregistrer,annuler,appliquer,rendre,saisie:()=>!!champ?.modifie};
  edition.commandes = commandes;
  zone.addEventListener("focusout", e => {
    if (ferme || zone.contains(e.relatedTarget) || edition.occupe()) return;
    if (champ || edition.enAttente()) enregistrer();
  });
  zone.onkeydown = e => {
    if (e.isComposing || edition.occupe()) return;
    const touche = e.key;
    if (touche === "Escape") annuler();
    else if (e.ctrlKey && (touche === "0" || e.code === "Digit0" || e.code === "Numpad0")) {
      if (edition.modifiable(i,j)) {
        terminer(true);
        edition.modifier(i,j,null);
        placer(i,j);
      }
    } else if (touche === "Enter" && !e.shiftKey) aller(i+1,j);
    else if (touche === "Tab") {
      const col = j+(e.shiftKey ? -1 : 1);
      if (i===0 && col<0 || i===derniere() && col===colonnes.length && !champ && !edition.enAttente()) return;
      if (col < 0) aller(i-1,colonnes.length-1);
      else if (col >= colonnes.length) aller(i+1,0);
      else aller(i,col);
    } else if (champ) {
      if (touche === "ArrowUp" || touche === "ArrowDown") aller(i+(touche==="ArrowUp"?-1:1),j);
      else return;
    } else if (touche === "F2") commencer();
    else if (touche === "Delete") edition.supprimer(i);
    else if (touche === "ArrowUp" || touche === "ArrowDown") aller(i+(touche==="ArrowUp"?-1:1),j);
    else if (touche === "ArrowLeft" || touche === "ArrowRight") aller(i,j+(touche==="ArrowLeft"?-1:1));
    else if (touche === "Home" || touche === "End") {
      const debut = touche === "Home";
      aller(e.ctrlKey ? (debut ? 0 : derniere()) : i,debut ? 0 : colonnes.length-1);
    } else if (touche.length === 1 && (!e.ctrlKey && !e.metaKey && !e.altKey || e.getModifierState?.("AltGraph"))) commencer(touche);
    else return;
    e.preventDefault();
    e.stopPropagation();
  };
  return {
    avantRendu() { terminer(); cellule = null; },
    ligne(r,num,l) {
      edition.decorer(r,num,l);
      num.onmousedown = e => { if (!e.button) { e.preventDefault(); aller(l,0,e,true); } };
    },
    cellule(c,l,k) {
      if (l === i && k === j) { cellule = c; c.classList.add("sel"); }
      if (!edition.modifiable(l,k)) c.setAttribute("aria-readonly","true");
      if (edition.modifiee(l,k)) c.classList.add("modifiee");
      c.onmousedown = e => {
        if (e.button || e.target === champ) return;
        e.preventDefault();
        // Conserver la cible DOM du premier clic pour recevoir le double clic natif.
        if (!champ && !edition.enAttente() && !edition.selectionMultiple() && e.detail === 1) {
          cellule?.classList.remove("sel");
          cellule = c;
          i = l;
          j = k;
          edition.selectionner(i,false,e);
          cellule.classList.add("sel");
          focus();
        } else aller(l,k,e);
      };
      c.ondblclick = e => {
        if (e.target !== champ && !champ) aller(l,k,{detail:2});
      };
    },
    liberer() { ferme = true; edition.commandes = null; }
  };
}
