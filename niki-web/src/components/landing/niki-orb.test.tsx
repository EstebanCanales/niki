import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

const thinkingOrbSpy = vi.hoisted(() => vi.fn());

vi.mock("thinking-orbs", () => ({
  ThinkingOrb: (props: Record<string, unknown>) => {
    thinkingOrbSpy(props);

    return (
      <canvas
        aria-label={props["aria-label"] as string}
        data-official-thinking-orb="true"
        role="img"
      />
    );
  },
}));

import { NIKI_ORB_STATES, NikiOrb } from "./niki-orb";

describe("NikiOrb", () => {
  afterEach(() => {
    cleanup();
    thinkingOrbSpy.mockClear();
  });

  it("exposes the complete official nine-state language", () => {
    expect(NIKI_ORB_STATES.map(({ state }) => state)).toEqual([
      "working",
      "searching",
      "solving",
      "listening",
      "connecting",
      "weaving",
      "composing",
      "breathing",
      "shaping",
    ]);
    expect(NIKI_ORB_STATES.every(({ label, description }) => label && description)).toBe(true);
  });

  it("is a thin accessible wrapper around the official renderer", () => {
    const { container } = render(
      <NikiOrb paused size={20} speed={1.25} state="searching" />,
    );

    expect(screen.getByRole("img", { name: "Niki está buscando" })).toBeVisible();
    expect(thinkingOrbSpy).toHaveBeenLastCalledWith(
      expect.objectContaining({
        "aria-label": "Niki está buscando",
        "data-state": "searching",
        paused: true,
        size: 20,
        speed: 1.25,
        state: "searching",
        theme: "dark",
      }),
    );
    expect(container.firstElementChild?.tagName).toBe("CANVAS");
    expect(container.querySelectorAll("span, div")).toHaveLength(0);
  });
});
