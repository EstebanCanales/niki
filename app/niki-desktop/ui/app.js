// Ventana de Niki. Habla solo con el backend local (http://127.0.0.1:8000) y siempre
// con la clave local en `x-niki-api-key`; nunca llama a un proveedor de modelos.
import { SpeechChunker, speakable } from "./speech.js";

const $ = (id) => document.getElementById(id);
const app = document.querySelector(".app");
const ui = {
  status: $("status"),
  statusText: document.querySelector(".status-text"),
  approvals: $("approvals"),
  messages: $("messages"),
  stage: document.querySelector(".stage"),
  composer: $("composer"),
  input: $("input"),
  send: $("send"),
  stop: $("stop"),
  voice: $("voice-toggle"),
  newChat: $("new-chat"),
  footnote: $("footnote"),
  suggestions: $("suggestions"),
  keyDialog: $("key-dialog"),
  keyInput: $("key-input"),
};

const state = {
  baseUrl: "http://127.0.0.1:8000",
  apiKey: "",
  sessionId: newSessionId(),
  history: [], // { role: "user" | "assistant", content }
  busy: false,
  abort: null,
  voice: localStorage.getItem("niki.voice") === "1",
  model: "",
  events: null,
  approvals: new Map(),
};

// ---------------------------------------------------------------------------
// Conexión
// ---------------------------------------------------------------------------

async function loadConnection() {
  const tauri = window.__TAURI__?.core;
  if (tauri) {
    const info = await tauri.invoke("backend_connection");
    state.baseUrl = info.baseUrl || state.baseUrl;
    state.apiKey = info.apiKey || "";
  }
  if (!state.apiKey) state.apiKey = sessionStorage.getItem("niki.key") || "";
}

function headers(extra = {}) {
  return { ...extra, "x-niki-api-key": state.apiKey };
}

async function api(path, { method = "GET", body, signal } = {}) {
  const res = await fetch(`${state.baseUrl}${path}`, {
    method,
    headers: headers(body ? { "Content-Type": "application/json" } : {}),
    body: body ? JSON.stringify(body) : undefined,
    signal,
  });
  if (res.status === 401) throw new KeyError();
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data?.message || data?.error || `HTTP ${res.status}`);
  return data;
}

class KeyError extends Error {
  constructor() {
    super("El backend no aceptó la clave local.");
  }
}

function setStatus(text, tone = "") {
  ui.statusText.textContent = text;
  ui.status.dataset.tone = tone;
}

async function checkHealth() {
  try {
    const live = await fetch(`${state.baseUrl}/livez`, { signal: AbortSignal.timeout(2500) });
    if (!live.ok) throw new Error();
  } catch {
    setStatus("Backend apagado: cd app/backend && npm run dev", "bad");
    return false;
  }
  try {
    const agent = await api("/agent/status");
    state.model = agent?.model?.model || "";
    const label = agentStateLabel(agent?.state);
    setStatus(state.model ? `${label} · ${state.model}` : label, agent?.state === "ready" ? "ok" : "warn");
    return true;
  } catch (error) {
    if (error instanceof KeyError) {
      setStatus("Falta la clave local", "bad");
      askForKey();
    } else {
      setStatus("Backend arriba, agente sin responder", "warn");
    }
    return false;
  }
}

function agentStateLabel(s) {
  return (
    {
      ready: "Lista",
      starting: "Arrancando el agente",
      restarting: "Reiniciando el agente",
      failed: "El agente no arrancó",
      disabled: "Agente apagado",
    }[s] || "Conectada"
  );
}

function askForKey() {
  if (ui.keyDialog.open) return;
  ui.keyInput.value = "";
  ui.keyDialog.showModal();
}

ui.keyDialog.addEventListener("close", () => {
  const key = ui.keyInput.value.trim();
  if (!key) return;
  state.apiKey = key;
  sessionStorage.setItem("niki.key", key);
  boot();
});

