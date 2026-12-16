import assert from "node:assert/strict";
import { test } from "node:test";

import { micErrorMessage, pickMimeType } from "./recorder.js";

test("en macOS (WebKit) graba en mp4; en Chromium, webm", () => {
  assert.equal(pickMimeType((t) => t === "audio/mp4"), "audio/mp4");
  assert.equal(pickMimeType((t) => t.startsWith("audio/webm")), "audio/webm;codecs=opus");
  assert.equal(pickMimeType(() => false), "");
});

test("un motor que tira al preguntar no rompe la elección", () => {
  assert.equal(
    pickMimeType((t) => {
      if (t.includes("webm")) throw new Error("no");
      return t === "audio/mp4";
    }),
    "audio/mp4",
  );
});

test("cada falla del micrófono tiene un mensaje que dice qué hacer", () => {
  assert.match(micErrorMessage({ name: "NotAllowedError" }), /Privacidad y seguridad > Micrófono/);
  assert.match(micErrorMessage({ name: "NotFoundError" }), /ningún micrófono/);
  assert.match(micErrorMessage({ name: "NotReadableError" }), /Otra app/);
  assert.match(micErrorMessage(new Error("raro")), /raro/);
});
