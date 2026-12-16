// Dibujar el texto que llega y contar cuánto tardó cada parte del turno.

/**
 * Junta los pedidos de dibujo y pinta una sola vez por cuadro. `ya()` pinta en el acto lo
 * que falte (al terminar la respuesta) y `cancelar()` descarta lo pendiente.
 */
export class FramePainter {
  constructor(pintar, raf = globalThis.requestAnimationFrame?.bind(globalThis), caf = globalThis.cancelAnimationFrame?.bind(globalThis)) {
    this.pintar = pintar;
    this.raf = raf || ((fn) => setTimeout(fn, 16));
    this.caf = caf || clearTimeout;
    this.cuadro = null;
  }

  pedir() {
    if (this.cuadro !== null) return;
    this.cuadro = this.raf(() => {
      this.cuadro = null;
      this.pintar();
    });
  }

  ya() {
    this.cancelar();
    this.pintar();
  }

  cancelar() {
    if (this.cuadro === null) return;
    this.caf(this.cuadro);
    this.cuadro = null;
  }
}

const NOMBRES = {
  contexto: "memoria y contexto",
  run: "agente listo",
  primer_evento: "primer evento",
  primer_token: "primera palabra",
  total: "total",
};

/** "memoria y contexto 0.04 s · primera palabra 2.30 s · …" para el tooltip del tiempo. */
export function describirTiempos(tiempos) {
  const etapas = tiempos?.etapas;
  if (!etapas || typeof etapas !== "object") return "";
  const partes = Object.entries(etapas)
    .filter(([, ms]) => Number.isFinite(ms))
    .map(([etapa, ms]) => `${NOMBRES[etapa] || etapa} ${(ms / 1000).toFixed(2)} s`);
  const ruta = tiempos.ruta === "rapida" ? "ruta rápida" : tiempos.ruta === "agente" ? "agente" : tiempos.ruta;
  const razonamiento = tiempos.razonamiento ? ` · razonamiento ${tiempos.razonamiento === "low" ? "bajo" : tiempos.razonamiento}` : "";
  return [ruta ? `${ruta}${razonamiento}` : "", ...partes].filter(Boolean).join(" · ");
}