// ---------------------------------------------------------------------------
// Eventos del runtime: estado del orbe y aprobaciones
// ---------------------------------------------------------------------------

function connectEvents() {
  state.events?.close();
  const url = `${state.baseUrl}/runtime/events?apiKey=${encodeURIComponent(state.apiKey)}`;
  const es = new EventSource(url);
  state.events = es;
  es.onmessage = (e) => {
    let evt;
    try {
      evt = JSON.parse(e.data);
    } catch {
      return;
    }
    if (evt.kind === "approval_request") showApproval(evt.payload);
    else if (evt.kind === "approval_resolved") removeApproval(evt.payload);
    else if (evt.kind === "partial" && evt.patch?.agent?.state && state.busy) {
      setOrb(evt.patch.agent.state === "acting" ? "acting" : "thinking");
    }
  };
  es.onerror = () => {
    es.close();
    if (state.events === es) state.events = null;
    setTimeout(() => !state.events && connectEvents(), 3000);
  };
}

const CHOICE_LABELS = {
  once: "Permitir una vez",
  session: "Permitir en esta sesión",
  always: "Permitir siempre",
  deny: "No",
};

function showApproval(req) {
  if (!req?.id || state.approvals.has(req.id)) return;
  const card = document.createElement("article");
  card.className = "approval";
  const title = document.createElement("h3");
  title.textContent = req.title || `Niki quiere usar ${req.toolName}`;
  const detail = document.createElement("pre");
  detail.textContent = req.detail || req.toolName || "";
  const row = document.createElement("div");
  row.className = "row";
  const choices = (req.choices?.length ? req.choices : ["once", "deny"]).filter((c) => c !== "always");
  for (const choice of choices) {
    const b = document.createElement("button");
    b.className = `btn ${choice === "once" ? "primary" : choice === "deny" ? "danger" : ""}`;
    b.textContent = CHOICE_LABELS[choice] || choice;
    b.addEventListener("click", () => answerApproval(req, choice, card));
    row.append(b);
  }
  const meta = document.createElement("span");
  meta.className = "meta";
  meta.textContent = req.toolName || "";
  row.append(meta);
  card.append(title, detail, row);
  ui.approvals.prepend(card);
  state.approvals.set(req.id, card);
  setOrb("waiting");
  notify(title.textContent);
}

async function answerApproval(req, choice, card) {
  card.querySelectorAll("button").forEach((b) => (b.disabled = true));
  try {
    await api("/runtime/approvals/respond", { method: "POST", body: { runId: req.runId, choice } });
  } catch (error) {
    card.querySelectorAll("button").forEach((b) => (b.disabled = false));
    ui.footnote.textContent = `No pude mandar tu respuesta: ${error.message}`;
    return;
  }
  removeApproval({ id: req.id });
}

function removeApproval(res) {
  const ids = res?.id ? [res.id] : [];
  for (const id of ids) {
    state.approvals.get(id)?.remove();
    state.approvals.delete(id);
  }
  if (!state.approvals.size && state.busy) setOrb("thinking");
}

function notify(text) {
  try {
    if (document.hasFocus() || !("Notification" in window)) return;
    if (Notification.permission === "granted") new Notification("Niki necesita tu OK", { body: text });
    else if (Notification.permission !== "denied") Notification.requestPermission();
  } catch {
    /* sin notificaciones */
  }
}

// ---------------------------------------------------------------------------
// Chat
// ---------------------------------------------------------------------------

function setOrb(s) {
  app.dataset.state = s;
}

function newSessionId() {
  return `niki-desktop-${crypto.randomUUID()}`;
}

function addMessage(role, text = "") {
  app.classList.add("has-messages");
  const li = document.createElement("li");
  li.className = `msg ${role}`;
  const bubble = document.createElement("div");
  bubble.className = "bubble";
  if (role === "user") bubble.textContent = text;
  li.append(bubble);
  ui.messages.append(li);
  scrollDown();
  return { li, bubble };
}

