import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import * as path from "node:path";

import { NikiVoiceRuntimeService } from "./niki-voice-runtime.service";
import { elegirRuta, esEscalada, esfuerzoParaTurno, MedidorTurno, pistaPersonal, type DatosRuta } from "./turn-speed";

const base: DatosRuta = {
  channel: "niki-desktop",
  input: "",
  conImagen: false,
  rapidaDisponible: true,
  pideHerramientas: false,
};
const ruta = (input: string, extra: Partial<DatosRuta> = {}) => elegirRuta({ ...base, input, ...extra });

test("una pregunta de charla o conocimiento general va por la ruta rápida", () => {
  assert.equal(ruta("¿Qué es un monorepo?"), "rapida");
  assert.equal(ruta("hola, ¿cómo estás?"), "rapida");
  assert.equal(ruta("dame un sinónimo de rápido"), "rapida");
});

test("lo que necesita herramientas, memoria, datos del día o archivos va al agente", () => {
  assert.equal(ruta("¿qué hora es?"), "agente");
  assert.equal(ruta("revisá el repo de niki"), "agente");
  assert.equal(ruta("hacé una carpeta nueva en el escritorio"), "agente");
  assert.equal(ruta("¿te acordás de lo que te dije ayer?"), "agente");
  assert.equal(ruta("leé https://example.com"), "agente");
  assert.equal(ruta("¿qué tiene ~/Descargas/informe.pdf?"), "agente");
  assert.equal(ruta("¿cómo va mi calendario?"), "agente");
  assert.equal(ruta("buscá las noticias de tecnología"), "agente");
});

test("la ruta rápida respeta el canal, la imagen, el ajuste y la clave", () => {
  assert.equal(ruta("¿Qué es un monorepo?", { channel: "niki-voice" }), "agente");
  assert.equal(ruta("¿Qué es un monorepo?", { channel: "niki-swift" }), "agente");
  assert.equal(ruta("¿Qué es esto?", { conImagen: true }), "agente");
  assert.equal(ruta("¿Qué es un monorepo?", { rapidaPermitida: false }), "agente");
  assert.equal(ruta("¿Qué es un monorepo?", { rapidaDisponible: false }), "agente");
  assert.equal(ruta("abrí Spotify", { pideHerramientas: true }), "agente");
});

test("un texto largo o de varias líneas va al agente", () => {
  assert.equal(ruta("explicame ".repeat(40)), "agente");
  assert.equal(ruta("uno\ndos\ntres\ncuatro"), "agente");
});

test("las tildes no rompen los bordes de palabra", () => {
  // Con \b normal, "hacé" seguido de espacio no se detectaba.
  assert.equal(ruta("hacé un resumen"), "agente");
  assert.equal(ruta("buscá algo"), "agente");
  // Y una palabra que solo contiene la secuencia no cuenta: "precioso" no es "precio".
  assert.equal(ruta("¿qué significa precioso?"), "rapida");
});

test("el razonamiento baja solo en turnos cortos de un paso", () => {
  assert.equal(esfuerzoParaTurno("¿cuánto mide el Everest?", false), "low");
  assert.equal(esfuerzoParaTurno("¿qué hora es?", false), "low");
  assert.equal(esfuerzoParaTurno("abrí Spotify", true), undefined);
  assert.equal(esfuerzoParaTurno("revisá el repo de niki", false), undefined);
  assert.equal(esfuerzoParaTurno("arreglá el `README`", false), undefined);
  assert.equal(esfuerzoParaTurno("¿por qué falla esto?", false), "low");
  assert.equal(esfuerzoParaTurno("a".repeat(200), false), undefined);
  assert.equal(esfuerzoParaTurno("   ", false), undefined);
});

test("la marca de escalar se reconoce aunque llegue en pedazos", () => {
  assert.equal(esEscalada(""), "falta");
  assert.equal(esEscalada("[["), "falta");
  assert.equal(esEscalada("  [[esca"), "falta");
  assert.equal(esEscalada("[[escalar]]"), "si");
  assert.equal(esEscalada("[[escalar]] porque"), "si");
  assert.equal(esEscalada("Un monorepo es"), "no");
  assert.equal(esEscalada("[[exec_status:ok]]"), "no");
});

