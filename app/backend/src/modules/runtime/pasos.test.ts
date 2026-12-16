import assert from "node:assert/strict";
import test from "node:test";
import { pasoDesdeEvento } from "./pasos";

test("tool steps include status and omit argument previews", () => {
  assert.deepEqual(pasoDesdeEvento("tool.started", {
    tool: "read_file",
    preview: "private-note.txt",
  }), { estado: "empieza", etiqueta: "Leyendo un archivo" });
  assert.deepEqual(pasoDesdeEvento("tool.completed", {
    tool: "read_file",
    error: true,
    duration: 0.75,
  }), { estado: "termina", etiqueta: "Leyendo un archivo", error: true, segundos: 0.75 });
});

test("irrelevant events and internal tools stay out of the chat", () => {
  assert.equal(pasoDesdeEvento("turn.completed", {}), null);
  assert.equal(pasoDesdeEvento("tool.started", { tool: "_internal_probe" }), null);
  assert.deepEqual(pasoDesdeEvento("tool.started", { tool: "unrecognized_private_identifier" }),
    { estado: "empieza", etiqueta: "Usando una herramienta" });
});
