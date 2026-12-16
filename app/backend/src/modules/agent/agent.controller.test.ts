import assert from "node:assert/strict";

import { AgentController } from "./agent.controller";

const runtime = {
  restart: async () => ({
    state: "restarting",
    baseUrl: "http://127.0.0.1:8643",
    restarts: 1,
  }),
};

void (async () => {
  const controller = new AgentController(runtime as never);
  const result = await controller.restart();

  assert.equal(result.state, "restarting");
  assert.equal(result.baseUrl, "http://127.0.0.1:8643");
  console.log("agent restart endpoint contract OK");
})();
