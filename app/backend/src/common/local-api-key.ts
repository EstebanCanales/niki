import { randomBytes, timingSafeEqual } from "node:crypto";
import { chmodSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";

/**
 * Clave local del backend.
 *
 * Antes WRAPPER_API_KEY venía vacía por defecto y eso apagaba toda la autenticación:
 * cualquier proceso de la Mac —y, con CORS abierto, cualquier página web abierta en el
 * navegador— podía leer la configuración (clave de Hermes incluida) o aprobar acciones.
 *
 * Ahora, si no hay clave en el entorno, el backend genera una al primer arranque y la
 * guarda en `app/backend/.niki/api-key` con permisos 600. Los clientes de Niki (la app,
 * el puente MCP, niki-rust) la leen de ese archivo. Nada de esto se versiona: `.niki/`
 * ya está en el .gitignore del backend.
 */

/** Raíz del backend (app/backend), tanto desde src/ con tsx como desde dist/. */
export function backendRoot(): string {
  return resolve(__dirname, "..", "..");
}

export function localApiKeyPath(): string {
  const override = String(process.env.NIKI_API_KEY_FILE ?? "").trim();
  return override || resolve(backendRoot(), ".niki", "api-key");
}

let cached: string | null = null;

export function resolveLocalApiKey(): string {
  const fromEnv = String(process.env.WRAPPER_API_KEY ?? process.env.CLAWBOT_API_KEY ?? "").trim();
  if (fromEnv) return fromEnv;
  if (cached) return cached;

  const file = localApiKeyPath();
  try {
    if (existsSync(file)) {
      const existing = readFileSync(file, "utf8").trim();
      if (existing.length >= 32) {
        cached = existing;
        return existing;
      }
    }
  } catch {
    // Si no se puede leer, se genera una nueva abajo.
  }

  const key = randomBytes(32).toString("base64url");
  try {
    mkdirSync(dirname(file), { recursive: true, mode: 0o700 });
    writeFileSync(file, `${key}\n`, { encoding: "utf8", mode: 0o600 });
    chmodSync(file, 0o600);
  } catch {
    // Sin disco escribible la clave vive solo en memoria: el backend sigue protegido,
    // pero los clientes tendrán que recibirla por NIKI_API_KEY.
  }
  cached = key;
  return key;
}

/** Comparación en tiempo constante, para no filtrar la clave por tiempos de respuesta. */
export function safeEqual(provided: string, expected: string): boolean {
  if (!provided || !expected) return false;
  const a = Buffer.from(provided);
  const b = Buffer.from(expected);
  if (a.length !== b.length) return false;
  return timingSafeEqual(a, b);
}

/** Solo para pruebas. */
export function __resetLocalApiKeyCache() {
  cached = null;
}
