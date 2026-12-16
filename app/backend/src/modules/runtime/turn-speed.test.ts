import { test } from "node:test";
import assert from "node:assert/strict";

import { elegirRuta, esEscalada, esfuerzoParaTurno, MedidorTurno, type DatosRuta } from "./turn-speed";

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
  assert.equal(esfuerzoParaTurno("explicame paso a paso cómo funciona un compilador", false), undefined);
  assert.equal(esfuerzoParaTurno("compará Rust y Go", false), undefined);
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
