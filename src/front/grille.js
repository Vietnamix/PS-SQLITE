// La hauteur des lignes et les largeurs restent stables entre deux fenêtres de rendu.
class Grille extends preact.Component {
  componentDidMount() {
    this.grille = creerGrille(this.props.jeu);
    this.base.replaceChildren(this.grille.element);
  }
  componentDidUpdate(avant) {
    if (avant.jeu !== this.props.jeu) {
      this.grille.liberer();
      this.componentDidMount();
    }
  }
  componentWillUnmount() { this.grille.liberer(); }
  render() { return preact.h("div", {class:"grille-hote"}); }
}

function creerGrille({colonnes, lignes}) {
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
  let precedent = "";
  function afficher() {
    const premiere = Math.floor(conteneur.scrollTop/hauteur);
    const debut = Math.max(0,premiere-6);
    const fin = Math.min(lignes.length,debut+Math.ceil(conteneur.clientHeight/hauteur)+14);
    if (precedent === debut+"/"+fin) return;
    precedent = debut+"/"+fin;
    corps.replaceChildren();
    espace(debut);
    for (let i=debut; i<fin; i++) {
      const r = corps.insertRow();
      const numero = r.insertCell();
      numero.className = "num";
      numero.textContent = i+1;
      for (const valeur of lignes[i]) {
        const c = r.insertCell();
        if (valeur === null) {
          c.className = "null";
          c.textContent = T.nul;
        } else if (typeof valeur === "object") {
          c.className = "blob";
          c.textContent = T.blob+" ("+atob(valeur.base64).length+" "+T.octets+")";
        } else {
          if (typeof valeur === "number") c.className = "nombre";
          c.textContent = valeur;
        }
        c.title = c.textContent;
      }
    }
    espace(lignes.length-fin);
  }
  conteneur.onscroll = afficher;
  const observateur = new ResizeObserver(afficher);
  observateur.observe(conteneur);
  afficher();
  return {element:conteneur, liberer:() => observateur.disconnect()};
}
