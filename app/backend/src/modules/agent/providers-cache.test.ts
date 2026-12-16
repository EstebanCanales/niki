import assert from "node:assert/strict";
import { test } from "node:test";

import { AgentRuntimeService } from "./agent-runtime.service";

function servicioConConteo(respuesta: unknown[]) {
  const svc = Object.create(AgentRuntimeService.prototype) as AgentRuntimeService & {
    listProvidersUncached: () => Promise<unknown[]>;
  };
  let llamadas = 0;
  Object.assign(svc, { providersCache: null, providersInFlight: null });
  svc.listProvidersUncached = async () => {
    llamadas += 1;
    await new Promise((r) => setTimeout(r, 10));
    return respuesta;
  };
  return { svc, llamadas: () => llamadas };
}

test("la lista de proveedores se consulta una vez y después sale de memoria", async () => {
  const { svc, llamadas } = servicioConConteo([{ id: "openai-codex" }]);
  await Promise.all([svc.listProviders(), svc.listProviders(), svc.listProviders()]);
  await svc.listProviders();
  assert.equal(llamadas(), 1);
  svc.invalidateProviders();
  await svc.listProviders();
  assert.equal(llamadas(), 2);
});

test("una lista vacía no se guarda, para no esconder un fallo", async () => {
  const { svc, llamadas } = servicioConConteo([]);
  await svc.listProviders();
  await svc.listProviders();
  assert.equal(llamadas(), 2);
});
