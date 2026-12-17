"use strict";
{
  const t = PSModules.textes("jointures");
  const types = ["INNER","LEFT","RIGHT","FULL","LEFT_ONLY","RIGHT_ONLY","FULL_ONLY"];
  const baseType = type => type.split("_")[0];
  const exclusif = type => type.endsWith("_ONLY");
  const nomType = type => exclusif(type) ? baseType(type) + " " + t.sans : type === "FULL" ? "FULL OUTER" : type;
  const nomTable = a => a.alias === a.nom ? a.nom : a.nom + " (" + a.alias + ")";
  const agregats = ["COUNT", "SUM", "AVG", "MIN", "MAX"];
  const operations = ["=", "<>", "<", ">", "<=", ">=", "LIKE", "IN", "IS NULL", "IS NOT NULL", "BETWEEN"];
  const filtresSansValeur = ["IS NULL", "IS NOT NULL"];
  const triSQL = ["ASC", "DESC"];
  const enteteSql = "-- PS-SQLITE J2 ";
  const objetDnd = "application/x-ps-sqlite-objet";
  const colonneDnd = "application/x-ps-sqlite-jointures-colonne";
  const largeurCarte = 220, hauteurEntete = 52, hauteurColonne = 20;
  const formatNombre = new Intl.NumberFormat("fr-FR");
  const collateur = new Intl.Collator("fr", {numeric:true});
  const dateLocale = new Intl.DateTimeFormat("fr-FR", {dateStyle:"short",timeStyle:"medium"});
  const horodatageUtc = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z$/;
  const citer = nom => '"' + nom.replaceAll('"', '""') + '"';
  const plier = nom => nom.replace(/[A-Z]/g, c => c.toLowerCase());
  const texte = valeur => typeof valeur === "string";
  const entier = valeur => Number.isSafeInteger(valeur) && valeur > 0;
  const simple = v => v === null || typeof v === "boolean" || texte(v) || Number.isFinite(v);
  const memeColonne = (r, id, col) => r.table === id && r.colonne === col;
  const memeLien = (r, g, d) => (r.gauche === g && r.droite === d) || (r.gauche === d && r.droite === g);
  const objet = (schema, nom) => schema.find(o => o.nom === nom);
  const colonne = (o, nom) => o?.colonnes.find(c => c.nom === nom);
  const disponible = (type, cap) => types.includes(type) &&
    (["INNER","LEFT"].includes(baseType(type)) || cap?.[baseType(type).toLowerCase()] === true);
  const nouveauModele = () => ({tables:[], liens:[], criteres:[], suivant:1});

  function propositions(gauche, droite, schema) {
    const a = objet(schema,gauche.nom), b = objet(schema,droite.nom);
    if (!a || !b) return [];

    function declarees(source, cible, inverse) {
      const cles = new Map();
      for (const cle of source.cles || []) {
        if (plier(cle.table) !== plier(cible.nom)) continue;
        if (!cles.has(cle.id)) cles.set(cle.id,[]);
        cles.get(cle.id).push(cle);
      }
      const pk = cible.colonnes.filter(c => c.primaire).sort((x,y) => x.primaire - y.primaire);
      return [...cles.values()].flatMap(groupe => {
        const paires = groupe.sort((x,y) => x.ordre - y.ordre).map(cle => {
          const de = source.colonnes.find(c => plier(c.nom) === plier(cle.de))?.nom;
          const vers = cle.vers == null ? pk[cle.ordre]?.nom :
            cible.colonnes.find(c => plier(c.nom) === plier(cle.vers))?.nom;
          return inverse ? {gauche:vers,droite:de} : {gauche:de,droite:vers};
        });
        return paires.every(p => p.gauche !== undefined && p.droite !== undefined) ? paires.length ? [paires] : [] : [];
      });
    }

    function candidates(source, cible, inverse) {
      const nom = plier(cible.nom);
      const racines = new Set([nom, nom.replace(/s$/, ""), nom.replace(/ies$/, "y"),
        nom.replace(/aux$/, "al")]);
      const pk = cible.colonnes.filter(c => c.primaire);
      if (pk.length > 1) return [];
      const identite = pk[0] || cible.colonnes.find(c => plier(c.nom) === "id");
      if (!identite) return [];
      return source.colonnes.filter(c => [...racines].some(n => plier(c.nom) === n + "_id") && c !== identite)
        .map(c => inverse ? {gauche:identite.nom,droite:c.nom} : {gauche:c.nom,droite:identite.nom});
    }

    const cles = [...declarees(a,b,false), ...declarees(b,a,true)];
    const avecCles = schema.some(o => o.cles?.length);
    const relations = avecCles ? cles : rapprochements();

    function rapprochements() {
      const noms = [...candidates(a,b,false), ...candidates(b,a,true)];
      if (noms.length) return noms.map(p => [p]);

      const references = new Set(["reference", "référence"]);
      return a.colonnes.flatMap(c => {
        const nom = plier(c.nom);
        if (a !== b && !references.has(nom)) return [];
        const homonyme = b.colonnes.find(p => plier(p.nom) === nom);
        return homonyme ? [[{gauche:c.nom,droite:homonyme.nom}]] : [];
      });
    }
    const connues = new Set();
    return relations.flatMap(paires => {
      const cle = JSON.stringify(paires);
      if (connues.has(cle)) return [];
      connues.add(cle);
      return [{gauche:gauche.id,droite:droite.id,type:"INNER",paires,proposee:true,source:avecCles ? "cle" : "noms"}];
    });
  }

  function ajouterTable(modele, nom, schema, emplacement) {
    if (!objet(schema,nom)) return modele;
    const utilises = new Set(modele.tables.map(a => plier(a.alias)));
    let alias = nom, rang = 2;
    while (utilises.has(plier(alias))) alias = nom + "_" + rang++;
    const n = modele.tables.length;
    const table = {id:modele.suivant,nom,alias,x:20 + (n % 3) * 344,y:20 + Math.floor(n / 3) * 320,...emplacement};
    let suivant = modele.suivant + 1;
    const liens = modele.tables.flatMap(a => propositions(a,table,schema).map(l => ({...l,id:suivant++})));
    return {...modele,tables:[...modele.tables,table],liens:[...modele.liens,...liens],suivant};
  }

  function planifier(modele, capacites) {
    const liens = modele.liens.filter(l => !l.proposee);
    for (const lien of liens) {
      if (!types.includes(lien.type) || !disponible(lien.type,capacites)) throw Error(t.indisponible);
      if (!lien.paires.length || lien.gauche === lien.droite) throw Error(t.jointureInvalide);
    }
    function planDepuis(racine, verifierTypes) {
      const rangs = new Map([[racine.id,0]]);
      const reste = liens.slice(), ordre = [];
      while (rangs.size < modele.tables.length) {
        const index = reste.findIndex(l => {
          const g = rangs.has(l.gauche), d = rangs.has(l.droite);
          return g !== d && (!verifierTypes || g || baseType(l.type) !== "LEFT" || disponible("RIGHT",capacites));
        });
        if (index < 0) return null;
        const lien = reste.splice(index,1)[0], direct = rangs.has(lien.gauche);
        const cible = direct ? lien.droite : lien.gauche;
        const operation = baseType(lien.type);
        const type = direct ? operation : ({LEFT:"RIGHT", RIGHT:"LEFT"}[operation] || operation);
        ordre.push({cible,type,liens:[lien]});
        rangs.set(cible,ordre.length);
      }
      if (reste.length && liens.some(l => l.type !== "INNER")) throw Error(t.cycle);
      for (const lien of reste) {
        const i = Math.max(rangs.get(lien.gauche),rangs.get(lien.droite)) - 1;
        ordre[i].liens.push(lien);
      }
      return {racine,ordre};
    }
    const racines = modele.tables.slice();
    if (racines.length === 2 && liens[0]?.gauche === racines[1].id) racines.reverse();
    for (const table of racines) {
      const plan = planDepuis(table,true);
      if (plan) return plan;
    }
    if (planDepuis(modele.tables[0],false)) throw Error(t.ordreJointure);
    throw Error(t.lienManquant);
  }

  function parametre(v, numerique) {
    if (!numerique || !texte(v)) return {type:"?",v};
    const s = v.trim();
    if (/^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$/.test(s) && Number.isFinite(Number(s)))
      return {type:"CAST(? AS NUMERIC)",v:s};
    return {type:"?",v};
  }

  function generer(modele, schema, capacites, compact = false) {
    if (!modele.tables.length) return {sql:"",valeurs:[]};
    const tables = new Map(modele.tables.map(a => [a.id,a]));
    const alias = modele.tables.map(a => plier(a.alias));
    if (new Set(alias).size !== alias.length || alias.some(a => !a.trim() || a.includes("\0")))
      throw Error(t.aliasDuplique);
    const ref = (id, nom) => {
      const table = tables.get(id);
      if (!colonne(objet(schema,table?.nom),nom)) throw Error(t.colonneAbsente);
      return citer(table.alias) + "." + citer(nom);
    };
    const source = a => citer("main") + "." + citer(a.nom) + " AS " + citer(a.alias);
    const expr = r => {
      const reference = ref(r.table,r.colonne);
      return agregats.includes(r.agregat) ? r.agregat + "(" + reference + ")" : reference;
    };
    const sorties = modele.criteres.filter(r => r.sortie);
    const groupes = modele.criteres.filter(r => r.groupe && !r.agregat);
    const tris = modele.criteres.filter(r => triSQL.includes(r.tri)).sort((a,b) => a.ordre - b.ordre);
    if (modele.criteres.length && !sorties.length) throw Error(t.aucuneSortie);
    if ((groupes.length || modele.criteres.some(r => r.agregat && (r.sortie || r.op || r.tri))) &&
        [...sorties,...tris].some(r => !r.groupe && !r.agregat)) throw Error(t.groupeRequis);

    const projection = sorties.length ? sorties.map(r => expr(r) + (r.alias ? " AS " + citer(r.alias) : "")) :
      modele.tables.map(a => citer(a.alias) + ".*");
    const plan = planifier(modele,capacites);
    const sans = [];
    const lignes = ["SELECT " + projection.join(compact ? ", " : ",\n       ")];
    if (compact) lignes[0] += " FROM " + source(plan.racine);
    else lignes.push("FROM " + source(plan.racine));
    for (const etape of plan.ordre) {
      const conditions = etape.liens.flatMap(l =>
        l.paires.map(p => ref(l.gauche,p.gauche) + " = " + ref(l.droite,p.droite)));
      for (const l of etape.liens.filter(l => exclusif(l.type))) {
        // Avec des égalités reliées par AND, une paire appariée ne peut contenir
        // de NULL. Tester les côtés d’origine, même si le plan inverse le JOIN.
        const g = ref(l.gauche,l.paires[0].gauche) + " IS NULL";
        const d = ref(l.droite,l.paires[0].droite) + " IS NULL";
        sans.push(l.type === "LEFT_ONLY" ? d : l.type === "RIGHT_ONLY" ? g : "(" + g + " OR " + d + ")");
      }
      lignes.push(etape.type + " JOIN " + source(tables.get(etape.cible)) + " ON " + conditions.join(" AND "));
    }
    const valeurs = [];
    function filtres(avecAgregat) {
      let clause = "";
      for (const r of modele.criteres.filter(r => !!r.agregat === avecAgregat && operations.includes(r.op))) {
        const type = colonne(objet(schema,tables.get(r.table).nom),r.colonne).type || "";
        const numerique = r.op !== "LIKE" && (["COUNT","SUM","AVG"].includes(r.agregat) ||
          /INT|REAL|FLOA|DOUB|NUMERIC|DECIMAL|BOOL/i.test(type));
        const lier = v => {
          const p = parametre(v,numerique);
          valeurs.push(p.v);
          return p.type;
        };
        let condition = expr(r) + " " + r.op;
        if (r.op === "IN") {
          let elements;
          try { elements = lireParametres(r.valeur); } catch { throw Error(t.listeInvalide); }
          if (!elements.length) throw Error(t.listeInvalide);
          condition += " (" + elements.map(lier).join(", ") + ")";
        } else if (r.op === "BETWEEN") condition += " " + lier(r.valeur) + " AND " + lier(r.valeur2);
        else if (!filtresSansValeur.includes(r.op)) condition += " " + lier(r.valeur);
        clause = clause ? "(" + clause + (r.combinaison === "OR" ? " OR " : " AND ") + condition + ")" : condition;
      }
      return clause;
    }
    const where = filtres(false), having = filtres(true);
    if (where) sans.push(where);
    if (sans.length) lignes.push("WHERE " + sans.join(" AND "));
    if (groupes.length) lignes.push("GROUP BY " + groupes.map(expr).join(", "));
    if (having) lignes.push("HAVING " + having);
    if (tris.length) lignes.push("ORDER BY " + tris.map(r => expr(r) + " " + r.tri).join(", "));
    return {sql:lignes.join("\n") + ";",valeurs};
  }

  function lireParametres(s) {
    const valeurs = JSON.parse(s);
    if (!Array.isArray(valeurs) || !valeurs.every(simple)) throw Error(t.parametresInvalides);
    return valeurs;
  }

  function lireFichierSql(s) {
    if (!s.startsWith(enteteSql)) return {sql:s,valeurs:[]};
    const fin = s.search(/[\r\n]/);
    if (fin < 0) throw Error(t.parametresInvalides);
    return {sql:s.slice(fin).replace(/^(?:\r\n|\r|\n)/,""),valeurs:lireParametres(s.slice(enteteSql.length,fin))};
  }

  const plafondValide = n => entier(n) && n <= 100000;

  function lireEtat(s, schema) {
    const contenu = JSON.parse(s);
    const m = contenu.modele;
    if (contenu.format !== "PS-SQLITE-J2" || contenu.version !== 1 || !m ||
        ![m.tables,m.liens,m.criteres].every(Array.isArray) || !entier(m.suivant)) throw Error(t.fichierInvalide);
    const ids = [...m.tables,...m.liens,...m.criteres].map(e => e?.id);
    const table = id => objet(schema,m.tables.find(a => a.id === id)?.nom);
    const chaine = v => texte(v) && !v.includes("\0");
    if (ids.some(id => !entier(id) || id >= m.suivant) || new Set(ids).size !== ids.length ||
        m.tables.some(a => !table(a.id) || !chaine(a.alias) ||
          [a.x,a.y].some(v => !Number.isFinite(v) || v < 0 || v > 100000)) ||
        m.liens.some(l => l.gauche === l.droite || !types.includes(l.type) ||
          typeof l.proposee !== "boolean" || !Array.isArray(l.paires) || !l.paires.length ||
          l.paires.some(p => !p || !colonne(table(l.gauche),p.gauche) || !colonne(table(l.droite),p.droite))) ||
        m.criteres.some(r => !colonne(table(r.table),r.colonne) || !chaine(r.alias) ||
          typeof r.sortie !== "boolean" || typeof r.groupe !== "boolean" ||
          !["",...agregats].includes(r.agregat) || !["",...operations].includes(r.op) ||
          !["",...triSQL].includes(r.tri) || !["AND","OR"].includes(r.combinaison) ||
          !texte(r.valeur) || !texte(r.valeur2) || !entier(r.ordre)) ||
        !["visuel","texte"].includes(contenu.mode) || !texte(contenu.sql) ||
        !texte(contenu.parametres) || (contenu.plafond !== null && !plafondValide(contenu.plafond)) ||
        ![";",",","\t","|"].includes(contenu.separateur) || typeof contenu.bom !== "boolean" ||
        !["utf8","utf16le"].includes(contenu.encodage ?? "utf8"))
      throw Error(t.fichierInvalide);
    return contenu;
  }

  if (typeof module !== "undefined" && module.exports)
    module.exports = {nouveauModele,ajouterTable,propositions,generer,lireFichierSql,lireEtat};

  if (typeof window !== "undefined") {
    const {h,Component} = preact;
    const bouton = (libelle, fn, options = {}) => h("button",{
      type:"button",class:"btn btn-discret btn-petit",onClick:fn,...options
    },libelle);
    const dessins = {
      ajouter:"M8 2v12M2 8h12", modifier:"M2 14l1-4 9-9 3 3-9 9zM10 3l3 3",
      supprimer:"M2 4h12M6 4V2h4v2M4 4l1 10h6l1-10M7 7v4M9 7v4",
      executer:"M4 2l9 6-9 6z", compter:"M2 6h12M2 10h12M7 2L5 14M11 2L9 14",
      arreter:"M3 3h10v10H3z", valider:"M2 8l4 4 8-9"
    };
    const icone = nom => h("svg",{width:15,height:15,viewBox:"0 0 16 16","aria-hidden":"true"},
      h("path",{d:dessins[nom],stroke:"currentColor",fill:["executer","arreter"].includes(nom) ? "currentColor" : "none",
        "stroke-width":1.7,"stroke-linejoin":"round","stroke-linecap":"round"}));
    const action = (nom,libelle,fn,options={}) => bouton([icone(nom),libelle],fn,{
      class:"btn j2-action j2-" + nom + (["executer","valider","compter"].includes(nom) ? " btn-principal" : ""),...options
    });
    const liste = (libelle, valeur, fn, options, extra = {}) => h("select",{
      class:"liste compacte","aria-label":libelle,value:valeur,onChange:e => fn(e.currentTarget.value),...extra
    },options.map(([v,l,indisponible]) => h("option",{
      key:v,value:v,disabled:!!indisponible,title:indisponible || undefined
    },l)));
    const saisie = (libelle, valeur, fn, extra = {}) => h("input",{
      class:"saisie","aria-label":libelle,value:valeur,onInput:e => fn(e.currentTarget.value),...extra
    });
    const coche = (libelle, active, fn, extra = {}) => h("input",{
      type:"checkbox","aria-label":libelle,checked:active,onChange:e => fn(e.currentTarget.checked),...extra
    });
    const bande = (...enfants) => h("div",{class:"jeu-titre j2-bande"},...enfants);
    const titre = texte => h("strong",null,texte);
    const ligne = (...enfants) => h("div",{class:"j2-ligne"},...enfants);
    const lib = (texte, champ) => h("label",{class:"j2-libelle"},texte,champ);
    const vide = texte => h("p",{class:"j2-vide"},texte);
    const valeurTexte = v => v === null ? "" : typeof v === "object" ? (v.base64 ?? JSON.stringify(v)) : String(v);
    const colonneLibelle = (a, nom) => a.alias + "." + nom;
    const routeApercu = "modules/jointures/apercu";
    let prochainOnglet = 0, capPromise;

    async function demander(route, corps, sql = "") {
      let rep, json;
      try {
        rep = await fetch("/api/" + route,corps === undefined ? undefined : {
          method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(corps)
        });
        json = await rep.json();
      } catch { throw Error(t.connexion); }
      if (!rep.ok) {
        const erreur = Error(json.erreur || t.erreur);
        if (Number.isInteger(json.position) && json.position >= 0 && sql) {
          const octets = new TextEncoder().encode(sql);
          const prefixe = new TextDecoder().decode(octets.subarray(0,json.position));
          erreur.index = prefixe.length;
          erreur.message = messagePosition(erreur.message,prefixe);
        }
        throw erreur;
      }
      return json;
    }

    function messagePosition(message,prefixe) {
      const lignes = prefixe.split(/\r\n?|\n/);
      return message + " (" + t.position + " " + lignes.length + ", " + t.positionColonne +
        " " + ([...lignes.at(-1)].length + 1) + ")";
    }

    function fichier(nom, contenu, type) {
      const url = URL.createObjectURL(new Blob([contenu],{type}));
      const a = document.createElement("a");
      a.href = url;
      a.download = nom;
      a.click();
      setTimeout(() => URL.revokeObjectURL(url),1000);
    }

    function valeurDnd(e, type) {
      try { return JSON.parse(e.dataTransfer.getData(type)); } catch { return null; }
    }

    function inverseLien(l) {
      return {...l,gauche:l.droite,droite:l.gauche,
        paires:l.paires.map(p => ({gauche:p.droite,droite:p.gauche}))};
    }

    // Deux cercles de rayon 20, distants de 24. Les trois régions sont disjointes.
    function venn(type) {
      const cote = baseType(type);
      const zone = (d,active) => h("path",{d,class:active ? "j2-retenue" : "j2-ecartee"});
      return h("svg",{class:"j2-venn",viewBox:"0 0 68 44","aria-hidden":"true"},
        zone("M34 6A20 20 0 1 0 34 38A20 20 0 0 1 34 6Z",cote === "LEFT" || cote === "FULL"),
        zone("M34 6A20 20 0 1 1 34 38A20 20 0 0 0 34 6Z",cote === "RIGHT" || cote === "FULL"),
        zone("M34 6A20 20 0 0 1 34 38A20 20 0 0 1 34 6Z",!exclusif(type)));
    }

    class Concepteur extends Component {
      constructor(props) {
        super(props);
        const schema = props.contexte.schema;
        const modele = ajouterTable(nouveauModele(),props.donnees?.nom,schema);
        this.numero = props.donnees.numero;
        this.editeur = creerEditeur("",() => this.setState({sql:this.editeur.texte()}));
        this.state = {selection:null,comptage:null,bilan:null,tailles:[42,19,17,22],taillesTexte:[50,50],
          schema,modele,capacites:null,mode:"visuel",sql:"",parametres:"[]",plafond:"",
          separateur:";",bom:true,encodage:"utf8",datesLocales:true,choixTable:"",lien:null,nomVue:null,erreur:"",info:"",
          resultats:null,jeu:0,tri:-1,sens:1,filtre:"",champFiltre:-1,occupe:false,sortie:"resultats"};
      }

      componentDidMount() {
        this.props.donnees.concepteur = this;
        document.addEventListener("keydown",this.clavier);
        capPromise ||= demander("modules/jointures/capacites").catch(e => { capPromise = null; throw e; });
        capPromise.then(capacites => this.setState({capacites})).catch(e => {
          this.setState({capacites:{right:false,full:false,erreur:e.message}});
          this.signaler(e);
        });
        if (!this.state.schema.length) this.chargerSchemaLocal().catch(e => this.signaler(e));
      }

      componentDidUpdate(anciennesProps) {
        if (this.dialogue && !this.dialogue.open) this.dialogue.showModal();
        if (!this.state.lien && this.retourLien) {
          this.retourLien.focus?.();
          this.retourLien = null;
        }
        const {schema} = this.props.contexte;
        if (schema.length && schema !== anciennesProps.contexte.schema) this.setState({schema});
      }

      componentWillUnmount() {
        document.removeEventListener("keydown",this.clavier);
        this.arreterComptage();
        delete this.props.donnees.concepteur;
      }

      clavier = e => {
        if (e.key !== "F5" || !this.base || this.base.closest("[hidden]")) return;
        e.preventDefault();
        if (!e.repeat && !this.state.lien && !document.querySelector?.("dialog[open]")) this.executer();
      };

      async chargerSchemaLocal() {
        const schema = await demander("schema?id=" + encodeURIComponent(this.props.contexte.session.id));
        if (!this.props.contexte.schema.length) this.setState({schema});
      }

      signaler = e => {
        this.setState({erreur:e.message,info:"",sortie:"messages"});
        if (Number.isInteger(e.index)) {
          const sql = this.state.mode === "texte" ? this.state.sql : this.editeur.texte();
          const index = sql.slice(0,e.index).replace(/\r\n?/g,"\n").length;
          this.editeur.aller(index,index + 1);
        }
      };

      agir = async (fn, occuper = false) => {
        if (occuper && this.enCours) return;
        if (occuper) this.enCours = true;
        this.setState({erreur:"",info:"",...(occuper ? {occupe:true} : {})});
        try { await fn(); }
        catch (e) { this.signaler(e); }
        finally {
          if (occuper) {
            this.enCours = false;
            this.setState({occupe:false});
          }
        }
      };

      changerModele(fn) {
        this.setState(({modele}) => ({modele:fn(modele)}));
      }

      mettreTable(id, changes) {
        this.changerModele(m => ({...m,tables:m.tables.map(a => a.id === id ? {...a,...changes} : a)}));
      }

      enleverTable(id) {
        this.setState(({modele:m,lien}) => ({
          modele:{...m,tables:m.tables.filter(a => a.id !== id),criteres:m.criteres.filter(r => r.table !== id),
            liens:m.liens.filter(l => l.gauche !== id && l.droite !== id)},
          lien:lien?.gauche === id || lien?.droite === id ? null : lien
        }));
      }

      poserTable(nom, emplacement) {
        this.setState(({modele,schema}) => ({modele:ajouterTable(modele,nom,schema,emplacement)}));
      }

      critere(id, nom, sortie, nouvelleLigne = false) {
        this.changerModele(m => {
          if (!nouvelleLigne && m.criteres.some(r => memeColonne(r,id,nom)))
            return {...m,criteres:m.criteres.map(r => memeColonne(r,id,nom) ? {...r,sortie} : r)};
          const r = {id:m.suivant,table:id,colonne:nom,alias:"",sortie,tri:"",ordre:m.criteres.length + 1,
            op:"",valeur:"",valeur2:"",combinaison:"AND",groupe:false,agregat:""};
          return {...m,suivant:m.suivant + 1,criteres:[...m.criteres,r]};
        });
      }

      changerCritere(id, changes) {
        this.changerModele(m => ({...m,criteres:m.criteres.map(r => r.id === id ? {...r,...changes} : r)}));
      }

      ouvrirLien(lien = null) {
        this.retourLien = document.activeElement;
        const [g,d] = this.state.modele.tables;
        this.setState({erreur:"",bilan:null,selection:lien?.id ?? null,lien:lien ? {...lien,paires:lien.paires.map(p => ({...p}))} :
          {gauche:g.id,droite:d.id,type:"INNER",paires:[{gauche:"",droite:""}]}});
      }

      deposerColonne(e, a, nom) {
        const de = valeurDnd(e,colonneDnd);
        if (!de || de.onglet !== this.numero || de.table === a.id) return;
        e.preventDefault();
        e.stopPropagation();
        const {modele:m,schema} = this.state;
        const source = m.tables.find(b => b.id === de.table);
        if (!source || !colonne(objet(schema,source.nom),de.colonne)) return;
        const existant = m.liens.find(l => !l.proposee && memeLien(l,source.id,a.id));
        const paire = {gauche:de.colonne,droite:nom};
        if (!existant) {
          this.ouvrirLien({gauche:source.id,droite:a.id,type:"INNER",paires:[paire]});
          return;
        }
        const ajout = existant.gauche === source.id ? paire : {gauche:nom,droite:de.colonne};
        const present = existant.paires.some(p => p.gauche === ajout.gauche && p.droite === ajout.droite);
        this.ouvrirLien({...existant,paires:present ? existant.paires : [...existant.paires,ajout]});
      }

      enregistrerLien = () => {
        const {lien,modele:m,schema,capacites} = this.state;
        const a = m.tables.find(a => a.id === lien.gauche), b = m.tables.find(b => b.id === lien.droite);
        const uniques = new Set(lien.paires.map(p => JSON.stringify([p.gauche,p.droite])));
        if (!a || !b || a.id === b.id || !lien.paires.length || uniques.size !== lien.paires.length ||
            lien.paires.some(p => !colonne(objet(schema,a.nom),p.gauche) || !colonne(objet(schema,b.nom),p.droite))) {
          this.signaler(Error(t.jointureInvalide));
          return;
        }
        if (!disponible(lien.type,capacites)) { this.signaler(Error(t.indisponible)); return; }
        if (m.liens.some(l => l.id !== lien.id && !l.proposee && memeLien(l,a.id,b.id))) {
          this.signaler(Error(t.relationExistante));
          return;
        }
        const garde = l => l.id !== lien.id && !(l.proposee && memeLien(l,a.id,b.id));
        const valide = {...lien,id:lien.id ?? m.suivant,proposee:false};
        // Une modification conserve l’ordre dans lequel les jointures sont assemblées.
        const liens = m.liens.flatMap(l => l.id === lien.id ? [valide] : garde(l) ? [l] : []);
        if (!m.liens.some(l => l.id === lien.id)) liens.push(valide);
        this.setState({selection:valide.id,modele:{...m,liens,suivant:lien.id == null ? m.suivant + 1 : m.suivant},lien:null,erreur:""});
      };

      changerLien(changes) {
        this.setState(({lien,bilan}) => ({lien:{...lien,...changes},erreur:"",bilan:changes.type ? bilan : null}));
      }

      fermerLien = () => {
        this.arreterComptage();
        this.setState({lien:null,erreur:""});
      };

      supprimerLien(l) {
        const alias = id => this.state.modele.tables.find(a => a.id === id).alias;
        if (!window.confirm(t.confirmerSuppression + " " + alias(l.gauche) + " · " + nomType(l.type) + " · " +
            alias(l.droite) + " ?")) return;
        this.setState(({modele:m}) => ({modele:{...m,liens:m.liens.filter(r => r.id !== l.id)},
          selection:null,lien:null,erreur:""}));
      }

      arreterComptage = () => {
        const jeton = this.jeton;
        if (!jeton) return;
        this.jeton = null;
        this.setState({comptage:null,bilan:null});
        demander("modules/jointures/compter",{id:this.props.contexte.session.id,jeton,arreter:true})
          .catch(e => this.signaler(e));
      };

      compter = async () => {
        const {lien:l,modele:m} = this.state;
        const table = id => m.tables.find(a => a.id === id).nom;
        const jeton = this.jeton = crypto.randomUUID();
        this.setState({comptage:jeton,bilan:null,erreur:""});
        try {
          const bilan = await demander("modules/jointures/compter",{id:this.props.contexte.session.id,
            jeton,gauche:table(l.gauche),droite:table(l.droite),paires:l.paires});
          if (this.jeton === jeton) this.setState({bilan});
        } catch (e) {
          if (this.jeton === jeton) this.setState({erreur:e.message});
        } finally {
          if (this.jeton === jeton) {
            this.jeton = null;
            this.setState({comptage:null});
          }
        }
      };

      deplacer(e, a) {
        if (e.button !== 0) return;
        const poignee = e.currentTarget;
        const point = [e.clientX,e.clientY];
        poignee.setPointerCapture(e.pointerId);
        poignee.onpointermove = evt => this.mettreTable(a.id,{
          x:Math.min(100000,Math.max(0,Math.round(a.x + evt.clientX - point[0]))),
          y:Math.min(100000,Math.max(0,Math.round(a.y + evt.clientY - point[1])))
        });
        poignee.onlostpointercapture = () => { poignee.onpointermove = null; };
      }

      visuel() {
        const {modele,schema,capacites} = this.state;
        return generer(modele,schema,capacites);
      }

      requete() {
        const {mode,sql,parametres} = this.state;
        if (mode === "visuel") return this.visuel();
        let valeurs;
        try { valeurs = lireParametres(parametres); }
        catch { throw Error(t.parametresInvalides); }
        return {sql,valeurs};
      }

      executer = () => this.agir(async () => {
        const {sql,valeurs} = this.requete(), plafond = this.plafond();
        if (!sql.trim()) return;
        this.setState({resultats:null,sortie:"resultats",jeu:0,tri:-1,sens:1,filtre:"",champFiltre:-1});
        const {api,session:{id}} = this.props.contexte;
        const jeton = crypto.randomUUID(), jeux = [];
        let finir, rappel;
        const fin = new Promise(ok => finir = ok);
        const execution = this.execution = {id,jeton,fin};
        const publier = () => this.setState({resultats:{jeux:jeux.map(j => ({...j}))}});
        try {
          const bilan = await api(routeApercu,{id,jeton,sql,valeurs,plafond,flux:true},false,paquet => {
            LectureSQL.ajouter(jeux,paquet);
            rappel ??= setTimeout(() => { rappel = null; publier(); },80);
          });
          this.setState({resultats:LectureSQL.terminer(jeux,bilan)});
          const diagnostic = bilan.messages.find(m => m.erreur);
          if (diagnostic) {
            const {position,code} = diagnostic;
            const e = Error(position < 0 ? diagnostic.erreur : messagePosition(diagnostic.erreur,sql.slice(0,position)));
            if (position >= 0 && this.editeur.texte() === sql.replace(/\r\n?/g,"\n")) e.index = position;
            if (code === 9 && jeux.length) this.setState({erreur:e.message});
            else this.signaler(e);
          }
        } catch (e) {
          if (jeux.length) { jeux.at(-1).partiel = true; publier(); }
          throw e;
        } finally {
          clearTimeout(rappel);
          this.execution = null;
          finir();
        }
      },true);

      arreter = async () => {
        const execution = this.execution;
        if (!execution) return;
        const {id,jeton,fin} = execution;
        const {api} = this.props.contexte;
        execution.arret ??= LectureSQL.interrompre(() => this.execution === execution,
          () => api(routeApercu,{id,jeton,arreter:true}),fin);
        try { await execution.arret; }
        catch (e) { execution.arret = null; throw e; }
      };

      plafond() {
        if (this.state.plafond === "") return null;
        const plafond = Number(this.state.plafond);
        if (!plafondValide(plafond)) throw Error(t.plafondInvalide);
        return plafond;
      }

      exporter = () => this.agir(async () => {
        const {sql,valeurs} = this.requete(), {separateur,bom,encodage} = this.state;
        const id = this.props.contexte.session.id;
        const {ticket} = await demander("modules/jointures/export",{id,sql,valeurs,separateur,bom,encodage},sql);
        const a = document.createElement("a");
        a.href = "/api/modules/jointures/export?" + new URLSearchParams({id,ticket});
        a.click();
        this.setState({info:t.exportLance});
      },true);

      creerVue = e => {
        e.preventDefault();
        return this.agir(async () => {
          const nom = this.state.nomVue.trim();
          if (!nom || nom.length > 255 || /^sqlite_/i.test(nom) || /[\u0000-\u001f\u007f]/.test(nom))
            throw Error(t.nomInvalide);
          const {sql,valeurs} = this.requete();
          const id = this.props.contexte.session.id;
          const rep = await demander("modules/jointures/vue",{id,sql,valeurs,nom,confirmation:true},sql);
          this.setState({nomVue:null,info:t.vueCreee + " · " + rep.nom});
          if (!await this.props.contexte.actualiserSchema()) await this.chargerSchemaLocal();
        },true);
      };

      enregistrerSql = () => this.agir(() => {
        const {sql,valeurs} = this.requete();
        const enregistrement = valeurs.length ? enteteSql + JSON.stringify(valeurs) + "\n" + sql : sql;
        fichier("requete.sql",enregistrement,"text/plain;charset=utf-8");
      });

      enregistrerEtat = () => this.agir(() => {
        const {modele,mode,sql,parametres,separateur,bom,encodage} = this.state;
        const plafond = this.plafond();
        const contenu = {format:"PS-SQLITE-J2",version:1,modele,mode,sql,parametres,plafond,separateur,bom,encodage};
        fichier("requete.j2.json",JSON.stringify(contenu,null,2),"application/json;charset=utf-8");
      });

      ouvrirFichier = e => {
        const f = e.currentTarget.files[0];
        e.currentTarget.value = "";
        if (!f) return;
        this.agir(async () => {
          const contenu = await f.text();
          const reste = {selection:null,lien:null,nomVue:null,resultats:null,sortie:"resultats",choixTable:""};
          if (/\.json$/i.test(f.name)) {
            let etat;
            try { etat = lireEtat(contenu,this.state.schema); } catch { throw Error(t.fichierInvalide); }
            const {modele,mode,sql,parametres,plafond,separateur,bom,encodage = "utf8"} = etat;
            this.setState({...reste,modele,mode,sql,parametres,plafond:plafond ?? "",separateur,bom,encodage});
          } else {
            const {sql,valeurs} = lireFichierSql(contenu);
            this.setState({...reste,modele:nouveauModele(),mode:"texte",sql,parametres:JSON.stringify(valeurs)});
          }
        });
      };

      basculer = () => this.agir(() => {
        if (this.state.mode === "visuel") {
          let requete;
          try { requete = this.visuel(); } catch { requete = {sql:"",valeurs:[]}; }
          this.setState({mode:"texte",sql:requete.sql,parametres:JSON.stringify(requete.valeurs)},() => this.editeur.aller(0));
          return;
        }
        let identique = false;
        try {
          const requete = this.visuel();
          identique = requete.sql === this.state.sql && JSON.stringify(requete.valeurs) === this.state.parametres;
        } catch {}
        if (identique || !this.state.sql.trim() || window.confirm(t.texteModifie)) this.setState({mode:"visuel"});
      });

      couleur(id) {
        const rang = this.state.modele.tables.findIndex(a => a.id === id);
        return "var(--j2-table-" + rang % 8 + ")";
      }

      rendreTrait(l,table) {
        const {selection,schema,modele} = this.state;
        const g = table(l.gauche), d = table(l.droite);
        const gauche = g.x <= d.x, sens = gauche ? 1 : -1;
        const proches = Math.abs(g.x-d.x) < largeurCarte + 36;
        const x = g.x + (gauche || proches ? largeurCarte : 0);
        const y = d.x + (!gauche || proches ? largeurCarte : 0);
        const milieu = proches ? Math.max(x,y) + 56 : (x+y)/2;
        // Dégager l’étiquette des cartes intercalées ou trop rapprochées.
        const bas = a => a.y + hauteurEntete + (objet(schema,a.nom)?.colonnes.length || 0)*hauteurColonne;
        const obstacles = modele.tables.filter(a => a !== g && a !== d &&
          a.x < Math.max(x,y) && a.x+largeurCarte > Math.min(x,y) &&
          a.y < Math.max(bas(g),bas(d)) && bas(a) > Math.min(g.y,d.y));
        const contour = !proches && (Math.abs(x-y)<94 || obstacles.length);
        const haut = Math.min(g.y,d.y,...obstacles.map(a => a.y));
        const passage = haut >= 20 ? haut-10 : Math.max(...[g,d,...obstacles].map(bas))+12;
        const ordonnee = (a,nom) => {
          const index = objet(schema,a.nom)?.colonnes.findIndex(c => c.nom === nom) ?? -1;
          return index < 0 ? null : a.y + 1 + hauteurEntete + (index + .5) * hauteurColonne;
        };
        const selectionne = l.id === selection;
        const operation = baseType(l.type);
        const etiquette = operation + (exclusif(l.type) ? " ≠" : "");
        const details = l.paires.map(p => colonneLibelle(g,p.gauche) + " = " + colonneLibelle(d,p.droite)).join(" · ");
        const nom = (l.proposee ? t.proposee + " · " : "") + nomType(l.type) + " · " + details;
        const extremite = (xx,yy,signe,fleche,couleur) => fleche ?
          h("polygon",{points:"0,0 11,-6 11,6",transform:"translate("+xx+" "+yy+") scale("+signe+" 1)",fill:couleur}) :
          h("circle",{cx:xx+3*signe,cy:yy,r:3.5,fill:couleur});
        const choisir = () => this.setState({selection:l.id});
        return h("g",{key:l.id,tabindex:0,role:"button","aria-label":nom,"aria-pressed":selectionne,
          class:"j2-trait" + (l.proposee ? " j2-proposition" : "") + (selectionne ? " j2-selection" : ""),
          onClick:e => { e.currentTarget.focus(); choisir(); },
          onDblClick:() => this.ouvrirLien(l),
          onKeyDown:e => {
            if (e.key === " ") { e.preventDefault(); choisir(); }
            if (e.key === "Enter") { e.preventDefault(); this.ouvrirLien(l); }
          }},
          h("title",null,nom),
          l.paires.map((p,i) => {
            const sg = ordonnee(g,p.gauche), sd = ordonnee(d,p.droite);
            if (sg === null || sd === null) return null;
            const mx = milieu + (i % 2 ? 1 : -1) * Math.ceil(i/2)*8, my = (sg+sd)/2;
            const niveau = contour ? passage : my;
            const trajet = (origine,h,signe) => "M"+origine+" "+h+" H"+
              (contour ? origine+signe*18 : mx)+" V"+niveau+" H"+mx;
            const debut = trajet(x,sg,sens), fin = trajet(y,sd,-sens);
            const segment = (path,id) => h("path",{d:path,class:"j2-segment",style:{stroke:this.couleur(id)}});
            return h("g",{key:i},
              h("path",{d:debut+" "+fin,class:"j2-cible"}),
              segment(debut,g.id),segment(fin,d.id),
              extremite(x,sg,proches ? 1 : sens,["LEFT","FULL"].includes(operation),this.couleur(g.id)),
              extremite(y,sd,proches ? 1 : -sens,["RIGHT","FULL"].includes(operation),this.couleur(d.id)),
              i ? null : h("g",{class:"j2-etiquette",transform:"translate("+mx+" "+niveau+")"},
                h("rect",{x:-32,y:-10,width:64,height:20,rx:5}),
                h("text",{"text-anchor":"middle",y:4},etiquette)));
          }));
      }

      rendreDiagramme() {
        const {modele:m,schema,choixTable,selection} = this.state;
        const table = id => m.tables.find(a => a.id === id);
        const actif = m.liens.find(l => l.id === selection);
        const largeur = Math.max(0,...m.tables.map(a => a.x + largeurCarte + 96));
        const hauteur = Math.max(0,...m.tables.map(a =>
          a.y + hauteurEntete + (objet(schema,a.nom)?.colonnes.length || 0) * hauteurColonne + 24));
        const cartes = m.tables.map(a => {
          const o = objet(schema,a.nom);
          return h("div",{key:a.id,class:"carte-table j2-table",style:{left:a.x,top:a.y,width:largeurCarte,"--j2-table":this.couleur(a.id)}},
            h("div",{class:"ct-entete"},
              h("button",{type:"button",class:"j2-poignee",title:t.deplacer + " · " + a.nom,
                onPointerDown:e => this.deplacer(e,a)},a.nom),
              Number.isInteger(o?.nombre) ? h("span",{class:"lignes"},formatNombre.format(o.nombre)) : null,
              action("supprimer",null,() => this.enleverTable(a.id),{"aria-label":t.supprimer + " " + a.alias,title:t.supprimer})),
            h("div",{class:"j2-alias"},
              saisie(t.aliasTable + " · " + a.nom,a.alias,v => this.mettreTable(a.id,{alias:v}),{title:t.aliasTable})),
            o?.colonnes.map(c => h("div",{key:c.nom,class:"ct-col" + (c.primaire ? " pk" : "")},
              coche(t.selectionColonne + " " + colonneLibelle(a,c.nom),
                m.criteres.some(r => memeColonne(r,a.id,c.nom) && r.sortie),v => this.critere(a.id,c.nom,v)),
              h("span",{draggable:true,class:"j2-colonne",title:colonneLibelle(a,c.nom),
                onDragStart:e => {
                  e.dataTransfer.effectAllowed = "link";
                  e.dataTransfer.setData(colonneDnd,JSON.stringify({onglet:this.numero,table:a.id,colonne:c.nom}));
                },
                onDragOver:e => {
                  if (e.dataTransfer.types.includes(colonneDnd)) {
                    e.preventDefault();
                    e.dataTransfer.dropEffect = "link";
                  }
                },
                onDrop:e => this.deposerColonne(e,a,c.nom)
              },c.nom),
              h("span",{class:"type",title:c.type},c.type))));
        });
        return h("section",{key:"diagramme",class:"j2-panneau j2-diagramme",onKeyDown:e => {
          if (e.key === "Delete" && actif && !e.repeat && !e.target.closest("input,textarea,select")) {
            e.preventDefault();
            this.supprimerLien(actif);
          }
        }},
          bande(titre(t.diagramme),h("span",{class:"pousse"}),
            liste(t.choisirTable,choixTable,v => this.setState({choixTable:v}),
              [["",t.choisirTable],...schema.map(o => [o.nom,o.nom])]),
            action("ajouter",t.ajouter,() => this.poserTable(choixTable),{disabled:!choixTable}),
            action("ajouter",t.ajouterJointure,() => this.ouvrirLien(),{disabled:m.tables.length < 2}),
            action("modifier",t.modifier,() => this.ouvrirLien(actif),{disabled:!actif}),
            action("supprimer",t.supprimer,() => this.supprimerLien(actif),{disabled:!actif,"aria-keyshortcuts":"Delete"})),
          h("div",{class:"diagramme j2-plateau",
            onDragOver:e => {
              if (e.dataTransfer.types.includes(objetDnd)) {
                e.preventDefault();
                e.dataTransfer.dropEffect = "copy";
              }
            },
            onDrop:e => {
              const data = valeurDnd(e,objetDnd);
              if (!data || this.props.contexte.session.id !== data.id) return;
              e.preventDefault();
              const zone = e.currentTarget.getBoundingClientRect();
              this.poserTable(data.nom,{
                x:Math.min(100000,Math.max(0,Math.round(e.clientX-zone.left+e.currentTarget.scrollLeft-42))),
                y:Math.min(100000,Math.max(0,Math.round(e.clientY-zone.top+e.currentTarget.scrollTop-14)))
              });
            }},
            h("div",{class:"j2-surface",style:{width:largeur,height:hauteur}},
              h("svg",{class:"relations","aria-label":t.relations},
                m.liens.map(l => this.rendreTrait(l,table))),
              cartes,
              !cartes.length ? vide(t.videDiagramme) : null)),
          m.liens.length ? h("div",{class:"j2-liens"},m.liens.map(l => {
            const g = table(l.gauche).alias, d = table(l.droite).alias;
            const source = l.source === "cle" ? t.sourceCle : t.sourceNoms;
            const texte = g + " " + nomType(l.type) + " " + d;
            const details = l.paires.map(p => g+"."+p.gauche+" = "+d+"."+p.droite).join(" · ");
            return bouton((l.proposee ? t.proposee + " · " : "") + texte,
              () => this.ouvrirLien(l),{key:l.id,title:l.proposee ? source + " · " + details : details,
                "aria-pressed":l.id === selection,class:"btn btn-discret btn-petit" + (l.proposee ? " j2-proposition" : "")});
          })) : m.tables.length > 1 ? vide(t.glisserColonnes) : null);
      }

      rendreLien() {
        const {lien:l,modele:m,schema,capacites,comptage,bilan,erreur,occupe} = this.state;
        const optionsTables = m.tables.map(a => [String(a.id),nomTable(a)]);
        const g = m.tables.find(a => a.id === l.gauche), d = m.tables.find(a => a.id === l.droite);
        const gauche = nomTable(g), droite = nomTable(d);
        const complet = l.paires.every(p => p.gauche && p.droite);
        const raison = type => disponible(type,capacites) ? "" : capacites?.erreur || (capacites ? t.indisponible : t.capacites);
        const choix = type => {
          let sql, aide = t.completer;
          if (complet) {
            try {
              const paire = {tables:[g,d],liens:[{...l,type,proposee:false}],criteres:[]};
              sql = generer(paire,schema,{right:true,full:true},true).sql;
            } catch (e) { aide = e.message; }
          }
          const phrase = t.phrases[type].replace(/\{(g|d)\}/g,(_,cle) => cle === "g" ? gauche : droite);
          return h("label",{key:type,class:"j2-choix" + (l.type === type ? " j2-actif" : "") +
              (raison(type) ? " j2-indisponible" : "")},
            h("input",{type:"radio",name:"j2-type-"+this.numero,value:type,checked:l.type === type,
              disabled:!!raison(type),onChange:() => this.changerLien({type})}),
            venn(type),
            h("span",{class:"j2-description"},titre(nomType(type)),h("span",null,phrase),
              raison(type) ? h("span",{class:"j2-raison"},raison(type)) : null),
            sql ? h("code",null,EditeurSQL.extrait(sql)) : h("span",{class:"j2-aide-sql"},aide));
        };
        const champs = id => {
          const a = m.tables.find(a => a.id === id);
          return [["",t.choisirColonne],...(objet(schema,a?.nom)?.colonnes || []).map(c => [c.nom,c.nom])];
        };
        const changerTable = (cote,id) => {
          if (l[cote] === Number(id)) return;
          const autre = cote === "gauche" ? "droite" : "gauche";
          if (l[autre] === Number(id)) this.changerLien(inverseLien(l));
          else this.changerLien({[cote]:Number(id),paires:l.paires.map(p => ({...p,[cote]:""}))});
        };
        const changerPaire = (index,cote,v) =>
          this.changerLien({paires:l.paires.map((p,j) => index === j ? {...p,[cote]:v} : p)});
        const bilanTexte = bilan ? [
          [t.correspondances,bilan.correspondances],[gauche + " · " + t.sans,bilan.gauche],
          [droite + " · " + t.sans,bilan.droite]
        ].map(([label,n]) => h("span",null,label," ",titre(formatNombre.format(n)))) : null;
        return h("dialog",{class:"j2-edition-lien",ref:e => { this.dialogue = e; },"aria-label":t.jointure,
            onCancel:e => { e.preventDefault(); this.fermerLien(); }},
          h("div",{class:"j2-dialogue-titre"},titre(t.jointure),h("span",null,t.portee)),
          h("div",{class:"j2-corps"},
            h("fieldset",{class:"j2-paires",disabled:!!comptage},
              ligne(lib(t.gauche,liste(t.gauche,String(l.gauche),v => changerTable("gauche",v),optionsTables)),
                lib(t.droite,liste(t.droite,String(l.droite),v => changerTable("droite",v),optionsTables)),
                bouton(t.inverser,() => this.changerLien(inverseLien(l)))),
              l.paires.map((p,i) => ligne(
                liste(t.colonneGauche,p.gauche,v => changerPaire(i,"gauche",v),champs(l.gauche)),
                h("span",{"aria-hidden":"true"},"="),
                liste(t.colonneDroite,p.droite,v => changerPaire(i,"droite",v),champs(l.droite)),
                action("supprimer",null,() => this.changerLien({paires:l.paires.filter((_,j) => j !== i)}),
                  {"aria-label":t.supprimerPaire+" "+(i+1),title:t.supprimerPaire,disabled:l.paires.length === 1}),
                i === l.paires.length-1 ? action("ajouter",t.paire,() =>
                  this.changerLien({paires:[...l.paires,{gauche:"",droite:""}]})) : null))),
            h("div",{class:"j2-choix-types",role:"radiogroup","aria-label":t.jointure},types.map(choix))),
          h("div",{class:"j2-pied"},
            erreur ? h("div",{class:"j2-erreur",role:"alert"},erreur) : null,
            ligne(comptage ? action("arreter",t.arreter,this.arreterComptage) :
                action("compter",t.compter,this.compter,{disabled:!complet || occupe}),
              h("div",{class:"j2-bilan",role:"status"},comptage ? t.comptage : bilanTexte || t.aideCompter),
              h("span",{class:"pousse"}),bouton(t.annuler,this.fermerLien),
              action("valider",l.id == null || l.proposee ? t.valider : t.appliquer,this.enregistrerLien,
                {disabled:!!comptage || !complet || !!raison(l.type)}))));
      }

      rendreCriteres() {
        const {modele:m,schema} = this.state;
        const champs = m.tables.flatMap(a => (objet(schema,a.nom)?.colonnes || []).map(c => ({a,c})));
        const options = [["",t.choisirColonne],...champs.map(({a,c},i) => [String(i),colonneLibelle(a,c.nom)])];
        const rangs = [t.colonne,t.alias,t.sortie,t.tri,t.ordre,t.filtre,t.valeur,t.combinaison,t.groupe,t.agregat,""];
        return h("section",{key:"criteres-zone",class:"j2-panneau j2-criteres-zone"},
          bande(titre(t.critere),champs.length ? liste(t.choisirColonne,"",v => {
            if (v !== "") this.critere(champs[Number(v)].a.id,champs[Number(v)].c.nom,true,true);
          },options) : null),
          !m.criteres.length ? vide(t.ajouterCritere) :
            h("div",{class:"j2-criteres"},h("table",{class:"tableau tableau-edition"},
              h("thead",null,h("tr",null,rangs.map((nom,i) => h("th",{key:i,scope:"col"},nom)))),
              h("tbody",null,m.criteres.map(r => {
                const nom = colonneLibelle(m.tables.find(a => a.id === r.table),r.colonne);
                const changer = (cle,v) => this.changerCritere(r.id,{[cle]:v});
                const choix = (libelle,cle,options,extra) => liste(libelle+" · "+nom,r[cle],v => changer(cle,v),options,extra);
                return h("tr",{key:r.id},
                  h("td",{class:"mono j2-reference",style:{"--j2-table":this.couleur(r.table)}},nom),
                  h("td",null,saisie(t.alias+" · "+nom,r.alias,v => changer("alias",v))),
                  h("td",{class:"coche"},coche(t.sortie+" · "+nom,r.sortie,v => changer("sortie",v))),
                  h("td",null,choix(t.tri,"tri",[["",""],["ASC",t.croissant],["DESC",t.decroissant]])),
                  h("td",null,saisie(t.ordre+" · "+nom,r.ordre,v => changer("ordre",Number(v)||1),
                    {type:"number",min:1,step:1,disabled:!r.tri})),
                  h("td",null,choix(t.filtre,"op",[["",""],...operations.map(op => [op,op])])),
                  h("td",null,r.op && !filtresSansValeur.includes(r.op) ? ligne(
                    saisie(t.valeur+" · "+nom,r.valeur,v => changer("valeur",v),
                      {title:r.op === "IN" ? t.aideIn : t.valeur,placeholder:r.op === "IN" ? '["Paris","Lyon"]' : ""}),
                    r.op === "BETWEEN" ? saisie(t.borne+" · "+nom,r.valeur2,v => changer("valeur2",v)) : null) : null),
                  h("td",null,choix(t.combinaison,"combinaison",[["AND",t.et],["OR",t.ou]],{title:t.aideCombinaison})),
                  h("td",{class:"coche"},coche(t.groupe+" · "+nom,r.groupe,v => changer("groupe",v),{disabled:!!r.agregat})),
                  h("td",null,choix(t.agregat,"agregat",[["",""],...agregats.map(op => [op,op])])),
                  h("td",null,action("supprimer",null,() => this.changerModele(m => ({...m,criteres:m.criteres.filter(c => c.id !== r.id)})),
                    {"aria-label":t.supprimer+" "+nom,title:t.supprimer})));
              })))));
      }

      rendreSql(sql, probleme) {
        const {mode,parametres,occupe} = this.state;
        const visuel = mode === "visuel", libelle = visuel ? t.sql : t.texte;
        const normalise = sql.replace(/\r\n?/g,"\n");
        if (this.editeur.texte() !== normalise) this.editeur.definir(normalise);
        return h("section",{key:"sql",class:"j2-panneau j2-sql"},
          bande(titre(libelle),h("span",{class:"pousse"}),
            action("modifier",visuel ? t.versTexte : t.versVisuel,this.basculer,{disabled:occupe}),
            bouton(t.copierSql,() => this.agir(async () => {
              await navigator.clipboard.writeText(sql);
              this.setState({info:t.copie});
            }),{disabled:!sql})),
          this.editeur.rendre(visuel || occupe,libelle),
          probleme ? vide(probleme) : null,
          mode === "texte" ? ligne(lib(t.parametres,saisie(t.parametres,parametres,v => this.setState({parametres:v}),
            {class:"saisie mono j2-parametres"}))) : null);
      }

      jeuVisible(jeu) {
        const {tri,sens,filtre,champFiltre} = this.state;
        if (!jeu) return null;
        const cle = [jeu,tri,sens,filtre,champFiltre];
        if (this.cacheJeu?.cle.every((v,i) => v === cle[i])) return this.cacheJeu.visible;
        const texteFiltre = filtre.toLocaleLowerCase("fr");
        const correspond = v => (v === null ? t.nul : valeurTexte(v)).toLocaleLowerCase("fr").includes(texteFiltre);
        let lignes = !filtre ? jeu.lignes :
          jeu.lignes.filter(r => champFiltre === -1 ? r.some(correspond) : correspond(r[champFiltre]));
        if (tri >= 0) {
          const comparer = (a,b) => {
            if (a === b) return 0;
            if (a === null) return -1;
            if (b === null) return 1;
            if (typeof a === "number" && typeof b === "number") return a-b;
            return collateur.compare(valeurTexte(a),valeurTexte(b));
          };
          lignes = lignes.slice().sort((a,b) => sens * comparer(a[tri],b[tri]));
        }
        const visible = {colonnes:jeu.colonnes,lignes};
        this.cacheJeu = {cle,visible};
        return visible;
      }

      presentation(jeu) {
        if (!jeu) return null;
        if (this.cachePresentation?.jeu === jeu) return this.cachePresentation;
        let dates = false;
        const lignes = jeu.lignes.map(r => {
          let transforme = false;
          const ligne = r.map(v => {
            if (!texte(v) || !horodatageUtc.test(v)) return v;
            const instant = Date.parse(v);
            if (!Number.isFinite(instant)) return v;
            dates = transforme = true;
            return dateLocale.format(instant);
          });
          return transforme ? ligne : r;
        });
        return this.cachePresentation = {jeu,dates,local:{colonnes:jeu.colonnes,lignes}};
      }

      copierResultats(jeu) {
        return this.agir(async () => {
          if (!jeu) throw Error(t.rienACopier);
          const champ = v => {
            const s = v === null ? t.nul : valeurTexte(v);
            return /["\t\r\n]/.test(s) ? '"' + s.replaceAll('"','""') + '"' : s;
          };
          const lignes = [jeu.colonnes,...jeu.lignes].map(r => r.map(champ).join("\t"));
          await navigator.clipboard.writeText(lignes.join("\r\n"));
          this.setState({info:t.copie});
        });
      }

      rendreResultats() {
        const {resultats,jeu:index,tri,sens,filtre,champFiltre,sortie,erreur,datesLocales} = this.state;
        const jeu = resultats?.jeux[index], visible = this.jeuVisible(jeu), presentation = this.presentation(visible);
        const {Grille} = this.props.contexte;
        const colonnes = jeu?.colonnes.map((nom,i) => [String(i),nom]) || [];
        const nombre = n => formatNombre.format(n) + " " + (n === 1 ? t.ligne : t.lignes);
        const resume = jeu ? [nombre(jeu.nombre),
          resultats.dureeMs == null ? "" : formatNombre.format(resultats.dureeMs) + " " + t.ms,
          jeu.partiel ? t.partiel : jeu.plafondAtteint ? t.plafondAtteint : ""].filter(Boolean).join(" · ") : "";
        const onglet = (id,nom) => bouton(nom,() => this.setState({sortie:id}),{
          class:"btn btn-petit " + (sortie === id ? "btn-principal" : "btn-discret"),"aria-pressed":sortie === id
        });
        return h("section",{key:"resultats",class:"j2-panneau j2-resultats"},
          bande(onglet("resultats",t.resultats),onglet("messages",t.messages),
            h("span",{class:"pousse"}),h("span",{class:"req-execution",role:"status"},
              this.execution && [h("span",{class:"rotation-sql","aria-hidden":true}),t.enCours],resume)),
          sortie === "messages" ? h("div",{class:"j2-messages",role:"status"},erreur || resume) :
            !jeu ? vide(t.aucunResultat) : [
              bande(
                resultats.jeux.length > 1 ? liste(t.resultats,String(index),v =>
                  this.setState({jeu:Number(v),tri:-1,sens:1,champFiltre:-1}),
                  resultats.jeux.map((_,i) => [String(i),t.resultats + " " + (i+1)])) : null,
                liste(t.trierLignes,String(tri),v => this.setState({tri:Number(v),sens:1}),
                  [["-1",t.tri],...colonnes]),
                bouton(sens === 1 ? "↑" : "↓",() => this.setState({sens:-sens}),
                  {title:sens === 1 ? t.croissant : t.decroissant,disabled:tri < 0}),
                liste(t.filtrerLignes,String(champFiltre),v => this.setState({champFiltre:Number(v)}),
                  [["-1",t.toutesColonnes],...colonnes]),
                saisie(t.filtrerLignes,filtre,v => this.setState({filtre:v}),{placeholder:t.filtrerLignes}),
                presentation.dates ? h("label",{class:"j2-libelle"},coche(t.datesLocales,datesLocales,
                  v => this.setState({datesLocales:v})),t.datesLocales) : null,
                h("span",{class:"pousse"}),bouton(t.copierGrille,() => this.copierResultats(visible))),
              h("div",{class:"j2-grille"},h(Grille,{jeu:datesLocales ? presentation.local : visible})),
              h("div",{class:"grille-pied"},nombre(visible.lignes.length) + " " + t.affichees)
            ]);
      }

      rendreOutils(sql) {
        const {occupe,plafond,separateur,bom,encodage,nomVue,erreur,info} = this.state;
        const {session,capacites} = this.props.contexte;
        const lectureSeule = session.lectureSeule || capacites?.lectureSeule;
        const sansRequete = occupe || !sql.trim();
        return h("div",{class:"j2-outils"},
          ligne(action("executer",t.executer,this.executer,{title:t.raccourci,
              "aria-keyshortcuts":"F5",disabled:sansRequete}),
            action("arreter",t.arreter,() => this.agir(this.arreter),{disabled:!this.execution}),
            lib(t.plafond,saisie(t.plafond,plafond,v => this.setState({plafond:v}),
              {type:"number",min:1,max:100000,step:1,placeholder:t.aucunPlafond,disabled:occupe})),
            h("span",{class:"pousse"}),
            h("input",{type:"file",accept:".sql,.json",hidden:true,onChange:this.ouvrirFichier,ref:e => { this.choisirFichier = e; }}),
            bouton(t.ouvrir,() => this.choisirFichier.click(),{disabled:occupe}),
            bouton(t.sqlFichier,this.enregistrerSql,{disabled:sansRequete}),
            bouton(t.etatFichier,this.enregistrerEtat),
            bouton(t.vue,() => this.setState({nomVue:"",erreur:""}),
              {disabled:sansRequete || lectureSeule,title:lectureSeule ? t.lectureSeule : t.vue})),
          ligne(lib(t.separateur,liste(t.separateur,separateur,v => this.setState({separateur:v}),
              [[";",t.pointVirgule],[",",t.virgule],["\t",t.tabulation],["|",t.barre]])),
            lib(t.encodage,liste(t.encodage,encodage,v => this.setState({encodage:v}),
              [["utf8","UTF-8"],["utf16le","UTF-16 LE"]])),
            h("label",{class:"j2-libelle"},coche(t.bom,bom,v => this.setState({bom:v})),t.bom),
            bouton(t.exporter,this.exporter,{disabled:sansRequete}),
            info ? h("span",{role:"status",class:"j2-info"},info) : null),
          nomVue !== null ? h("form",{class:"j2-vue",onSubmit:this.creerVue},
            lib(t.nomVue,saisie(t.nomVue,nomVue,v => this.setState({nomVue:v}),{required:true,maxLength:255,autoFocus:true})),
            h("span",null,t.confirmerVue),
            h("button",{type:"submit",class:"btn btn-principal btn-petit",disabled:sansRequete},t.creerVue),
            bouton(t.annuler,() => this.setState({nomVue:null}))) : null,
          erreur && !this.state.lien ? h("div",{class:"j2-erreur",role:"alert"},erreur,
            bouton("×",() => this.setState({erreur:""}),{"aria-label":t.fermer,title:t.fermer})) : null);
      }

      separateur(i,nom,cle) {
        const tailles = this.state[cle];
        const debut = tailles[i], total = debut + tailles[i+1], min = 12, max = total-min;
        const regler = valeur => {
          const avant = Math.min(max,Math.max(min,Math.round(valeur)));
          const suite = tailles.slice();
          suite.splice(i,2,avant,total-avant);
          this.setState({[cle]:suite});
        };
        return h("div",{key:cle+i,role:"separator",tabIndex:0,class:"j2-separateur",title:t.redimensionner,
          "aria-label":nom,"aria-orientation":"horizontal","aria-valuenow":debut,"aria-valuemin":min,"aria-valuemax":max,
          onKeyDown:e => {
            const pas = e.shiftKey ? 5 : 1;
            const valeur = {ArrowUp:debut-pas,ArrowDown:debut+pas,Home:min,End:max}[e.key];
            if (valeur === undefined) return;
            e.preventDefault();
            regler(valeur);
          },
          onPointerDown:e => {
            if (e.button !== 0) return;
            const cible = e.currentTarget, y = e.clientY;
            const hauteur = cible.parentNode.clientHeight - (tailles.length-1)*8;
            cible.setPointerCapture(e.pointerId);
            cible.onpointermove = evt => regler(debut+(evt.clientY-y)*100/hauteur);
            cible.onlostpointercapture = () => { cible.onpointermove = null; };
          }
        });
      }

      render() {
        const {mode} = this.state;
        let sql = this.state.sql, probleme = "";
        if (mode === "visuel") {
          try { sql = this.visuel().sql; } catch (e) { sql = ""; probleme = e.message; }
        }
        const visuel = mode === "visuel";
        const cle = visuel ? "tailles" : "taillesTexte";
        const lignes = this.state[cle].map(n => "minmax(0," + n + "fr)").join(" 8px ");
        const panneaux = [
          ...(visuel ? [this.rendreDiagramme(),this.separateur(0,t.diagramme+" / "+t.critere,cle),
            this.rendreCriteres(),this.separateur(1,t.critere+" / "+t.sql,cle)] : []),
          this.rendreSql(sql,probleme),this.separateur(visuel ? 2 : 0,(visuel ? t.sql : t.texte)+" / "+t.resultats,cle),
          this.rendreResultats()
        ];
        return h("section",{class:"j2-concepteur"},
          this.rendreOutils(sql),
          h("div",{class:"j2-espaces"+(visuel ? "" : " j2-texte"),style:{gridTemplateRows:lignes}},panneaux),
          this.state.lien ? this.rendreLien() : null);
      }
    }

    const ouvrir = contexte => {
      const numero = ++prochainOnglet;
      contexte.ouvrirDocument("concepteur",{id:numero,donnees:{numero,nom:contexte.objet?.nom}});
    };
    PSModules.enregistrer("jointures",{
      barreOutils:[{icone:"requete",libelle:t.titre,desactive:c => !c.session,
        executer:c => ouvrir({...c,objet:null})}],
      menuContextuel:[{groupe:40,ordre:20,icone:"requete",libelle:t.contexte,
        visible:c => !!c.session && !c.colonne && ["table","view"].includes(c.objet?.type),executer:ouvrir}],
      onglets:{concepteur:{titre:t.titre,icone:"requete",
        avantFermeture:async d => { await d.concepteur?.arreter(); return true; },
        rendre:props => h(Concepteur,props)}}
    });
  }
}
