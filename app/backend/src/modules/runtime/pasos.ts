/** A safe summary of tool activity. Argument previews stay out of the client stream. */

/** Un paso del agente tal como lo recibe la ventana en el cuadro `niki_paso`. */
export type PasoAgente = {
  estado: "empieza" | "termina";
  etiqueta: string;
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

export function etiquetaHerramienta(herramienta: string): string {
  const nombre = String(herramienta ?? "").toLowerCase();
  for (const [patron, etiqueta] of ETIQUETAS) if (patron.test(nombre)) return etiqueta;
  return "Usando una herramienta";
}

/** `tool.started` / `tool.completed` de Hermes → el paso para la ventana. */
export function pasoDesdeEvento(eventType: string, data: unknown): PasoAgente | null {
  if (eventType !== "tool.started" && eventType !== "tool.completed") return null;
  const d = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
  const herramienta = typeof d.tool === "string" ? d.tool : "";
  if (!herramienta || herramienta.startsWith("_")) return null;
  const etiqueta = etiquetaHerramienta(herramienta);
  if (eventType === "tool.started") {
    return { estado: "empieza", etiqueta };
  }
  const segundos = typeof d.duration === "number" && Number.isFinite(d.duration) ? d.duration : undefined;
  return {
    estado: "termina",
    etiqueta,
    ...(d.error === true ? { error: true } : {}),
    ...(segundos !== undefined ? { segundos } : {}),
  };
}
