"use strict";
const PSModules = (() => {
  const modules = new Map(), textes = new Map();
  return Object.freeze({
    definirTextes(id, libelles) {
      if (textes.has(id)) throw Error("Textes dupliqués pour "+id);
      textes.set(id, Object.freeze({...libelles}));
    },
    enregistrer(id, definition) {
      if (!/^[a-z][a-z0-9-]*$/.test(id) || modules.has(id)) throw Error("Module invalide ou dupliqué : "+id);
      modules.set(id, definition);
    },
    modules: () => [...modules],
    textes: id => textes.get(id) || {}
  });
})();
