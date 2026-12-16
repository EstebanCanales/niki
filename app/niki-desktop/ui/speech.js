// Corta texto en frases para hablarlas una por una mientras el resto sigue llegando.
// Misma regla que niki-rust (voice::speech_chunks): un punto solo corta si lo sigue un
// espacio o el final, así "3.5" y "app.rs" quedan enteros; las frases muy cortas se
// juntan con la siguiente para que la voz no suene entrecortada.

const TERMINATORS = new Set([".", "!", "?", "…", ";"]);
const TRAILING = new Set([".", "!", "?", "…", '"', "»", ")"]);
export const MIN_CHARS = 24;

/** Separa en frases. Devuelve las completas y el resto todavía abierto. */
export function splitSentences(text, { final = false } = {}) {
  const sentences = [];
  let current = "";
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (ch === "\n") {
      push(sentences, current);
      current = "";
      continue;
    }
    current += ch;
    if (TERMINATORS.has(ch)) {
      while (i + 1 < text.length && TRAILING.has(text[i + 1])) current += text[++i];
      const next = text[i + 1];
      if (next === undefined ? final : /\s/.test(next)) {
        push(sentences, current);
        current = "";
      }
    }
  }
  if (final) {
    push(sentences, current);
    current = "";
  }
  return { sentences, rest: current };
}

function push(list, sentence) {
  const s = sentence.trim();
  if (s) list.push(s);
}

/** Junta frases cortas. Con `final`, lo que quede se suma al último trozo o va solo. */
export function joinShort(sentences, { final = false } = {}) {
  const chunks = [];
  let pending = "";
  for (const s of sentences) {
    pending = pending ? `${pending} ${s}` : s;
    if ([...pending].length >= MIN_CHARS) {
      chunks.push(pending);
      pending = "";
    }
  }
  if (final && pending) {
    if (chunks.length && [...pending].length < MIN_CHARS / 2) chunks[chunks.length - 1] += ` ${pending}`;
    else chunks.push(pending);
    pending = "";
  }
  return { chunks, pending };
}

export function speechChunks(text) {
  return joinShort(splitSentences(text, { final: true }).sentences, { final: true }).chunks;
}

/**
 * Para texto que llega de a pedazos: `push(delta)` devuelve los trozos listos para decir,
 * `finish()` devuelve lo que quedaba.
 */
export class SpeechChunker {
  constructor() {
    this.buffer = "";
    this.carry = [];
  }
  push(delta) {
    this.buffer += delta;
    const { sentences, rest } = splitSentences(this.buffer);
    this.buffer = rest;
    const { chunks, pending } = joinShort([...this.carry, ...sentences]);
    this.carry = pending ? [pending] : [];
    return chunks;
  }
  finish() {
    const { sentences } = splitSentences(this.buffer, { final: true });
    this.buffer = "";
    const { chunks } = joinShort([...this.carry, ...sentences], { final: true });
    this.carry = [];
    return chunks;
  }
}

/** Quita lo que no se lee en voz alta: bloques de código, markdown y las marcas internas. */
export function speakable(text) {
  return text
    .replace(/```[\s\S]*?```/g, " ")
    .replace(/\[\[exec_status:[^\]]*\]\]/g, "")
    .replace(/`([^`]*)`/g, "$1")
    .replace(/[*_#>]+/g, "")
    .replace(/\s+\n/g, "\n");
}
