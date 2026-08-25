# Niki Landing Scroll Transition Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Rebuild the landing transition so the hero scrolls away first, then a separate dark panel expands naturally without overlap or excessive margins.

**Architecture:** Keep the hero and animated panel as independent document-flow sections. `LandingPage` owns section order and static content; `ScrollBox` owns only its local sticky stage and GSAP progress, calculated after the section reaches the viewport.

**Tech Stack:** Next.js 16, React 19, TypeScript, Tailwind CSS 4, GSAP 3, Vitest, Testing Library.

## Global Constraints

- Do not run the frontend or backend development servers.
- Do not use negative margins between the hero and scroll section.
- The hero must scroll away normally before panel expansion begins.
- Final panel margins are `12px` on mobile and `16px` on desktop.
- Preserve rounded corners throughout the animation.
- Respect `prefers-reduced-motion`.

---

### Task 1: Define the ScrollBox layout contract

**Files:**
- Create: `niki-web/src/components/ScrollBox.test.tsx`
- Modify: `niki-web/src/components/ScrollBox.tsx`

**Interfaces:**
- Consumes: `children?: ReactNode`
- Produces: `ScrollBox`, a section with `data-testid="scroll-box-section"`, `data-testid="scroll-box-stage"`, and `data-testid="scroll-box-panel"`.

- [x] **Step 1: Write the failing structural test**

```tsx
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import ScrollBox from "./ScrollBox";

vi.mock("gsap", () => ({
  default: { set: vi.fn(), quickTo: vi.fn(() => vi.fn()), killTweensOf: vi.fn() },
}));

afterEach(cleanup);

describe("ScrollBox", () => {
  it("keeps the sticky stage inside its own document-flow section", () => {
    render(<ScrollBox>Content</ScrollBox>);
    expect(screen.getByTestId("scroll-box-section")).toHaveClass("h-[150svh]");
    expect(screen.getByTestId("scroll-box-stage")).toHaveClass("sticky", "top-0", "h-svh");
    expect(screen.getByTestId("scroll-box-panel")).toHaveClass("inset-3", "sm:inset-4");
  });
});
```

- [x] **Step 2: Run the test and verify failure**

Run: `cd niki-web && npm test -- src/components/ScrollBox.test.tsx`

Expected: FAIL because the test IDs and new layout classes are absent.

- [x] **Step 3: Rebuild the component structure**

Replace percentage-based absolute sizing with a full sticky stage and an inset panel:

```tsx
<section ref={sectionRef} data-testid="scroll-box-section" className="relative h-[150svh] w-full bg-white">
  <div data-testid="scroll-box-stage" className="sticky top-0 h-svh w-full overflow-hidden bg-white">
    <div ref={panelRef} data-testid="scroll-box-panel" className="absolute inset-3 overflow-hidden rounded-[28px] sm:inset-4">
      {children}
    </div>
  </div>
</section>
```

Use transforms (`scale`) rather than animated width and height so layout remains stable.

- [x] **Step 4: Run the structural test**

Run: `cd niki-web && npm test -- src/components/ScrollBox.test.tsx`

Expected: PASS.

### Task 2: Implement stable GSAP scroll progress

**Files:**
- Modify: `niki-web/src/components/ScrollBox.tsx`
- Modify: `niki-web/src/components/ScrollBox.test.tsx`

**Interfaces:**
- Consumes: section viewport position, `prefers-reduced-motion`.
- Produces: transform scale from `0.82` to `1`, radius from `28px` to `18px`, and content opacity from `0.72` to `1`.

- [x] **Step 1: Add a reduced-motion test**

```tsx
it("shows the final panel state when reduced motion is enabled", () => {
  vi.stubGlobal("matchMedia", vi.fn(() => ({
    matches: true,
    addEventListener: vi.fn(),
    removeEventListener: vi.fn(),
  })));
  render(<ScrollBox>Content</ScrollBox>);
  expect(gsap.set).toHaveBeenCalledWith(
    screen.getByTestId("scroll-box-panel"),
    expect.objectContaining({ scale: 1, borderRadius: 18 }),
  );
});
```

- [x] **Step 2: Run the test and verify failure**

Run: `cd niki-web && npm test -- src/components/ScrollBox.test.tsx`

Expected: FAIL because reduced-motion handling is absent.

- [x] **Step 3: Implement direct progress mapping**

Calculate progress only after the section top reaches the viewport top:

```ts
const scrollRange = Math.max(1, section.offsetHeight - window.innerHeight);
const progress = Math.max(0, Math.min(1, -section.getBoundingClientRect().top / scrollRange));
```

Use `gsap.quickTo` setters for `scale`, `borderRadius`, and content opacity. Set `transformOrigin: "center center"`. For reduced motion, set final values once and skip scroll listeners.

- [x] **Step 4: Run component tests**

Run: `cd niki-web && npm test -- src/components/ScrollBox.test.tsx`

Expected: PASS.

### Task 3: Rebuild the page transition without overlap

**Files:**
- Modify: `niki-web/src/app/page.tsx`

**Interfaces:**
- Consumes: `ScrollBox` from Task 1.
- Produces: hero, transition spacer, and scroll panel in normal document order.

- [x] **Step 1: Remove overlap sources**

Delete `translate-y-10`, the wrapper using `-mt-[22vh] sm:-mt-[26vh]`, and any cross-section z-index positioning.

- [x] **Step 2: Normalize hero geometry**

Use `min-h-svh` on the hero and its content container. Keep the LineWaves and gradients absolutely contained inside the hero.

- [x] **Step 3: Add the normal-flow transition**

Render the panel after a small white spacer:

```tsx
<div aria-hidden="true" className="h-16 bg-white sm:h-20" />
<ScrollBox>...</ScrollBox>
```

The `ScrollBox` must not have a negative-margin wrapper.

- [x] **Step 4: Confirm source-level invariants**

Run: `cd niki-web && rg -n "-mt-|translate-y-10" src/app/page.tsx src/components/ScrollBox.tsx`

Expected: no matches.

### Task 4: Validate the rebuilt landing

**Files:**
- Verify: `niki-web/src/app/page.tsx`
- Verify: `niki-web/src/components/ScrollBox.tsx`
- Verify: `niki-web/src/components/ScrollBox.test.tsx`

**Interfaces:**
- Consumes: completed Tasks 1-3.
- Produces: validated frontend changes.

- [x] **Step 1: Run focused tests**

Run: `cd niki-web && npm test -- src/components/ScrollBox.test.tsx`

Expected: PASS.

- [x] **Step 2: Run type checking**

Run: `cd niki-web && npm run typecheck`

Expected: exits successfully with no TypeScript errors.

- [x] **Step 3: Run the production build**

Run: `cd niki-web && npm run build`

Expected: Next.js webpack build exits successfully.

- [x] **Step 4: Review the final diff**

Run: `git diff --check && git diff -- niki-web/src/app/page.tsx niki-web/src/components/ScrollBox.tsx niki-web/src/components/ScrollBox.test.tsx`

Expected: no whitespace errors; diff contains no negative-margin overlap workaround.
