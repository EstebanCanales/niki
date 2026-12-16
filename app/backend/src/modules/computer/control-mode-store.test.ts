import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";

import { readStoredControlMode, writeStoredControlMode } from "./control-mode-store";

test("el modo elegido se guarda y se vuelve a leer", () => {
  const file = join(mkdtempSync(join(tmpdir(), "niki-modo-")), ".niki", "control-mode");
  assert.equal(readStoredControlMode(file), null);
  assert.equal(writeStoredControlMode(file, "locked"), true);
  assert.equal(readStoredControlMode(file), "locked");
});

test("un valor raro en el archivo no cuenta como modo", () => {
  const file = join(mkdtempSync(join(tmpdir(), "niki-modo-")), "control-mode");
  writeFileSync(file, "abierto-a-todo\n");
  assert.equal(readStoredControlMode(file), null);
});
