#!/usr/bin/env node
// Prueba de calidad de Niki de punta a punta: manda preguntas fijas al backend, como la
// ventana, y guarda qué ruta tomó cada una, cuánto tardó, qué pasos hizo y qué contestó.
// Sirve para comparar una ronda de cambios con la anterior con datos de tu Mac, no de
// un simulador. Las preguntas solo leen: ninguna escribe, borra, manda ni abre nada.
//
// Uso (con el backend corriendo):
//   node scripts/probar-calidad.mjs
//   node scripts/probar-calidad.mjs --comparar .niki/calidad/2026-12-16T02-50.json
//   node scripts/probar-calidad.mjs --solo saludo,hora --sin-rapida
//   node scripts/probar-calidad.mjs --swift   (mide como la app de Swift: todo por Hermes)
//
// Deja el resultado en .niki/calidad/<fecha>.json y un resumen legible al lado (.md).

import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const AQUI = dirname(fileURLToPath(import.meta.url));
const BACKEND = resolve(AQUI, "..");
const BASE = process.env.BASE ?? "http://127.0.0.1:8000";
const TIEMPO_MAXIMO_MS = Number(process.env.NIKI_CALIDAD_TIMEOUT_MS ?? 180_000);

function argumento(nombre) {
  const i = process.argv.indexOf(nombre);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

function clave() {
  const env = process.env.NIKI_BACKEND_API_KEY?.trim();
  if (env) return env;
  try {
    return readFileSync(join(BACKEND, ".niki", "api-key"), "utf8").trim();
  } catch {
    return "";
  }
}

/** Lo mismo que hace la ventana con el stream, sin DOM. */
export async function preguntar(texto, { sinRapida = false, canal = "niki-desktop", key = clave(), base = BASE } = {}) {
  const inicio = performance.now();
  const res = await fetch(`${base}/chat/stream`, {
    method: "POST",
    headers: { "content-type": "application/json", ...(key ? { "x-niki-api-key": key } : {}) },
    body: JSON.stringify({
      sessionId: `niki-calidad-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`,
      channel: canal,
      input: texto,
      messages: [{ role: "user", content: texto }],
      rapida: !sinRapida,
    }),
    signal: AbortSignal.timeout(TIEMPO_MAXIMO_MS),
  });
  if (res.status === 403) throw new Error("El backend rechazó a Swift: la clave no coincide con la del backend.");
  if (res.status === 400 && canal !== "niki-desktop") throw new Error("Swift necesita el Hermes dedicado de Niki (NIKI_AGENT_PORT, por defecto 8643).");
  if (res.status === 401) throw new Error("El backend pidió la clave: falta .niki/api-key o NIKI_BACKEND_API_KEY.");
  if (!res.ok || !res.body) throw new Error(`El backend respondió HTTP ${res.status}.`);

  let texto_ = "";
  let primera = 0;
  let tiempos = null;
  const pasos = [];
  const decoder = new TextDecoder();
  let pendiente = "";
  for await (const trozo of res.body) {
    pendiente += decoder.decode(trozo, { stream: true });
    let corte;
    while ((corte = pendiente.indexOf("\n\n")) >= 0) {
      const cuadro = pendiente.slice(0, corte);
      pendiente = pendiente.slice(corte + 2);
      const data = cuadro.split("\n").find((l) => l.startsWith("data: "))?.slice(6).trim();
      if (!data || data === "[DONE]") continue;
      let p;
      try {
        p = JSON.parse(data);
      } catch {
        continue;
      }
      if (p.niki_tiempos) tiempos = p.niki_tiempos;
      else if (p.niki_paso) {
        if (p.niki_paso.estado === "empieza") pasos.push(p.niki_paso.etiqueta);
        else if (p.niki_paso.error) pasos.push(`${p.niki_paso.etiqueta} (falló)`);
      } else {
        const delta = p?.choices?.[0]?.delta?.content;
        if (delta) {
          if (!primera) primera = performance.now();
          texto_ += delta;
        }
      }
    }
  }
  const estado = [...texto_.matchAll(/\[\[exec_status:([a-z_]+)\|[^\]]*\]\]/g)].map((m) => m[1]).at(-1) ?? null;
  const respuesta = texto_.replace(/\[\[exec_status:[^\]]*\]\]/g, "").trim();
  return {
    respuesta,
    ruta: tiempos?.ruta ?? null,
    razonamiento: tiempos?.razonamiento ?? null,
    primera_palabra_s: primera ? +((primera - inicio) / 1000).toFixed(2) : null,
    total_s: +((performance.now() - inicio) / 1000).toFixed(2),
    etapas_ms: tiempos?.etapas ?? null,
    pasos,
    estado,
  };
}

