// Historial de conversaciones de la ventana. Vive en el almacenamiento local de la propia
// ventana: no sale de la Mac ni pasa por el backend. Cada conversación guarda su
// sessionId y sus mensajes, así al retomarla Niki recibe el mismo contexto que tenía.

const KEY = "niki.conversations.v1";
export const MAX_CONVERSATIONS = 60;
export const MAX_MESSAGES = 200;

/** Título corto a partir del primer mensaje del usuario. */
export function titleFrom(history) {
  const first = history.find((m) => m.role === "user")?.content ?? "";
  const clean = first.replace(/\s+/g, " ").trim();
  if (!clean) return "Conversación sin título";
  return clean.length > 60 ? `${clean.slice(0, 57).trimEnd()}…` : clean;
}

export class ConversationStore {
  /** @param {{getItem(k: string): string | null, setItem(k: string, v: string): void, removeItem(k: string): void}} storage */
  constructor(storage, now = () => Date.now()) {
    this.storage = storage;
    this.now = now;
  }

  #read() {
    try {
      const parsed = JSON.parse(this.storage.getItem(KEY) || "[]");
      return Array.isArray(parsed) ? parsed.filter((c) => c && typeof c.id === "string" && Array.isArray(c.history)) : [];
    } catch {
      // Un JSON roto no puede dejar la ventana sin arrancar: se empieza de cero.
      return [];
    }
  }

  #write(list) {
    try {
      this.storage.setItem(KEY, JSON.stringify(list));
    } catch {
      // Sin espacio: se descarta la mitad más vieja y se intenta una vez más.
      const half = list.slice(0, Math.max(1, Math.floor(list.length / 2)));
      try {
        this.storage.setItem(KEY, JSON.stringify(half));
      } catch {
        /* nada más que hacer: el historial es una comodidad, no un requisito */
      }
    }
  }

  /** Las conversaciones, la más reciente primero, sin los mensajes. */
  list() {
    return this.#read()
      .sort((a, b) => b.updatedAt - a.updatedAt)
      .map(({ id, title, updatedAt, history }) => ({ id, title, updatedAt, count: history.length }));
  }

  get(id) {
    return this.#read().find((c) => c.id === id) ?? null;
  }

  /** Guarda o actualiza una conversación. Las vacías no se guardan. */
  save(id, history) {
    const messages = history
      .filter((m) => (m.role === "user" || m.role === "assistant") && typeof m.content === "string" && m.content.trim())
      .slice(-MAX_MESSAGES);
    if (!messages.length) return null;
    const list = this.#read().filter((c) => c.id !== id);
    const entry = { id, title: titleFrom(messages), updatedAt: this.now(), history: messages };
    list.unshift(entry);
    list.sort((a, b) => b.updatedAt - a.updatedAt);
    this.#write(list.slice(0, MAX_CONVERSATIONS));
    return entry;
  }

  remove(id) {
    this.#write(this.#read().filter((c) => c.id !== id));
  }

  clear() {
    this.storage.removeItem(KEY);
  }
}

/** "hace 5 min", "ayer", "12 dic". */
export function relativeTime(ts, now = Date.now()) {
  const diff = Math.max(0, now - ts);
  const min = Math.round(diff / 60000);
  if (min < 1) return "ahora";
  if (min < 60) return `hace ${min} min`;
  const h = Math.round(min / 60);
  if (h < 24) return `hace ${h} h`;
  const d = Math.round(h / 24);
  if (d === 1) return "ayer";
  if (d < 7) return `hace ${d} días`;
  return new Date(ts).toLocaleDateString("es", { day: "numeric", month: "short" });
}