function scrollDown() {
  const nearBottom = ui.stage.scrollHeight - ui.stage.scrollTop - ui.stage.clientHeight < 160;
  if (nearBottom) ui.stage.scrollTop = ui.stage.scrollHeight;
}

const STATUS_RE = /\[\[exec_status:([a-z_]+)\|[^\]]*\]\]/g;
const STATUS_CHIPS = {
  verificada: ["Hecho y verificado", "ok"],
  parcial: ["Hecho en parte", "warn"],
  sin_acciones: ["No pudo hacerlo", "bad"],
};

async function send(text) {
  text = text.trim();
  if (!text || state.busy) return;
  state.busy = true;
  ui.input.value = "";
  autosize();
  toggleBusy(true);
  addMessage("user", text);
  state.history.push({ role: "user", content: text });

  const { li, bubble } = addMessage("niki");
  bubble.innerHTML = '<span class="typing"><i></i><i></i><i></i></span>';
  setOrb("thinking");

  const started = performance.now();
  let firstToken = 0;
  let raw = "";
  const speaker = state.voice ? new Speaker() : null;
  const chunker = speaker ? new SpeechChunker() : null;
  state.abort = new AbortController();

  try {
    const res = await fetch(`${state.baseUrl}/chat/stream`, {
      method: "POST",
      headers: headers({ "Content-Type": "application/json" }),
      body: JSON.stringify({
        sessionId: state.sessionId,
        channel: "niki-desktop",
        input: text,
        messages: state.history,
      }),
      signal: state.abort.signal,
    });
    if (res.status === 401) throw new KeyError();
    if (!res.ok || !res.body) throw new Error(`El backend respondió HTTP ${res.status}.`);

    const reader = res.body.getReader();
    const decoder = new TextDecoder();
    let pending = "";
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      pending += decoder.decode(value, { stream: true });
      let cut;
      while ((cut = pending.indexOf("\n\n")) >= 0) {
        const frame = pending.slice(0, cut);
        pending = pending.slice(cut + 2);
        const data = frame
          .split("\n")
          .find((l) => l.startsWith("data: "))
          ?.slice(6)
          .trim();
        if (!data || data === "[DONE]") continue;
        let payload;
        try {
          payload = JSON.parse(data);
        } catch {
          continue;
        }
        if (payload.error) throw new Error(String(payload.error));
        const delta = payload?.choices?.[0]?.delta?.content;
        if (!delta) continue;
        if (!firstToken) {
          firstToken = performance.now();
          setOrb(speaker ? "speaking" : "thinking");
        }
        raw += delta;
        // Mientras llega, una marca interna a medio escribir ("[[exe") tampoco se muestra.
        bubble.innerHTML = renderMarkdown(raw.replace(STATUS_RE, "").replace(/\[\[[^\]]*$/, "").trim());
        scrollDown();
        if (chunker) for (const c of chunker.push(speakable(delta))) speaker.say(c);
      }
    }
    if (chunker) for (const c of chunker.finish()) speaker.say(c);

    const visible = raw.replace(STATUS_RE, "").trim();
    if (!visible) throw new Error("Niki no recibió texto de respuesta.");
    state.history.push({ role: "assistant", content: visible });
    finishMessage(li, visible, raw, started, firstToken);
  } catch (error) {
    if (error.name === "AbortError") {
      const visible = raw.replace(STATUS_RE, "").trim();
      if (visible) state.history.push({ role: "assistant", content: visible });
      bubble.innerHTML = renderMarkdown(visible || "_Detenido._");
    } else {
      if (error instanceof KeyError) askForKey();
      bubble.innerHTML = renderMarkdown(`**No pude responder.** ${error.message}`);
      setOrb("error");
    }
    speaker?.stop();
  } finally {
    state.busy = false;
    state.abort = null;
    toggleBusy(false);
    if (app.dataset.state !== "error") {
      if (speaker) speaker.onIdle(() => !state.busy && setOrb("idle"));
      else setOrb("idle");
    }
    ui.input.focus();
  }
}

