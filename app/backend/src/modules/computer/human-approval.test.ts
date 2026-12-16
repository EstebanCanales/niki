import assert from "node:assert/strict";
import { test } from "node:test";

import {
  COMPUTER_APPROVAL_RUN_PREFIX,
  HumanApprovalBroker,
  type HumanApprovalRequest,
  isTerminalLikeApp,
} from "./human-approval";

function withUi(broker: HumanApprovalBroker) {
  const requests: HumanApprovalRequest[] = [];
  const resolved: string[] = [];
  broker.setListeners({
    request: (r) => requests.push(r),
    resolved: (r) => resolved.push(r.decision),
  });
  return { requests, resolved };
}

test("sin una app conectada que pregunte, la acción se niega", async () => {
  assert.equal(await new HumanApprovalBroker(1_000).request("shell_exec", "rm -rf /"), "deny");
});

test("la acción espera a la persona y sigue solo con su sí", async () => {
  const broker = new HumanApprovalBroker(1_000);
  const ui = withUi(broker);
  const pending = broker.request("shell_exec", "ls");
  assert.equal(ui.requests.length, 1);
  assert.ok(ui.requests[0].runId.startsWith(COMPUTER_APPROVAL_RUN_PREFIX));
  assert.equal(broker.list().length, 1);
  assert.equal(broker.resolve(ui.requests[0].runId, "once"), 1);
  assert.equal(await pending, "once");
  assert.deepEqual(ui.resolved, ["once"]);
  assert.equal(broker.list().length, 0);
});

test("si nadie contesta, vence y cuenta como no", async () => {
  const broker = new HumanApprovalBroker(20);
  withUi(broker);
  assert.equal(await broker.request("fs_write", "/etc/hosts"), "timeout");
});

test("una respuesta rara cuenta como no, y 'session' deja pasar esa herramienta", async () => {
  const broker = new HumanApprovalBroker(1_000);
  const ui = withUi(broker);
  const a = broker.request("shell_exec", "x");
  broker.resolve(ui.requests[0].id, "sure, whatever");
  assert.equal(await a, "deny");

  const b = broker.request("shell_exec", "y");
  broker.resolve(ui.requests[1].runId, "session");
  assert.equal(await b, "session");
  assert.equal(await broker.request("shell_exec", "z"), "session");
  assert.equal(ui.requests.length, 2);
});

test("'all' resuelve todas las pendientes", async () => {
  const broker = new HumanApprovalBroker(1_000);
  withUi(broker);
  const p = [broker.request("a", ""), broker.request("b", "")];
  assert.equal(broker.resolve("", "deny", true), 2);
  assert.deepEqual(await Promise.all(p), ["deny", "deny"]);
});

test("reconoce terminales sin confundir otras apps", () => {
  for (const n of ["Terminal", "iTerm2", "Warp", "Ghostty", "kitty", "WezTerm"]) assert.ok(isTerminalLikeApp(n), n);
  for (const n of ["Safari", "Notes", "Xcode", null, ""]) assert.equal(isTerminalLikeApp(n), false, String(n));
});
