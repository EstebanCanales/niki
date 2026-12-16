import assert from "node:assert/strict";
import { test } from "node:test";

import { SpeechChunker, speakable, speechChunks } from "./speech.js";

test("corta por frase sin romper números ni nombres de archivo", () => {
  assert.deepEqual(
    speechChunks("Listo, abrí el proyecto y corrí las pruebas. Pasaron todas en 3.5 segundos. Lo dejé en app.rs para que lo veas."),
    [
      "Listo, abrí el proyecto y corrí las pruebas.",
      "Pasaron todas en 3.5 segundos.",
      "Lo dejé en app.rs para que lo veas.",
    ],
  );
});

test("junta las frases muy cortas", () => {
  assert.deepEqual(speechChunks("Sí. Ya está. Lo dejé en el escritorio."), ["Sí. Ya está. Lo dejé en el escritorio."]);
  assert.deepEqual(speechChunks("   "), []);
});

test("con texto que llega de a pedazos, devuelve frases apenas se cierran", () => {
  const c = new SpeechChunker();
  const out = [];
  for (const delta of ["Hola, ya revisé ", "el repositorio entero", ". Hay dos cosas ", "para mirar con calma.", " La primera es la clave."]) {
    out.push(...c.push(delta));
  }
  assert.deepEqual(out, ["Hola, ya revisé el repositorio entero.", "Hay dos cosas para mirar con calma."]);
  assert.deepEqual(c.finish(), ["La primera es la clave."]);
});

test("no lee código ni marcas internas", () => {
  assert.equal(speakable("Corré `npm test`.\n```sh\nrm -rf x\n```\n[[exec_status:verificada|hermes]]").trim(), "Corré npm test.");
});
