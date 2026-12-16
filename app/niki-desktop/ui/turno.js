/**
 * Lo que la ventana manda al backend en cada turno. Separado de app.js para poder
 * probarlo sin DOM, sobre todo el caso del botón "Pensar más".
 */
export function cuerpoTurno({ sessionId, texto, historial, rapida, pensarMas = false }) {
  return {
    sessionId,
    channel: "niki-desktop",
    input: texto,
    // "Pensar más" repite la pregunta al final para el agente, pero no la agrega al
    // historial guardado: en pantalla es la misma pregunta con una segunda respuesta.
    messages: pensarMas ? [...historial, { role: "user", content: texto }] : historial,
    // Pensar más siempre va al agente completo, aunque la ruta rápida esté prendida.
    rapida: pensarMas ? false : rapida,
    ...(pensarMas ? { pensarMas: true } : {}),
  };
}
