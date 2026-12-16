/**
 * Los pasos que el agente va dando, tal como llegan en el cuadro `niki_paso` del stream.
 * Sin DOM: app.js los dibuja. Un "termina" cierra el último paso abierto con la misma
 * etiqueta; si no encuentra ninguno (llegó solo el final), lo agrega ya cerrado.
 */
export class ListaPasos {
  constructor() {
    this.pasos = [];
  }

  agregar(paso) {
    if (!paso || typeof paso.etiqueta !== "string") return;
    if (paso.estado === "empieza") {
      this.pasos.push({ etiqueta: paso.etiqueta, detalle: paso.detalle || "", estado: "corriendo" });
      return;
    }
    const abierto = [...this.pasos].reverse().find((p) => p.estado === "corriendo" && p.etiqueta === paso.etiqueta);
    const destino = abierto || { etiqueta: paso.etiqueta, detalle: "" };
    destino.estado = paso.error ? "fallo" : "listo";
    if (typeof paso.segundos === "number") destino.segundos = paso.segundos;
    if (!abierto) this.pasos.push(destino);
  }

  get vacia() {
    return this.pasos.length === 0;
  }

  /** Lo que dice el resumen cuando la respuesta ya terminó. */
  resumen() {
    const n = this.pasos.length;
    const fallos = this.pasos.filter((p) => p.estado === "fallo").length;
    const base = n === 1 ? "Hizo 1 paso" : `Hizo ${n} pasos`;
    return fallos ? `${base}, ${fallos === 1 ? "1 falló" : `${fallos} fallaron`}` : base;
  }
}

/** Una línea por paso: "Corriendo un comando · git status (1.2 s)". */
export function textoPaso(p) {
  const detalle = p.detalle ? ` · ${p.detalle}` : "";
  const tiempo = typeof p.segundos === "number" && p.segundos >= 0.1 ? ` (${p.segundos.toFixed(1)} s)` : "";
  return `${p.etiqueta}${detalle}${tiempo}`;
}
