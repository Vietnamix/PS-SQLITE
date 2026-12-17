(() => {
  "use strict";
  const id = "edition-donnees", t = PSModules.textes(id);
  const documents = new WeakMap();
  const afficher = ligne => ligne.slice(1).map(v =>
    v === "n" ? null : v[0] === "b" ? {base64:v.slice(1)} : v.slice(1));

  class EditionDonnees extends preact.Component {
    constructor(props) {
      super(props);
      this.state = {plafond:"200",journal:[],message:""};
      this.selection = new Set();
      this.changements = new Map();
      this.active = 0;
      this.conflit = false;
      this.busy = false;
    }
    componentDidMount() {
      documents.set(this.props.donnees,this);
      this.charger();
    }
    componentWillUnmount() { this.ferme = true; documents.delete(this.props.donnees); }
    get lectureSeule() { return !!this.page.raison; }
    occupe() { return this.busy; }
    selectionMultiple() { return this.selection.size > 0; }
    enAttente() { return this.changements.size > 0; }
    modifiee(i,j) { return i === this.active && this.changements.has(j); }
    modifiable(i,j) {
      return !this.page.raison && this.page.colonnes[j].modifiable && this.page.lignes[i]?.[j+1][0] !== "b";
    }
    defaut(j) {
      const col = this.page.colonnes[j];
      return col.generee ? t.calculee : col.defaut ?? "";
    }
    hex(v) {
      if (v.hexa) return v.hexa;
      const octets = atob(v.base64);
      const blocs = [];
      for (let i=0;i<octets.length;i+=4096) {
        blocs.push(Array.from(octets.slice(i,i+4096),c=>c.charCodeAt(0).toString(16).padStart(2,"0")).join(""));
      }
      v.hexa = "0x"+blocs.join("").toUpperCase();
      return v.hexa;
    }
    async appeler(action,options) {
      const {contexte,donnees} = this.props;
      const r = await contexte.api("modules/"+id,{
        id:contexte.session.id, table:donnees.table, action, version:this.page?.version, ...options
      });
      if (r.journal) this.setState(s => ({journal:[...r.journal.slice().reverse(),...s.journal].slice(0,40)}));
      if (r.erreur) {
        const cause = r.code === 19 && Object.keys(t.contraintes).find(c=>r.erreur.startsWith(c));
        const message = cause ? t.contraintes[cause] : r.code===19 ? t.contrainte : "";
        throw Error(message ? message+" · "+r.erreur : r.erreur);
      }
      if (r.conflit) {
        this.conflit = true;
        throw Error(r.conflit);
      }
      return r;
    }
    actualiserSchema() {
      this.props.contexte.actualiserSchema().catch(e => this.setState({avertissement:t.schema+" "+e.message}));
    }
    commencer() {
      this.busy = true;
      this.operation = new Promise(resolve => { this.terminerOperation = resolve; });
      this.setState({message:"",avertissement:""});
    }
    finir() {
      this.busy = false;
      this.terminerOperation();
      this.commandes?.rendre();
      this.setState({});
    }
    signaler(e,i) {
      this.erreur = {i,texte:e.message};
      this.setState({message:""});
    }
    vide() { return this.page.colonnes.map(() => undefined); }
    async charger() {
      if (this.busy) return;
      if (this.commandes && !await this.commandes.enregistrer()) return;
      const plafond = Number(this.state.plafond);
      if (!Number.isInteger(plafond) || plafond<1 || plafond>100000) {
        this.setState({message:t.invalide});
        return;
      }
      this.commencer();
      try {
        this.page = await this.appeler("lire",{plafond});
        const lignes = this.page.lignes.map(afficher);
        if (!this.page.raison) lignes.push(this.vide());
        this.jeu = {colonnes:this.page.colonnes.map(c => c.nom),lignes};
        this.active = this.ancre = 0;
        this.selection.clear();
        this.erreur = null;
        this.conflit = false;
      } catch (e) { this.signaler(e); }
      finally { this.busy = false; this.terminerOperation(); this.setState({}); }
    }
    selectionner(i,numero,e) {
      if (i !== this.active && !this.enAttente()) {
        const erreur = this.erreur;
        this.erreur = null;
        this.conflit = false;
        if (erreur) this.commandes.rendre();
      }
      this.active = Math.min(this.page.lignes.length,Math.max(0,i));
      if (!numero || !e.ctrlKey && !e.shiftKey) this.selection.clear();
      if (numero && i < this.page.lignes.length) {
        if (e.shiftKey) {
          this.selection.clear();
          for (let k=Math.min(this.ancre,i); k<=Math.max(this.ancre,i); k++) this.selection.add(k);
        } else {
          this.ancre = i;
          if (this.selection.has(i)) this.selection.delete(i);
          else this.selection.add(i);
        }
      }
      this.setState({});
    }
    decorer(r,num,i) {
      const ajout = i === this.page.lignes.length;
      num.title = ajout ? t.nouvelle : t.selection;
      if (ajout) { num.textContent = "+"; r.classList.add("nouvelle"); }
      if (this.selection.has(i)) r.classList.add("sel");
      if (i===this.active && this.enAttente()) r.classList.add(ajout ? "inseree" : "modifiee");
      if (this.erreur?.i === i) {
        r.classList.add("erreur");
        num.textContent = "! "+num.textContent;
        num.title = this.erreur.texte;
      }
    }
    modifier(i,j,valeur) {
      this.active = i;
      this.selection.clear();
      const code = valeur === null ? "n" : "s"+valeur;
      if (this.page.lignes[i]?.[j+1] === code) this.changements.delete(j);
      else this.changements.set(j,code);
      this.jeu.lignes[i][j] = valeur;
      if (!this.conflit) this.erreur = null;
      this.setState({message:this.enAttente() ? t.modifiee : ""});
    }
    annuler(i) {
      this.jeu.lignes[i] = this.page.lignes[i] ? afficher(this.page.lignes[i]) : this.vide();
      this.changements.clear();
      this.erreur = null;
      this.conflit = false;
      this.setState({message:""});
    }
    remplacer(i,ligne) {
      if (ligne) {
        this.page.lignes[i] = ligne;
        this.jeu.lignes[i] = afficher(ligne);
      } else if (i<this.page.lignes.length) {
        this.page.lignes.splice(i,1);
        this.jeu.lignes.splice(i,1);
      }
      if (this.jeu.lignes.length === this.page.lignes.length) this.jeu.lignes.push(this.vide());
      this.selection.clear();
      this.ancre = this.active = Math.min(i,this.page.lignes.length);
      this.changements.clear();
      this.erreur = null;
      this.conflit = false;
    }
    async enregistrer(i) {
      if (!this.enAttente()) return true;
      if (this.busy || this.conflit) return false;
      const origine = this.page.lignes[i];
      const saisies = this.page.colonnes.map((_,j) => this.changements.get(j) ?? "-");
      this.commencer();
      try {
        const {ligne} = await this.appeler(origine ? "modifier" : "ajouter",{origine,saisies});
        this.remplacer(i,ligne);
        this.setState({message:ligne ? t.succes : t.retiree});
        this.actualiserSchema();
        return true;
      } catch (e) { this.signaler(e,i); return false; }
      finally { this.finir(); }
    }
    async recharger() {
      const i = this.erreur.i;
      this.commencer();
      try {
        const {ligne} = await this.appeler("recharger",{origine:this.page.lignes[i]});
        this.remplacer(i,ligne);
        this.setState({message:ligne ? t.relue : t.retiree});
        if (!ligne) this.actualiserSchema();
      } catch (e) { this.signaler(e,i); }
      finally { this.finir(); }
      return this.active;
    }
    supprimer(i) {
      if (this.busy || this.lectureSeule) return;
      if (this.enAttente() || this.commandes.saisie()) { this.setState({message:t.terminer}); return; }
      const indices = this.selection.size ? [...this.selection].sort((a,b)=>b-a) :
        i<this.page.lignes.length ? [i] : [];
      if (!indices.length || !window.confirm(t.confirmation(indices.length))) return;
      return this.commandes.appliquer(async () => {
        this.commencer();
        let k, nombre = 0;
        try {
          for (k of indices) {
            if (this.ferme) break;
            await this.appeler("supprimer",{origine:this.page.lignes[k]});
            this.remplacer(k,null);
            nombre++;
          }
        } catch (e) { this.active = k; this.signaler(e,k); }
        finally {
          if (nombre) {
            this.setState({message:t.supprimees(nombre)});
            this.actualiserSchema();
          }
          this.finir();
        }
        return this.active;
      });
    }
    render() {
      const {h,Grille} = this.props.contexte;
      const {journal,plafond,message,avertissement} = this.state;
      const page = this.page, n = page?.lignes.length;
      const bouton = (texte,fn,desactive=false,classe="") => h("button",{
        type:"button",class:"btn "+classe,disabled:this.busy || desactive,
        onMouseDown:e=>e.preventDefault(),onClick:fn
      },texte);
      return h("section",{class:"edition-donnees","aria-busy":this.busy},
        h("div",{class:"ed-outils"},
          h("strong",{class:"tronque"},this.props.donnees.table),
          h("label",null,t.plafond,h("input",{class:"saisie",type:"number",min:1,max:100000,value:plafond,
            disabled:this.busy,onInput:e=>this.setState({plafond:e.target.value}),
            onKeyDown:e=>{ if (e.key==="Enter") this.charger(); }})),
          bouton(t.actualiser,()=>this.charger()),
          page && !page.raison && [
            bouton(t.enregistrer,()=>this.commandes.enregistrer(),this.conflit,"btn-principal"),
            bouton(t.annuler,()=>this.commandes.annuler()),
            bouton(t.supprimer+(this.selection.size ? " ("+this.selection.size+")" : ""),
              ()=>this.supprimer(this.active),!n || this.active===n || this.enAttente(),"ed-supprimer")
          ]),
        page?.raison && h("div",{class:"ed-info"},page.raison),
        this.erreur && h("div",{class:"ed-erreur",role:"alert"},
          h("span",null,this.erreur.i!=null ? t.ligne+" "+(this.erreur.i+1)+" · " : "",this.erreur.texte),
          this.conflit && bouton(t.recharger,()=>this.commandes.appliquer(()=>this.recharger()))),
        avertissement && h("div",{role:"alert"},avertissement),
        page && h(Grille,{jeu:this.jeu,edition:this}),
        h("div",{class:"grille-pied",role:"status"},
          page && h("strong",null,n+" "+(n===1 ? t.ligne.toLowerCase() : t.lignes)),
          page && !page.raison && h("span",null,t.identite+" · "+page.identite.join(", ")),
          h("span",null,this.busy ? t.attente : message || (page && !page.raison ? t.aide : ""))),
        h("details",{class:"ed-journal"},h("summary",null,t.journal+" ("+journal.length+")"),
          journal.map(entree=>h("div",null,EditeurSQL.extrait(entree.sql),
            h("small",null,t.valeurs),h("pre",null,JSON.stringify(entree.valeurs))))));
    }
  }

  PSModules.enregistrer(id,{
    menuContextuel:[{groupe:20,ordre:10,
      libelle:t.ouvrir,icone:"grille",
      visible:({session,objet,colonne,capacites}) => !!session && !session.lectureSeule &&
        !capacites?.lectureSeule && objet?.type==="table" && !colonne,
      executer:({objet,ouvrirDocument}) => ouvrirDocument("table",{
        id:objet.nom,titre:t.titre+" · "+objet.nom,donnees:{table:objet.nom}
      })
    },{
      groupe:20,ordre:10,libelle:t.ouvrir,icone:"grille",
      visible:({session,objet,colonne,capacites}) => !!session && !!(session.lectureSeule || capacites?.lectureSeule) &&
        objet?.type==="table" && !colonne,
      desactive:()=>true
    }],
    onglets:{table:{titre:t.titre,icone:"grille",
      etat:donnees => {
        const doc = documents.get(donnees);
        const modifie = !!(doc?.enAttente() || doc?.commandes?.saisie());
        return {modifie,avertir:modifie || doc?.busy};
      },
      avantFermeture:async donnees => {
        const doc = documents.get(donnees);
        if (!doc) return true;
        if (doc.busy) await doc.operation;
        if (doc.commandes?.saisie() && await doc.commandes.enregistrer()) return true;
        return !doc.enAttente() || window.confirm(t.abandonner);
      },
      rendre:props => props.contexte.h(EditionDonnees,props)}}
  });
})();
