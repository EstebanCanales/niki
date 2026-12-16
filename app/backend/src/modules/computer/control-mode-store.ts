import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import * as path from "node:path";

export type StoredControlMode = "open" | "guarded" | "locked";

/**
 * El modo de control que se eligió desde la ventana. Sin esto el cambio se perdía al
 * reiniciar el backend y volvía al de `.env` sin avisar: uno ponía "solo mirar" y al otro
 * día Niki volvía a poder escribir.
 */
export function controlModeFile(backendRoot: string): string {
  return process.env.NIKI_CONTROL_MODE_FILE?.trim() || path.join(backendRoot, ".niki", "control-mode");
}

export function readStoredControlMode(file: string): StoredControlMode | null {
  try {
    const value = readFileSync(file, "utf8").trim().toLowerCase();
    return value === "open" || value === "guarded" || value === "locked" ? value : null;
  } catch {
    return null;
  }
}

export function writeStoredControlMode(file: string, mode: StoredControlMode): boolean {
  try {
    mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
    writeFileSync(file, `${mode}\n`, { mode: 0o600 });
    return true;
  } catch {
    return false;
  }
}
