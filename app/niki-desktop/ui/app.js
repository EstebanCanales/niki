// Ventana de Niki. Habla solo con el backend local (http://127.0.0.1:8000) y siempre
// con la clave local en `x-niki-api-key`; nunca llama a un proveedor de modelos.
import { SpeechChunker, speakable } from "./speech.js";
import { ConversationStore, relativeTime } from "./conversations.js";
import { VoiceRecorder, micErrorMessage } from "./recorder.js";
import { FramePainter, describirTiempos } from "./timing.js";
import { cuerpoTurno } from "./turno.js";
import { ListaPasos, textoPaso } from "./pasos.js";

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
  mic: $("mic"),
  micLevel: document.querySelector(".mic-level"),
  historyToggle: $("history-toggle"),
  history: $("history"),
  historyList: $("history-list"),
  historyEmpty: $("history-empty"),
  historySearch: $("history-search"),
  settingsOpen: $("settings-open"),
  settings: $("settings"),
  setProvider: $("set-provider"),
  setModel: $("set-model"),
  setModelSave: $("set-model-save"),
  setModelNote: $("set-model-note"),
  setModeNote: $("set-mode-note"),
  setVoice: $("set-voice"),
  setAutosend: $("set-autosend"),
  setRapida: $("set-rapida"),
  setFastModel: $("set-fast-model"),
  setFastModelNote: $("set-fast-model-note"),
  setFastModelSave: $("set-fast-model-save"),
  setKey: $("set-key"),
  setClearHistory: $("set-clear-history"),
};

const state = {
  baseUrl: "http://127.0.0.1:8000",
  apiKey: "",
  sessionId: newSessionId(),
  history: [], // { role: "user" | "assistant", content }
  busy: false,
  abort: null,
  speaker: null, // la voz que está sonando, para poder cortarla
  voice: localStorage.getItem("niki.voice") === "1",
  model: "",
  events: null,
  approvals: new Map(),
  autosend: localStorage.getItem("niki.autosend") !== "0",
  rapida: localStorage.getItem("niki.rapida") !== "0",
  listening: false,
};

const conversations = new ConversationStore(localStorage);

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

/**
 * Manda una pregunta. Con `pensarMas` es el botón "Pensar más" de una respuesta: la misma
 * pregunta otra vez, por el agente completo y con razonamiento alto. No se agrega otra
 * burbuja ni otra pregunta al historial; la respuesta nueva queda debajo de la anterior.
 */