test("el medidor guarda cada etapa una sola vez, desde el inicio del turno", () => {
  let ahora = 1000;
  const medidor = new MedidorTurno(() => ahora);
  ahora = 1040;
  medidor.marcar("contexto");
  ahora = 1300;
  medidor.marcar("primer_token");
  ahora = 1900;
  medidor.marcar("primer_token");
  medidor.marcar("total");
  assert.deepEqual(medidor.resumen(), { contexto: 40, primer_token: 300, total: 900 });
  assert.equal(medidor.linea(), "contexto=40ms primer_token=300ms total=900ms");
});

test("planear, comparar o pedidos largos piden razonamiento alto, salvo en voz", () => {
  assert.equal(esfuerzoParaTurno("explicame paso a paso cómo funciona un compilador", false), "high");
  assert.equal(esfuerzoParaTurno("compará Rust y Go para el backend", false), "high");
  assert.equal(esfuerzoParaTurno("planeá la semana de estudio del TOEIC", false), "high");
  assert.equal(esfuerzoParaTurno("x ".repeat(400), false), "high");
  assert.equal(esfuerzoParaTurno("compará Rust y Go", false, { channel: "niki-voice" }), undefined);
});

test("Pensar más siempre va al agente con razonamiento alto", () => {
  assert.equal(esfuerzoParaTurno("hola", false, { pensarMas: true }), "high");
  assert.equal(esfuerzoParaTurno("hola", false, { channel: "niki-voice", pensarMas: true }), "high");
  assert.equal(ruta("¿Qué es un monorepo?", { pensarMas: true }), "agente");
});

test("la pista personal lleva el nombre y el tono, nada más", () => {
  const ctx = JSON.stringify({ user: { displayName: "Esteban", email: "x@y" }, durableMemory: ["secreto"] });
  const pista = pistaPersonal(ctx, { assistantName: "Niki", tone: "direct", brevity: "concise" });
  assert.match(pista, /Esteban/);
  assert.match(pista, /al grano/);
  assert.doesNotMatch(pista, /secreto|x@y/);
  assert.equal(pistaPersonal("no es json", null), "");
  assert.equal(pistaPersonal(undefined, undefined), "");
  assert.doesNotMatch(pistaPersonal(JSON.stringify({ user: { displayName: "Niki Operator" } }), null), /Operator/);
});

test("planear, comparar o analizar va al agente con razonamiento alto", () => {
  const base = { channel: "niki-desktop", rapidaDisponible: true, rapidaPermitida: true, pideHerramientas: false, conImagen: false };
  for (const input of ["comparame Postgres y SQLite para una app chica", "planeemos la semana", "analizalo con calma", "¿qué me conviene, Rust o Go?"]) {
    assert.equal(elegirRuta({ ...base, input }), "agente", input);
    assert.equal(esfuerzoParaTurno(input, false, { channel: "niki-desktop" }), "high", input);
  }
  for (const input of ["contame del planeta Marte", "te comparto algo lindo", "me encanta el diseño de esa app", "gracias crack"]) {
    assert.equal(elegirRuta({ ...base, input }), "rapida", input);
  }
});

test("las preguntas de la prueba de calidad toman la ruta que dicen", () => {
  // scripts/probar-calidad.mjs compara la ruta real con esta: si el router cambia,
  // o el archivo de preguntas, esta prueba avisa antes que la corrida en la Mac.
  const archivo = path.resolve(__dirname, "../../../scripts/preguntas-calidad.json");
  const { preguntas } = JSON.parse(readFileSync(archivo, "utf8")) as {
    preguntas: Array<{ id: string; pregunta: string; ruta: "rapida" | "agente" }>;
  };
  assert.ok(preguntas.length >= 15);
  const voz = new NikiVoiceRuntimeService();
  for (const p of preguntas) {
    const ruta = elegirRuta({
      input: p.pregunta,
      channel: "niki-desktop",
      rapidaDisponible: true,
      rapidaPermitida: true,
      pideHerramientas: voz.needsFullAgent(p.pregunta),
      conImagen: false,
    });
    assert.equal(ruta, p.ruta, `${p.id}: "${p.pregunta}"`);
  }
});
