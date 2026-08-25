import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import gsap from "gsap";

import ScrollBox from "./ScrollBox";

vi.mock("gsap", () => ({
  default: {
    set: vi.fn(),
    quickTo: vi.fn(() => vi.fn()),
    killTweensOf: vi.fn(),
  },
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

describe("ScrollBox", () => {
  it("keeps the sticky stage inside its own document-flow section", () => {
    render(<ScrollBox>Content</ScrollBox>);

    expect(screen.getByTestId("scroll-box-section")).toHaveClass(
      "h-[150svh]",
    );
    expect(screen.getByTestId("scroll-box-stage")).toHaveClass(
      "sticky",
      "top-0",
      "h-svh",
    );
    expect(screen.getByTestId("scroll-box-panel")).toHaveClass(
      "inset-3",
      "sm:inset-4",
    );
  });

  it("shows the final panel state when reduced motion is enabled", () => {
    vi.stubGlobal(
      "matchMedia",
      vi.fn(() => ({
        matches: true,
        addEventListener: vi.fn(),
        removeEventListener: vi.fn(),
      })),
    );

    render(<ScrollBox>Content</ScrollBox>);

    expect(gsap.set).toHaveBeenCalledWith(
      screen.getByTestId("scroll-box-panel"),
      expect.objectContaining({
        scale: 1,
        borderRadius: 18,
      }),
    );
  });

  it("starts at the navbar width on wide screens", () => {
    vi.stubGlobal("innerWidth", 1440);

    render(<ScrollBox>Content</ScrollBox>);

    expect(gsap.set).toHaveBeenCalledWith(
      screen.getByTestId("scroll-box-panel"),
      expect.objectContaining({
        scale: 1180 / (1440 - 32),
      }),
    );
  });
});
