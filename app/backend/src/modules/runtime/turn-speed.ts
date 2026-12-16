/**
 * Decisiones de velocidad de un turno de texto. Todo sin red y sin modelo: decidirlo con
 * una llamada extra costaría justo el tiempo que se quiere ahorrar.
 *
 * Hay dos palancas:
 *
 * 1. La ruta rápida. Una pregunta de charla o de conocimiento general ("¿qué es un
 *    monorepo?") no necesita al agente: ni herramientas, ni memoria, ni razonamiento
 *    largo. La contesta el modelo rápido en ~300 ms en vez de esperar varios segundos a
 *    Hermes. Acá se es conservador al revés que en voz: ante la duda, va al agente. En
 *    texto no hay una app que escale después, y una respuesta floja escrita se queda ahí.
 *
 * 2. El esfuerzo de razonamiento. Lo que sí va al agente pero es corto y de un solo paso
 *    se pide con razonamiento bajo. El razonamiento es lo que más pesa antes del primer
 *    token, y "¿cuánto es 15% de 80?" no lo necesita.
 */

/** Canales de texto que pueden usar la ruta rápida. La voz tiene la suya. */
const CANALES_TEXTO = new Set(["niki-desktop"]);

/** Más largo que esto ya no es una pregunta suelta. */
const MAX_RAPIDA = 240;
const MAX_ESFUERZO_BAJO = 160;

/**
 * `\b` de JavaScript no entiende de tildes: en "hacé " no hay borde de palabra después
 * de la é, porque para él la é no es letra. Este borde sí cuenta letras de cualquier
 * idioma, así los patrones se escriben con `\b` y funcionan con español.
 */
const BORDE = String.raw`(?:(?<![\p{L}\p{N}_])(?=[\p{L}\p{N}_])|(?<=[\p{L}\p{N}_])(?![\p{L}\p{N}_]))`;
function patron(re: RegExp): RegExp {
  return new RegExp(re.source.replaceAll(String.raw`\b`, BORDE), "iu");
}

/**
 * Señales de que el turno necesita datos que el modelo rápido no tiene: el día, cosas de
 * él que viven en la memoria, archivos o la web.
 */
const NECESITA_DATOS = [
  /https?:\/\/|www\./i,
  /(^|\s)(~\/|\/[\w.-]+\/|[a-z]:\\)/i,
  /\.(ts|tsx|js|mjs|py|rs|swift|json|ya?ml|md|txt|pdf|png|jpe?g|csv|xlsx?)\b/i,
  /\b(hoy|ahora|ayer|mañana|esta semana|este mes|hora|fecha|clima|tiempo hace|noticias?|precio|cotizaci[oó]n|último|ultima|última|reciente)\b/i,
  /\b(acord[aá]s|acuerdas|record[aá]s|recuerdas|te dije|te cont[eé]|qu[eé] sab[eé]s de m[ií]|mi[s]?\s+(calendario|agenda|correo|mail|tareas?|archivos?|carpetas?|proyectos?|repo|c[oó]digo|notas?|mac|compu))\b/i,
  // Su máquina, sus cosas y el proyecto aunque no diga "mi": "¿qué apps tengo abiertas?",
  // "¿en qué rama está el proyecto?". La prueba de calidad las encontró yendo a la rápida.
  /\b(la mac|la compu|esta mac|memoria libre|memoria ram|espacio en disco|bater[ií]a|el proyecto|la carpeta|git|rama de)\b/i,
  /\b(tengo|ten[eé]s|tienes)\s+(abiert[ao]s?|pendientes?|instalad[ao]s?)\b/i,
  /\b(qu[eé]|cu[aá]nt[ao]s?|cu[aá]les)\s+(tareas?|apps?|aplicaciones|archivos?|carpetas?|ventanas?|pesta[nñ]as?)\b/i,
].map(patron);

/**
 * Señales de que el turno pide hacer algo o trabajar sobre código: va al agente y, aunque
 * sea corto, con el razonamiento que tenga configurado.
 */