/** Señales que se miden sin opinar: largo, formato que no se puede leer en voz, errores. */
export function senales(r) {
  const palabras = r.respuesta.split(/\s+/).filter(Boolean).length;
  return {
    palabras,
    emojis: /\p{Extended_Pictographic}/u.test(r.respuesta),
    error: /^>?\s*Error|No pude responder|No se pudo conectar/i.test(r.respuesta) || r.estado === "sin_acciones",
  };
}

function mediana(xs) {
  const v = xs.filter((x) => typeof x === "number").sort((a, b) => a - b);
  if (!v.length) return null;
  const m = Math.floor(v.length / 2);
  return v.length % 2 ? v[m] : +((v[m - 1] + v[m]) / 2).toFixed(2);
}

export function resumen(resultados) {
  const por = (ruta) => resultados.filter((r) => r.ruta === ruta);
  return {
    preguntas: resultados.length,
    ruta_esperada: resultados.filter((r) => r.ruta === r.ruta_esperada).length,
    // En porcentaje, para comparar corridas con distinta cantidad de preguntas.
    ruta_esperada_pct: resultados.length
      ? Math.round((100 * resultados.filter((r) => r.ruta === r.ruta_esperada).length) / resultados.length)
      : null,
    errores: resultados.filter((r) => r.senales?.error || r.fallo).length,
    rapida: { n: por("rapida").length, primera_palabra_s: mediana(por("rapida").map((r) => r.primera_palabra_s)) },
    agente: {
      n: por("agente").length,
      primera_palabra_s: mediana(por("agente").map((r) => r.primera_palabra_s)),
      total_s: mediana(por("agente").map((r) => r.total_s)),
    },
    palabras_mediana: mediana(resultados.map((r) => r.senales?.palabras)),
  };
}

function flecha(antes, ahora, menosEsMejor = true) {
  if (antes == null || ahora == null) return "";
  const d = +(ahora - antes).toFixed(2);
  if (d === 0) return " (igual)";
  // Menos de un 10 % de diferencia es ruido de red, no un cambio.
  if (antes !== 0 && Math.abs(d / antes) < 0.1) return " (casi igual)";
  const mejor = menosEsMejor ? d < 0 : d > 0;
  return ` (${d > 0 ? "+" : ""}${d}, ${mejor ? "mejor" : "peor"})`;
}

