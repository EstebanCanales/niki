// Grabación del micrófono para hablarle a Niki. El audio va solo al backend local
// (/voice/transcribe), que lo transcribe y lo descarta; la ventana no lo guarda.

/** Formatos en orden de preferencia. WebKit (macOS) graba audio/mp4; Chromium, webm. */
export const MIME_CANDIDATES = ["audio/webm;codecs=opus", "audio/mp4", "audio/webm", "audio/ogg;codecs=opus"];

export function pickMimeType(isSupported) {
  for (const type of MIME_CANDIDATES) {
    try {
      if (isSupported(type)) return type;
    } catch {
      /* algunos motores tiran en vez de devolver false */
    }
  }
  return "";
}

/** Un clic corto en el botón no es una frase: se descarta en vez de mandar ruido. */
export const MIN_RECORDING_MS = 350;
export const MAX_RECORDING_MS = 60_000;

/** Mensaje claro para cada forma en que puede fallar el micrófono. */
export function micErrorMessage(error) {
  const name = error?.name || "";
  if (name === "NotAllowedError" || name === "SecurityError")
    return "No tengo permiso para el micrófono. Dalo en Ajustes del Sistema > Privacidad y seguridad > Micrófono.";
  if (name === "NotFoundError" || name === "OverconstrainedError") return "No encuentro ningún micrófono conectado.";
  if (name === "NotReadableError") return "Otra app está usando el micrófono.";
  return `No pude usar el micrófono: ${error?.message || name || "error desconocido"}.`;
}

export class VoiceRecorder {
  constructor({ onLevel, onLimit } = {}) {
    this.onLevel = onLevel;
    this.onLimit = onLimit;
    this.recorder = null;
    this.stream = null;
    this.chunks = [];
    this.startedAt = 0;
    this.limit = null;
    this.meter = null;
  }

  get recording() {
    return Boolean(this.recorder && this.recorder.state === "recording");
  }

  async start() {
    if (this.recording) return;
    if (!navigator.mediaDevices?.getUserMedia || typeof MediaRecorder === "undefined") {
      throw new Error("Esta ventana no puede grabar audio.");
    }
    this.stream = await navigator.mediaDevices.getUserMedia({
      audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true },
    });
    const mimeType = pickMimeType((t) => MediaRecorder.isTypeSupported(t));
    this.recorder = new MediaRecorder(this.stream, mimeType ? { mimeType } : undefined);
    this.chunks = [];
    this.recorder.ondataavailable = (e) => e.data?.size && this.chunks.push(e.data);
    this.recorder.start(250);
    this.startedAt = performance.now();
    this.#startMeter();
    // Un minuto como máximo: si se queda trabado el botón, no graba para siempre.
    this.limit = setTimeout(() => this.onLimit?.(), MAX_RECORDING_MS);
  }

  /** Termina y devuelve el audio, o null si fue demasiado corto. */
  async stop() {
    clearTimeout(this.limit);
    const rec = this.recorder;
    if (!rec) return null;
    const duration = performance.now() - this.startedAt;
    const done = new Promise((resolve) => (rec.onstop = resolve));
    if (rec.state !== "inactive") rec.stop();
    await done;
    this.#release();
    if (duration < MIN_RECORDING_MS || !this.chunks.length) return null;
    return new Blob(this.chunks, { type: rec.mimeType || this.chunks[0].type || "audio/webm" });
  }

  cancel() {
    clearTimeout(this.limit);
    try {
      if (this.recorder?.state !== "inactive") this.recorder?.stop();
    } catch {
      /* ya estaba detenido */
    }
    this.chunks = [];
    this.#release();
  }

  #startMeter() {
    if (!this.onLevel || typeof AudioContext === "undefined") return;
    try {
      const ctx = new AudioContext();
      const source = ctx.createMediaStreamSource(this.stream);
      const analyser = ctx.createAnalyser();
      analyser.fftSize = 512;
      source.connect(analyser);
      const data = new Uint8Array(analyser.fftSize);
      const tick = () => {
        analyser.getByteTimeDomainData(data);
        let sum = 0;
        for (const v of data) sum += ((v - 128) / 128) ** 2;
        this.onLevel(Math.min(1, Math.sqrt(sum / data.length) * 4));
        this.meter.raf = requestAnimationFrame(tick);
      };
      this.meter = { ctx, raf: requestAnimationFrame(tick) };
    } catch {
      this.meter = null;
    }
  }

  #release() {
    if (this.meter) {
      cancelAnimationFrame(this.meter.raf);
      this.meter.ctx.close().catch(() => {});
      this.meter = null;
      this.onLevel?.(0);
    }
    this.stream?.getTracks().forEach((t) => t.stop());
    this.stream = null;
    this.recorder = null;
  }
}
