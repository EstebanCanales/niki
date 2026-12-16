import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";

/** La config sin comentarios, para que un ejemplo comentado no haga pasar la prueba. */
function configSinComentarios(): string {
  return fs
    .readFileSync(path.resolve(process.cwd(), "agent-home/config.yaml"), "utf8")
    .split("\n")
    .filter((line) => !line.trimStart().startsWith("#"))
    .join("\n");
}

test("el agente principal usa un modelo capaz de usar herramientas, no el de pruebas", () => {
  const config = configSinComentarios();
  const model = config.match(/^model:\n((?:[ \t]+.*\n)+)/m)?.[1] ?? "";
  assert.match(model, /default:\s*\S+/);
  assert.doesNotMatch(model, /llama3\.2:3b/);
  assert.match(model, /provider:\s*openai-codex/);
});

test("el agente de la app tiene herramientas", () => {
  const config = configSinComentarios();
  const apiServer = config.match(/api_server:\s*\n((?:[ \t]*-.*\n)+)/)?.[1] ?? "";
  assert.match(apiServer, /-\s*terminal/);
  assert.match(apiServer, /-\s*file/);
});

test("la config no tiene rutas fijas de una sola Mac", () => {
  const config = configSinComentarios();
  assert.doesNotMatch(config, /\/Users\/[^/\s]+\//);
  assert.match(config, /\$\{NIKI_BACKEND_DIR\}\/scripts\/mcp-niki\.mjs/);
});

test("la terminal del agente trabaja en la carpeta del proyecto que diga el backend", () => {
  assert.match(configSinComentarios(), /terminal:\s*\n\s+cwd:\s*\$\{NIKI_PROJECT_DIR\}/);
});

test("Hermes puede buscar en internet con DDGS para las consultas públicas de Hestia", () => {
  const config = configSinComentarios();
  const apiServer = config.match(/api_server:\s*\n((?:[ \t]*-.*\n)+)/)?.[1] ?? "";
  assert.match(apiServer, /-\s*web/);
  assert.match(config, /^web:\n  search_backend: ddgs$/m);
});
