import { test } from "node:test";
import assert from "node:assert/strict";

import { FramePainter, describirTiempos } from "./timing.js";

function relojFalso() {
  const cola = new Map();
  let id = 0;
  return {
    raf: (fn) => (cola.set(++id, fn), id),
    caf: (n) => cola.delete(n),
    cuadro: () => {
      const fns = [...cola.values()];
      cola.clear();
      fns.forEach((fn) => fn());
    },
    pendientes: () => cola.size,
  };
}

test("muchos pedidos en un cuadro pintan una sola vez", () => {
  const r = relojFalso();
  let pintadas = 0;
  const p = new FramePainter(() => pintadas++, r.raf, r.caf);
  for (let i = 0; i < 50; i++) p.pedir();
  assert.equal(r.pendientes(), 1);
  r.cuadro();
  assert.equal(pintadas, 1);
  p.pedir();
  r.cuadro();
  assert.equal(pintadas, 2);
});

test("ya() pinta en el acto y no deja otro dibujo pendiente", () => {
  const r = relojFalso();
  let pintadas = 0;
  const p = new FramePainter(() => pintadas++, r.raf, r.caf);
  p.pedir();
  p.ya();
  assert.equal(pintadas, 1);
  r.cuadro();
  assert.equal(pintadas, 1);
});

test("cancelar() descarta lo pendiente", () => {
  const r = relojFalso();
  let pintadas = 0;
  const p = new FramePainter(() => pintadas++, r.raf, r.caf);
  p.pedir();
  p.cancelar();
  r.cuadro();
  assert.equal(pintadas, 0);
});

test("los tiempos del backend se describen en palabras", () => {
  assert.equal(describirTiempos(null), "");
  assert.equal(
    describirTiempos({ ruta: "agente", razonamiento: "low", etapas: { contexto: 40, primer_token: 2300, total: 5100 } }),
    "agente · razonamiento bajo · memoria y contexto 0.04 s · primera palabra 2.30 s · total 5.10 s",
  );
  assert.equal(
    describirTiempos({ ruta: "rapida", razonamiento: null, etapas: { primer_token: 320 } }),
    "ruta rápida · primera palabra 0.32 s",
  );
});