const PIDE_ACCION = [
  /`|```/,
  /\b(busc[aá]|buscame|busca|investig[aá]|investiga|revis[aá]|revisa|analiz[aá]|analiza|arregl[aá]|arregla|instal[aá]|instala|configur[aá]|configura|program[aá]|programa|cre[aá]|crea|hac[eé]|haz|hacé|abr[ií]|abre|cerr[aá]|cierra|mov[eé]|mueve|copi[aá]|copia|orden[aá]|ordena|descarg[aá]|descarga|sub[ií]|sube|ejecut[aá]|ejecuta|corr[eé]|corre)\b/i,
  /\b(repo|commit|branch|pull request|deploy|terminal|comando|script|servidor|backend|frontend|base de datos)\b/i,
].map(patron);

/** Señales de que el turno pide pensar con calma: planear, comparar, diseñar. */
const PIDE_PENSAR = [
  // Raíces de verbo con cualquier terminación: "comparame", "planeemos", "analizalo".
  // Sin "planeta", "te comparto" ni "el diseño": esos son charla.
  /\b(plane(?:[aá]|ame|alo|emos|ar|o)|planific\p{L}*|compar(?:[aá]|ame|alo|emos|ar|ando|aci[oó]n)|analiz\p{L}*|an[aá]lisis|demostr\p{L}*|demuestr\p{L}*|optimiz\p{L}*|diseñ(?:[aá]|ame|alo|emos|ar))\b/iu,
  /\b(paso a paso|plan de|an[aá]lisis|estrategia|arquitectura|pros y contras|ventajas y desventajas|deber[ií]a elegir|qu[eé] me conviene|cu[aá]l me conviene)\b/i,
  /\b(y despu[eé]s|y luego|primero .* despu[eé]s)\b/i,
].map(patron);

/** Un pedido así de largo suele traer varias partes; se piensa con calma. */
const LARGO_PARA_PENSAR = 600;

export type RutaTurno = "rapida" | "agente";

export type DatosRuta = {
  channel: string;
  input: string;
  conImagen: boolean;
  /** Lo que diga el usuario en Ajustes. Si no dice nada, la ruta rápida está prendida. */
  rapidaPermitida?: boolean;
  /** El modelo rápido está configurado (hay clave de Groq). */
  rapidaDisponible: boolean;
  /** El chequeo de herramientas que ya usa la voz. */
  pideHerramientas: boolean;
  /** "Pensar más" en la ventana: siempre el agente completo. */
  pensarMas?: boolean;
};

export function elegirRuta(datos: DatosRuta): RutaTurno {
  if (datos.pensarMas) return "agente";
  if (!CANALES_TEXTO.has(datos.channel)) return "agente";
  if (datos.rapidaPermitida === false || !datos.rapidaDisponible) return "agente";
  if (datos.conImagen || datos.pideHerramientas) return "agente";
  const texto = datos.input.trim();
  if (!texto || texto.length > MAX_RAPIDA) return "agente";
  if (texto.split("\n").length > 3) return "agente";
  if (NECESITA_DATOS.some((p) => p.test(texto))) return "agente";
  if (PIDE_ACCION.some((p) => p.test(texto))) return "agente";
  // Planear, comparar o analizar sale mejor con el agente pensando a fondo.
  if (PIDE_PENSAR.some((p) => p.test(texto))) return "agente";
  return "rapida";
}

export type Esfuerzo = "low" | "high";

/**
 * Esfuerzo de razonamiento para un turno que va al agente. `undefined` deja el de
 * config.yaml. Baja para lo corto de un paso, sube para planear, comparar o diseñar y
 * para pedidos largos. En voz nunca sube: hablando, esperar es peor que una respuesta
 * un poco menos pensada. "Pensar más" lo pide la ventana a mano y siempre sube.
 */
