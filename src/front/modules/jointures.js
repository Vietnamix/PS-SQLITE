"use strict";
{
  const t = PSModules.textes("jointures");
  const types = ["INNER", "LEFT", "RIGHT", "FULL"];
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
  const disponible = (type, cap) => type === "INNER" || type === "LEFT" || cap?.[type.toLowerCase()] === true;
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
    const table = {id:modele.suivant,nom,alias,x:20 + (n % 3) * 260,y:20 + Math.floor(n / 3) * 260,...emplacement};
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
          return g !== d && (!verifierTypes || g || l.type !== "LEFT" || disponible("RIGHT",capacites));
        });
        if (index < 0) return null;
        const lien = reste.splice(index,1)[0], direct = rangs.has(lien.gauche);
        const cible = direct ? lien.droite : lien.gauche;
        const type = direct ? lien.type : ({LEFT:"RIGHT", RIGHT:"LEFT"}[lien.type] || lien.type);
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
    for (const table of modele.tables) {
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

  function generer(modele, schema, capacites) {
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
    const lignes = ["SELECT " + projection.join(",\n       "), "FROM " + source(plan.racine)];
    for (const etape of plan.ordre) {
      const conditions = etape.liens.flatMap(l =>
        l.paires.map(p => ref(l.gauche,p.gauche) + " = " + ref(l.droite,p.droite)));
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
    if (where) lignes.push("WHERE " + where);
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
        !texte(contenu.parametres) || !entier(contenu.plafond) || contenu.plafond > 100000 ||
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
          const lignes = prefixe.split(/\r\n|\r|\n/);
          erreur.index = prefixe.length;
          erreur.message += " (" + t.position + " " + lignes.length + ", " + t.positionColonne +
            " " + ([...lignes.at(-1)].length + 1) + ")";
        }
        throw erreur;
      }
      return json;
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

    class Concepteur extends Component {
      constructor(props) {
        super(props);
        const schema = props.contexte.schema;
        const modele = ajouterTable(nouveauModele(),props.donnees?.nom,schema);
        this.numero = props.donnees.numero;
        this.state = {schema,modele,capacites:null,mode:"visuel",sql:"",parametres:"[]",plafond:1000,
          separateur:";",bom:true,encodage:"utf8",datesLocales:true,choixTable:"",lien:null,nomVue:null,erreur:"",info:"",
          resultats:null,jeu:0,tri:-1,sens:1,filtre:"",champFiltre:-1,occupe:false,sortie:"resultats"};
      }

      componentDidMount() {
        document.addEventListener("keydown",this.clavier);
        capPromise ||= demander("modules/jointures/capacites").catch(e => { capPromise = null; throw e; });
        capPromise.then(capacites => this.setState({capacites})).catch(e => this.signaler(e));
        if (!this.state.schema.length) this.chargerSchemaLocal().catch(e => this.signaler(e));
      }

      componentDidUpdate(anciennesProps) {
        const {schema} = this.props.contexte;
        if (schema.length && schema !== anciennesProps.contexte.schema) this.setState({schema});
      }

      componentWillUnmount() { document.removeEventListener("keydown",this.clavier); }

      clavier = e => {
        if (e.key !== "F5" || !this.base || this.base.closest("[hidden]")) return;
        e.preventDefault();
        if (!e.repeat) this.executer();
      };

      async chargerSchemaLocal() {
        const schema = await demander("schema?id=" + encodeURIComponent(this.props.contexte.session.id));
        if (!this.props.contexte.schema.length) this.setState({schema});
      }

      signaler = e => {
        this.setState({erreur:e.message,info:"",sortie:"messages"});
        if (Number.isInteger(e.index) && this.editeur) {
          this.editeur.focus();
          this.editeur.setSelectionRange(e.index,e.index + 1);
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
        const [g,d] = this.state.modele.tables;
        this.setState({erreur:"",lien:lien ? {...lien,paires:lien.paires.map(p => ({...p}))} :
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
        this.setState({modele:{...m,liens,suivant:lien.id == null ? m.suivant + 1 : m.suivant},lien:null,erreur:""});
      };

      changerLien(changes) { this.setState(({lien}) => ({lien:{...lien,...changes}})); }

      supprimerLien(id) {
        this.setState(({modele:m}) => ({modele:{...m,liens:m.liens.filter(l => l.id !== id)},lien:null,erreur:""}));
      }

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
        const {sql,valeurs} = this.requete(), plafond = Number(this.state.plafond);
        if (!sql.trim()) return;
        if (!entier(plafond) || plafond > 100000) throw Error(t.plafondInvalide);
        this.setState({resultats:null,sortie:"resultats"});
        const id = this.props.contexte.session.id;
        const route = this.state.mode === "texte" ? "modules/jointures/apercu" : "executer";
        const resultats = await demander(route,{id,sql,valeurs,plafond},sql);
        this.setState({resultats,sortie:"resultats",jeu:0,tri:-1,sens:1,filtre:"",champFiltre:-1});
      },true);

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
        const plafond = Number(this.state.plafond);
        if (!entier(plafond) || plafond > 100000) throw Error(t.plafondInvalide);
        const contenu = {format:"PS-SQLITE-J2",version:1,modele,mode,sql,parametres,plafond,separateur,bom,encodage};
        fichier("requete.j2.json",JSON.stringify(contenu,null,2),"application/json;charset=utf-8");
      });

      ouvrirFichier = e => {
        const f = e.currentTarget.files[0];
        e.currentTarget.value = "";
        if (!f) return;
        this.agir(async () => {
          const contenu = await f.text();
          const reste = {lien:null,nomVue:null,resultats:null,sortie:"resultats",choixTable:""};
          if (/\.json$/i.test(f.name)) {
            let etat;
            try { etat = lireEtat(contenu,this.state.schema); } catch { throw Error(t.fichierInvalide); }
            const {modele,mode,sql,parametres,plafond,separateur,bom,encodage = "utf8"} = etat;
            this.setState({...reste,modele,mode,sql,parametres,plafond,separateur,bom,encodage});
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
          this.setState({mode:"texte",sql:requete.sql,parametres:JSON.stringify(requete.valeurs)});
          return;
        }
        let identique = false;
        try {
          const requete = this.visuel();
          identique = requete.sql === this.state.sql && JSON.stringify(requete.valeurs) === this.state.parametres;
        } catch {}
        if (identique || !this.state.sql.trim() || window.confirm(t.texteModifie)) this.setState({mode:"visuel"});
      });

      rendreDiagramme() {
        const {modele:m,schema,choixTable,lien} = this.state;
        const table = id => m.tables.find(a => a.id === id);
        const largeur = Math.max(0,...m.tables.map(a => a.x + largeurCarte + 28));
        const hauteur = Math.max(0,...m.tables.map(a =>
          a.y + hauteurEntete + (objet(schema,a.nom)?.colonnes.length || 0) * hauteurColonne + 24));
        const chemin = (l,p) => {
          const g = table(l.gauche), d = table(l.droite);
          const de = objet(schema,g.nom)?.colonnes.findIndex(c => c.nom === p.gauche) ?? -1;
          const vers = objet(schema,d.nom)?.colonnes.findIndex(c => c.nom === p.droite) ?? -1;
          if (de < 0 || vers < 0) return null;
          const sg = g.y + hauteurEntete + (de + .5) * hauteurColonne;
          const sd = d.y + hauteurEntete + (vers + .5) * hauteurColonne;
          const droite = g.x <= d.x;
          const x = g.x + (droite ? largeurCarte : 0), y = d.x + (droite ? 0 : largeurCarte);
          const milieu = (x+y)/2;
          const path = "M" + x + " " + sg + " H" + milieu + " V" + sd + " H" + y;
          return h("path",{key:l.id + ":" + de + ":" + vers,d:path,class:l.proposee ? "j2-proposition" : "sel"});
        };
        const cartes = m.tables.map(a => {
          const o = objet(schema,a.nom);
          return h("div",{key:a.id,class:"carte-table j2-table",style:{left:a.x,top:a.y,width:largeurCarte}},
            h("div",{class:"ct-entete"},
              h("button",{type:"button",class:"j2-poignee",title:t.deplacer + " · " + a.nom,
                onPointerDown:e => this.deplacer(e,a)},a.nom),
              Number.isInteger(o?.nombre) ? h("span",{class:"lignes"},formatNombre.format(o.nombre)) : null,
              bouton("×",() => this.enleverTable(a.id),{"aria-label":t.supprimer + " " + a.alias,title:t.supprimer})),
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
        return h("section",{class:"j2-panneau j2-diagramme"},
          bande(titre(t.diagramme),h("span",{class:"pousse"}),
            liste(t.choisirTable,choixTable,v => this.setState({choixTable:v}),
              [["",t.choisirTable],...schema.map(o => [o.nom,o.nom])]),
            bouton(t.ajouter,() => this.poserTable(choixTable),{disabled:!choixTable}),
            bouton(t.ajouterJointure,() => this.ouvrirLien(),{disabled:m.tables.length < 2})),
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
              h("svg",{class:"relations","aria-hidden":"true"},
                m.liens.flatMap(l => l.paires.map(p => chemin(l,p)))),
              cartes,
              !cartes.length ? vide(t.videDiagramme) : null)),
          m.liens.length ? h("div",{class:"j2-liens"},m.liens.map(l => {
            const g = table(l.gauche).alias, d = table(l.droite).alias;
            const source = l.source === "cle" ? t.sourceCle : t.sourceNoms;
            const texte = g + " " + l.type + " " + d;
            const details = l.paires.map(p => g+"."+p.gauche+" = "+d+"."+p.droite).join(" · ");
            return bouton((l.proposee ? t.proposee + " · " : "") + texte,
              () => this.ouvrirLien(l),{key:l.id,title:l.proposee ? source + " · " + details : details,
                class:"btn btn-discret btn-petit" + (l.proposee ? " j2-proposition" : "")});
          })) : m.tables.length > 1 ? vide(t.glisserColonnes) : null,
          lien ? this.rendreLien() : null);
      }

      rendreLien() {
        const {lien:l,modele:m,schema,capacites} = this.state;
        const optionsTables = m.tables.map(a => [String(a.id),a.alias]);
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
        return h("div",{class:"j2-edition-lien"},
          ligne(titre(t.jointure),
            lib(t.gauche,liste(t.gauche,String(l.gauche),v => changerTable("gauche",v),optionsTables)),
            lib(t.droite,liste(t.droite,String(l.droite),v => changerTable("droite",v),optionsTables)),
            liste(t.jointure,l.type,v => this.changerLien({type:v}),types.map(type => {
              const raison = disponible(type,capacites) ? "" : capacites ? t.indisponible : t.capacites;
              return [type,raison ? type + " · " + raison : type,raison];
            }),{class:"liste compacte j2-type-jointure"}),
            bouton(t.inverser,() => this.changerLien(inverseLien(l)))),
          l.paires.map((p,i) => ligne(
            liste(t.colonneGauche,p.gauche,v => changerPaire(i,"gauche",v),champs(l.gauche)),
            h("span",{"aria-hidden":"true"},"="),
            liste(t.colonneDroite,p.droite,v => changerPaire(i,"droite",v),champs(l.droite)),
            bouton("×",() => this.changerLien({paires:l.paires.filter((_,j) => j !== i)}),
              {"aria-label":t.supprimer,disabled:l.paires.length === 1}))),
          ligne(bouton(t.paire,() => this.changerLien({paires:[...l.paires,{gauche:"",droite:""}]})),
            bouton(l.id == null || l.proposee ? t.valider : t.appliquer,this.enregistrerLien,
              {class:"btn btn-principal btn-petit"}),
            l.id != null ? bouton(t.supprimer,() => this.supprimerLien(l.id)) : null,
            bouton(t.annuler,() => this.setState({lien:null,erreur:""}))));
      }

      rendreCriteres() {
        const {modele:m,schema} = this.state;
        const champs = m.tables.flatMap(a => (objet(schema,a.nom)?.colonnes || []).map(c => ({a,c})));
        const options = [["",t.choisirColonne],...champs.map(({a,c},i) => [String(i),colonneLibelle(a,c.nom)])];
        const rangs = [t.colonne,t.alias,t.sortie,t.tri,t.ordre,t.filtre,t.valeur,t.combinaison,t.groupe,t.agregat,""];
        return h("section",{class:"j2-panneau"},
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
                  h("td",{class:"mono"},nom),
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
                  h("td",null,bouton("×",() => this.changerModele(m => ({...m,criteres:m.criteres.filter(c => c.id !== r.id)})),
                    {"aria-label":t.supprimer+" "+nom,title:t.supprimer})));
              })))));
      }

      rendreSql(sql, probleme) {
        const {mode,parametres} = this.state;
        return h("section",{class:"j2-panneau j2-sql"},
          bande(titre(mode === "visuel" ? t.sql : t.texte),h("span",{class:"pousse"}),
            bouton(mode === "visuel" ? t.versTexte : t.versVisuel,this.basculer),
            bouton(t.copierSql,() => this.agir(async () => {
              await navigator.clipboard.writeText(sql);
              this.setState({info:t.copie});
            }),{disabled:!sql})),
          h("textarea",{class:"j2-editeur mono",ref:e => { this.editeur = e; },
            "aria-label":mode === "visuel" ? t.sql : t.texte,spellcheck:false,value:sql,
            onInput:e => {
              if (mode === "visuel") {
                let valeurs = [];
                try { valeurs = this.visuel().valeurs; } catch {}
                this.setState({mode:"texte",sql:e.currentTarget.value,parametres:JSON.stringify(valeurs)});
              } else this.setState({sql:e.currentTarget.value});
            }}),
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
        const {resultats,jeu:index,tri,sens,filtre,champFiltre,sortie,erreur,occupe,datesLocales} = this.state;
        const jeu = resultats?.jeux[index], visible = this.jeuVisible(jeu), presentation = this.presentation(visible);
        const {Grille} = this.props.contexte;
        const colonnes = jeu?.colonnes.map((nom,i) => [String(i),nom]) || [];
        const nombre = n => formatNombre.format(n) + " " + (n === 1 ? t.ligne : t.lignes);
        const resume = jeu ? nombre(jeu.nombre) + " · " + formatNombre.format(resultats.dureeMs) + " " + t.ms +
          " · " + (jeu.plafondAtteint ? t.plafondAtteint : t.sousPlafond) : "";
        const onglet = (id,nom) => bouton(nom,() => this.setState({sortie:id}),{
          class:"btn btn-petit " + (sortie === id ? "btn-principal" : "btn-discret"),"aria-pressed":sortie === id
        });
        return h("section",{class:"j2-panneau j2-resultats"},
          bande(onglet("resultats",t.resultats),onglet("messages",t.messages),
            h("span",{class:"pousse"}),h("span",{role:"status"},occupe && !jeu ? t.enCours : resume)),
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
          ligne(bouton(t.executer,this.executer,{class:"btn btn-principal btn-petit",title:t.raccourci,
              "aria-keyshortcuts":"F5",disabled:sansRequete}),
            bouton(t.arreter,() => this.agir(() => demander("interrompre",{id:session.id})),{disabled:!occupe}),
            lib(t.plafond,saisie(t.plafond,plafond,v => this.setState({plafond:v}),{type:"number",min:1,max:100000,step:1})),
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
          erreur ? h("div",{class:"j2-erreur",role:"alert"},erreur,
            bouton("×",() => this.setState({erreur:""}),{"aria-label":t.fermer,title:t.fermer})) : null);
      }

      render() {
        const {mode} = this.state;
        let sql = this.state.sql, probleme = "";
        if (mode === "visuel") {
          try { sql = this.visuel().sql; } catch (e) { sql = ""; probleme = e.message; }
        }
        return h("section",{class:"j2-concepteur"},
          this.rendreOutils(sql),mode === "visuel" ? this.rendreDiagramme() : null,
          mode === "visuel" ? this.rendreCriteres() : null,
          this.rendreSql(sql,probleme),this.rendreResultats());
      }
    }

    const ouvrir = contexte => {
      const numero = ++prochainOnglet;
      contexte.ouvrirDocument("concepteur",{id:numero,donnees:{numero,nom:contexte.objet?.nom}});
    };
    PSModules.enregistrer("jointures",{
      barreOutils:[{icone:"requete",libelle:t.titre,desactive:c => !c.session,
        executer:c => ouvrir({...c,objet:null})}],
      menuContextuel:[{icone:"requete",libelle:t.contexte,
        visible:c => !!c.session && !c.colonne && ["table","view"].includes(c.objet?.type),executer:ouvrir}],
      onglets:{concepteur:{titre:t.titre,icone:"requete",
        rendre:props => h(Concepteur,props)}}
    });
  }
}
