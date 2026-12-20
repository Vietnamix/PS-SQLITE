// La hauteur des lignes et les largeurs restent stables entre deux fenêtres de rendu.
// Une grille sans objet edition reçoit aussi enCours (lecture des lignes en cours), bilan et indice
// (lot exécuté et rang du jeu, pour la réécriture) et reecrire(texte), qui ouvre une fenêtre SQL.
class Grille extends preact.Component {
  componentDidMount() {
    const {jeu, edition, enCours, bilan, indice, reecrire} = this.props;
    this.grille = creerGrille(jeu, edition, {enCours, bilan, indice, reecrire});
    this.base.replaceChildren(...this.grille.elements);
  }
  componentDidUpdate(avant) {
    const p = this.props;
    if (avant.jeu !== p.jeu || avant.edition !== p.edition) {
      this.grille.liberer();
      this.componentDidMount();
      return;
    }
    this.grille.regler({enCours:p.enCours, bilan:p.bilan, indice:p.indice, reecrire:p.reecrire});
    if (avant.nombre !== p.nombre) this.grille.afficher();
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

// Tri et filtre des grilles en lecture, côté navigateur, sur les lignes reçues.
// Ordre de SQLite : NULL, nombres (comparaison numérique), textes (points de code, comme la
// collation BINARY), BLOB (octets). Le serveur envoie en chaîne JSON les entiers hors de ±(2^53-1)
// et les réels infinis : une chaîne qui a exactement cette forme (entier 64 bits canonique hors de
// cette plage, Infinity, -Infinity) est traitée comme un nombre.
const TriGrille = (() => {
  const SUR = 9007199254740991n, MAX = 9223372036854775807n, MIN = -9223372036854775808n;
  const entierLong = /^-?[1-9]\d{15,18}$/;
  function grandNombre(s) {
    if (s === "Infinity" || s === "-Infinity") return true;
    if (!entierLong.test(s)) return false;
    const n = BigInt(s);
    return n > SUR ? n <= MAX : n < -SUR && n >= MIN;
  }
  // Clés d'une colonne : rang du type, valeur numérique, entier exact s'il dépasse 2^53, texte.
  function cles(lignes, c) {
    const n = lignes.length, rang = new Uint8Array(n), nombres = new Float64Array(n);
    const textes = new Array(n), hautes = new Uint8Array(n);
    let grands = null;
    for (let i = 0; i < n; i++) {
      const v = lignes[i][c];
      if (v === null || v === undefined) continue;
      if (typeof v === "number") { rang[i] = 1; nombres[i] = v; }
      else if (typeof v === "object") { rang[i] = 3; textes[i] = atob(v.base64 || ""); }
      else if (typeof v === "string" && grandNombre(v)) {
        rang[i] = 1;
        if (v.endsWith("Infinity")) nombres[i] = v[0] === "-" ? -Infinity : Infinity;
        else { nombres[i] = Number(v); (grands ??= [])[i] = BigInt(v); }
      } else {
        const s = String(v);
        rang[i] = 2;
        textes[i] = s;
        if (/[\ud800-\udfff]/.test(s)) hautes[i] = 1;
      }
    }
    return {n, rang, nombres, grands, textes, hautes};
  }
  // Les unités UTF-16 suivent l'ordre des points de code, sauf les paires de substitution
  // (D800 à DFFF), qui codent des points de code supérieurs à E000 à FFFF.
  function pointsDeCode(x, y) {
    const n = Math.min(x.length, y.length);
    for (let i = 0; i < n; i++) {
      let a = x.charCodeAt(i), b = y.charCodeAt(i);
      if (a === b) continue;
      if (a >= 0xd800 && b >= 0xd800) {
        a = a <= 0xdfff ? a + 0x2000 : a - 0x800;
        b = b <= 0xdfff ? b + 0x2000 : b - 0x800;
      }
      return a - b;
    }
    return x.length - y.length;
  }
  function comparer(x, a, y, b) {
    const r = x.rang[a], s = y.rang[b];
    if (r !== s) return r - s;
    if (r === 0) return 0;
    if (r === 1) {
      const p = x.nombres[a], q = y.nombres[b];
      const ga = x.grands?.[a], gb = y.grands?.[b];
      if (ga === undefined && gb === undefined || p !== q) return p < q ? -1 : p > q ? 1 : 0;
      // Même double : départager par la valeur exacte (un double de cette taille est entier).
      const u = ga ?? BigInt(p), v = gb ?? BigInt(q);
      return u < v ? -1 : u > v ? 1 : 0;
    }
    const u = x.textes[a], v = y.textes[b];
    if (r === 2 && (x.hautes[a] || y.hautes[b])) return pointsDeCode(u, v);
    return u < v ? -1 : u > v ? 1 : 0;
  }
  // Comparateur d'une colonne : direct quand elle ne mêle qu'un type (et NULL), sans grand entier
  // ni caractère hors du plan de base ; sinon le cas général.
  function comparateur(k) {
    const {n, rang, nombres, grands, textes, hautes} = k;
    let type = 0, simple = !grands;
    for (let i = 0; i < n && simple; i++) {
      const r = rang[i];
      if (hautes[i] || r && type && r !== type) simple = false;
      else if (r) type = r;
    }
    if (!simple) return (a, b) => comparer(k, a, k, b);
    if (type === 1) return (a, b) => {
      const r = rang[a] - rang[b];
      if (r) return r;
      const p = nombres[a], q = nombres[b];
      return p < q ? -1 : p > q ? 1 : 0;
    };
    return (a, b) => {
      const r = rang[a] - rang[b];
      if (r) return r;
      const u = textes[a], v = textes[b];
      return u === v ? 0 : u < v ? -1 : 1;
    };
  }
  const comparerValeurs = (v, w) => comparer(cles([[v]], 0), 0, cles([[w]], 0), 0);
  // Texte affiché d'une valeur non nulle, pour le filtre « contient ».
  function affiche(v) {
    if (v === null || v === undefined) return null;
    if (typeof v === "object") return T.blob + " (" + atob(v.base64 || "").length + " " + T.octets + ")";
    return String(v);
  }
  const plier = s => /[^\x00-\x7f]/.test(s) ? s.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "") : s.toLowerCase();

  // Instruction d'origine d'un jeu, seulement si la correspondance est sûre : chaque instruction du
  // lot a produit un jeu, le début noté par le serveur ouvre une instruction du texte envoyé et le
  // début de son texte concorde. Seuls SELECT, VALUES et WITH … SELECT sont réécrits.
  function instruction(bilan, indice) {
    const envoi = bilan?.envoi, messages = bilan?.messages, m = messages?.[indice];
    if (!envoi || !m || typeof EditeurSQL === "undefined") return {raison:T.raisonInconnue};
    if (messages.length !== bilan.jeux.length) return {raison:T.raisonLot};
    const s = EditeurSQL.instructions(envoi.sql).find(x => x.debut + envoi.decalage === m.debut);
    if (!s) return {raison:T.raisonInconnue};
    const texte = envoi.sql.slice(s.debut, s.jetons.at(-1).fin), note = m.texte || "";
    const k = Math.min(texte.length, note.length);
    if (!k || texte.slice(0, k) !== note.slice(0, k)) return {raison:T.raisonInconnue};
    const u = s.jetons.map(j => j.classe === "chaine" ? "" : j.texte.toUpperCase());
    let verbe = u[0];
    if (verbe === "WITH") {
      verbe = "";
      for (let p = 0, i = 1; i < u.length; i++) {
        if (u[i] === "(") p++;
        else if (u[i] === ")") p--;
        else if (!p && /^(SELECT|VALUES|INSERT|REPLACE|UPDATE|DELETE)$/.test(u[i])) { verbe = u[i]; break; }
      }
    }
    if (verbe !== "SELECT" && verbe !== "VALUES") return {raison:T.raisonType};
    return {sql:texte};
  }
  function litteral(v) {
    if (v === null || v === undefined) return "NULL";
    if (typeof v === "number") return Number.isFinite(v) ? String(v) : v > 0 ? "9e999" : "-9e999";
    if (typeof v === "object") {
      const octets = atob(v.base64 || "");
      let hex = "";
      for (let k = 0; k < octets.length; k++) hex += octets.charCodeAt(k).toString(16).padStart(2, "0");
      return "X'" + hex.toUpperCase() + "'";
    }
    if (typeof v === "string" && grandNombre(v)) return v === "Infinity" ? "9e999" : v === "-Infinity" ? "-9e999" : v;
    return "'" + String(v).replaceAll("'", "''") + "'";
  }
  // SELECT * FROM (instruction) AS r WHERE … ORDER BY …, noms de colonnes cités.
  function requete(source, colonnes, tri, conditions) {
    const minuscules = s => s.replace(/[A-Z]/g, x => x.toLowerCase());
    for (const c of new Set([...tri.map(k => k.c), ...conditions.map(f => f.c)])) {
      const nom = minuscules(colonnes[c]);
      if (colonnes.some((x, k) => k !== c && minuscules(x) === nom)) return {raison:T.raisonNoms.replace("{nom}", colonnes[c])};
    }
    const citer = c => '"' + colonnes[c].replaceAll('"', '""') + '"';
    const where = conditions.map(f => {
      if (f.mode === "contient") {
        if (f.texte.toUpperCase() === "NULL") return citer(f.c) + " IS NULL";
        return citer(f.c) + " LIKE '%" + f.texte.replace(/[\\%_]/g, "\\$&").replaceAll("'", "''") + "%' ESCAPE '\\'";
      }
      if (f.v === null || f.v === undefined) return citer(f.c) + (f.mode === "egal" ? " IS NULL" : " IS NOT NULL");
      return citer(f.c) + (f.mode === "egal" ? " = " : " IS NOT ") + litteral(f.v);
    });
    let sql = "SELECT * FROM (\n" + source + "\n) AS r";
    if (where.length) sql += "\nWHERE " + where.join("\n  AND ");
    if (tri.length) sql += "\nORDER BY " + tri.map(k => citer(k.c) + (k.desc ? " DESC" : " ASC")).join(", ");
    return {sql:sql + ";"};
  }
  return {grandNombre, cles, comparer, comparateur, comparerValeurs, affiche, plier, instruction, litteral, requete};
})();

function creerGrille(jeu, edition, options = {}) {
  const {colonnes, lignes} = jeu;
  const conteneur = document.createElement("div");
  conteneur.className = "grille-conteneur";
  conteneur.tabIndex = 0;
  const table = document.createElement("table");
  table.className = "grille";
  conteneur.append(table);
  const groupe = document.createElement("colgroup");
  table.append(groupe);
  const tete = table.createTHead();
  const entete = tete.insertRow();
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

  // Tri et filtre : seulement sans objet edition, même ouvert en lecture seule. vue contient les
  // indices des lignes affichées, dans l'ordre affiché ; jeu.lignes n'est jamais réordonné.
  const triable = !edition;
  let reglages = {...options}, vue = null, version = 0, tri = [], valeurs = [], filtresVisibles = false;
  const contient = colonnes.map(() => "");
  const enTetes = [], boutonsTri = [], saisies = [], caches = {cles:[], plies:[]};
  let boutonFiltres = null, rangFiltres = null, barre = null;
  const total = () => vue ? vue.length : lignes.length;
  const origine = p => vue ? vue[p] : p;
  const pret = () => !reglages.enCours;
  const filtreActif = () => valeurs.length > 0 || contient.some(t => t.trim());

  [T.numero,...colonnes].forEach((nom,i) => {
    const th = document.createElement("th");
    th.textContent = th.title = nom;
    entete.append(th);
    groupe.append(document.createElement("col"));
    ajuster(i,largeurs[i]);
    // Grille en lecture : clic sur l'en-tête pour choisir la colonne, sur le coin pour tout.
    th.onmousedown = e => { if (e.target === th) choix?.entete(i-1, e); };
    if (!i) {
      th.className = "num";
      if (triable) {
        boutonFiltres = document.createElement("button");
        boutonFiltres.type = "button";
        boutonFiltres.className = "grille-bouton-filtres";
        boutonFiltres.setAttribute("aria-label", T.afficherFiltres);
        boutonFiltres.setAttribute("aria-pressed", "false");
        boutonFiltres.title = T.afficherFiltres + " (Ctrl+Maj+F)";
        boutonFiltres.onmousedown = e => e.preventDefault();
        boutonFiltres.onclick = () => basculerFiltres();
        th.append(boutonFiltres);
      }
      return;
    }
    if (triable) {
      const bouton = document.createElement("button");
      bouton.type = "button";
      bouton.className = "tri";
      bouton.onmousedown = e => e.preventDefault();
      bouton.onclick = e => trier(i-1, !!e?.shiftKey);
      th.append(bouton);
      enTetes.push(th);
      boutonsTri.push(bouton);
    }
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
  if (triable) {
    // Rangée de filtres « contient », sous les en-têtes, masquée au départ.
    rangFiltres = tete.insertRow();
    rangFiltres.className = "grille-filtres";
    rangFiltres.hidden = true;
    const coin = document.createElement("th");
    coin.className = "num";
    rangFiltres.append(coin);
    colonnes.forEach((nom, c) => {
      const th = document.createElement("th");
      const saisie = document.createElement("input");
      saisie.type = "search";
      saisie.className = "grille-filtre";
      saisie.placeholder = T.contient;
      saisie.spellcheck = false;
      saisie.setAttribute("aria-label", T.filtrerColonne + " « " + nom + " »");
      saisie.oninput = () => { contient[c] = saisie.value; appliquer(); };
      th.append(saisie);
      rangFiltres.append(th);
      saisies.push(saisie);
    });
    barre = document.createElement("div");
    barre.className = "grille-barre";
    barre.setAttribute("role", "status");
    barre.hidden = true;
  }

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
    const n = total();
    const premiere = Math.floor(conteneur.scrollTop/hauteur);
    const debut = Math.max(0,premiere-6);
    const fin = Math.min(n,debut+Math.ceil(conteneur.clientHeight/hauteur)+14);
    if (precedent === debut+"/"+fin+"/"+n+"/"+version) return;
    precedent = debut+"/"+fin+"/"+n+"/"+version;
    controle?.avantRendu();
    corps.replaceChildren();
    espace(debut);
    // p : position affichée ; i : indice de la ligne dans jeu.lignes, dont le numéro est montré.
    for (let p=debut; p<fin; p++) {
      const i = origine(p);
      const r = corps.insertRow();
      const numero = r.insertCell();
      numero.className = "num";
      numero.textContent = i+1;
      if (vue) numero.title = T.ligneOrigine.replace("{i}", (i+1).toLocaleString("fr-FR")).replace("{p}", (p+1).toLocaleString("fr-FR"));
      controle?.ligne(r, numero, i);
      choix?.ligne(numero, p);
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
        choix?.cellule(c,p,k);
      }
    }
    espace(n-fin);
  }

  // ---------------------------------------------------------------- Tri et filtre
  const colonneCles = c => caches.cles[c]?.n === lignes.length ? caches.cles[c] : (caches.cles[c] = TriGrille.cles(lignes, c));
  function colonnePliee(c) {
    let p = caches.plies[c];
    if (!p || p.length !== lignes.length) {
      p = caches.plies[c] = new Array(lignes.length);
      for (let i = 0; i < lignes.length; i++) {
        const s = TriGrille.affiche(lignes[i][c]);
        p[i] = s === null ? null : TriGrille.plier(s);
      }
    }
    return p;
  }
  function conditions() {
    const liste = [];
    contient.forEach((t, c) => { t = t.trim(); if (t) liste.push({c, mode:"contient", texte:t}); });
    return liste.concat(valeurs);
  }
  // Tri stable de toutes les lignes, gardé tant que les clés ne changent pas : saisir un filtre
  // ne relance pas le tri.
  function ordreTrie() {
    const signature = tri.map(k => k.c + (k.desc ? "d" : "a")).join(",") + "/" + lignes.length;
    if (caches.tri?.signature === signature) return caches.tri.ordre;
    const ordre = Array.from({length:lignes.length}, (_, i) => i);
    const fs = tri.map(k => {
      const cle = colonneCles(k.c);
      cle.comparateur ??= TriGrille.comparateur(cle);
      return [cle.comparateur, k.desc ? -1 : 1];
    });
    if (fs.length === 1) {
      const [f, s] = fs[0];
      ordre.sort((a, b) => f(a, b) * s || a - b);
    } else ordre.sort((a, b) => {
      for (let j = 0; j < fs.length; j++) {
        const r = fs[j][0](a, b);
        if (r) return r * fs[j][1];
      }
      return a - b;
    });
    caches.tri = {signature, ordre};
    return ordre;
  }
  // Ordre trié (ou d'origine), puis filtre qui le préserve ; null si l'ordre d'origine suffit.
  function calculer() {
    const n = lignes.length, tests = [];
    for (const f of conditions()) {
      if (f.mode === "contient" && f.texte.toUpperCase() === "NULL") {
        const k = colonneCles(f.c);
        tests.push(i => k.rang[i] === 0);
      } else if (f.mode === "contient") {
        const p = colonnePliee(f.c), motif = TriGrille.plier(f.texte);
        tests.push(i => p[i] !== null && p[i].includes(motif));
      } else {
        const k = colonneCles(f.c), u = TriGrille.cles([[f.v]], 0), egal = f.mode === "egal";
        tests.push(i => (TriGrille.comparer(k, i, u, 0) === 0) === egal);
      }
    }
    const ordre = tri.length ? ordreTrie() : null;
    if (!tests.length) return ordre;
    const liste = [], nt = tests.length;
    suivante: for (let p = 0; p < n; p++) {
      const i = ordre ? ordre[p] : p;
      for (let j = 0; j < nt; j++) if (!tests[j](i)) continue suivante;
      liste.push(i);
    }
    return liste;
  }
  function appliquer() {
    vue = calculer();
    version++;
    choix.oublier();
    conteneur.scrollTop = 0;
    majEntetes();
    majBarre();
    precedent = "";
    afficher();
  }
  // Sans Maj : croissant, décroissant, puis ordre d'origine sur cette seule colonne.
  // Avec Maj : la colonne s'ajoute comme clé secondaire, ou change de sens à son rang.
  function trier(c, ajouter = false, sens) {
    if (!pret()) return choix.annoncer(T.triAttente);
    const k = tri.findIndex(x => x.c === c);
    if (sens) tri = [{c, desc:sens === "desc"}];
    else if (ajouter) {
      if (k < 0) tri.push({c, desc:false});
      else if (!tri[k].desc) tri[k].desc = true;
      else tri.splice(k, 1);
    } else if (tri.length === 1 && k === 0) tri = tri[0].desc ? [] : [{c, desc:true}];
    else tri = [{c, desc:false}];
    appliquer();
  }
  function filtrerValeur(c, v, mode) {
    if (!pret()) return choix.annoncer(T.triAttente);
    if (mode === "egal") valeurs = valeurs.filter(f => !(f.c === c && f.mode === "egal"));
    if (!valeurs.some(f => f.c === c && f.mode === mode && TriGrille.comparerValeurs(f.v, v) === 0)) valeurs.push({c, mode, v});
    appliquer();
  }
  function effacerFiltres() {
    contient.fill("");
    saisies.forEach(s => { s.value = ""; });
    valeurs = [];
    appliquer();
  }
  function basculerFiltres(montrer = !filtresVisibles) {
    if (!pret()) return choix.annoncer(T.triAttente);
    filtresVisibles = montrer;
    rangFiltres.hidden = !montrer;
    boutonFiltres.setAttribute("aria-pressed", String(montrer));
    if (montrer) saisies[choix.colonne() ?? 0]?.focus();
    else conteneur.focus({preventScroll:true});
  }
  function majEntetes() {
    if (!triable) return;
    const attente = !pret();
    boutonsTri.forEach((b, c) => {
      const k = tri.findIndex(x => x.c === c), cle = tri[k];
      enTetes[c].setAttribute("aria-sort", !cle ? "none" : cle.desc ? "descending" : "ascending");
      enTetes[c].className = cle ? "trie" : "";
      b.textContent = (!cle ? "↕" : cle.desc ? "▼" : "▲") + (cle && tri.length > 1 ? k+1 : "");
      b.setAttribute("aria-label", T.trierPar + " « " + colonnes[c] + " »");
      b.title = attente ? T.triAttente : (!cle ? T.nonTrie : (cle.desc ? T.triDecroissantEtat : T.triCroissantEtat) +
        (tri.length > 1 ? " (" + T.cle + " " + (k+1) + ")" : "")) + ". " + T.aideTri;
      b.disabled = attente;
    });
    boutonFiltres.disabled = attente;
    saisies.forEach(s => { s.disabled = attente; });
  }
  function reecriture() {
    if (typeof reglages.reecrire !== "function") return {raison:T.raisonInconnue};
    const r = TriGrille.instruction(reglages.bilan, reglages.indice);
    return r.sql === undefined ? r : TriGrille.requete(r.sql, colonnes, tri, conditions());
  }
  function majBarre() {
    if (!barre) return;
    const parties = [];
    const morceau = (classe, texte) => {
      const s = document.createElement("span");
      s.className = classe;
      s.textContent = texte;
      parties.push(s);
    };
    const bouton = (texte, aide, executer) => {
      const b = document.createElement("button");
      b.type = "button";
      b.className = "btn";
      b.textContent = texte;
      b.title = aide;
      b.onclick = executer;
      parties.push(b);
    };
    const nombre = n => n.toLocaleString("fr-FR") + " " + (n === 1 ? T.ligne : T.lignes);
    if (filtreActif()) {
      morceau("grille-compte", nombre(vue.length) + " " + T.sur + " " + lignes.length.toLocaleString("fr-FR"));
      const valeur = v => v === null || v === undefined ? T.nul : "« " + TriGrille.affiche(v) + " »";
      morceau("grille-resume tronque", T.filtres + " : " + conditions().map(f => "« " + colonnes[f.c] + " » " +
        (f.mode === "contient" ? (f.texte.toUpperCase() === "NULL" ? T.estNul : T.contientTexte + " « " + f.texte + " »") :
          (f.mode === "egal" ? "= " : "≠ ") + valeur(f.v))).join(" ; "));
      bouton(T.effacerFiltres, T.effacerFiltres, effacerFiltres);
    }
    if ((tri.length || filtreActif()) && (jeu.plafondAtteint || jeu.partiel)) {
      morceau("grille-avert", (jeu.partiel ? T.avertPartiel : T.avertPlafond).replace("{n}", lignes.length.toLocaleString("fr-FR")));
      const r = reecriture();
      if (r.sql) bouton(T.reecrire, T.reecrireAide, () => reglages.reecrire(r.sql));
      else morceau("grille-raison", T.sansReecriture + " " + r.raison);
    }
    barre.replaceChildren(...parties);
    barre.hidden = !parties.length;
  }

  // Sélection de cellules d'une grille en lecture : clic, Maj+clic, glisser, flèches avec ou sans
  // Maj, Ctrl+A ; copie par Ctrl+C, avec les en-têtes par Ctrl+Maj+C ou le menu contextuel.
  // Les lignes l sont des positions affichées : la sélection et la copie suivent le tri et le filtre.
  function choisirCellules() {
    let actif = null, ancre = null, glisse = false, annonce = null, minuterie = 0;
    const n = colonnes.length, derniere = () => total()-1;
    conteneur.className += " grille-lecture";
    const plage = () => actif && {l1:Math.min(ancre.l,actif.l), l2:Math.max(ancre.l,actif.l),
      c1:Math.min(ancre.c,actif.c), c2:Math.max(ancre.c,actif.c)};
    const dedans = (p,l,c) => p && l >= p.l1 && l <= p.l2 && (c === undefined || c >= p.c1 && c <= p.c2);
    const rafraichir = () => { precedent = ""; afficher(); };
    const prendreFocus = () => conteneur.focus({preventScroll:true});
    // Place la cellule active ; etendre garde l'ancre, depuis impose une nouvelle ancre.
    function choisir(l, c, etendre = false, depuis = null, montrer = true) {
      if (!total() || !n) return;
      actif = {l:Math.max(0,Math.min(l,derniere())), c:Math.max(0,Math.min(c,n-1))};
      if (depuis) ancre = depuis;
      else if (!etendre || !ancre) ancre = {...actif};
      if (montrer) montrerActive();
      rafraichir();
    }
    function toutChoisir() { choisir(derniere(), n-1, false, {l:0, c:0}, false); }
    // En-tête et colonne des numéros restent collés : la cellule active doit rester hors d'eux.
    function montrerActive() {
      const haut = conteneur.scrollTop, visible = conteneur.clientHeight-hauteur*(filtresVisibles ? 2 : 1);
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
      const rangees = vue ? vue.slice(p.l1, p.l2+1).map(i => lignes[i]) : lignes;
      const texte = texteGrille(colonnes, rangees, vue ? {...p, l1:0, l2:nl-1} : p, entetes);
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
      // Dans un champ de filtre, la saisie garde ses touches ; Échap rend le focus à la grille.
      const saisie = e.target?.localName === "input";
      if (triable && ctrl && e.shiftKey && (lettre === "f" || e.code === "KeyF")) basculerFiltres();
      else if (saisie) {
        if (t !== "Escape") return;
        prendreFocus();
      } else if (ctrl && (lettre === "c" || e.code === "KeyC")) copier(e.shiftKey);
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
      const actions = [
        {libelle:T.copier+" (Ctrl+C)", icone:"copier", groupe:1, executer:() => copier(false)},
        {libelle:T.copierEntetes+" (Ctrl+Maj+C)", icone:"copier", groupe:1, executer:() => copier(true)},
        {libelle:T.toutSelectionner+" (Ctrl+A)", icone:"grille", groupe:2, executer:toutChoisir}];
      if (triable) {
        const c = actif.c, v = lignes[origine(actif.l)][c], attente = () => !pret(), raison = () => T.triAttente;
        actions.push(
          {libelle:T.filtrerValeur, icone:"filtre", groupe:3, desactive:attente, raison, executer:() => filtrerValeur(c, v, "egal")},
          {libelle:T.exclureValeur, icone:"filtre", groupe:3, desactive:attente, raison, executer:() => filtrerValeur(c, v, "exclu")},
          {libelle:T.effacerFiltres, icone:"filtre", groupe:3, desactive:() => !filtreActif(), executer:effacerFiltres},
          {libelle:T.triCroissant, icone:"tri-haut", groupe:4, desactive:attente, raison, executer:() => trier(c, false, "asc")},
          {libelle:T.triDecroissant, icone:"tri-bas", groupe:4, desactive:attente, raison, executer:() => trier(c, false, "desc")});
      }
      PSMenu.afficher(e, actions);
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
        if (e.button || !total()) return;
        e.preventDefault();
        prendreFocus();
        if (k < 0) return toutChoisir();
        choisir(derniere(), k, false, {l:0, c:e.shiftKey && ancre ? ancre.c : k}, false);
      },
      oublier() { actif = ancre = null; },
      colonne: () => actif?.c,
      annoncer,
      liberer() { if (minuterie) clearTimeout(minuterie); }
    };
  }

  conteneur.onscroll = afficher;
  const observateur = new ResizeObserver(afficher);
  observateur.observe(conteneur);
  majEntetes();
  afficher();
  return {element:conteneur, elements:barre ? [barre, conteneur] : [conteneur], afficher,
    // Réception terminée ou nouveau bilan : réactiver le tri et le filtre, revoir le bandeau.
    regler(o) {
      const change = o.enCours !== reglages.enCours || o.bilan !== reglages.bilan || o.indice !== reglages.indice;
      reglages = {...reglages, ...o};
      if (change && triable) { majEntetes(); majBarre(); }
    },
    liberer:() => { observateur.disconnect(); controle?.liberer(); choix?.liberer(); }};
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