export function esfuerzoParaTurno(
  input: string,
  pideHerramientas: boolean,
  opciones: { channel?: string; pensarMas?: boolean } = {},
): Esfuerzo | undefined {
  const texto = input.trim();
  if (opciones.pensarMas) return "high";
  if (!texto) return undefined;
  const voz = opciones.channel === "niki-voice";
  if (!voz && (texto.length > LARGO_PARA_PENSAR || PIDE_PENSAR.some((p) => p.test(texto)))) return "high";
  if (texto.length > MAX_ESFUERZO_BAJO) return undefined;
  if (pideHerramientas) return undefined;
  if (PIDE_ACCION.some((p) => p.test(texto))) return undefined;
  if (PIDE_PENSAR.some((p) => p.test(texto))) return undefined;
  return "low";
}

/** Si el modelo rápido decide que no puede, contesta con esta marca y nada más. */
export const MARCA_ESCALAR = "[[escalar]]";

/**
 * ¿El comienzo de la respuesta rápida es la marca de escalar? Devuelve "si", "no" o
 * "falta" cuando todavía no llegó texto suficiente para saberlo.
 */
export function esEscalada(inicio: string): "si" | "no" | "falta" {
  const t = inicio.trimStart();
  if (!t) return "falta";
  if (t.length >= MARCA_ESCALAR.length) return t.startsWith(MARCA_ESCALAR) ? "si" : "no";
  return MARCA_ESCALAR.startsWith(t) ? "falta" : "no";
}

/**
 * Cuánto tardó cada etapa de un turno. Las marcas se guardan desde el inicio del turno,
 * así el resumen dice "el primer token llegó a los 2.4 s" y no hay que sumar.
 */
export class MedidorTurno {
  private readonly inicio: number;
  private readonly marcas: Array<[string, number]> = [];

  constructor(private readonly reloj: () => number = () => performance.now()) {
    this.inicio = reloj();
  }

  marcar(etapa: string) {
    if (this.marcas.some(([nombre]) => nombre === etapa)) return;
    this.marcas.push([etapa, Math.round(this.reloj() - this.inicio)]);
  }

  resumen(): Record<string, number> {
    return Object.fromEntries(this.marcas);
  }

  /** Una línea para el log: `contexto=40ms run=120ms primer_token=2300ms total=5100ms`. */
  linea(): string {
    return this.marcas.map(([nombre, ms]) => `${nombre}=${ms}ms`).join(" ");
  }
}

/**
 * Lo poco que la ruta rápida sabe de él: cómo se llama y cómo le gusta que le hablen.
 * A propósito no lleva la memoria ni las tareas: esas preguntas van al agente, y lo que
 * sale hacia el modelo rápido se queda en lo mínimo.
 */
export function pistaPersonal(
  contextJson: string | undefined,
  perfil?: { assistantName?: string; tone?: string; brevity?: string } | null,
): string {
  let nombre = "";
  try {
    const ctx = JSON.parse(contextJson || "{}") as { user?: { displayName?: unknown } };
    if (typeof ctx.user?.displayName === "string") nombre = ctx.user.displayName.trim().slice(0, 40);
    // El nombre de demo de versiones viejas no es él: mejor ningún nombre que ese.
    if (/^niki operator$/i.test(nombre)) nombre = "";
  } catch {
    /* sin contexto, sin nombre */
  }
  const partes: string[] = [];
  if (perfil?.assistantName && perfil.assistantName.trim() && perfil.assistantName.trim() !== "Niki") {
    partes.push(`Tu nombre es ${perfil.assistantName.trim().slice(0, 30)}.`);
  }
  if (nombre) partes.push(`Le estás hablando a ${nombre}; usá su nombre cuando quede natural, no en cada respuesta.`);
  if (perfil?.tone === "direct") partes.push("Le gusta que vayas al grano.");
  if (perfil?.brevity === "detailed") partes.push("Si la pregunta lo pide, podés explayarte un poco más.");
  return partes.join(" ");
}
