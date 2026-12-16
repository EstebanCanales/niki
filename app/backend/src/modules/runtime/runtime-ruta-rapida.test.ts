import assert from "node:assert/strict";
import test from "node:test";

import { RuntimeService } from "./runtime.service";
import { MedidorTurno } from "./turn-speed";

/**
 * La ruta rápida de texto sin levantar el servicio entero: se arma un RuntimeService
 * vacío con solo lo que `streamVoiceReply` toca, y un `res` que junta lo escrito.
 */
function armar(fragmentos: string[]) {
  const svc = Object.create(RuntimeService.prototype) as Record<string, unknown>;
  const eventos: string[] = [];
  svc.logger = { log: () => undefined, warn: () => undefined };
  svc.broadcastPatch = () => undefined;
  svc.broadcastEvent = (_tone: string, _src: string, tipo: string) => eventos.push(tipo);
  svc.conversationContext = { recordAssistantReply: async () => undefined };
  svc.turnRecorder = { record: () => undefined, signal: () => undefined };
  svc.voiceRuntime = {
    streamTexto: async function* () {
      for (const f of fragmentos) yield f;
    },
    stream: async function* () {
      for (const f of fragmentos) yield f;
    },
  };
  const escrito: string[] = [];
  const res = {
    writableEnded: false,
    write(chunk: string) {
      escrito.push(chunk);
      return true;
    },
    end() {
      this.writableEnded = true;
    },
  };
  const correr = (modo: "voz" | "texto", channel = "niki-desktop") =>
    (svc.streamVoiceReply as (...args: unknown[]) => Promise<boolean>).call(
      svc,
      res,
      "¿qué es un monorepo?",
      { messages: [] },
      "u",
      "s",
      channel,
      true,
      modo,
      new MedidorTurno(),
    );
  return { correr, escrito, eventos };
}

const texto = (escrito: string[]) =>
  escrito
    .map((c) => c.match(/^data: (.*)\n\n$/s)?.[1])
    .filter((d): d is string => Boolean(d) && d !== "[DONE]")
    .map((d) => JSON.parse(d))
    .map((p) => p?.choices?.[0]?.delta?.content ?? "")
    .join("");

test("si el modelo rápido escala, no se escribe nada y el turno sigue al agente", async () => {
  const { correr, escrito } = armar(["[[esc", "alar]]"]);
  assert.equal(await correr("texto"), false);
  assert.deepEqual(escrito, []);
});

test("una respuesta normal se escribe entera, con los tiempos y el [DONE]", async () => {
  const { correr, escrito, eventos } = armar(["[", "Un monorepo", " es un repo con varios proyectos."]);
  assert.equal(await correr("texto"), true);
  assert.equal(texto(escrito), "[Un monorepo es un repo con varios proyectos.");
  const tiempos = escrito.map((c) => c.slice(6)).find((c) => c.includes("niki_tiempos"));
  assert.ok(tiempos, "la ventana recibe los tiempos");
  const datos = JSON.parse(tiempos!).niki_tiempos;
  assert.equal(datos.ruta, "rapida");
  assert.ok("primer_token" in datos.etapas && "total" in datos.etapas);
  assert.equal(escrito.at(-1), "data: [DONE]\n\n");
  assert.ok(eventos.includes("rapida.turno"));
});

test("una respuesta más corta que la marca igual se escribe", async () => {
  const { correr, escrito } = armar(["Sí."]);
  assert.equal(await correr("texto"), true);
  assert.equal(texto(escrito), "Sí.");
});

test("la voz no retiene nada y otros canales no reciben el cuadro de tiempos", async () => {
  const { correr, escrito } = armar(["Hola"]);
  assert.equal(await correr("voz", "niki-voice"), true);
  assert.equal(texto(escrito), "Hola");
  assert.ok(!escrito.some((c) => c.includes("niki_tiempos")));
});
