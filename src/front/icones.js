/* =====================================================================
   PS-SQLITE : jeu d'icônes original des maquettes
   ---------------------------------------------------------------------
   Usage dans une page :
     <script src="assets/icones.js"></script>
     <i data-icone="table"></i>                  icône de 16 px
     <i data-icone="table" class="ic-table"></i> classes recopiées sur le SVG
     <i data-icone="base" data-taille="24"></i>  tailles : 12, 16, 20, 24, 32
     <i data-icone="info" data-libelle="Information"></i>  icône porteuse de sens
   Chaque <i data-icone> est remplacé par un <svg class="icone"> dessiné
   sur une grille de 16 x 16, trait de 1,35 px, couleur currentColor.
   Toutes les icônes ont été dessinées pour PS-SQLITE ; aucune ne reprend
   un jeu existant. Liste complète : PSIcones.noms().
   Après un ajout dynamique de contenu : PSIcones.injecter(element).
   ===================================================================== */
(function () {
  "use strict";

  var C = '<circle cx="8" cy="11.6" r=".65" fill="currentColor" stroke="none"/>';
  var CYL = '<ellipse cx="8" cy="3.5" rx="5.5" ry="2"/><path d="M2.5 3.5v9c0 1.1 2.5 2 5.5 2s5.5-.9 5.5-2v-9"/>';

  var I = {
    /* --- Objets de base de données --- */
    "base": CYL + '<path d="M2.5 8c0 1.1 2.5 2 5.5 2s5.5-.9 5.5-2"/>',
    "base-attachee": '<ellipse cx="6.5" cy="3.5" rx="4.5" ry="1.8"/><path d="M2 3.5v7.5c0 1 2 1.8 4.5 1.8"/><path d="M11 3.5v3.5"/><path d="M2 7.25c0 1 2 1.8 4.5 1.8"/><path d="M10.25 9.5h-.75a1.75 1.75 0 0 0 0 3.5h.75M12.75 9.5h.75a1.75 1.75 0 0 1 0 3.5h-.75M10.25 11.25h2.5"/>',
    "base-memoire": '<rect x="4" y="4" width="8" height="8" rx="1"/><path d="M6.5 1.5V4M9.5 1.5V4M6.5 12v2.5M9.5 12v2.5M1.5 6.5H4M1.5 9.5H4M12 6.5h2.5M12 9.5h2.5"/><path d="M6.5 6.5h3v3h-3z"/>',
    "nouvelle-base": '<ellipse cx="7" cy="3.5" rx="5" ry="1.8"/><path d="M2 3.5v9c0 1 2.25 1.8 5 1.8"/><path d="M12 3.5v4"/><path d="M2 8c0 1 2.25 1.8 5 1.8"/><path d="M12 10v5M9.5 12.5h5"/>',
    "table": '<rect x="1.5" y="2.5" width="13" height="11" rx="1.5"/><path d="M1.5 6h13M1.5 9.75h13M6 6v7.5"/>',
    "table-virtuelle": '<rect x="1.5" y="2.5" width="13" height="11" rx="1.5" stroke-dasharray="2.2 1.6"/><path d="M1.5 6h13M6 6v7.5"/>',
    "table-systeme": '<path d="M8.5 13.5H3a1.5 1.5 0 0 1-1.5-1.5V4A1.5 1.5 0 0 1 3 2.5h10A1.5 1.5 0 0 1 14.5 4v4"/><path d="M1.5 6h13M6 6v7.5"/><circle cx="12.25" cy="12.25" r="1.3"/><path d="M12.25 9.6v.8M12.25 14.1v.8M9.6 12.25h.8M14.1 12.25h.8"/>',
    "vue": '<rect x="1.5" y="2.5" width="13" height="11" rx="1.5"/><path d="M1.5 5.5h13"/><path d="M4 9.5s1.6-2.5 4-2.5 4 2.5 4 2.5-1.6 2.5-4 2.5-4-2.5-4-2.5z"/><circle cx="8" cy="9.5" r=".9"/>',
    "index": '<path d="M2 4h5M2 8h7.5M2 12h10"/><path d="M13 2.5v6.5M11 7l2 2 2-2"/>',
    "declencheur": '<path d="M9.25 1.5 3.5 9h4.25l-1 5.5L12.5 7H8.25z"/>',
    "colonne": '<rect x="5" y="1.5" width="6" height="13" rx="1"/><path d="M5 5h6"/>',
    "cle-primaire": '<circle cx="5" cy="8" r="3"/><path d="M8 8h6.5M12 8v2.5M14.5 8v2"/>',
    "cle-etrangere": '<circle cx="4.5" cy="10.5" r="2.5"/><path d="M7 10.5h4M9.5 10.5v2"/><path d="M9.5 2.5h5V7.5M14.5 2.5 9.75 7.25"/>',
    "cle": '<circle cx="5" cy="8" r="3"/><path d="M8 8h6.5M12 8v2.5M14.5 8v2"/>',
    "contrainte": '<path d="M4.5 2.5h-2v11h2M11.5 2.5h2v11h-2"/><path d="M5.5 8.25l1.75 1.75L10.5 6.5"/>',
    "fonction": '<path d="M9.5 2.6c-1.5-.5-2.5.3-2.75 1.75L5.5 12c-.25 1.4-1.25 2-2.5 1.5"/><path d="M4.5 6.5H9"/><path d="M10 8.5l3.5 4.5M13.5 8.5 10 13"/>',
    "recherche-texte": '<path d="M1.5 3.5h7M1.5 6.5h4.5M1.5 9.5h3.5"/><circle cx="10" cy="9" r="3"/><path d="M12.2 11.2l2.3 2.3"/>',
    "spatial": '<rect x="1.5" y="1.5" width="9" height="7" rx=".5"/><rect x="5.5" y="5.5" width="9" height="9" rx=".5" stroke-dasharray="2 1.5"/>',
    "dossier": '<path d="M1.5 4.5a1 1 0 0 1 1-1H6l1.5 1.5h6a1 1 0 0 1 1 1v6.5a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1z"/>',
    "dossier-ouvert": '<path d="M1.5 12.5v-8a1 1 0 0 1 1-1H6l1.5 1.5h5a1 1 0 0 1 1 1v1"/><path d="M1.5 12.5 3.5 7.5H15l-2 5z"/>',
    "fichier": '<path d="M3.5 1.5h6l3 3v10h-9z"/><path d="M9.5 1.5v3h3"/><path d="M5.5 8h5M5.5 10.5h5M5.5 13h3"/>',
    "requete": '<path d="M3.5 1.5h6l3 3v10h-9z"/><path d="M9.5 1.5v3h3"/><path d="M7 8 5.5 9.75 7 11.5M9 8l1.5 1.75L9 11.5"/>',
    "script": '<path d="M4 11V2.5a1 1 0 0 1 1-1h8.5V12a2.5 2.5 0 0 1-2.5 2.5H3.5a2 2 0 0 1-2-2V11H9v1.5a2 2 0 0 0 2 2"/><path d="M6.5 4.5h4.5M6.5 7.5h4.5"/>',
    "modele": '<path d="M2.5 5V2.5H5M11 2.5h2.5V5M13.5 11v2.5H11M5 13.5H2.5V11"/><path d="M5.5 6.5h5M5.5 9.5h3"/>',
    "journal": '<path d="M4.5 1.5h8v11h-8z"/><path d="M2.5 3.5v11h8"/><path d="M6.5 4.5h4M6.5 7h4M6.5 9.5h2.5"/>',
    "pages": '<rect x="1.5" y="1.5" width="5.5" height="5.5" rx=".75"/><rect x="9" y="1.5" width="5.5" height="5.5" rx=".75"/><rect x="1.5" y="9" width="5.5" height="5.5" rx=".75"/><rect x="9" y="9" width="5.5" height="5.5" rx=".75" stroke-dasharray="1.6 1.2"/>',
    "blob": '<rect x="1.5" y="3.5" width="13" height="9" rx="1"/><path d="M4.5 6v4M7 6.5a1 1 0 0 1 2 0v3a1 1 0 0 1-2 0zM11.5 6v4"/>',
    "image": '<rect x="1.5" y="2.5" width="13" height="11" rx="1.5"/><circle cx="5.5" cy="6" r="1.25"/><path d="M1.5 12 6 8.5l3 2.5 2-1.5 3.5 3"/>',
    "valeur-null": '<circle cx="8" cy="8" r="4.5"/><path d="M3 13 13 3"/>',

    /* --- Exécution et édition --- */
    "executer": '<path d="M4.5 2.5v11l9-5.5z" fill="currentColor"/>',
    "arreter": '<rect x="3.5" y="3.5" width="9" height="9" rx="1.5" fill="currentColor"/>',
    "pause": '<path d="M5.5 3v10M10.5 3v10"/>',
    "enregistrer": '<path d="M2.5 2.5h9l2 2v9h-11z"/><path d="M5 2.5v3.5h5.5V2.5"/><rect x="4.5" y="9" width="7" height="4.5"/>',
    "ouvrir": '<path d="M1.5 12.5v-8a1 1 0 0 1 1-1H6l1.5 1.5h5a1 1 0 0 1 1 1v1"/><path d="M1.5 12.5 3.5 7.5H15l-2 5z"/>',
    "nouveau": '<path d="M9.5 1.5h-6v13h9v-6"/><path d="M12.5 1.5v5M10 4h5"/>',
    "actualiser": '<path d="M13.5 8a5.5 5.5 0 1 1-1.6-3.9"/><path d="M12.5 1.5v3h-3"/>',
    "filtre": '<path d="M1.5 2.5h13l-5 6v5l-3 1.5V8.5z"/>',
    "rechercher": '<circle cx="7" cy="7" r="4.5"/><path d="M10.5 10.5l4 4"/>',
    "plan": '<rect x="1.5" y="2" width="5" height="3.5" rx=".75"/><rect x="9.5" y="2" width="5" height="3.5" rx=".75"/><rect x="5.5" y="10.5" width="5" height="3.5" rx=".75"/><path d="M4 5.5V8h8V5.5M8 8v2.5"/>',
    "bytecode": '<path d="M2.5 3.5h2M2.5 6.5h2M2.5 9.5h2M2.5 12.5h2M6.5 3.5h7M6.5 6.5h5M6.5 9.5h7M6.5 12.5h4"/>',
    "copier": '<rect x="5.5" y="5.5" width="9" height="9" rx="1.5"/><path d="M10.5 5.5V3a1.5 1.5 0 0 0-1.5-1.5H3A1.5 1.5 0 0 0 1.5 3v6A1.5 1.5 0 0 0 3 10.5h2.5"/>',
    "coller": '<rect x="2.5" y="3" width="11" height="11.5" rx="1.5"/><path d="M5.5 3V1.5h5V3"/><path d="M5.5 7.5h5M5.5 10.5h3.5"/>',
    "couper": '<circle cx="4.5" cy="11.5" r="2"/><circle cx="11.5" cy="11.5" r="2"/><path d="M6 10 12 2M10 10 4 2"/>',
    "modifier": '<path d="M10.5 2.5l3 3L6 13H3v-3z"/><path d="M9 4l3 3"/>',
    "supprimer": '<path d="M2.5 4h11M6 4V2.5h4V4"/><path d="M3.75 4l.75 10h7l.75-10"/><path d="M6.5 6.5v5M9.5 6.5v5"/>',
    "annuler": '<path d="M5.5 3 2.5 6l3 3"/><path d="M2.5 6h7a4 4 0 0 1 0 8h-3"/>',
    "retablir": '<path d="M10.5 3l3 3-3 3"/><path d="M13.5 6h-7a4 4 0 0 0 0 8h3"/>',
    "commenter": '<path d="M2.5 3.5h11V11H7l-3 2.5V11H2.5z"/><path d="M5 7.25h6"/>',
    "indenter": '<path d="M6.5 3.5h7M6.5 6.5h7M6.5 9.5h7M2.5 12.5h11"/><path d="M2.5 5l2 1.5-2 1.5"/>',
    "formater": '<path d="M2.5 3.5h11M4.5 6.5h9M4.5 9.5h6M2.5 12.5h11"/>',
    "ligne-plus": '<rect x="1.5" y="2.5" width="13" height="7" rx="1"/><path d="M1.5 6h13M8 11v4M6 13h4"/>',
    "ligne-moins": '<rect x="1.5" y="2.5" width="13" height="7" rx="1"/><path d="M1.5 6h13M5.5 13h5"/>',
    "valider": '<path d="M2.5 8.5 6 12l7.5-8"/>',
    "transaction": '<path d="M2.5 5.5h9M9 3l2.5 2.5L9 8"/><path d="M13.5 10.5h-9M7 8l-2.5 2.5L7 13"/>',
    "lecture-seule": '<path d="M10.5 2.5l3 3L6 13H3v-3z"/><path d="M1.5 1.5l13 13"/>',
    "historique": '<path d="M2.5 8a5.5 5.5 0 1 0 1.6-3.9"/><path d="M2 2.5V5h2.5"/><path d="M8 5v3.25l2 1.25"/>',
    "horloge": '<circle cx="8" cy="8" r="6.5"/><path d="M8 4.5V8l2.5 1.5"/>',
    "grille": '<rect x="1.5" y="1.5" width="13" height="13" rx="1"/><path d="M1.5 6h13M1.5 10.5h13M6 1.5v13M10.5 1.5v13"/>',
    "texte": '<path d="M2.5 3.5h11M2.5 6.5h11M2.5 9.5h11M2.5 12.5h7"/>',
    "json": '<path d="M5.5 2.5c-1.5 0-2 .5-2 2V6c0 1-.5 2-1.5 2 1 0 1.5 1 1.5 2v1.5c0 1.5.5 2 2 2"/><path d="M10.5 2.5c1.5 0 2 .5 2 2V6c0 1 .5 2 1.5 2-1 0-1.5 1-1.5 2v1.5c0 1.5-.5 2-2 2"/>',
    "tri-haut": '<path d="M8 13V3M4.5 6.5 8 3l3.5 3.5"/>',
    "tri-bas": '<path d="M8 3v10M4.5 9.5 8 13l3.5-3.5"/>',

    /* --- Tâches, outils, fenêtres --- */
    "sauvegarde": '<ellipse cx="8" cy="10" rx="5.5" ry="1.8"/><path d="M2.5 10v2.5c0 1 2.5 1.8 5.5 1.8s5.5-.8 5.5-1.8V10"/><path d="M8 1.5V7M5.5 4.5 8 7l2.5-2.5"/>',
    "restauration": '<ellipse cx="9.5" cy="4" rx="4.5" ry="1.6"/><path d="M5 4v6c0 .9 2 1.6 4.5 1.6S14 10.9 14 10V4"/><path d="M1.75 8.5a6 6 0 0 0 4.75 6"/><path d="M1.5 11.25V8.5h2.75"/>',
    "importer": '<path d="M9.5 2.5h3a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-3"/><path d="M1.5 8h8M6.5 5l3 3-3 3"/>',
    "exporter": '<path d="M6.5 2.5h-3a1 1 0 0 0-1 1v9a1 1 0 0 0 1 1h3"/><path d="M6.5 8h8M11.5 5l3 3-3 3"/>',
    "telecharger": '<path d="M8 2v8.5M4.5 7 8 10.5 11.5 7"/><path d="M2.5 11.5v2h11v-2"/>',
    "televerser": '<path d="M8 10.5V2M4.5 5.5 8 2l3.5 3.5"/><path d="M2.5 11.5v2h11v-2"/>',
    "compacter": '<path d="M2 2l3.5 3.5M5.5 2.75V5.5H2.75M14 14l-3.5-3.5M10.5 13.25V10.5h2.75M14 2l-3.5 3.5M10.5 2.75V5.5h2.75M2 14l3.5-3.5M5.5 13.25V10.5H2.75"/>',
    "integrite": '<rect x="2.5" y="1.5" width="11" height="13" rx="1.5"/><path d="M5 5.5l1 1 2-2M5 10l1 1 2-2M9.5 6h2M9.5 10.5h2"/>',
    "checkpoint": '<path d="M3.5 14.5v-13M3.5 2.5h9l-2 3 2 3h-9"/>',
    "calendrier": '<rect x="1.5" y="2.5" width="13" height="12" rx="1.5"/><path d="M1.5 6h13M5 1v3M11 1v3M4.5 9h1.5M7.5 9H9M10.5 9H12M4.5 11.75h1.5M7.5 11.75H9"/>',
    "parametres": '<circle cx="8" cy="8" r="2.25"/><path d="M6.9 1.5h2.2l.4 1.9 1.3.7 1.8-.7 1.1 1.9-1.4 1.3v1.6l1.4 1.3-1.1 1.9-1.8-.7-1.3.7-.4 1.9H6.9l-.4-1.9-1.3-.7-1.8.7-1.1-1.9 1.4-1.3V7.1L2.3 5.8l1.1-1.9 1.8.7 1.3-.7z"/>',
    "securite": '<path d="M8 1.5l5.5 2V8c0 3.2-2.4 5.6-5.5 6.5C4.9 13.6 2.5 11.2 2.5 8V3.5z"/><path d="M5.5 8l1.75 1.75L10.5 6.5"/>',
    "verrou": '<rect x="3" y="7" width="10" height="7.5" rx="1.5"/><path d="M5 7V5a3 3 0 0 1 6 0v2"/><path d="M8 10v1.5"/>',
    "verrou-ouvert": '<rect x="3" y="7" width="10" height="7.5" rx="1.5"/><path d="M5 7V5a3 3 0 0 1 5.8-1"/><path d="M8 10v1.5"/>',
    "moniteur": '<rect x="1.5" y="2.5" width="13" height="9" rx="1"/><path d="M3.5 8h2L7 5l2 5 1.5-2h2"/><path d="M5.5 14.5h5M8 11.5v3"/>',
    "jauge": '<path d="M2.5 11.5a5.5 5.5 0 1 1 11 0"/><path d="M8 11.5l3-3.5"/><circle cx="8" cy="11.5" r=".9"/>',
    "rapport": '<path d="M3.5 1.5h9v13h-9z"/><path d="M6 11.5v-2M8 11.5v-5M10 11.5V8"/>',
    "graphique": '<path d="M1.5 1.5v13h13"/><path d="M5 11V8M8.5 11V4.5M12 11V6.5"/>',
    "diagramme": '<rect x="1.5" y="1.5" width="5.5" height="4.5" rx="1"/><rect x="9" y="10" width="5.5" height="4.5" rx="1"/><path d="M4.25 6v6.25H9"/><path d="M7 3.75h4.25V10"/>',
    "comparer": '<rect x="1.5" y="2.5" width="5" height="11" rx="1"/><rect x="9.5" y="2.5" width="5" height="11" rx="1"/><path d="M6.5 6h3M8.5 4.75 9.75 6 8.5 7.25M9.5 10h-3M7.5 8.75 6.25 10l1.25 1.25"/>',
    "assistant": '<path d="M2 14 10.5 5.5"/><path d="M9 4l3 3"/><path d="M12.5 1.5v2M11.5 2.5h2M14 5.5V7M13.25 6.25h1.5M5.5 2v1.5M4.75 2.75h1.5"/>',
    "console": '<rect x="1.5" y="2.5" width="13" height="11" rx="1.5"/><path d="M4.5 6.5l2 1.75-2 1.75M8 11h3.5"/>',
    "liste": '<path d="M5.5 3.5h9M5.5 8h9M5.5 12.5h9"/><circle cx="2.5" cy="3.5" r=".6" fill="currentColor"/><circle cx="2.5" cy="8" r=".6" fill="currentColor"/><circle cx="2.5" cy="12.5" r=".6" fill="currentColor"/>',
    "utilisateur": '<circle cx="8" cy="5" r="2.75"/><path d="M2.5 14.5c.5-3 2.75-4.5 5.5-4.5s5 1.5 5.5 4.5"/>',
    "processus": '<rect x="2.5" y="2.5" width="11" height="11" rx="1.5"/><path d="M5 6h6M5 8.5h6M5 11h3.5"/><path d="M2.5 1v1.5M13.5 1v1.5"/>',
    "reseau": '<rect x="5.5" y="1.5" width="5" height="4" rx=".75"/><rect x="1.5" y="10.5" width="5" height="4" rx=".75"/><rect x="9.5" y="10.5" width="5" height="4" rx=".75"/><path d="M8 5.5V8M4 10.5V8h8v2.5"/>',
    "lien": '<path d="M7 9a3 3 0 0 0 4.2.3l2-2A3 3 0 0 0 9 3.1L8 4"/><path d="M9 7a3 3 0 0 0-4.2-.3l-2 2A3 3 0 0 0 7 12.9l1-.9"/>',
    "jeton": '<rect x="1.5" y="3.5" width="13" height="9" rx="1.5"/><circle cx="5.25" cy="8" r="1.5"/><path d="M8.5 6.5h3.5M8.5 9.5h2.5"/>',
    "langue": '<circle cx="8" cy="8" r="6.5"/><path d="M1.5 8h13M8 1.5c-2.2 2-2.2 11 0 13M8 1.5c2.2 2 2.2 11 0 13"/>',
    "clavier": '<rect x="1.5" y="4" width="13" height="8.5" rx="1.25"/><path d="M4 6.75h.01M6.5 6.75h.01M9 6.75h.01M11.5 6.75h.01M4.5 10h7"/>',
    "police": '<path d="M1.5 13.5 5 3h1l3.5 10.5M2.8 10h5.4"/><path d="M14.5 13.5v-4a1.75 1.75 0 0 0-3.25-.9M14.5 11.25c-2.25 0-3.5.5-3.5 1.25s.6 1 1.4 1c1.1 0 2.1-.8 2.1-2.25"/>',
    "imprimer": '<path d="M4.5 5.5v-4h7v4"/><rect x="1.5" y="5.5" width="13" height="6" rx="1"/><path d="M4.5 9.5h7v5h-7z"/>',
    "fenetre": '<rect x="1.5" y="2.5" width="13" height="11" rx="1.5"/><path d="M1.5 5.5h13"/>',
    "panneau-gauche": '<rect x="1.5" y="2.5" width="13" height="11" rx="1.5"/><path d="M6 2.5v11"/>',
    "panneau-droit": '<rect x="1.5" y="2.5" width="13" height="11" rx="1.5"/><path d="M10 2.5v11"/>',
    "panneau-bas": '<rect x="1.5" y="2.5" width="13" height="11" rx="1.5"/><path d="M1.5 9.5h13"/>',
    "agrandir": '<path d="M9.5 1.5h5v5M14.5 1.5 9.5 6.5M6.5 14.5h-5v-5M1.5 14.5l5-5"/>',
    "poignee": '<circle cx="6" cy="4" r=".7" fill="currentColor"/><circle cx="10" cy="4" r=".7" fill="currentColor"/><circle cx="6" cy="8" r=".7" fill="currentColor"/><circle cx="10" cy="8" r=".7" fill="currentColor"/><circle cx="6" cy="12" r=".7" fill="currentColor"/><circle cx="10" cy="12" r=".7" fill="currentColor"/>',
    "plus-options": '<circle cx="3.5" cy="8" r=".9" fill="currentColor"/><circle cx="8" cy="8" r=".9" fill="currentColor"/><circle cx="12.5" cy="8" r=".9" fill="currentColor"/>',
    "accueil": '<path d="M2 7.5 8 2l6 5.5"/><path d="M3.5 6.5v7H7v-4h2v4h3.5v-7"/>',
    "favori": '<path d="M8 1.75l1.9 3.95 4.35.55-3.2 3 .85 4.3L8 11.4l-3.9 2.15.85-4.3-3.2-3 4.35-.55z"/>',
    "favori-plein": '<path d="M8 1.75l1.9 3.95 4.35.55-3.2 3 .85 4.3L8 11.4l-3.9 2.15.85-4.3-3.2-3 4.35-.55z" fill="currentColor"/>',
    "epingle": '<path d="M9.5 1.5l5 5-2 .5-2.5 2.5-.5 3-5-5 3-.5L10 4.5z"/><path d="M4.5 11.5l-3 3"/>',
    "oeil": '<path d="M1.5 8S4 3.5 8 3.5 14.5 8 14.5 8 12 12.5 8 12.5 1.5 8 1.5 8z"/><circle cx="8" cy="8" r="2"/>',
    "quitter": '<path d="M8 1.5v6"/><path d="M4.5 3.75a5.5 5.5 0 1 0 7 0"/>',
    "interdit": '<circle cx="8" cy="8" r="6.5"/><path d="M3.4 12.6l9.2-9.2"/>',
    "theme": '<circle cx="8" cy="8" r="6"/><path d="M8 2a6 6 0 0 0 0 12z" fill="currentColor"/>',
    "aide": '<circle cx="8" cy="8" r="6.5"/><path d="M6.1 6.1a2 2 0 0 1 3.9.6c0 1.3-2 1.6-2 2.8"/>' + C,

    /* --- États et messages --- */
    "avertissement": '<path d="M8 1.75 14.75 13.5H1.25z"/><path d="M8 6v3.5"/>' + C,
    "erreur": '<circle cx="8" cy="8" r="6.5"/><path d="M5.75 5.75l4.5 4.5M10.25 5.75l-4.5 4.5"/>',
    "info": '<circle cx="8" cy="8" r="6.5"/><path d="M8 7.25v4"/><circle cx="8" cy="4.9" r=".65" fill="currentColor" stroke="none"/>',
    "succes": '<circle cx="8" cy="8" r="6.5"/><path d="M5.25 8.25l2 2 3.5-4"/>',

    /* --- Commandes génériques --- */
    "fermer": '<path d="M4 4l8 8M12 4l-8 8"/>',
    "plus": '<path d="M8 3v10M3 8h10"/>',
    "moins": '<path d="M3 8h10"/>',
    "chevron-droite": '<path d="M6 3.5 10.5 8 6 12.5"/>',
    "chevron-gauche": '<path d="M10 3.5 5.5 8 10 12.5"/>',
    "chevron-bas": '<path d="M3.5 6 8 10.5 12.5 6"/>',
    "chevron-haut": '<path d="M3.5 10 8 5.5 12.5 10"/>',
    "chevrons-droite": '<path d="M3.5 3.5 8 8l-4.5 4.5M8.5 3.5 13 8l-4.5 4.5"/>',
    "chevrons-gauche": '<path d="M12.5 3.5 8 8l4.5 4.5M7.5 3.5 3 8l4.5 4.5"/>',
    "menu": '<path d="M2.5 4h11M2.5 8h11M2.5 12h11"/>',
    "deplier-tout": '<rect x="2" y="2" width="12" height="12" rx="1.5"/><path d="M5 8h6M8 5v6"/>',
    "replier-tout": '<rect x="2" y="2" width="12" height="12" rx="1.5"/><path d="M5 8h6"/>',
    "glisser": '<path d="M8 1.5v13M1.5 8h13M6 3.5l2-2 2 2M6 12.5l2 2 2-2M3.5 6l-2 2 2 2M12.5 6l2 2-2 2"/>'
  };

  /* Pictogramme de la marque PS-SQLITE, sur une grille de 20 x 20 :
     carré arrondi à la couleur d'accent, cylindre de données au trait clair,
     invite de commande à l'intérieur (PowerShell + SQLite). */
  var MARQUE = '<svg class="marque-picto" viewBox="0 0 20 20" aria-hidden="true">' +
    '<rect width="20" height="20" rx="4.5" fill="var(--accent)"/>' +
    '<g fill="none" stroke="#fff" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">' +
    '<ellipse cx="10" cy="5.6" rx="5.2" ry="1.9"/>' +
    '<path d="M4.8 5.6v8.6c0 1.05 2.35 1.9 5.2 1.9s5.2-.85 5.2-1.9V5.6"/>' +
    '<path d="M7.4 9.4l2.1 1.7-2.1 1.7M10.9 13h2.1"/></g></svg>';

  var TAILLES = { "12": "icone-12", "16": "", "20": "icone-20", "24": "icone-24", "32": "icone-32" };

  function svgPour(nom) {
    var corps = I[nom];
    if (corps === undefined) {
      if (window.console) { console.warn("PS-SQLITE icônes : nom inconnu « " + nom + " »"); }
      corps = '<rect x="2.5" y="2.5" width="11" height="11" rx="1.5" stroke-dasharray="2 1.5"/>';
    }
    return corps;
  }

  function remplacer(el) {
    var nom = el.getAttribute("data-icone");
    var html;
    if (nom === "marque") {
      html = MARQUE;
    } else {
      var classes = "icone";
      var t = el.getAttribute("data-taille");
      if (t && TAILLES[t]) { classes += " " + TAILLES[t]; }
      if (el.className) { classes += " " + el.className; }
      var libelle = el.getAttribute("data-libelle");
      var aria = libelle ? ' role="img" aria-label="' + libelle.replace(/"/g, "&quot;") + '"' : ' aria-hidden="true"';
      html = '<svg class="' + classes + '" viewBox="0 0 16 16" focusable="false"' + aria + ">" + svgPour(nom) + "</svg>";
    }
    var gabarit = document.createElement("template");
    gabarit.innerHTML = html;
    var svg = gabarit.content.firstChild;
    var titre = el.getAttribute("title");
    if (titre) { svg.setAttribute("data-titre", titre); }
    var style = el.getAttribute("style");
    if (style) { svg.setAttribute("style", style); }
    el.parentNode.replaceChild(svg, el);
  }

  function injecter(racine) {
    var liste = (racine || document).querySelectorAll("i[data-icone]");
    for (var k = 0; k < liste.length; k++) { remplacer(liste[k]); }
  }

  window.PSIcones = {
    injecter: injecter,
    svg: function (nom) { return '<svg class="icone" viewBox="0 0 16 16" aria-hidden="true">' + svgPour(nom) + "</svg>"; },
    noms: function () { return Object.keys(I).concat(["marque"]); }
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", function () { injecter(document); });
  } else {
    injecter(document);
  }
})();
