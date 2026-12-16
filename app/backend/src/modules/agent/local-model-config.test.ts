import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";

test("Hermes usa Llama 3.2 local y liviano para pruebas", () => {
  const config = fs.readFileSync(path.resolve(process.cwd(), "agent-home/config.yaml"), "utf8");

  assert.match(config, /default:\s*llama3\.2:3b/);
  assert.match(config, /provider:\s*custom/);
  assert.match(config, /base_url:\s*http:\/\/127\.0\.0\.1:11434\/v1/);
  assert.match(config, /context_length:\s*131072/);
  assert.match(config, /^platform_toolsets:\n  api_server:\n  - web\n(?:\n|$)/m);
  assert.match(config, /^web:\n  search_backend: ddgs$/m);
});
