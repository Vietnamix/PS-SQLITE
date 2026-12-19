PSModules.definirTextes("sauvegarde", {
  titre:"Sauvegarde", menu:"Sauvegarder la base…",
  explication:"Copie en ligne par l’API de sauvegarde de SQLite : la base reste utilisable pendant la copie, qui reflète son dernier état validé.",
  source:"Base", destination:"Fichier de sauvegarde", parcourir:"Parcourir…", choisir:"Choisir le fichier de sauvegarde",
  verifier:"Vérifier la copie (PRAGMA quick_check)", compresser:"Compresser en .zip",
  sauvegarder:"Sauvegarder", arreter:"Arrêter", nouvelle:"Nouvelle sauvegarde",
  demarrage:"Préparation…", copie:"Copie", verification:"Vérification de la copie…", compression:"Compression…",
  pages:"pages", sur:"sur", remplacer:"Remplacer le fichier existant", interrompue:"Sauvegarde interrompue : aucun fichier n’a été écrit.",
  terminee:"Sauvegarde terminée", verifiee:"vérification : ok", nonVerifiee:"copie non vérifiée",
  anomalie:"La vérification de la copie signale des anomalies ; contrôlez aussi la base source (PRAGMA integrity_check)", taille:"Taille", duree:"Durée",
  chemin:"Fichier", vide:"Indiquez le fichier de sauvegarde.", enCours:"Une sauvegarde est en cours. L’arrêter et fermer ?"
});
