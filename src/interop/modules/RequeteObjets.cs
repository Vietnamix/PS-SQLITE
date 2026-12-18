namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;

public sealed partial class Session {
    public string ObjetRequete(string action,string type,string nom,string argument,string accord) {
        return Planifier(c => c.ObjetRequete(action,type,nom,argument,accord)).GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    // Une confirmation est propre à la connexion, à la demande et à son instantané.
    string accordObjet, demandeObjet;

    string ConfirmerObjet(string accord,string action,string type,string nom,string argument,
                          long version,object lignes,List<string> dependances) {
        string demande = Json.Texte(new object[]{action,type,nom,argument,version,lignes,dependances});
        bool accepte = accordObjet != null && accordObjet == accord && demandeObjet == demande;
        demandeObjet = accepte ? null : demande;
        accordObjet = accepte ? null : Guid.NewGuid().ToString("N");
        if (accepte) return null;
        return Json.Texte(new Hashtable {{"confirmer",true},{"accord",accordObjet},
            {"lignes",lignes},{"dependances",dependances}});
    }

    List<object[]> ObjetsRequete() {
        // sqlite_master plutôt que sqlite_schema (3.33) : même table, nom accepté par toutes les versions.
        return Lire("SELECT type,name,tbl_name,sql FROM main.sqlite_master "+
                    "WHERE type IN ('table','view','trigger','index') AND sql IS NOT NULL ORDER BY rowid");
    }

    List<string> DependancesObjet(List<object[]> objets,string nom,bool table) {
        var resultat = new List<string>();
        foreach (var r in objets) {
            string type = (string)r[0], autre = (string)r[1];
            if (type == "table" && table) {
                foreach (var cle in Lire("PRAGMA main.foreign_key_list("+Identifiant(autre)+")")) {
                    if (MemeNom((string)cle[2],nom))
                        resultat.Add("Clé étrangère de "+autre+" ("+cle[3]+", ON DELETE "+cle[6]+")");
                }
            } else if (type == "trigger" || (type == "view" && !MemeNom(autre,nom))) {
                if ((type == "trigger" && MemeNom((string)r[2],nom)) ||
                    MotsVue((string)r[3]).Any(m => MemeNom(m.Valeur,nom)))
                    resultat.Add((type == "trigger" ? "Déclencheur " : "Vue ")+autre);
            }
        }
        return resultat;
    }

    internal string ObjetRequete(string action,string type,string nom,string argument,string accord) {
        bool table = type == "table";
        // Index et déclencheurs de l'explorateur : script CREATE ou DROP et suppression seulement.
        bool annexe = type == "index" || type == "trigger";
        if ((!table && type != "view" && !annexe) || String.IsNullOrEmpty(nom) || nom.Contains("\0") ||
            nom.StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Table, vue, index ou déclencheur utilisateur attendu.");
        if (annexe && action != "script" && action != "supprimer")
            throw new ArgumentException("Opération indisponible pour cet objet.");
        bool lecture = action == "script" || action == "definition" || action == "tester";
        if (!lecture && LectureSeule) throw new InvalidOperationException("Base en lecture seule.");
        if (TransactionOuverte) throw new InvalidOperationException("Terminez la transaction de la base.");
        if (!table && action == "modifier")
            return ModifierVue(nom,nom,argument,null,action,accord);
        if (!table && action == "renommer")
            return ModifierVue(argument,nom,"",null,action,accord);

        Lire(lecture ? "BEGIN" : "BEGIN IMMEDIATE");
        try {
            var objets = ObjetsRequete();
            var objet = objets.Find(r => (string)r[0] == type && (string)r[1] == nom);
            if (objet == null) throw new ArgumentException("Objet introuvable. Actualisez le schéma.");
            string cible = "main."+Identifiant(nom);
            if (lecture) {
                string sql;
                int debut = 0;
                if (annexe) {
                    if (action != "script" || (argument != "CREATE" && argument != "DROP"))
                        throw new ArgumentException("Script indisponible pour cet objet.");
                    sql = argument == "CREATE" ? (string)objet[3]+";" :
                        (type == "index" ? "DROP INDEX " : "DROP TRIGGER ")+"\"main\"."+Identifiant(nom)+";";
                }
                else if (action == "script") sql = ScriptObjet(objets,objet,argument);
                else if (table) throw new ArgumentException("Vue attendue.");
                else if (action == "definition") sql = RenommerDeclaration((string)objet[3],nom,false);
                else {
                    string selection;
                    AnalyserVue(argument,nom,out selection,out debut);
                    sql = SelectionVue(selection);
                }
                Lire("COMMIT");
                return Json.Texte(new Hashtable {{"sql",sql},{"debut",debut}});
            }

            string commande;
            object lignes = null;
            if (action == "supprimer") {
                if (table) lignes = Lire("SELECT count(*) FROM "+cible)[0][0];
                commande = (table ? "DROP TABLE " : type == "view" ? "DROP VIEW " :
                            type == "index" ? "DROP INDEX " : "DROP TRIGGER ")+cible;
            } else if (table && action == "renommer" && !String.IsNullOrWhiteSpace(argument) && !argument.Contains("\0")) {
                commande = "ALTER TABLE "+cible+" RENAME TO "+Identifiant(argument);
            } else throw new ArgumentException("Opération ou nom invalide.");
            var dependances = annexe ? new List<string>() : DependancesObjet(objets,nom,table);
            long version = (long)Lire("PRAGMA main.schema_version")[0][0];
            string question = ConfirmerObjet(accord,action,type,nom,argument,version,lignes,dependances);
            if (question != null) {
                AnnulerTransaction();
                return question;
            }
            ExecuterDefinition(commande);
            Lire("COMMIT");
            return "{\"confirmer\":false}";
        } catch {
            AnnulerTransaction();
            throw;
        }
    }

    string ScriptObjet(List<object[]> objets,object[] objet,string script) {
        string nom = (string)objet[1], id = Identifiant(nom), cible = "\"main\"."+id;
        bool table = (string)objet[0] == "table";
        if (script == "CREATE") {
            var definitions = new List<string>{(string)objet[3]};
            if (table) foreach (string type in new[]{"index","trigger"})
                definitions.AddRange(objets.Where(r => (string)r[0] == type && MemeNom((string)r[2],nom))
                                           .Select(r => (string)r[3]));
            return String.Join(";\n\n",definitions)+";";
        }
        if (script == "DROP") return (table ? "DROP TABLE " : "DROP VIEW ")+cible+";";
        var infos = InfosColonnes(id);
        var visibles = infos.Where(r => (long)r[6] != 1).Select(r => Identifiant((string)r[1])).ToList();
        if (visibles.Count == 0) throw new ArgumentException("Aucune colonne disponible.");
        if (script == "SELECT") return "SELECT "+String.Join(", ",visibles)+"\nFROM "+cible+";";
        if (!table || (script != "INSERT" && script != "UPDATE" && script != "DELETE"))
            throw new ArgumentException("Script indisponible pour cet objet.");
        var colonnes = infos.Where(r => (long)r[6] == 0).Select(r => Identifiant((string)r[1])).ToList();
        if (script == "INSERT")
            return "INSERT INTO "+cible+" ("+String.Join(", ",colonnes)+")\nVALUES ("+
                String.Join(", ",colonnes.Select((c,i) => "@p"+(i+1)))+");";
        var cles = infos.Where(r => (long)r[5] > 0).OrderBy(r => (long)r[5])
                        .Select(r => Identifiant((string)r[1])).ToList();
        if (cles.Count == 0) {
            string rowid = new[]{"rowid","_rowid_","oid"}.FirstOrDefault(n => !infos.Any(r => MemeNom((string)r[1],n)));
            if (rowid == null) throw new ArgumentException("Aucune clé de ligne accessible.");
            cles.Add(Identifiant(rowid));
        }
        string filtre = "\nWHERE "+String.Join(" AND ",cles.Select((c,i) => c+" = @cle"+(i+1)))+";";
        if (script == "DELETE") return "DELETE FROM "+cible+filtre;
        var valeurs = colonnes.Except(cles).ToList();
        if (valeurs.Count == 0) valeurs = colonnes;
        return "UPDATE "+cible+"\nSET "+String.Join(", ",valeurs.Select((c,i) => c+" = @p"+(i+1)))+filtre;
    }
}
}
