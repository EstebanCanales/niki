import assert from "node:assert/strict";
import test from "node:test";

import { buildNikiRuntimeInstructions, conContexto } from "./runtime.service";

test("las instrucciones de sistema no cambian de un turno al otro", () => {
  // El contexto del turno ya no va acá: si cambiara cada vez, el proveedor no podría
  // reusar el prefijo en caché de la conversación.
  assert.equal(buildNikiRuntimeInstructions("niki-desktop"), buildNikiRuntimeInstructions("niki-desktop"));
  assert.doesNotMatch(buildNikiRuntimeInstructions("niki-desktop"), /Wrapper context JSON/);
});

test("el contexto del turno va al principio del mensaje, marcado", () => {
  const conCtx = conContexto("¿qué tengo hoy?", '{"user":{"displayName":"Esteban"}}');
  assert.match(conCtx, /^<niki_context>\n\{"user"/);
  assert.match(conCtx, /<\/niki_context>\n\n¿qué tengo hoy\?$/);
  assert.equal(conContexto("hola", ""), "hola");
  assert.equal(conContexto("hola", undefined), "hola");
});

test("Pensar más agrega su instrucción y la voz la suya", () => {
  assert.match(buildNikiRuntimeInstructions("niki-desktop", { pensarMas: true }), /Pensar más/);
  assert.doesNotMatch(buildNikiRuntimeInstructions("niki-desktop"), /Pensar más/);
  assert.match(buildNikiRuntimeInstructions("niki-voice"), /MODO VOZ/);
});
