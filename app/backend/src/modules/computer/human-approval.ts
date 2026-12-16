import { randomUUID } from "node:crypto";

/**
 * Aprobación humana para acciones de alto riesgo sobre la máquina.
 *
 * Antes, en modo `guarded`, una acción peligrosa pasaba si los parámetros traían
 * `confirm: true`. El problema es quién escribía esos parámetros: el propio modelo. O
 * sea que el modelo se daba permiso a sí mismo, y un correo o una página con
 * instrucciones escondidas podía terminar en `shell_exec`. Ahora `confirm` se ignora:
 * la acción queda en pausa, la app muestra la aprobación (la misma tarjeta que ya usan
 * las aprobaciones de Hermes) y solo sigue si una persona la acepta.
 */

export type HumanDecision = "once" | "session" | "always" | "deny" | "timeout";

export type HumanApprovalRequest = {
  id: string;
  runId: string;
  title: string;
  toolName: string;
  detail: string;
  choices: string[];
};

export type HumanApprovalResolution = {
  id: string;
  runId: string;
  decision: string;
  resolved: number;
};

export type HumanApprovalListeners = {
  request: (req: HumanApprovalRequest) => void;
  resolved: (res: HumanApprovalResolution) => void;
};

/** Prefijo de runId que distingue estas aprobaciones de las que vienen de Hermes. */
export const COMPUTER_APPROVAL_RUN_PREFIX = "computer:";

type Pending = {
  request: HumanApprovalRequest;
  finish: (decision: HumanDecision) => void;
  timer: ReturnType<typeof setTimeout>;
};

export class HumanApprovalBroker {
  private readonly pending = new Map<string, Pending>();
  /** Herramientas aprobadas "por esta sesión": se vacía al reiniciar el backend. */
  private readonly sessionAllowed = new Set<string>();
  private listeners: HumanApprovalListeners | null = null;

  constructor(private readonly timeoutMs = 90_000) {}

  setListeners(listeners: HumanApprovalListeners | null) {
    this.listeners = listeners;
  }

  hasListeners(): boolean {
    return this.listeners !== null;
  }

  isSessionAllowed(toolName: string): boolean {
    return this.sessionAllowed.has(toolName);
  }

  list(): HumanApprovalRequest[] {
    return Array.from(this.pending.values()).map((p) => p.request);
  }

  /** Pide aprobación y espera la respuesta (o el vencimiento, que cuenta como "no"). */
  request(toolName: string, detail: string): Promise<HumanDecision> {
    if (this.sessionAllowed.has(toolName)) return Promise.resolve("session");
    if (!this.listeners) {
      // Sin ninguna interfaz conectada que pueda mostrar la tarjeta, no hay a quién
      // preguntar: se niega, no se asume que sí.
      return Promise.resolve("deny");
    }

    const id = randomUUID();
    const request: HumanApprovalRequest = {
      id,
      runId: `${COMPUTER_APPROVAL_RUN_PREFIX}${id}`,
      title: `Niki quiere usar ${toolName}`,
      toolName,
      detail: detail.slice(0, 600),
      choices: ["once", "session", "deny"],
    };

    return new Promise<HumanDecision>((resolve) => {
      const finish = (decision: HumanDecision) => {
        const entry = this.pending.get(id);
        if (!entry) return;
        clearTimeout(entry.timer);
        this.pending.delete(id);
        if (decision === "session" || decision === "always") this.sessionAllowed.add(toolName);
        this.listeners?.resolved({ id, runId: request.runId, decision, resolved: 1 });
        resolve(decision);
      };
      const timer = setTimeout(() => finish("timeout"), this.timeoutMs);
      this.pending.set(id, { request, finish, timer });
      this.listeners?.request(request);
    });
  }

  /**
   * Resuelve una aprobación por su runId (o por su id). `all` resuelve todas las
   * pendientes con la misma decisión. Devuelve cuántas resolvió.
   */
  resolve(runIdOrId: string, choice: string, all = false): number {
    const decision = normalizeDecision(choice);
    if (all) {
      const ids = Array.from(this.pending.keys());
      for (const id of ids) this.pending.get(id)?.finish(decision);
      return ids.length;
    }
    const id = runIdOrId.startsWith(COMPUTER_APPROVAL_RUN_PREFIX)
      ? runIdOrId.slice(COMPUTER_APPROVAL_RUN_PREFIX.length)
      : runIdOrId;
    const entry = this.pending.get(id);
    if (!entry) return 0;
    entry.finish(decision);
    return 1;
  }
}

export function normalizeDecision(choice: string): HumanDecision {
  const c = choice.trim().toLowerCase();
  if (c === "once" || c === "approve" || c === "yes" || c === "allow") return "once";
  if (c === "session") return "session";
  if (c === "always") return "always";
  return "deny";
}

/** Apps donde tipear equivale a ejecutar comandos. */
const TERMINAL_APPS = [
  "terminal",
  "iterm",
  "iterm2",
  "warp",
  "ghostty",
  "kitty",
  "alacritty",
  "wezterm",
  "hyper",
  "tabby",
  "script editor",
  "editor de scripts",
];

export function isTerminalLikeApp(name: string | null | undefined): boolean {
  if (!name) return false;
  const n = name.trim().toLowerCase();
  return TERMINAL_APPS.some((t) => n === t || n.startsWith(`${t} `) || n.startsWith(`${t}.`));
}
