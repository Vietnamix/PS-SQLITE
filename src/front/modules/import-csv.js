"use strict";
{
  const module = "import-csv";
  const t = PSModules.textes(module);
  const {h, Component} = preact;
  const enCours = etat => ["attente", "analyse", "import"].includes(etat);
  const nombre = new Intl.NumberFormat("fr-FR");
  const bouton = (libelle, action, classe = "", disabled = false) =>
    h("button", {type:"button", class:"btn " + classe, onClick:action, disabled}, libelle);
  const champ = (libelle, controle) => h("label", {class:"champ"}, h("span", {class:"etiquette"}, libelle), controle);
  const saisie = (value, changer, options = {}) =>
    h("input", {class:"saisie", type:"text", value, onInput:e => changer(e.currentTarget.value), ...options});
  const select = (value, changer, options, attributs = {}) =>
    h("select", {class:"saisie", value, onChange:e => changer(e.currentTarget.value), ...attributs},
      options.map(([v, libelle]) => h("option", {key:v, value:v}, libelle)));
  const caseACocher = (libelle, checked, changer, disabled = false) =>
    h("label", {class:"case"}, h("input", {type:"checkbox", checked, disabled, onChange:e => changer(e.currentTarget.checked)}), libelle);
  const alerte = (message, classe = "avert") => h("div", {
    class:"bandeau bandeau-" + classe, role:classe === "erreur" ? "alert" : undefined
  }, message);

  class AssistantCsv extends Component {
    constructor(props) {
      super(props);
      this.script = creerEditeur("",undefined,{libelle:t.script});
      this.state = this.initialiser();
    }

    initialiser() {
      const tableContexte = this.props.donnees?.table || "";
      return {
        etape:0, sourceMode:"chemin", chemin:"", fichier:null, source:null, apercu:null, jeu:null,
        lecture:{separateur:"Auto", autreSeparateur:"", encodage:"Auto", separateurDecimal:"Virgule", sansEntete:false,
          datesFrancaises:false, chaineVide:false, noms:"Originaux"}, sale:false,
        mode:tableContexte ? "Ajouter" : "Creer", table:tableContexte, tables:[], colonnes:[],
        noms:[], types:[], cle:"", strict:false, conflit:"ToutImporter", mapping:null,
        vider:false, confirmerVidage:false, confirmerRemplacement:false, plan:null,
        bilan:null, annulation:false, attente:false, erreur:""
      };
    }

    componentWillUnmount() {
      this.ferme = true;
      clearTimeout(this.sonde);
    }

    api(route, objet) {
      const id = this.props.contexte.session.id;
      const prefixe = "modules/" + module + "/" + route;
      return objet ? this.props.contexte.api(prefixe, {id, ...objet}) :
        this.props.contexte.api(prefixe + (route.includes("?") ? "&" : "?") + "id=" + encodeURIComponent(id));
    }

    async action(fn) {
      if (this.occupe) return;
      this.occupe = true;
      this.setState({attente:true, erreur:""});
      try { await fn(); }
      catch (e) { if (!this.ferme) this.setState({erreur:e.message}); }
      finally {
        this.occupe = false;
        if (!this.ferme) this.setState({attente:false});
      }
    }

    lecture() {
      const {separateur, autreSeparateur, noms, ...options} = this.state.lecture;
      return {...options, separateur:separateur === "Autre" ? autreSeparateur : separateur,
        normaliserNoms:noms !== "Originaux", retirerAccents:noms === "SansAccents"};
    }

    async apercu(nouvelleSource) {
      return this.action(async () => {
        let {source, chemin, fichier, sourceMode, mode, table} = this.state;
        if (nouvelleSource) {
          source = sourceMode === "chemin" ? {chemin:chemin.trim()} :
            {televersement:(await this.props.contexte.televerser(fichier)).id, nom:fichier.name};
          if (this.ferme) return;
          this.setState({source});
        }
        const apercu = await this.api("apercu", {...source, options:this.lecture()});
        if (this.ferme) return;
        const options = this.state.lecture;
        const jeu = {
          colonnes:apercu.noms.map((n, i) => n + " · " + apercu.types[i]),
          lignes:apercu.lignes.map(r => r.map(v => v === "" && !options.chaineVide ? null : v))
        };
        this.setState({etape:1, apercu, jeu, sale:false, plan:null, mapping:null,
          table:mode === "Creer" ? apercu.table : table, noms:apercu.noms, types:apercu.types, cle:""});
      });
    }

    options(mode = this.state.mode, table = this.state.table, mapping = this.state.mapping) {
      const s = this.state;
      const lecture = {...this.lecture(), encodage:s.apercu.encodage, separateur:s.apercu.separateur, conflit:s.conflit};
      if (mode === "Ajouter") return {...lecture, mode, table, correspondance:mapping,
        viderAvant:s.vider && s.confirmerVidage};
      return {...lecture, mode, table, noms:s.noms, types:s.types, strict:s.strict, avecId:s.cle === "id",
        colonneCle:s.cle && s.cle !== "id" ? Number(s.cle) : 0, remplacerTable:s.confirmerRemplacement};
    }

    async chargerAjout(table) {
      if (!table) return {colonnes:[], mapping:null, plan:null};
      const [colonnes, plan] = await Promise.all([
        this.api("colonnes?table=" + encodeURIComponent(table)),
        this.api("plan", {...this.state.source, options:this.options("Ajouter", table, null)})
      ]);
      return {colonnes, mapping:plan.correspondance, plan};
    }

    allerDestination() {
      return this.action(async () => {
        const {mode, table} = this.state;
        const tables = await this.api("tables");
        if (this.ferme) return;
        this.setState({etape:2, tables});
        if (mode === "Ajouter" && table && this.state.mapping === null) {
          const ajouts = await this.chargerAjout(table);
          if (!this.ferme) this.setState(ajouts);
        }
      });
    }

    changerTable(table) {
      this.setState({mode:"Ajouter", table, colonnes:[], mapping:null, plan:null,
        confirmerVidage:false, confirmerRemplacement:false, erreur:""});
      return this.action(async () => {
        const ajouts = await this.chargerAjout(table);
        if (!this.ferme) this.setState(ajouts);
      });
    }

    changerMode(mode) {
      if (mode === "Ajouter") {
        this.changerTable(this.props.donnees?.table || this.state.tables[0] || "");
      } else {
        this.setState({mode, table:this.state.apercu.table, plan:null, confirmerVidage:false,
          confirmerRemplacement:false, erreur:""});
      }
    }

    regler(nom, valeur) {
      this.setState({[nom]:valeur, plan:null, erreur:""});
    }

    reglerColonne(nom, indice, valeur) {
      const liste = [...this.state[nom]];
      liste[indice] = valeur;
      this.regler(nom, liste);
    }

    verifier() {
      return this.action(async () => {
        const plan = await this.api("plan", {...this.state.source, options:this.options()});
        if (!this.ferme) this.setState({plan});
      });
    }

    demarrer() {
      return this.action(async () => {
        const bilan = await this.api("demarrer", {...this.state.source, options:this.options()});
        await this.recevoirBilan(bilan, {etape:3});
      });
    }

    async recevoirBilan(bilan, changements) {
      if (this.ferme) return;
      this.setState({bilan, erreur:"", ...changements});
      if (bilan.etat === "termine") {
        try { await this.props.contexte.actualiserSchema(); }
        catch (e) { if (!this.ferme) this.setState({erreur:e.message}); }
      } else if (enCours(bilan.etat)) this.sonder(bilan);
    }

    sonder(bilan) {
      this.sonde = setTimeout(async () => {
        let suivant;
        try {
          suivant = await this.api("progression?travail=" + encodeURIComponent(bilan.travail));
        } catch (e) {
          if (this.ferme) return;
          this.setState({erreur:e.message});
          this.sonder(bilan);
          return;
        }
        await this.recevoirBilan(suivant);
      }, 1000);
    }

    annuler() {
      return this.action(async () => {
        const rep = await this.api("annuler", {travail:this.state.bilan.travail});
        if (!this.ferme) this.setState({annulation:rep.annulation});
      });
    }

    async parcourir() {
      try {
        const chemin = await this.props.contexte.choisirFichier({type:"csv", titre:t.choisirFichier, chemin:this.state.chemin});
        if (chemin !== null && !this.ferme) this.setState({chemin, erreur:""});
      } catch (e) {
        if (!this.ferme) this.setState({erreur:e.message});
      }
    }

    pageFichier() {
      const s = this.state;
      return [
        champ(t.source, select(s.sourceMode, sourceMode => this.setState({sourceMode}),
          [["chemin", t.chemin], ["fichier", t.fichier]])),
        s.sourceMode === "chemin" ?
          h("div", {class:"champ"}, h("span", {class:"etiquette","aria-hidden":"true"}, t.chemin),
            h("div", {class:"ligne"}, saisie(s.chemin, chemin => this.setState({chemin}), {class:"saisie mono","aria-label":t.chemin}),
              bouton(t.parcourir, () => this.parcourir())),
            h("small", {class:"champ-aide"}, t.cheminAide)) :
          h("div", {class:"import-csv-depot", onDragOver:e => e.preventDefault(), onDrop:e => {
            e.preventDefault();
            if (e.dataTransfer.files.length) this.setState({fichier:e.dataTransfer.files[0]});
          }}, champ(t.depot, h("input", {type:"file", accept:".csv,.tsv,.txt,text/csv,text/tab-separated-values",
            onChange:e => this.setState({fichier:e.currentTarget.files[0] || null})})),
          s.fichier && h("div", {class:"mono"}, s.fichier.name))
      ];
    }

    pageApercu() {
      const {apercu:a, jeu, lecture:o} = this.state;
      const changer = (cle, valeur) => this.setState({lecture:{...this.state.lecture, [cle]:valeur}, sale:true});
      const sep = t.separateurs.find(([v]) => v === (a.separateur === "\t" ? "Tabulation" : a.separateur))?.[1] ||
        t.separateurPersonnalise(a.separateur);
      return [
        h("div", {class:"import-csv-champs"},
          champ(t.sep, select(o.separateur, v => changer("separateur", v), t.separateurs)),
          o.separateur === "Autre" && champ(t.autreSeparateur,
            saisie(o.autreSeparateur, v => changer("autreSeparateur", v), {maxLength:1})),
          champ(t.enc, select(o.encodage, v => changer("encodage", v), t.encodages)),
          champ(t.decimal, select(o.separateurDecimal, v => changer("separateurDecimal", v), t.decimales))),
        (o.separateur === "," || o.separateur === "Auto" && a.separateur === ",") && o.separateurDecimal === "Virgule" &&
          h("small", {class:"champ-aide"}, t.virgulesAide),
        h("div", {class:"import-csv-champs"},
          caseACocher(t.sansEntete, o.sansEntete, v => changer("sansEntete", v)),
          caseACocher(t.dates, o.datesFrancaises, v => changer("datesFrancaises", v)),
          caseACocher(t.vides, o.chaineVide, v => changer("chaineVide", v)),
          champ(t.noms, select(o.noms, v => changer("noms", v), t.optionsNoms))),
        h("div", {class:"ligne"}, h("span", null, t.formatDetecte(a.encodage, sep, a.virguleDecimale)),
          h("span", {class:"pousse"}), h("span", null, t.resumeApercu(a.lignes.length))),
        h("div", {class:"import-csv-apercu"}, h(this.props.contexte.Grille, {jeu})),
        a.tronque && h("small", {class:"champ-aide"}, t.apercuTronque),
        a.nomsRepli.length > 0 && alerte(h("ul", null, a.nomsRepli.map(e =>
          h("li", {key:e.colonne}, t.nomRepli(e.colonne, e.nom, e.motif))))),
        a.anomalies.length > 0 && alerte(h("ul", null, a.anomalies.map(e => h("li", {key:e.ligne}, t.ligne(e.ligne, e.motif)))))
      ];
    }

    grilleDestination() {
      const s = this.state;
      const creer = s.mode === "Creer";
      if (!creer && !s.mapping) return null;
      const destinations = [["", t.ignorerColonne], ...s.colonnes.map(c => [c.nom, c.nom + (c.type ? " · " + c.type : "")])];
      const types = (s.strict ? ["INTEGER", "REAL", "TEXT", "ANY"] : ["INTEGER", "REAL", "TEXT"]).map(v => [v, v]);
      return h("div", {class:"import-csv-defile"},
        h("table", {class:"import-csv-colonnes"},
          h("thead", null, h("tr", null, h("th", {scope:"col"}, t.sourceCsv), h("th", {scope:"col"}, t.destination),
            creer && h("th", {scope:"col"}, t.type))),
          h("tbody", null, s.apercu.entetes.map((nom, i) => {
            const source = nom || s.apercu.noms[i];
            return h("tr", {key:i},
              h("th", {scope:"row"}, source),
              h("td", null, creer ?
                saisie(s.noms[i], v => this.reglerColonne("noms", i, v), {"aria-label":t.destination + " · " + source}) :
                select(s.mapping[i] || "", v => this.reglerColonne("mapping", i, v || null), destinations,
                  {"aria-label":t.destination + " · " + source})),
              creer && h("td", null, select(s.types[i], v => this.reglerColonne("types", i, v), types,
                {"aria-label":t.type + " · " + source})));
          }))));
    }

    pageDestination() {
      const s = this.state;
      if (s.plan?.creation && this.script.texte() !== s.plan.creation) this.script.definir(s.plan.creation);
      const creer = s.mode === "Creer";
      const strictDispo = this.props.contexte.capacites.version >= 3037000;
      const cles = [["", t.aucuneCle], ["id", t.cleId], ...s.noms.map((n, i) => [String(i + 1), n || s.apercu.noms[i]])];
      return [
        h("div", {class:"import-csv-champs"},
          champ(t.mode, select(s.mode, v => this.changerMode(v), t.modes)),
          creer ? champ(t.nomTable, saisie(s.table, v => this.setState({table:v, plan:null, confirmerRemplacement:false}))) :
            champ(t.table, select(s.table, v => this.changerTable(v), [["", t.choisir], ...s.tables.map(n => [n,n])]))),
        this.grilleDestination(),
        creer ? h("div", {class:"import-csv-champs"},
          champ(t.cle, select(s.cle, v => this.regler("cle", v), cles)),
          h("div", null, caseACocher(t.strict, s.strict, strict => {
            const types = s.types.map(v => v === "ANY" && !strict ? "TEXT" : v);
            this.setState({strict, types, plan:null});
          }, !strictDispo), !strictDispo && h("small", {class:"champ-aide"}, t.strictIndisponible))) : null,
        h("div", {class:"import-csv-champs"},
          champ(t.conflit, select(s.conflit, v => this.regler("conflit", v), t.conflits)),
          !creer && caseACocher(t.vider, s.vider, v => this.setState({vider:v, confirmerVidage:false}))),
        s.conflit === "ToutImporter" && h("small", {class:"champ-aide"}, t.toutImporterAide),
        s.conflit === "Remplacer" && alerte(t.avertRemplacer),
        !creer && s.vider && caseACocher(t.confirmerVidage, s.confirmerVidage, v => this.setState({confirmerVidage:v})),
        creer && s.plan?.remplacement && caseACocher(t.confirmerRemplacement, s.confirmerRemplacement,
          v => this.setState({confirmerRemplacement:v})),
        s.plan?.alertes.length > 0 && alerte(h("ul", null, s.plan.alertes.map((a, i) => h("li", {key:i}, a)))),
        s.plan?.creation && h("div", {class:"champ"}, h("span", {class:"etiquette"}, t.script),
          h("div",{class:"import-csv-script"},this.script.rendre(true)))
      ];
    }

    pageExecution() {
      const {bilan:b, annulation} = this.state;
      const actif = enCours(b.etat);
      const progression = b.etat === "termine" ? 100 : Math.min(99, b.taille ? Math.floor(100 * b.octets / b.taille) : 0);
      const id = encodeURIComponent(this.props.contexte.session.id);
      return [
        h("h3", {role:"status"}, t.etats[b.etat]),
        (actif || b.etat === "termine") && h("progress", {max:100,
          value:b.etat === "analyse" || b.etat === "attente" ? undefined : progression,
          "aria-label":t.etats[b.etat]}),
        h("dl", {class:"import-csv-bilan"}, ["lues", "inserees", "ignorees", "rejetees", "duree"].map(cle =>
          h("div", {key:cle}, h("dt", null, t[cle]), h("dd", null,
            cle === "duree" ? nombre.format(b.dureeMs) + " " + t.uniteMs : nombre.format(b[cle]))))),
        b.erreur && b.etat !== "annule" && alerte(b.erreur, "erreur"),
        actif && bouton(annulation ? t.annulation : t.annuler, () => this.annuler(), "btn-danger import-csv-annuler", annulation || this.state.attente),
        b.rejets && h("a", {class:"btn import-csv-annuler", download:true,
          href:"/api/modules/import-csv/rejets?id=" + id + "&travail=" + encodeURIComponent(b.travail)}, t.rejets)
      ];
    }

    pied() {
      const s = this.state;
      const btn = (label, action, disabled = false) => bouton(label, action, "btn-principal", s.attente || disabled);
      switch (s.etape) {
        case 0: return btn(t.suivant, () => this.apercu(true), s.sourceMode === "chemin" ? !s.chemin.trim() : !s.fichier);
        case 1: return s.sale ? btn(t.actualiser, () => this.apercu(false),
          s.lecture.separateur === "Autre" && !s.lecture.autreSeparateur) : btn(t.suivant, () => this.allerDestination());
        case 2: return s.plan ?
          btn(t.importer, () => this.demarrer(), s.vider && s.mode === "Ajouter" && !s.confirmerVidage ||
            s.plan.remplacement && !s.confirmerRemplacement) :
          btn(t.verifier, () => this.verifier(), !s.table.trim() || s.mode === "Ajouter" && s.mapping === null);
        default: return !enCours(s.bilan.etat) && btn(t.nouveau, () => this.setState(this.initialiser()));
      }
    }

    render() {
      const s = this.state;
      const pages = [this.pageFichier, this.pageApercu, this.pageDestination, this.pageExecution];
      return h("section", {class:"import-csv"},
        h("header", {class:"doc-entete"}, h("h2", null, t.titre),
          h("span", {class:"tronque"}, this.props.contexte.session.nom)),
        h("div", {class:"assistant"},
          h("ol", {class:"etapes", "aria-label":t.etapesAccessibles}, t.etapes.map((nom, i) =>
            h("li", {key:nom, class:"etape" + (s.etape === i ? " courante" : s.etape > i ? " faite" : ""),
              "aria-current":s.etape === i ? "step" : undefined}, nom))),
          h("div", {class:"assistant-page", "aria-busy":s.attente},
            h("h3", {class:"import-csv-titre-etape"}, t.etapes[s.etape]),
            s.erreur && alerte(s.erreur, "erreur"),
            h("fieldset", {class:"import-csv-page", disabled:s.attente},
              pages[s.etape].call(this)))),
        h("footer", {class:"import-csv-pied"},
          s.etape > 0 && s.etape < 3 && bouton(t.precedent,
            () => this.setState({etape:s.etape - 1, erreur:""}), "", s.attente),
          h("span", {class:"pousse"}),
          s.attente && h("span", {role:"status"}, t.attente),
          this.pied()));
    }
  }

  const ouvrir = (contexte, table) =>
    contexte.ouvrirDocument("assistant", {id:table || "import", donnees:{table}});
  PSModules.enregistrer(module, {
    barreOutils:[{icone:"importer", libelle:t.titre,
      desactive:c => !c.session || c.session.lectureSeule, executer:c => ouvrir(c)}],
    menuContextuel:[{groupe:40,ordre:10,icone:"importer", libelle:t.actionTable,
      visible:c => c.objet?.type === "table" && !c.colonne,
      desactive:c => c.session.lectureSeule, executer:c => ouvrir(c, c.objet.nom)}],
    onglets:{assistant:{titre:t.titre, icone:"importer", rendre:props => h(AssistantCsv, props)}}
  });
}
