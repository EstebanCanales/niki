import { cleanup, render, screen } from "@testing-library/react";
import type { ComponentProps } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import LandingPage from "./page";

vi.mock("gsap", () => ({
  default: {
    set: vi.fn(),
    quickTo: vi.fn(() => vi.fn()),
    killTweensOf: vi.fn(),
    timeline: vi.fn(),
  },
}));

vi.mock("next/image", () => ({
  default: ({ priority: _priority, ...props }: ComponentProps<"img"> & { priority?: boolean }) => (
    <img {...props} />
  ),
}));

vi.mock("@/components/LineWaves", () => ({
  default: () => <div aria-hidden="true" />,
}));

vi.mock("@/components/landing/niki-orb", () => ({
  NikiOrb: ({ size, state }: { size: number; state: string }) => (
    <div
      aria-label="Orb de contexto"
      data-size={size}
      data-state={state}
      data-testid="context-orb"
      role="img"
    />
  ),
}));

beforeEach(() => {
  vi.stubGlobal(
    "matchMedia",
    vi.fn(() => ({
      matches: false,
      addEventListener: vi.fn(),
      removeEventListener: vi.fn(),
    })),
  );
});

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
  vi.unstubAllGlobals();
});

describe("LandingPage", () => {
  it("places the scroll transition after the complete hero in document flow", () => {
    render(<LandingPage />);

    const hero = screen.getByTestId("landing-hero");
    const spacer = screen.getByTestId("scroll-transition-spacer");
    const scrollSection = screen.getByTestId("scroll-box-section");

    expect(hero).toHaveClass("min-h-svh");
    expect(spacer).toHaveClass("h-16", "sm:h-20");
    expect(hero.nextElementSibling).toBe(spacer);
    expect(spacer.nextElementSibling).toBe(scrollSection);
    expect(screen.getByTestId("context-orb")).toHaveAttribute("data-state", "weaving");
    expect(screen.getByTestId("context-orb")).toHaveAttribute("data-size", "64");
  });
});
