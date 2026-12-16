import assert from "node:assert/strict";
import test from "node:test";

import { cuerpoTurno } from "./turno.js";

const historial = [
  { role: "user", content: "¿Conviene Postgres o SQLite para esto?" },
  { role: "assistant", content: "SQLite alcanza." },
];

test("un turno normal manda el historial tal cual y respeta la ruta rápida", () => {
  const c = cuerpoTurno({ sessionId: "s1", texto: "hola", historial, rapida: true });
  assert.equal(c.messages, historial);
  assert.equal(c.rapida, true);
  assert.equal("pensarMas" in c, false);
  assert.equal(c.channel, "niki-desktop");
});

test("Pensar más va al agente, con la pregunta al final y sin tocar el historial", () => {
  const c = cuerpoTurno({ sessionId: "s1", texto: historial[0].content, historial, rapida: true, pensarMas: true });
  assert.equal(c.pensarMas, true);
  assert.equal(c.rapida, false);
  assert.equal(c.messages.length, 3);
  assert.deepEqual(c.messages.at(-1), { role: "user", content: historial[0].content });
  assert.equal(historial.length, 2);
});