function finishMessage(li, visible, raw, started, firstToken) {
  const extras = document.createElement("div");
  extras.className = "tools";
  for (const [, code] of raw.matchAll(STATUS_RE)) {
    const [label, tone] = STATUS_CHIPS[code] || [code, ""];
    const chip = document.createElement("span");
    chip.className = `chip ${tone}`;
    chip.textContent = label;
    extras.append(chip);
  }
  const timing = document.createElement("span");
  timing.className = "timing";
  const total = ((performance.now() - started) / 1000).toFixed(1);
  const ttft = firstToken ? ((firstToken - started) / 1000).toFixed(1) : null;
  timing.textContent = ttft ? `primera palabra ${ttft} s · total ${total} s` : `${total} s`;
  extras.append(timing);

  const actions = document.createElement("div");
  actions.className = "actions";
  const copy = document.createElement("button");
  copy.textContent = "Copiar";
  copy.addEventListener("click", async () => {
    await navigator.clipboard.writeText(visible);
    copy.textContent = "Copiado";
    setTimeout(() => (copy.textContent = "Copiar"), 1200);
  });
  const speak = document.createElement("button");
  speak.textContent = "Leer en voz alta";
  speak.addEventListener("click", () => {
    const s = new Speaker();
    const c = new SpeechChunker();
    for (const chunk of [...c.push(speakable(visible)), ...c.finish()]) s.say(chunk);
  });
  actions.append(copy, speak);
  li.append(extras, actions);
}

function toggleBusy(on) {
  ui.send.hidden = on;
  ui.stop.hidden = !on;
  ui.send.disabled = !ui.input.value.trim();
}

// ---------------------------------------------------------------------------
// Voz: se pide el audio de cada frase apenas se cierra y se reproducen en orden
// ---------------------------------------------------------------------------

class Speaker {
  constructor() {
    this.queue = []; // promesas de audio, en orden
    this.playing = false;
    this.stopped = false;
    this.current = null;
    this.idleCallbacks = [];
  }
  say(text) {
    if (this.stopped || !text.trim()) return;
    this.queue.push(this.synthesize(text));
    if (!this.playing) this.drain();
  }
  async synthesize(text) {
    try {
      const data = await api("/voice/synthesize", { method: "POST", body: { text, language: "es-ES" } });
      if (!data?.ok || !data.audio) throw new Error(data?.error || "sin audio");
      return `data:${data.mime || "audio/wav"};base64,${data.audio}`;
    } catch (error) {
      ui.footnote.textContent = `La voz no está disponible: ${error.message}`;
      return null;
    }
  }
  async drain() {
    this.playing = true;
    while (this.queue.length && !this.stopped) {
      const src = await this.queue.shift();
      if (!src || this.stopped) continue;
      setOrb("speaking");
      await new Promise((resolve) => {
        const audio = new Audio(src);
        this.current = audio;
        audio.onended = audio.onerror = resolve;
        audio.play().catch(resolve);
      });
    }
    this.playing = false;
    this.current = null;
    const cbs = this.idleCallbacks.splice(0);
    cbs.forEach((cb) => cb());
  }
  onIdle(cb) {
    if (!this.playing && !this.queue.length) cb();
    else this.idleCallbacks.push(cb);
  }
  stop() {
    this.stopped = true;
    this.queue = [];
    this.current?.pause();
  }
}

// ---------------------------------------------------------------------------
// Markdown mínimo y seguro: todo se escapa antes de dar formato
// ---------------------------------------------------------------------------

function escapeHtml(s) {
  return s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
}

