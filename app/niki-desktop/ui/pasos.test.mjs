import assert from "node:assert/strict";
import test from "node:test";

import { ListaPasos, textoPaso } from "./pasos.js";

test("un paso empieza corriendo y termina listo", () => {
  const l = new ListaPasos();
  l.agregar({ estado: "empieza", etiqueta: "Corriendo un comando", detalle: "git status" });
  assert.equal(l.pasos[0].estado, "corriendo");
  l.agregar({ estado: "termina", etiqueta: "Corriendo un comando", segundos: 1.23 });
  assert.equal(l.pasos[0].estado, "listo");
  assert.equal(textoPaso(l.pasos[0]), "Corriendo un comando · git status (1.2 s)");
  assert.equal(l.resumen(), "Hizo 1 paso");
});

test("cada final cierra su propio paso y los fallos se cuentan", () => {
  const l = new ListaPasos();
  l.agregar({ estado: "empieza", etiqueta: "Leyendo un archivo", detalle: "a.md" });
  l.agregar({ estado: "empieza", etiqueta: "Corriendo un comando", detalle: "npm test" });
  l.agregar({ estado: "termina", etiqueta: "Corriendo un comando", error: true });
  l.agregar({ estado: "termina", etiqueta: "Leyendo un archivo" });
  assert.deepEqual(l.pasos.map((p) => p.estado), ["listo", "fallo"]);
  assert.equal(l.resumen(), "Hizo 2 pasos, 1 falló");
});

test("un final sin comienzo igual queda, y lo raro se ignora", () => {
  const l = new ListaPasos();
  l.agregar(null);
  l.agregar({ estado: "empieza" });
  assert.equal(l.vacia, true);
  l.agregar({ estado: "termina", etiqueta: "Abriendo una app", segundos: 0.05 });
  assert.equal(l.pasos.length, 1);
  assert.equal(textoPaso(l.pasos[0]), "Abriendo una app");
});