async function send(text, { pensarMas = false } = {}) {
  text = text.trim();
  if (!text || state.busy) return;
  state.busy = true;
  toggleBusy(true);
  if (!pensarMas) {
    ui.input.value = "";
    autosize();
    addMessage("user", text);
    state.history.push({ role: "user", content: text });
  }

  const { li, bubble } = addMessage("niki");
  li.dataset.pregunta = text;
  if (pensarMas) li.classList.add("a-fondo");
  bubble.innerHTML = '<span class="typing"><i></i><i></i><i></i></span>';
  setOrb("thinking");

  const started = performance.now();
  let firstToken = 0;
  let raw = "";
  let tiempos = null;
  // El texto se vuelve a dibujar como mucho una vez por cuadro. Antes se re-armaba todo
  // el markdown con cada pedacito que llegaba, y en una respuesta larga eso son cientos
  // de veces por segundo para algo que la pantalla muestra 60.
  const pintar = new FramePainter(() => {
    bubble.innerHTML = renderMarkdown(raw.replace(STATUS_RE, "").replace(/\[\[[^\]]*$/, "").trim());
    scrollDown();
  });
  // Lo que el agente va haciendo, arriba de la respuesta. Mientras trabaja queda abierto;
  // al terminar se pliega en una línea ("Hizo 2 pasos") que se puede abrir.
  const lista = new ListaPasos();
  let pasosEl = null;
  const dibujarPasos = (terminado = false) => {
    if (lista.vacia) return;
    if (!pasosEl) {
      pasosEl = document.createElement("details");
      pasosEl.className = "pasos";
      li.insertBefore(pasosEl, bubble);
    }
    pasosEl.open = !terminado;
    const titulo = document.createElement("summary");
    titulo.textContent = terminado ? lista.resumen() : "Trabajando…";
    const items = document.createElement("ul");
    for (const p of lista.pasos) {
      const item = document.createElement("li");
      item.className = `paso ${p.estado}`;
      item.textContent = textoPaso(p);
      items.append(item);
    }
    pasosEl.replaceChildren(titulo, items);
    scrollDown();
  };
  const speaker = state.voice ? new Speaker() : null;
  const chunker = speaker ? new SpeechChunker() : null;
  state.speaker = speaker;
  state.abort = new AbortController();

  try {
    const res = await fetch(`${state.baseUrl}/chat/stream`, {
      method: "POST",
      headers: headers({ "Content-Type": "application/json" }),
      body: JSON.stringify(
        cuerpoTurno({
          sessionId: state.sessionId,
          texto: text,
          historial: state.history,
          rapida: state.rapida,
          pensarMas,
        }),
      ),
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
        if (payload.niki_tiempos) {
          tiempos = payload.niki_tiempos;
          continue;
        }
        if (payload.niki_paso) {
          lista.agregar(payload.niki_paso);
          dibujarPasos();
          if (!firstToken) setOrb("acting");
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
        pintar.pedir();
        if (chunker) for (const c of chunker.push(speakable(delta))) speaker.say(c);
      }
    }
    if (chunker) for (const c of chunker.finish()) speaker.say(c);
    pintar.ya();

    const visible = raw.replace(STATUS_RE, "").trim();
    if (!visible) throw new Error("Niki no recibió texto de respuesta.");
    state.history.push({ role: "assistant", content: visible });
    finishMessage(li, visible, raw, started, firstToken, tiempos, { pensarMas });
    saveConversation();
  } catch (error) {
    pintar.cancelar();
    if (error.name === "AbortError") {
      const visible = raw.replace(STATUS_RE, "").trim();
      if (visible) state.history.push({ role: "assistant", content: visible });
      bubble.innerHTML = renderMarkdown(visible || "_Detenido._");
      saveConversation();
    } else {
      if (error instanceof KeyError) askForKey();
      bubble.innerHTML = renderMarkdown(`**No pude responder.** ${error.message}`);
      setOrb("error");
    }
    speaker?.stop();
  } finally {
    dibujarPasos(true);
    state.busy = false;
    state.abort = null;
    toggleBusy(false);
    if (app.dataset.state !== "error") {
      if (speaker) speaker.onIdle(() => !state.busy && !state.listening && setOrb("idle"));
      else setOrb("idle");
    }
    ui.input.focus();
  }
}

function finishMessage(li, visible, raw, started, firstToken, tiempos, { pensarMas = false } = {}) {
  const extras = document.createElement("div");
  extras.className = "tools";
  if (pensarMas) {
    const chip = document.createElement("span");
    chip.className = "chip ok";
    chip.textContent = "Pensado a fondo";
    chip.title = "La rehizo el agente completo con razonamiento alto.";
    extras.append(chip);
  }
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
  if (tiempos?.ruta === "rapida") {
    const chip = document.createElement("span");
    chip.className = "chip";
    chip.textContent = "Respuesta rápida";
    chip.title = "La contestó el modelo rápido, sin herramientas.";
    extras.append(chip);
  }
  const detalle = describirTiempos(tiempos);
  if (detalle) timing.title = detalle;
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
    state.speaker?.stop();
    const s = new Speaker();
    state.speaker = s;
    const c = new SpeechChunker();
    for (const chunk of [...c.push(speakable(visible)), ...c.finish()]) s.say(chunk);
  });
  actions.append(copy, speak);
  const pregunta = li.dataset.pregunta;
  if (pregunta && !pensarMas) {
    const pensar = document.createElement("button");
    pensar.className = "pensar-mas";
    pensar.textContent = "Pensar más";
    pensar.title = "Rehacer esta respuesta con el agente completo, pensando más a fondo.";
    pensar.addEventListener("click", () => {
      if (state.busy) return;
      pensar.remove();
      send(pregunta, { pensarMas: true });
    });
    actions.append(pensar);
  }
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
  get hablando() {
    return this.playing && !this.stopped;
  }
  stop() {
    this.stopped = true;
    this.queue = [];
    const audio = this.current;
    audio?.pause();
    // pause() no dispara "ended": sin esto drain() quedaba esperando para siempre y la
    // ventana no volvía a quedar libre después de cortar la voz.
    audio?.onended?.();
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
ui.stop.addEventListener("click", () => interrumpir());
ui.suggestions.addEventListener("click", (e) => {
  if (e.target instanceof HTMLButtonElement) send(e.target.textContent);
});
ui.newChat.addEventListener("click", () => startConversation(newSessionId(), []));

function startConversation(sessionId, history) {
  if (state.busy) state.abort?.abort();
  cancelListening();
  state.sessionId = sessionId;
  state.history = history.map((m) => ({ ...m }));
  ui.messages.replaceChildren();
  app.classList.toggle("has-messages", history.length > 0);
  for (const m of history) {
    const { bubble } = addMessage(m.role === "user" ? "user" : "niki", m.content);
    if (m.role !== "user") bubble.innerHTML = renderMarkdown(m.content);
  }
  ui.stage.scrollTop = ui.stage.scrollHeight;
  setOrb("idle");
  renderHistory();
  ui.input.focus();
}

function renderVoiceToggle() {
  ui.voice.setAttribute("aria-pressed", String(state.voice));
  ui.voice.title = state.voice ? "Voz activada: leo las respuestas en voz alta" : "Leer las respuestas en voz alta";
}
ui.voice.addEventListener("click", () => setVoice(!state.voice));

function setVoice(on) {
  state.voice = on;
  localStorage.setItem("niki.voice", on ? "1" : "0");
  renderVoiceToggle();
  ui.setVoice.checked = on;
}

window.addEventListener("keydown", (e) => {
  const mod = e.metaKey || e.ctrlKey;
  if (mod && e.key.toLowerCase() === "n") {
    e.preventDefault();
    ui.newChat.click();
  }
  if (mod && e.key.toLowerCase() === "k") {
    e.preventDefault();
    toggleHistory();
  }
  if (mod && e.key === ",") {
    e.preventDefault();
    openSettings();
  }
  // Mantener ⌥ Espacio graba; soltar manda. e.code no cambia con la distribución del teclado.
  if (e.altKey && e.code === "Space" && !mod) {
    e.preventDefault();
    if (!e.repeat) startListening();
  }
  if (e.key === "Escape") {
    if (state.listening) cancelListening();
    else if (state.busy) interrumpir();
    else if (state.speaker?.hablando) state.speaker.stop();
    else if (!ui.history.hidden) toggleHistory(false);
  }
});
window.addEventListener("keyup", (e) => {
  if (state.listening && (e.code === "Space" || e.key === "Alt")) {
    e.preventDefault();
    stopListening();
  }
});
window.addEventListener("blur", () => state.listening && stopListening());

// ---------------------------------------------------------------------------
// Historial
// ---------------------------------------------------------------------------

function saveConversation() {
  conversations.save(state.sessionId, state.history);
  if (!ui.history.hidden) renderHistory();
}

function toggleHistory(force) {
  const open = force ?? ui.history.hidden;
  ui.history.hidden = !open;
  app.classList.toggle("history-open", open);
  ui.historyToggle.setAttribute("aria-expanded", String(open));
  if (open) {
    renderHistory();
    ui.historySearch.focus();
  }
}

function renderHistory() {
  const query = ui.historySearch.value.trim().toLowerCase();
  const items = conversations.list().filter((c) => !query || c.title.toLowerCase().includes(query));
  ui.historyEmpty.hidden = items.length > 0;
  ui.historyEmpty.textContent = query ? "Nada coincide con esa búsqueda." : "Todavía no hay conversaciones guardadas.";
  ui.historyList.replaceChildren(
    ...items.map((c) => {
      const li = document.createElement("li");
      li.className = "history-item";
      if (c.id === state.sessionId) li.classList.add("current");
      const open = document.createElement("button");
      open.className = "history-pick";
      open.dataset.id = c.id;
      const title = document.createElement("span");
      title.className = "history-title";
      title.textContent = c.title;
      const meta = document.createElement("span");
      meta.className = "history-meta";
      meta.textContent = `${relativeTime(c.updatedAt)} · ${c.count} mensajes`;
      open.append(title, meta);
      const del = document.createElement("button");
      del.className = "history-delete";
      del.dataset.delete = c.id;
      del.title = "Borrar esta conversación";
      del.setAttribute("aria-label", `Borrar ${c.title}`);
      del.textContent = "×";
      li.append(open, del);
      return li;
    }),
  );
}

ui.historyToggle.addEventListener("click", () => toggleHistory());
ui.historySearch.addEventListener("input", renderHistory);
ui.historyList.addEventListener("click", (e) => {
  const target = e.target instanceof Element ? e.target.closest("button") : null;
  if (!target) return;
  if (target.dataset.delete) {
    conversations.remove(target.dataset.delete);
    if (target.dataset.delete === state.sessionId) startConversation(newSessionId(), []);
    renderHistory();
    return;
  }
  const convo = conversations.get(target.dataset.id);
  if (convo) {
    toggleHistory(false);
    startConversation(convo.id, convo.history);
  }
});
// Un clic fuera del panel lo cierra, como cualquier menú.
document.addEventListener("pointerdown", (e) => {
  if (ui.history.hidden || !(e.target instanceof Node)) return;
  if (!ui.history.contains(e.target) && !ui.historyToggle.contains(e.target)) toggleHistory(false);
});

// ---------------------------------------------------------------------------
// Voz: mantener presionado para hablar
// ---------------------------------------------------------------------------

const recorder = new VoiceRecorder({
  onLevel: (level) => ui.micLevel.style.setProperty("--level", level.toFixed(3)),
  onLimit: () => stopListening(),
});
let pendingStart = null;

/** Hablarle a Niki la interrumpe: se calla y, si todavía estaba respondiendo, corta. */
function interrumpir() {
  const cortó = Boolean(state.speaker?.hablando || state.busy);
  state.speaker?.stop();
  if (state.busy) state.abort?.abort();
  return cortó;
}

/** Espera a que termine de cerrarse la respuesta que se cortó. */
function esperarLibre(ms = 3000) {
  const inicio = performance.now();
  return new Promise((listo) => {
    const mirar = () => (!state.busy || performance.now() - inicio > ms ? listo() : setTimeout(mirar, 30));
    mirar();
  });
}

async function startListening() {
  if (state.listening) return;
  interrumpir();
  state.listening = true;
  ui.mic.setAttribute("aria-pressed", "true");
  setOrb("listening");
  ui.footnote.textContent = "Escuchando… soltá para mandar, Esc para cancelar.";
  pendingStart = recorder.start().catch((error) => {
    state.listening = false;
    ui.mic.setAttribute("aria-pressed", "false");
    setOrb("idle");
    ui.footnote.textContent = micErrorMessage(error);
    throw error;
  });
  try {
    await pendingStart;
  } catch {
    /* ya avisado */
  }
}

async function stopListening() {
  if (!state.listening) return;
  state.listening = false;
  ui.mic.setAttribute("aria-pressed", "false");
  try {
    // Si soltó antes de que el micrófono arrancara (por ejemplo, con el aviso de permiso
    // abierto), se espera a que arranque para cortarlo y no dejarlo grabando solo.
    await pendingStart;
  } catch {
    return;
  }
  const audio = await recorder.stop();
  if (!audio) {
    setOrb("idle");
    ui.footnote.textContent = "Muy corto: mantené presionado mientras hablás.";
    return;
  }
  setOrb("thinking");
  ui.footnote.textContent = "Transcribiendo…";
  try {
    const text = await transcribe(audio);
    ui.footnote.textContent = "";
    if (state.autosend) {
      await esperarLibre();
      send(text);
    } else {
      ui.input.value = ui.input.value ? `${ui.input.value.trimEnd()} ${text}` : text;
      autosize();
      ui.input.focus();
      setOrb("idle");
    }
  } catch (error) {
    if (error instanceof KeyError) askForKey();
    ui.footnote.textContent = error.message;
    setOrb("idle");
  }
}

function cancelListening() {
  if (!state.listening) return;
  state.listening = false;
  ui.mic.setAttribute("aria-pressed", "false");
  Promise.resolve(pendingStart)
    .catch(() => {})
    .then(() => recorder.cancel());
  ui.footnote.textContent = "";
  setOrb("idle");
}

async function transcribe(audio) {
  const form = new FormData();
  const ext = audio.type.includes("mp4") ? "m4a" : audio.type.includes("ogg") ? "ogg" : "webm";
  form.append("audio", audio, `voz.${ext}`);
  form.append("language", "es");
  const res = await fetch(`${state.baseUrl}/voice/transcribe`, {
    method: "POST",
    headers: headers(),
    body: form,
    signal: AbortSignal.timeout(30_000),
  });
  if (res.status === 401) throw new KeyError();
  const data = await res.json().catch(() => ({}));
  if (!res.ok || data.ok === false) throw new Error(data.error || `No pude transcribir (HTTP ${res.status}).`);
  const text = String(data.text ?? "").trim();
  if (!text) throw new Error("No escuché palabras claras. Probá de nuevo más cerca del micrófono.");
  return text;
}

ui.mic.addEventListener("pointerdown", (e) => {
  e.preventDefault();
  ui.mic.setPointerCapture(e.pointerId);
  startListening();
});
ui.mic.addEventListener("pointerup", () => stopListening());
ui.mic.addEventListener("pointercancel", () => cancelListening());
ui.mic.addEventListener("keydown", (e) => {
  if ((e.key === " " || e.key === "Enter") && !e.repeat) {
    e.preventDefault();
    startListening();
  }
});
ui.mic.addEventListener("keyup", (e) => {
  if (e.key === " " || e.key === "Enter") stopListening();
});

// ---------------------------------------------------------------------------
// Ajustes
// ---------------------------------------------------------------------------

let providers = [];

async function openSettings() {
  ui.setVoice.checked = state.voice;
  ui.setAutosend.checked = state.autosend;
  ui.setRapida.checked = state.rapida;
  ui.setModelNote.textContent = "Cargando…";
  ui.setModeNote.textContent = "";
  if (!ui.settings.open) ui.settings.showModal();
  ui.setFastModelNote.textContent = "";
  const [prov, comp, rapido] = await Promise.allSettled([
    api("/agent/providers"),
    api("/computer/config"),
    api("/agent/fast-model"),
  ]);

  if (rapido.status === "fulfilled") {
    ui.setFastModel.value = rapido.value.model || "";
    ui.setFastModelNote.textContent = rapido.value.enabled
      ? ""
      : "Falta la clave de Groq en .env: sin ella todo va al agente.";
  } else {
    ui.setFastModelNote.textContent = rapido.reason?.message || "No pude leer el modelo rápido.";
  }

  if (prov.status === "fulfilled") {
    providers = prov.value.providers || [];
    const current = prov.value.current || {};
    ui.setProvider.replaceChildren(
      ...providers.map((p) => {
        const o = document.createElement("option");
        o.value = p.id;
        o.textContent = p.credentialReady ? p.name : `${p.name} (sin sesión)`;
        return o;
      }),
    );
    ui.setProvider.value = current.provider || "";
    ui.setModel.value = current.model || "";
    ui.setModelNote.textContent = current.model ? `Ahora: ${current.model}` : "";
  } else {
    ui.setModelNote.textContent = prov.reason?.message || "No pude leer los proveedores.";
  }

  if (comp.status === "fulfilled") {
    const mode = comp.value?.config?.mode;
    for (const r of ui.settings.querySelectorAll('input[name="set-mode"]')) r.checked = r.value === mode;
    ui.setModeNote.textContent =
      mode === "open"
        ? "Ahora está en modo abierto (sin preguntar), definido en .env. Elegí una opción para cambiarlo."
        : "";
  } else {
    ui.setModeNote.textContent = comp.reason?.message || "No pude leer el modo de control.";
  }
}

ui.settingsOpen.addEventListener("click", openSettings);

ui.setModelSave.addEventListener("click", async () => {
  const provider = ui.setProvider.value;
  const model = ui.setModel.value.trim();
  if (!provider || !model) {
    ui.setModelNote.textContent = "Elegí un proveedor y escribí el modelo.";
    return;
  }
  ui.setModelSave.disabled = true;
  ui.setModelNote.textContent = "Guardando…";
  try {
    const res = await api("/agent/model", { method: "PUT", body: { provider, model } });
    ui.setModelNote.textContent = `Listo: ${res.model}. El agente se reinicia con el nuevo modelo.`;
    checkHealth();
  } catch (error) {
    ui.setModelNote.textContent = error.message;
  } finally {
    ui.setModelSave.disabled = false;
  }
});

ui.setFastModelSave.addEventListener("click", async () => {
  const model = ui.setFastModel.value.trim();
  if (!model) {
    ui.setFastModelNote.textContent = "Escribí el nombre del modelo de Groq.";
    return;
  }
  ui.setFastModelSave.disabled = true;
  ui.setFastModelNote.textContent = "Guardando…";
  try {
    const res = await api("/agent/fast-model", { method: "PUT", body: { model } });
    ui.setFastModelNote.textContent = `Listo: ${res.model}.`;
  } catch (error) {
    ui.setFastModelNote.textContent = error.message;
  } finally {
    ui.setFastModelSave.disabled = false;
  }
});

ui.setProvider.addEventListener("change", () => {
  const p = providers.find((x) => x.id === ui.setProvider.value);
  ui.setModelNote.textContent = p && !p.credentialReady ? `${p.name} todavía no tiene sesión ni clave.` : "";
});

ui.settings.addEventListener("change", async (e) => {
  const t = e.target;
  if (!(t instanceof HTMLInputElement)) return;
  if (t.name === "set-mode") {
    ui.setModeNote.textContent = "Guardando…";
    try {
      const res = await api("/computer/config", { method: "POST", body: { mode: t.value } });
      ui.setModeNote.textContent = res?.config?.mode === t.value ? "Guardado." : "El backend no aceptó el cambio.";
    } catch (error) {
      ui.setModeNote.textContent = error.message;
    }
  } else if (t.id === "set-voice") {
    setVoice(t.checked);
  } else if (t.id === "set-autosend") {
    state.autosend = t.checked;
    localStorage.setItem("niki.autosend", t.checked ? "1" : "0");
  } else if (t.id === "set-rapida") {
    state.rapida = t.checked;
    localStorage.setItem("niki.rapida", t.checked ? "1" : "0");
  }
});

ui.setKey.addEventListener("click", () => {
  ui.settings.close();
  askForKey();
});

ui.setClearHistory.addEventListener("click", () => {
  if (!ui.setClearHistory.dataset.confirm) {
    ui.setClearHistory.dataset.confirm = "1";
    ui.setClearHistory.textContent = "Tocá otra vez para borrar todo";
    setTimeout(() => {
      delete ui.setClearHistory.dataset.confirm;
      ui.setClearHistory.textContent = "Borrar el historial";
    }, 4000);
    return;
  }
  delete ui.setClearHistory.dataset.confirm;
  ui.setClearHistory.textContent = "Historial borrado";
  conversations.clear();
  renderHistory();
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
