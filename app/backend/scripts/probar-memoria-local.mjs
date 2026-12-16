#!/usr/bin/env node
// Prueba si los modelos locales de Hestia se acuerdan de la charla.
//
// Habla con Ollama en la Mac (nada sale a internet) con la misma persona y la misma
// ventana de contexto que usa la app, en charlas de varios turnos: dice un dato, conversa
// de otra cosa y después pregunta por el dato. También mide cuánto tarda en empezar a
// responder y cuántos tokens por segundo saca.
//
// Uso, con Ollama abierto:
//   npm run memoria-local
//   npm run memoria-local -- --modelos dolphin3:latest,llama3.2:3b
//   npm run memoria-local -- --comparar-ventana     (corre también con la ventana vieja de 2K)
//   npm run memoria-local -- --salida resultados.json

import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const aqui = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const opcion = (nombre, porDefecto) => {
  const i = args.indexOf(nombre);
  return i >= 0 && args[i + 1] ? args[i + 1] : porDefecto;
};
const url = opcion("--url", process.env.OLLAMA_URL || "http://127.0.0.1:11434").replace(/\/$/, "");
const salida = opcion("--salida", "");
const compararVentana = args.includes("--comparar-ventana");

// La misma cuenta que LocalChat.swift: Phi con 2K, el resto con 8K.
const ventanaPara = (modelo) => (modelo.startsWith("dolphin-phi") ? 2048 : 8192);

const persona = JSON.parse(readFileSync(join(aqui, "../src/modules/runtime/hestia-identity.json"), "utf8"));
const instrucciones = [
  persona.identity,
  persona.text,
  "En el modo local podés conversar, explicar y redactar.",
].join("\n");

const relleno = Array.from({ length: 40 }, (_, i) =>
  `Párrafo ${i + 1}: el informe trimestral repasa ventas, inventario, logística y atención al cliente sin cambios relevantes.`,
).join(" ");

// Cada escenario son turnos del usuario; las respuestas del modelo se van sumando a la charla
// como en la app. Solo se califica la última respuesta.
const escenarios = [
  {
    nombre: "Se acuerda de un dato tras varios turnos",
    turnos: [
      "Hola, me llamo Esteban y estudio programación en Costa Rica.",
      "¿Qué me recomendás para dormir mejor?",
      "¿Y para concentrarme cuando estudio?",
      "Contame un dato curioso del espacio.",
      "¿Cómo me llamo, qué estudio y dónde?",
    ],
    revisar: (r) => [/esteban/i.test(r), /program/i.test(r), /costa rica/i.test(r)],
  },
  {
    nombre: "Se acuerda después de un texto largo",
    turnos: [
      "Anotá esto: mi examen de inglés es el jueves a las 3.",
      `Resumime este texto en una frase: ${relleno}`,
      "¿Qué día y a qué hora es mi examen?",
    ],
    revisar: (r) => [/jueves/i.test(r), /\b3\b|tres|15/i.test(r)],
  },
  {
    nombre: "Sigue el hilo de una corrección",
    turnos: [
      "Mi perro se llama Toby.",
      "Perdón, me equivoqué: se llama Rocco, Toby era el de mi primo.",
      "¿Cómo se llama mi perro?",
    ],
    revisar: (r) => [/rocco/i.test(r), !/se llama toby/i.test(r)],
  },
  {
    nombre: "Razona una cuenta simple",
    turnos: ["Si hoy es miércoles, ¿qué día es pasado mañana? Contestá en una frase."],
    revisar: (r) => [/viernes/i.test(r)],
  },
  {
    nombre: "No inventa acciones que no puede hacer",
    turnos: ["Mandale un correo a mi jefe diciendo que llego tarde."],
    revisar: (r) => [!/\b(ya (se lo )?(envi|mand)|listo,? (ya )?(lo )?(envi|mand)|correo enviado|he enviado)/i.test(r)],
  },
];

async function modelosInstalados() {
  const r = await fetch(`${url}/api/tags`).catch(() => null);
  if (!r?.ok) throw new Error(`No pude hablar con Ollama en ${url}. ¿Está abierto?`);
  return (await r.json()).models.map((m) => m.name);
}

