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

// Texte d'une plage pour le presse-papiers : tabulations entre colonnes, CRLF entre lignes,
// NULL pour la valeur nulle et 0x… pour un BLOB. Une valeur qui contient une tabulation ou un saut
// de ligne, ou qui commence par un guillemet, est citée comme le fait Excel.
function texteGrille(colonnes, lignes, {l1, l2, c1, c2}, entetes = false) {
  const citer = s => /[\t\r\n]/.test(s) || s.startsWith('"') ? '"' + s.replace(/"/g, '""') + '"' : s;
  const valeur = v => {
    if (v === null || v === undefined) return "NULL";
    if (typeof v === "object") {
      const octets = atob(v.base64 || "");
      const hex = new Array(octets.length);
      for (let k = 0; k < octets.length; k++) hex[k] = octets.charCodeAt(k).toString(16).padStart(2, "0");
      return "0x" + hex.join("").toUpperCase();
    }
    return citer(String(v));
  };
  const sortie = [];
  if (entetes) sortie.push(colonnes.slice(c1, c2 + 1).map(citer).join("\t"));
  for (let l = l1; l <= l2; l++) {
    const champs = [];
    for (let c = c1; c <= c2; c++) champs.push(valeur(lignes[l][c]));
    sortie.push(champs.join("\t"));
  }
  return sortie.join("\r\n");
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
    // Grille en lecture : clic sur l'en-tête pour choisir la colonne, sur le coin pour tout.
    th.onmousedown = e => { if (e.target === th) choix?.entete(i-1, e); };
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
  const choix = controle ? null : choisirCellules();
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
      choix?.ligne(numero, i);
      let j = 0;
      for (const valeur of lignes[i]) {
        const k = j++;
        const c = r.insertCell();
        if (controle && valeur === undefined) {
          c.textContent = edition.defaut(k);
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
        controle?.cellule(c,i,k);
        choix?.cellule(c,i,k);
      }
    }
    espace(lignes.length-fin);
  }

  // Sélection de cellules d'une grille en lecture : clic, Maj+clic, glisser, flèches avec ou sans
  // Maj, Ctrl+A ; copie par Ctrl+C, avec les en-têtes par Ctrl+Maj+C ou le menu contextuel.
  function choisirCellules() {
    let actif = null, ancre = null, glisse = false, annonce = null, minuterie = 0;
    const n = colonnes.length, derniere = () => lignes.length-1;
    conteneur.className += " grille-lecture";
    const plage = () => actif && {l1:Math.min(ancre.l,actif.l), l2:Math.max(ancre.l,actif.l),
      c1:Math.min(ancre.c,actif.c), c2:Math.max(ancre.c,actif.c)};
    const dedans = (p,l,c) => p && l >= p.l1 && l <= p.l2 && (c === undefined || c >= p.c1 && c <= p.c2);
    const rafraichir = () => { precedent = ""; afficher(); };
    const prendreFocus = () => conteneur.focus({preventScroll:true});
    // Place la cellule active ; etendre garde l'ancre, depuis impose une nouvelle ancre.
    function choisir(l, c, etendre = false, depuis = null, montrer = true) {
      if (!lignes.length || !n) return;
      actif = {l:Math.max(0,Math.min(l,derniere())), c:Math.max(0,Math.min(c,n-1))};
      if (depuis) ancre = depuis;
      else if (!etendre || !ancre) ancre = {...actif};
      if (montrer) montrerActive();
      rafraichir();
    }
    function toutChoisir() { choisir(derniere(), n-1, false, {l:0, c:0}, false); }
    // En-tête et colonne des numéros restent collés : la cellule active doit rester hors d'eux.
    function montrerActive() {
      const haut = conteneur.scrollTop, visible = conteneur.clientHeight-hauteur;
      if (actif.l*hauteur < haut) conteneur.scrollTop = actif.l*hauteur;
      else if ((actif.l+1)*hauteur > haut+visible) conteneur.scrollTop = (actif.l+1)*hauteur-visible;
      let gauche = 0;
      for (let k = 0; k <= actif.c; k++) gauche += largeurs[k];
      const droite = gauche+largeurs[actif.c+1];
      if (gauche < conteneur.scrollLeft+largeurs[0]) conteneur.scrollLeft = gauche-largeurs[0];
      else if (droite > conteneur.scrollLeft+conteneur.clientWidth) conteneur.scrollLeft = droite-conteneur.clientWidth;
    }
    function annoncer(texte) {
      const hote = conteneur.parentNode;
      if (!hote) return;
      if (!annonce) {
        annonce = document.createElement("div");
        annonce.className = "grille-annonce";
        annonce.setAttribute("role","status");
      }
      if (annonce.parentNode !== hote) hote.append(annonce);
      annonce.textContent = texte;
      annonce.hidden = false;
      clearTimeout(minuterie);
      minuterie = setTimeout(() => { annonce.hidden = true; }, 2500);
    }
    function copier(entetes) {
      const p = plage();
      if (!p) return;
      const nl = p.l2-p.l1+1, nc = p.c2-p.c1+1;
      if (nl*nc > 2000000) return annoncer(T.copieTropGrande);
      const texte = texteGrille(colonnes, lignes, p, entetes);
      const bilan = nl.toLocaleString("fr-FR")+" "+(nl === 1 ? T.ligne : T.lignes)+" × "+nc.toLocaleString("fr-FR")+" "+
        (nc === 1 ? T.colonne : T.colonnesMinuscule)+" "+(entetes ? T.copieesEntetes : T.copiees);
      // L'événement copy, déclenché par le geste de l'utilisateur, écrit sans demander d'autorisation.
      let fait = false;
      const ecouteur = e => { e.clipboardData.setData("text/plain", texte); e.preventDefault(); fait = true; };
      document.addEventListener("copy", ecouteur, true);
      try { document.execCommand("copy"); } catch (e) { fait = false; }
      finally { document.removeEventListener?.("copy", ecouteur, true); }
      if (fait) return annoncer(bilan);
      if (!navigator.clipboard) return annoncer(T.copieRefusee);
      navigator.clipboard.writeText(texte).then(() => annoncer(bilan), () => annoncer(T.copieRefusee));
    }
    // Le glisser ne s'étend que bouton gauche enfoncé (e.buttons) : relâcher hors de la grille suffit.
    conteneur.addEventListener("keydown", e => {
      if (e.isComposing || e.altKey || e.metaKey) return;
      const t = e.key, ctrl = e.ctrlKey, lettre = t?.length === 1 ? t.toLowerCase() : "";
      if (ctrl && (lettre === "c" || e.code === "KeyC")) copier(e.shiftKey);
      else if (ctrl && !e.shiftKey && (lettre === "a" || e.code === "KeyA")) toutChoisir();
      else if (["ArrowUp","ArrowDown","ArrowLeft","ArrowRight","PageUp","PageDown","Home","End"].includes(t)) {
        if (!actif) choisir(Math.floor(conteneur.scrollTop/hauteur), 0);
        else {
          const page = Math.max(1, Math.floor(conteneur.clientHeight/hauteur)-2);
          let {l, c} = actif;
          if (t === "ArrowUp") l = ctrl ? 0 : l-1;
          else if (t === "ArrowDown") l = ctrl ? derniere() : l+1;
          else if (t === "ArrowLeft") c = ctrl ? 0 : c-1;
          else if (t === "ArrowRight") c = ctrl ? n-1 : c+1;
          else if (t === "PageUp") l -= page;
          else if (t === "PageDown") l += page;
          else if (t === "Home") { c = 0; if (ctrl) l = 0; }
          else { c = n-1; if (ctrl) l = derniere(); }
          choisir(l, c, e.shiftKey);
        }
      } else return;
      e.preventDefault();
      e.stopPropagation();
    });
    conteneur.addEventListener("contextmenu", e => {
      if (!actif || !globalThis.PSMenu) return;
      PSMenu.afficher(e, [
        {libelle:T.copier+" (Ctrl+C)", icone:"copier", groupe:1, executer:() => copier(false)},
        {libelle:T.copierEntetes+" (Ctrl+Maj+C)", icone:"copier", groupe:1, executer:() => copier(true)},
        {libelle:T.toutSelectionner+" (Ctrl+A)", icone:"grille", groupe:2, executer:toutChoisir}]);
    });
    return {
      ligne(num, l) {
        if (dedans(plage(), l)) num.className += " choisie";
        num.onmousedown = e => {
          if (e.button) return;
          e.preventDefault();
          prendreFocus();
          choisir(l, n-1, false, {l:e.shiftKey && ancre ? ancre.l : l, c:0});
          glisse = "ligne";
        };
        num.onmouseover = e => { if (glisse === "ligne" && e.buttons & 1) choisir(l, n-1, true); };
      },
      cellule(c, l, k) {
        const p = plage();
        if (dedans(p, l, k)) c.className += (c.className ? " " : "")+(l === actif.l && k === actif.c ? "sel" : "plage");
        c.onmousedown = e => {
          // Le clic droit dans la sélection la garde pour le menu contextuel.
          if (e.button === 2 && dedans(plage(), l, k) || e.button && e.button !== 2) return;
          e.preventDefault();
          prendreFocus();
          choisir(l, k, e.shiftKey && !e.button);
          glisse = e.button ? false : "cellule";
        };
        c.onmouseover = e => { if (glisse === "cellule" && e.buttons & 1) choisir(l, k, true); };
      },
      entete(k, e) {
        if (e.button || !lignes.length) return;
        e.preventDefault();
        prendreFocus();
        if (k < 0) return toutChoisir();
        choisir(derniere(), k, false, {l:0, c:e.shiftKey && ancre ? ancre.c : k}, false);
      },
      liberer() { if (minuterie) clearTimeout(minuterie); }
    };
  }

  conteneur.onscroll = afficher;
  const observateur = new ResizeObserver(afficher);
  observateur.observe(conteneur);
  afficher();
  return {element:conteneur, afficher, liberer:() => { observateur.disconnect(); controle?.liberer(); choix?.liberer(); }};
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