function markdown(corrida, anterior) {
  const s = corrida.resumen;
  const a = anterior?.resumen;
  const l = [];
  l.push(`# Prueba de calidad de Niki · ${corrida.fecha}`, "");
  l.push(`- Ruta esperada: ${s.ruta_esperada} de ${s.preguntas}${flecha(a?.ruta_esperada_pct, s.ruta_esperada_pct, false).replace(/\(([+-]?[\d.]+),/, "($1 puntos,")}`);
  l.push(`- Errores: ${s.errores}${flecha(a?.errores, s.errores)}`);
  l.push(`- Ruta rápida: ${s.rapida.n} ${s.rapida.n === 1 ? "pregunta" : "preguntas"}, primera palabra ${s.rapida.primera_palabra_s ?? "—"} s${flecha(a?.rapida?.primera_palabra_s, s.rapida.primera_palabra_s)}`);
  l.push(`- Agente: ${s.agente.n} ${s.agente.n === 1 ? "pregunta" : "preguntas"}, primera palabra ${s.agente.primera_palabra_s ?? "—"} s${flecha(a?.agente?.primera_palabra_s, s.agente.primera_palabra_s)}, total ${s.agente.total_s ?? "—"} s${flecha(a?.agente?.total_s, s.agente.total_s)}`);
  l.push(`- Largo (mediana): ${s.palabras_mediana ?? "—"} palabras${flecha(a?.palabras_mediana, s.palabras_mediana)}`, "");
  for (const r of corrida.resultados) {
    const marca = r.fallo ? "✗" : r.ruta === r.ruta_esperada ? "✓" : "≠";
    l.push(`## ${marca} ${r.id}: ${r.pregunta}`);
    if (r.fallo) {
      l.push("", `Falló: ${r.fallo}`, "");
      continue;
    }
    l.push(
      "",
      `Ruta ${r.ruta ?? "?"} (esperada ${r.ruta_esperada})${r.razonamiento ? `, razonamiento ${r.razonamiento}` : ""} · primera palabra ${r.primera_palabra_s ?? "—"} s · total ${r.total_s} s${r.pasos.length ? ` · pasos: ${r.pasos.join(", ")}` : ""}`,
      "",
      r.respuesta.split("\n").map((x) => `> ${x}`).join("\n"),
      "",
    );
  }
  return l.join("\n");
}

async function main() {
  const { preguntas } = JSON.parse(readFileSync(join(AQUI, "preguntas-calidad.json"), "utf8"));
  const solo = argumento("--solo")?.split(",").map((x) => x.trim());
  const lista = solo ? preguntas.filter((p) => solo.includes(p.id)) : preguntas;
  const swift = process.argv.includes("--swift");
  // Swift nunca usa la ruta rápida: todo va a Hermes.
  const sinRapida = swift || process.argv.includes("--sin-rapida");
  const canal = swift ? "niki-swift" : "niki-desktop";
  const key = clave();

  const resultados = [];
  for (const [i, p] of lista.entries()) {
    process.stdout.write(`[${i + 1}/${lista.length}] ${p.id}… `);
    try {
      const r = await preguntar(p.pregunta, { sinRapida, canal, key });
      const fila = { id: p.id, pregunta: p.pregunta, ruta_esperada: sinRapida ? "agente" : p.ruta, ...r };
      fila.senales = senales(fila);
      resultados.push(fila);
      console.log(`${r.ruta ?? "?"} · ${r.primera_palabra_s ?? "—"} s / ${r.total_s} s${fila.senales.error ? " · ERROR" : ""}`);
    } catch (error) {
      resultados.push({ id: p.id, pregunta: p.pregunta, ruta_esperada: p.ruta, fallo: String(error?.message ?? error), pasos: [] });
      console.log(`falló: ${error?.message ?? error}`);
    }
  }

  const fecha = new Date().toISOString().slice(0, 19).replaceAll(":", "-");
  const corrida = { fecha, base: BASE, canal, sin_rapida: sinRapida, resumen: resumen(resultados), resultados };
  const anteriorRuta = argumento("--comparar");
  const anterior = anteriorRuta ? JSON.parse(readFileSync(resolve(anteriorRuta), "utf8")) : null;

  const carpeta = join(BACKEND, ".niki", "calidad");
  mkdirSync(carpeta, { recursive: true, mode: 0o700 });
  const json = join(carpeta, `${fecha}.json`);
  writeFileSync(json, JSON.stringify(corrida, null, 2));
  writeFileSync(join(carpeta, `${fecha}.md`), markdown(corrida, anterior));

  console.log("");
  console.log(markdown(corrida, anterior).split("\n").slice(2, 7).join("\n"));
  console.log("");
  console.log(`Guardado en ${json} (y el .md al lado, con cada respuesta).`);
}

if (import.meta.url === `file://${process.argv[1]}`) {
  main().catch((error) => {
    console.error(error?.message ?? error);
    process.exit(1);
  });
}