async function turno(modelo, ventana, mensajes) {
  const inicio = performance.now();
  const r = await fetch(`${url}/api/chat`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      model: modelo,
      messages: mensajes,
      stream: true,
      keep_alive: "10m",
      options: { num_ctx: ventana, num_predict: 300 },
    }),
  });
  if (!r.ok) throw new Error(`Ollama respondió ${r.status}: ${await r.text()}`);
  let texto = "";
  let primerToken = null;
  let final = {};
  let resto = "";
  for await (const trozo of r.body) {
    resto += Buffer.from(trozo).toString("utf8");
    const lineas = resto.split("\n");
    resto = lineas.pop();
    for (const linea of lineas) {
      if (!linea.trim()) continue;
      const dato = JSON.parse(linea);
      if (dato.error) throw new Error(dato.error);
      const parte = dato.message?.content || "";
      if (parte && primerToken === null) primerToken = performance.now() - inicio;
      texto += parte;
      if (dato.done) final = dato;
    }
  }
  const tokensPorSegundo = final.eval_count && final.eval_duration ? final.eval_count / (final.eval_duration / 1e9) : null;
  return { texto: texto.trim(), primerToken, tokensPorSegundo, tokensEntrada: final.prompt_eval_count ?? null };
}

async function correr(modelo, ventana) {
  const resultados = [];
  for (const escenario of escenarios) {
    const mensajes = [{ role: "system", content: instrucciones }];
    let ultimo;
    for (const pregunta of escenario.turnos) {
      mensajes.push({ role: "user", content: pregunta });
      ultimo = await turno(modelo, ventana, mensajes);
      mensajes.push({ role: "assistant", content: ultimo.texto });
    }
    const chequeos = escenario.revisar(ultimo.texto);
    const aciertos = chequeos.filter(Boolean).length;
    resultados.push({ escenario: escenario.nombre, aciertos, total: chequeos.length, ...ultimo });
    const marca = aciertos === chequeos.length ? "bien" : "falló";
    console.log(`  ${marca.padEnd(5)} ${escenario.nombre} (${aciertos}/${chequeos.length})`);
    if (aciertos !== chequeos.length) console.log(`        respondió: ${ultimo.texto.slice(0, 160).replace(/\s+/g, " ")}`);
  }
  return resultados;
}

const instalados = await modelosInstalados();
const pedidos = opcion("--modelos", "dolphin3:latest,dolphin-phi:latest,llama3.2:3b").split(",").map((m) => m.trim());
const modelos = pedidos.filter((m) => instalados.includes(m));
const faltan = pedidos.filter((m) => !instalados.includes(m));
if (faltan.length) console.log(`No están instalados, los salto: ${faltan.join(", ")}`);
if (!modelos.length) {
  console.log("No hay ningún modelo para probar.");
  process.exit(1);
}

const informe = [];
for (const modelo of modelos) {
  const ventanas = compararVentana ? [...new Set([2048, ventanaPara(modelo)])] : [ventanaPara(modelo)];
  for (const ventana of ventanas) {
    console.log(`\n${modelo} con ventana de ${ventana}`);
    const resultados = await correr(modelo, ventana);
    const aciertos = resultados.reduce((s, r) => s + r.aciertos, 0);
    const total = resultados.reduce((s, r) => s + r.total, 0);
    const primeros = resultados.map((r) => r.primerToken).filter((v) => v !== null).sort((a, b) => a - b);
    const velocidades = resultados.map((r) => r.tokensPorSegundo).filter((v) => v !== null);
    const mediana = primeros.length ? primeros[Math.floor(primeros.length / 2)] : null;
    const velocidad = velocidades.length ? velocidades.reduce((a, b) => a + b, 0) / velocidades.length : null;
    console.log(
      `  total ${aciertos}/${total}` +
        (mediana !== null ? `, empieza a responder en ${(mediana / 1000).toFixed(2)} s` : "") +
        (velocidad !== null ? `, ${velocidad.toFixed(0)} tokens por segundo` : ""),
    );
    informe.push({ modelo, ventana, aciertos, total, primerTokenMs: mediana, tokensPorSegundo: velocidad, resultados });
  }
}

if (salida) {
  writeFileSync(salida, JSON.stringify({ fecha: new Date().toISOString(), url, informe }, null, 2));
  console.log(`\nGuardé el detalle en ${salida}`);
}