function inline(s) {
  return s
    .replace(/`([^`]+)`/g, "<code>$1</code>")
    .replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>")
    .replace(/(^|[^*])\*([^*\n]+)\*/g, "$1<em>$2</em>")
    .replace(/(^|\s)_([^_\n]+)_/g, "$1<em>$2</em>");
}

export function renderMarkdown(text) {
  const parts = escapeHtml(text).split(/```/);
  return parts
    .map((part, i) => {
      if (i % 2 === 1) {
        const body = part.replace(/^[a-zA-Z0-9_+-]*\n/, "");
        return `<pre><code>${body.replace(/\n$/, "")}</code></pre>`;
      }
      return part
        .split(/\n{2,}/)
        .map(renderBlock)
        .join("");
    })
    .join("");
}

/** Un bloque de texto: párrafos, listas y citas pueden venir mezclados línea a línea. */
function renderBlock(block) {
  const out = [];
  let para = [];
  let list = [];
  let quote = [];
  const flush = () => {
    if (para.length) out.push(`<p>${inline(para.join("<br>"))}</p>`);
    if (list.length) out.push(`<ul>${list.map((l) => `<li>${inline(l)}</li>`).join("")}</ul>`);
    if (quote.length) out.push(`<blockquote>${inline(quote.join("<br>"))}</blockquote>`);
    para = [];
    list = [];
    quote = [];
  };
  for (const line of block.split("\n")) {
    if (!line.trim()) continue;
    const item = line.match(/^\s*(?:[-*•]|\d+[.)])\s+(.*)$/);
    const q = line.match(/^&gt;\s?(.*)$/);
    if (item) {
      if (para.length || quote.length) flush();
      list.push(item[1]);
    } else if (q) {
      if (para.length || list.length) flush();
      quote.push(q[1]);
    } else {
      if (list.length || quote.length) flush();
      para.push(line);
    }
  }
  flush();
  return out.join("");
}

// ---------------------------------------------------------------------------
// Compositor y botones
// ---------------------------------------------------------------------------

function autosize() {
  ui.input.style.height = "auto";
  ui.input.style.height = `${Math.min(ui.input.scrollHeight, 200)}px`;
  ui.send.disabled = !ui.input.value.trim();
}

ui.input.addEventListener("input", autosize);
ui.input.addEventListener("keydown", (e) => {
  if (e.key === "Enter" && !e.shiftKey && !e.isComposing) {
    e.preventDefault();
    send(ui.input.value);
  }
});
ui.composer.addEventListener("submit", (e) => {
  e.preventDefault();
  send(ui.input.value);
});
ui.stop.addEventListener("click", () => state.abort?.abort());
ui.suggestions.addEventListener("click", (e) => {
  if (e.target instanceof HTMLButtonElement) send(e.target.textContent);
});
ui.newChat.addEventListener("click", () => {
  if (state.busy) state.abort?.abort();
  state.sessionId = newSessionId();
  state.history = [];
  ui.messages.replaceChildren();
  app.classList.remove("has-messages");
  setOrb("idle");
  ui.input.focus();
});

function renderVoiceToggle() {
  ui.voice.setAttribute("aria-pressed", String(state.voice));
  ui.voice.title = state.voice ? "Voz activada: leo las respuestas en voz alta" : "Leer las respuestas en voz alta";
}
ui.voice.addEventListener("click", () => {
  state.voice = !state.voice;
  localStorage.setItem("niki.voice", state.voice ? "1" : "0");
  renderVoiceToggle();
});

window.addEventListener("keydown", (e) => {
  if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "n") {
    e.preventDefault();
    ui.newChat.click();
  }
  if (e.key === "Escape" && state.busy) state.abort?.abort();
});

// ---------------------------------------------------------------------------

async function boot() {
  await loadConnection();
  renderVoiceToggle();
  autosize();
  if (!state.apiKey) {
    setStatus("Falta la clave local", "bad");
    askForKey();
    return;
  }
  if (await checkHealth()) connectEvents();
  ui.input.focus();
}

setInterval(async () => {
  if (state.busy || !state.apiKey) return;
  if ((await checkHealth()) && !state.events) connectEvents();
}, 15_000);
boot();
