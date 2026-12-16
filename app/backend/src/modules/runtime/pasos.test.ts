import assert from "node:assert/strict";
import test from "node:test";

import { detallePaso, etiquetaHerramienta, eventoConError, pasoDesdeEvento } from "./pasos";

test("las herramientas se dicen en castellano", () => {
  assert.equal(etiquetaHerramienta("terminal"), "Corriendo un comando");
  assert.equal(etiquetaHerramienta("read_file"), "Leyendo un archivo");
  assert.equal(etiquetaHerramienta("mcp_niki_niki_app_activate"), "Abriendo una app");
  assert.equal(etiquetaHerramienta("mcp_niki_niki_open_url"), "Abriendo una página");
  assert.equal(etiquetaHerramienta("mcp_otro_cosa_rara"), "Usando cosa rara");
  assert.equal(etiquetaHerramienta(""), "Trabajando");
});

test("el detalle va en una línea, corto y sin secretos", () => {
  assert.equal(detallePaso("npm   test\n -- --watch"), "npm test -- --watch");
  assert.equal(detallePaso("x".repeat(200))!.length, 70);
  assert.equal(detallePaso("export GROQ_API_KEY=gsk_abcdefghijklmnop"), undefined);
  assert.equal(detallePaso("curl -H 'Authorization: Bearer abc'"), undefined);
  assert.equal(detallePaso("password=hunter2"), undefined);
  assert.equal(detallePaso("echo sk-abcdefghijklmnopqrstu"), undefined);
  assert.equal(detallePaso(undefined), undefined);
  assert.equal(detallePaso("   "), undefined);
});

test("los eventos de Hermes se vuelven pasos", () => {
  assert.deepEqual(pasoDesdeEvento("tool.started", { tool: "terminal", preview: "git status" }), {
    estado: "empieza",
    etiqueta: "Corriendo un comando",
    detalle: "git status",
  });
  assert.deepEqual(pasoDesdeEvento("tool.completed", { tool: "terminal", duration: 1.2, error: true }), {
    estado: "termina",
    etiqueta: "Corriendo un comando",
    error: true,
    segundos: 1.2,
  });
  assert.equal(pasoDesdeEvento("tool.started", { tool: "_thinking" }), null);
  assert.equal(pasoDesdeEvento("message.delta", { tool: "terminal" }), null);
  assert.equal(pasoDesdeEvento("tool.started", "no es objeto"), null);
});

test("cerrar una herramienta o el turno no es un error", () => {
  assert.equal(eventoConError("tool.completed"), false);
  assert.equal(eventoConError("run.completed"), false);
  assert.equal(eventoConError("message.delta"), false);
  assert.equal(eventoConError("run.failed"), true);
  assert.equal(eventoConError("tool.error"), true);
});
