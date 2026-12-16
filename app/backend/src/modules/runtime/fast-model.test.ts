import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import * as path from "node:path";
import test from "node:test";

import { FastModelController } from "./fast-model.controller";
import { MODELO_RAPIDO_POR_DEFECTO, NikiVoiceRuntimeService } from "./niki-voice-runtime.service";

/** Cada test con su archivo propio, para no tocar el `.niki/fast-model` real. */
function conArchivo(fn: (archivo: string) => void) {
  const dir = mkdtempSync(path.join(tmpdir(), "niki-fast-"));
  const archivo = path.join(dir, "sub", "fast-model");
  const antes = process.env.NIKI_FAST_MODEL_FILE;
  const antesEnv = process.env.NIKI_FAST_MODEL;
  process.env.NIKI_FAST_MODEL_FILE = archivo;
  delete process.env.NIKI_FAST_MODEL;
  try {
    fn(archivo);
  } finally {
    if (antes === undefined) delete process.env.NIKI_FAST_MODEL_FILE;
    else process.env.NIKI_FAST_MODEL_FILE = antes;
    if (antesEnv === undefined) delete process.env.NIKI_FAST_MODEL;
    else process.env.NIKI_FAST_MODEL = antesEnv;
    rmSync(dir, { recursive: true, force: true });
  }
}

test("sin elección, la ruta rápida usa el modelo por defecto", () => {
  conArchivo(() => {
    assert.equal(new NikiVoiceRuntimeService().modeloRapido(), MODELO_RAPIDO_POR_DEFECTO);
  });
});

test("cambiar el modelo rápido lo guarda y sobrevive a un reinicio", () => {
  conArchivo((archivo) => {
    const s = new NikiVoiceRuntimeService();
    assert.equal(s.cambiarModeloRapido("llama-3.1-8b-instant"), true);
    assert.equal(s.modeloRapido(), "llama-3.1-8b-instant");
    assert.equal(readFileSync(archivo, "utf8").trim(), "llama-3.1-8b-instant");
    assert.equal(statSync(archivo).mode & 0o777, 0o600);
    assert.equal(new NikiVoiceRuntimeService().modeloRapido(), "llama-3.1-8b-instant");
  });
});

test("un nombre que no tiene forma de modelo se rechaza y no cambia nada", () => {
  conArchivo(() => {
    const s = new NikiVoiceRuntimeService();
    for (const malo of ["", "   ", "rm -rf /", "../../etc", "a".repeat(200), "modelo\nrapido"]) {
      assert.equal(s.cambiarModeloRapido(malo), false, `debería rechazar ${JSON.stringify(malo)}`);
    }
    assert.equal(s.modeloRapido(), MODELO_RAPIDO_POR_DEFECTO);
  });
});

test("un archivo guardado con basura se ignora", () => {
  conArchivo((archivo) => {
    new NikiVoiceRuntimeService().cambiarModeloRapido("llama-3.1-8b-instant");
    writeFileSync(archivo, "esto no es un modelo; echo hola\n");
    assert.equal(new NikiVoiceRuntimeService().modeloRapido(), MODELO_RAPIDO_POR_DEFECTO);
  });
});

test("el controlador muestra y cambia el modelo rápido", () => {
  conArchivo(() => {
    const c = new FastModelController(new NikiVoiceRuntimeService());
    assert.equal(c.get().model, MODELO_RAPIDO_POR_DEFECTO);
    assert.equal(c.get().default, MODELO_RAPIDO_POR_DEFECTO);
    assert.deepEqual(c.set({ model: "llama-3.1-8b-instant" }), { ok: true, model: "llama-3.1-8b-instant" });
    assert.equal(c.get().model, "llama-3.1-8b-instant");
    assert.throws(() => c.set({ model: "no vale" }), /no es válido/);
    assert.throws(() => c.set({}), /no es válido/);
  });
});
