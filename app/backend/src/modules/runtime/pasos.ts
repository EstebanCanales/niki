/**
 * Lo que el agente está haciendo, dicho en castellano para la app. Por defecto solo va la
 * etiqueta: el resumen de argumentos de Hermes ("private-note.txt") y los nombres de
 * herramientas que no conocemos quedan fuera del stream. La ventana de Tauri pide el
 * detalle a propósito (`conDetalle`), y aun así se oculta si parece traer un secreto.
 */

/** Un paso del agente tal como lo recibe la ventana en el cuadro `niki_paso`. */
export type PasoAgente = {
  estado: "empieza" | "termina";
  etiqueta: string;
  detalle?: string;
  error?: boolean;
  segundos?: number;
};

/** De más específico a más general: la primera que encaja gana. */
const ETIQUETAS: Array<[RegExp, string]> = [
  [/app_activate|open_app/, "Abriendo una app"],
  [/app_list/, "Mirando qué apps tenés abiertas"],
  [/open_url/, "Abriendo una página"],
  [/screen_capture|screenshot/, "Mirando la pantalla"],
  [/screen_info/, "Mirando tus pantallas"],
  [/clipboard_read/, "Leyendo el portapapeles"],
  [/clipboard_write/, "Copiando al portapapeles"],
  [/notify/, "Mandando una notificación"],
  [/system_info/, "Revisando la Mac"],
  [/work_item|todo/, "Revisando tus tareas"],
  [/memory/, "Repasando lo que recuerdo"],
  [/web_search|search_web|x_search/, "Buscando en internet"],
  [/web_extract|fetch|browser/, "Leyendo una página"],
  [/read_file/, "Leyendo un archivo"],
  [/write_file/, "Escribiendo un archivo"],
  [/patch|edit_file/, "Editando un archivo"],
  [/search_files|grep|glob/, "Buscando en los archivos"],
  [/execute_code/, "Corriendo código"],
  [/terminal|shell|bash/, "Corriendo un comando"],
  [/skill/, "Usando una habilidad"],
  [/delegate|subagent/, "Pidiendo ayuda a otro agente"],
];

const MAX_DETALLE = 70;

export function etiquetaHerramienta(herramienta: string): string {
  const nombre = String(herramienta ?? "").toLowerCase();
  for (const [patron, etiqueta] of ETIQUETAS) if (patron.test(nombre)) return etiqueta;
  return "Usando una herramienta";
}

/**
 * El resumen de argumentos en una línea y corto. Si parece traer una clave o un token,
 * no se muestra: la ventana no tiene por qué repetir secretos que el agente leyó.
 */
export function detallePaso(preview: unknown): string | undefined {
  if (typeof preview !== "string") return undefined;
  const linea = preview.replace(/\s+/g, " ").trim();
  if (!linea) return undefined;
  if (/(api[_-]?key|token|secret|password|contraseña)\s*[:=]|\bbearer\s+\S/i.test(linea)) return undefined;
  if (/\b(sk|gsk|ghp|xox[bp])[-_][A-Za-z0-9]{12,}/.test(linea)) return undefined;
  return linea.length > MAX_DETALLE ? `${linea.slice(0, MAX_DETALLE - 1)}…` : linea;
}

/** `tool.started` / `tool.completed` de Hermes → el paso para la ventana. */
export function pasoDesdeEvento(
  eventType: string,
  data: unknown,
  opciones: { conDetalle?: boolean } = {},
): PasoAgente | null {
  if (eventType !== "tool.started" && eventType !== "tool.completed") return null;
  const d = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
  const herramienta = typeof d.tool === "string" ? d.tool : "";
  if (!herramienta || herramienta.startsWith("_")) return null;
  const etiqueta = etiquetaHerramienta(herramienta);
  if (eventType === "tool.started") {
    const detalle = opciones.conDetalle ? detallePaso(d.preview) : undefined;
    return { estado: "empieza", etiqueta, ...(detalle ? { detalle } : {}) };
  }
  const segundos = typeof d.duration === "number" && Number.isFinite(d.duration) ? d.duration : undefined;
  return {
    estado: "termina",
    etiqueta,
    ...(d.error === true ? { error: true } : {}),
    ...(segundos !== undefined ? { segundos } : {}),
  };
}

/**
 * Si un evento de Hermes cuenta como turno con error. `tool.completed` y `run.completed`
 * no: son el cierre normal de cada herramienta y del turno.
 */
export function eventoConError(eventType: string): boolean {
  return eventType.includes("error") || eventType.includes("failed");
}
