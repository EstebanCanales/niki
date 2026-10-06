import { cleanup, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("thinking-orbs", () => ({
  ThinkingOrb: ({
    state,
    "aria-label": ariaLabel,
  }: {
    state: string;
    "aria-label": string;
  }) => <canvas aria-label={ariaLabel} data-state={state} role="img" />,
}));

import { ProductDemo } from "./product-demo";

describe("ProductDemo", () => {
  afterEach(cleanup);

  it("makes all nine agent actions understandable without relying on motion", async () => {
    const user = userEvent.setup();

    render(<ProductDemo />);
    const presence = screen.getByRole("region", { name: "Presencia de Niki" });
    const controls = screen.getByRole("group", { name: "Estados de Niki" });

    expect(presence).toBeVisible();
    expect(presence).toHaveAttribute(
      "data-presence-state",
      "breathing",
    );
    expect(screen.getByLabelText("Niki está disponible")).toBeVisible();
    expect(controls.querySelectorAll("button")).toHaveLength(9);

    await user.click(screen.getByRole("button", { name: "Buscar" }));

    expect(screen.getByLabelText("Niki está buscando")).toBeVisible();
    expect(presence).toHaveAttribute("data-presence-state", "searching");
    expect(screen.getByText("Busca en web, archivos y fuentes.")).toBeVisible();

    await user.click(screen.getByRole("button", { name: "Integrar" }));

    expect(screen.getByLabelText("Niki está integrando")).toBeVisible();
    expect(presence).toHaveAttribute("data-presence-state", "weaving");
    expect(screen.getByRole("button", { name: "Integrar" })).toHaveAttribute(
      "aria-pressed",
      "true",
    );
    expect(screen.getByText("Une memoria, contexto y resultados.")).toBeVisible();

    await user.click(screen.getByRole("button", { name: "Finalizar" }));

    expect(screen.getByLabelText("Niki está finalizando")).toBeVisible();
    expect(presence).toHaveAttribute("data-presence-state", "shaping");
    expect(screen.getByText("Cierra y presenta el resultado.")).toBeVisible();
  });
});
