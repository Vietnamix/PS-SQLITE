PSModules.definirTextes("edition-donnees", {
  ouvrir:"Modifier les 200 premières lignes", titre:"Édition", plafond:"Premières lignes",
  actualiser:"Actualiser", enregistrer:"Enregistrer", annuler:"Annuler", supprimer:"Supprimer",
  recharger:"Recharger la ligne", journal:"Journal SQL", valeurs:"Valeurs liées",
  identite:"Identifiant", nouvelle:"Ajouter une ligne", ligne:"Ligne", lignes:"lignes",
  selection:"Sélectionner la ligne. Ctrl pour ajouter, Maj pour une plage.",
  aide:"F2 ou double clic pour modifier · Ctrl+0 pour NULL · Échap pour annuler · Quitter la ligne pour enregistrer",
  confirmation:n => "Supprimer "+(n===1 ? "cette ligne" : "ces "+n+" lignes")+" ? Les suppressions en cascade s’appliquent. Chaque ligne sera validée séparément.",
  attente:"Opération en cours…", modifiee:"Modifications en attente", succes:"Ligne enregistrée.",
  retiree:"La ligne n’existe plus sous cet identifiant.", relue:"Ligne rechargée.",
  supprimees:n => n===1 ? "Une ligne supprimée." : n+" lignes supprimées.",
  terminer:"Enregistrez ou annulez la modification avant de supprimer.",
  abandonner:"Abandonner la ligne non enregistrée et fermer cet onglet ?", calculee:"Calculée",
  contraintes:{
    "NOT NULL":"Cette colonne exige une valeur.",
    "UNIQUE":"Cette valeur existe déjà.",
    "CHECK":"La valeur ne respecte pas la condition de la table.",
    "FOREIGN KEY":"Cette opération viole une contrainte de clé étrangère."
  },
  contrainte:"Contrainte SQLite", invalide:"Indiquez un nombre entier de 1 à 100 000.",
  schema:"Impossible d’actualiser l’explorateur."
});
