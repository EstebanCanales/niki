import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, statSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import type { Request } from "express";

import { __resetLocalApiKeyCache, resolveLocalApiKey, safeEqual } from "./local-api-key";
import { isRequestAuthorized, routeKey } from "./local-security.middleware";
import { isTrustedOrigin } from "../modules/common/request-context";

const KEYS = { wrapperApiKey: "k".repeat(43), internalApiKey: "i".repeat(43) };

function req(method: string, url: string, headers: Record<string, string> = {}, query: Record<string, string> = {}) {
  return { method, originalUrl: url, url, headers, query } as unknown as Request;
}

test("la clave local se genera una vez, con permisos 600, y se reutiliza", () => {
  const dir = mkdtempSync(join(tmpdir(), "niki-key-"));
  const file = join(dir, "sub", "api-key");
  const prev = { f: process.env.NIKI_API_KEY_FILE, w: process.env.WRAPPER_API_KEY, c: process.env.CLAWBOT_API_KEY };
  process.env.NIKI_API_KEY_FILE = file;
  delete process.env.WRAPPER_API_KEY;
  delete process.env.CLAWBOT_API_KEY;
  try {
    __resetLocalApiKeyCache();
    const first = resolveLocalApiKey();
    assert.ok(first.length >= 32);
    assert.equal(readFileSync(file, "utf8").trim(), first);
    if (process.platform !== "win32") assert.equal(statSync(file).mode & 0o777, 0o600);
    __resetLocalApiKeyCache();
    assert.equal(resolveLocalApiKey(), first);
  } finally {
    process.env.NIKI_API_KEY_FILE = prev.f;
    if (prev.w !== undefined) process.env.WRAPPER_API_KEY = prev.w;
    if (prev.c !== undefined) process.env.CLAWBOT_API_KEY = prev.c;
    if (prev.f === undefined) delete process.env.NIKI_API_KEY_FILE;
    __resetLocalApiKeyCache();
  }
});

test("safeEqual no acepta vacíos ni claves distintas", () => {
  assert.equal(safeEqual("", ""), false);
  assert.equal(safeEqual("abc", ""), false);
  assert.equal(safeEqual("abc", "abd"), false);
  assert.equal(safeEqual("abc", "abcd"), false);
  assert.equal(safeEqual("abc", "abc"), true);
});

test("sin clave no se entra a ninguna ruta, ni a las que antes estaban abiertas", () => {
  for (const [m, u] of [
    ["GET", "/runtime/config"],
    ["POST", "/runtime/approvals/respond"],
    ["POST", "/agent/restart"],
    ["GET", "/healthz"],
  ]) {
    assert.equal(isRequestAuthorized(req(m, u), KEYS), false, `${m} ${u}`);
  }
});

test("la clave en header abre; la de query solo vale para runtime/events", () => {
  assert.equal(isRequestAuthorized(req("GET", "/runtime/config", { "x-niki-api-key": KEYS.wrapperApiKey }), KEYS), true);
  assert.equal(isRequestAuthorized(req("GET", "/agent/x", { "x-internal-api-key": KEYS.internalApiKey }), KEYS), true);
  assert.equal(isRequestAuthorized(req("GET", "/runtime/events?apiKey=x", {}, { apiKey: KEYS.wrapperApiKey }), KEYS), true);
  assert.equal(isRequestAuthorized(req("POST", "/runtime/approvals/respond", {}, { apiKey: KEYS.wrapperApiKey }), KEYS), false);
});

test("routeKey ignora query y barra final", () => {
  assert.equal(routeKey(req("get", "/runtime/events/?a=1")), "GET /runtime/events");
});

test("solo se aceptan orígenes locales o de la app", () => {
  assert.equal(isTrustedOrigin(req("GET", "/", {})), true);
  assert.equal(isTrustedOrigin(req("GET", "/", { origin: "tauri://localhost" })), true);
  assert.equal(isTrustedOrigin(req("GET", "/", { origin: "http://localhost:1420" })), true);
  assert.equal(isTrustedOrigin(req("GET", "/", { origin: "https://evil.example" })), false);
  assert.equal(isTrustedOrigin(req("GET", "/", { origin: "http://localhost.evil.example" })), false);
});
