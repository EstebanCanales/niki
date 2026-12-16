import assert from "node:assert/strict";
import { test } from "node:test";

import { ConversationStore, MAX_CONVERSATIONS, relativeTime, titleFrom } from "./conversations.js";

function memoryStorage() {
  const data = new Map();
  return {
    getItem: (k) => (data.has(k) ? data.get(k) : null),
    setItem: (k, v) => data.set(k, String(v)),
    removeItem: (k) => data.delete(k),
    data,
  };
}

test("el título sale del primer mensaje del usuario, recortado", () => {
  assert.equal(titleFrom([{ role: "user", content: "  abrí   spotify  " }]), "abrí spotify");
  assert.equal(titleFrom([]), "Conversación sin título");
  const largo = titleFrom([{ role: "user", content: "a".repeat(100) }]);
  assert.ok(largo.length <= 60 && largo.endsWith("…"));
});

test("guardar, listar y retomar una conversación", () => {
  let now = 1000;
  const store = new ConversationStore(memoryStorage(), () => now);
  store.save("s1", [{ role: "user", content: "hola" }, { role: "assistant", content: "¿qué hacemos?" }]);
  now = 2000;
  store.save("s2", [{ role: "user", content: "otra" }]);
  const list = store.list();
  assert.deepEqual(list.map((c) => c.id), ["s2", "s1"]);
  assert.equal(list[1].count, 2);
  assert.equal(store.get("s1").history[1].content, "¿qué hacemos?");
});

test("seguir una conversación vieja la sube arriba sin duplicarla", () => {
  let now = 1;
  const store = new ConversationStore(memoryStorage(), () => now++);
  store.save("a", [{ role: "user", content: "uno" }]);
  store.save("b", [{ role: "user", content: "dos" }]);
  store.save("a", [{ role: "user", content: "uno" }, { role: "assistant", content: "listo" }]);
  assert.deepEqual(store.list().map((c) => c.id), ["a", "b"]);
});

test("las conversaciones vacías no se guardan y hay un tope", () => {
  let now = 0;
  const store = new ConversationStore(memoryStorage(), () => now++);
  assert.equal(store.save("vacia", [{ role: "assistant", content: "  " }]), null);
  for (let i = 0; i < MAX_CONVERSATIONS + 5; i++) store.save(`s${i}`, [{ role: "user", content: `m${i}` }]);
  assert.equal(store.list().length, MAX_CONVERSATIONS);
  assert.equal(store.get("s0"), null, "se van las más viejas");
});

test("borrar una o todas", () => {
  const storage = memoryStorage();
  const store = new ConversationStore(storage);
  store.save("a", [{ role: "user", content: "uno" }]);
  store.save("b", [{ role: "user", content: "dos" }]);
  store.remove("a");
  assert.deepEqual(store.list().map((c) => c.id), ["b"]);
  store.clear();
  assert.deepEqual(store.list(), []);
});

test("un historial roto no rompe la ventana", () => {
  const storage = memoryStorage();
  storage.setItem("niki.conversations.v1", "{no es json");
  assert.deepEqual(new ConversationStore(storage).list(), []);
});

test("fechas relativas", () => {
  const now = Date.UTC(2026, 11, 15, 12);
  assert.equal(relativeTime(now - 20_000, now), "ahora");
  assert.equal(relativeTime(now - 5 * 60_000, now), "hace 5 min");
  assert.equal(relativeTime(now - 3 * 3600_000, now), "hace 3 h");
  assert.equal(relativeTime(now - 26 * 3600_000, now), "ayer");
});
