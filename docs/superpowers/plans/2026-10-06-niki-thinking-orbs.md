# Niki Thinking Orbs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace every custom Niki orb with the Thinking Orbs visual system and connect all nine animations to distinct, truthful agent functions.

**Architecture:** Keep the existing operational `agent.state` contract for compatibility and add a separate nine-value `orbState` to runtime patches. The macOS app renders the existing native geometry port with a one-to-one state mapping; the web uses the official `thinking-orbs@0.3.1` React package directly.

**Tech Stack:** Swift 5.10, SwiftUI Canvas/TimelineView, NestJS 11, TypeScript 6, SSE, Next.js 16, React 19, Vitest, `thinking-orbs@0.3.1`.

**Spec:** `docs/superpowers/specs/2026-10-06-niki-thinking-orbs-design.md`

## Global Constraints

- Do not run the frontend or backend servers.
- Work on the current branch `agente/hermes-interno` and preserve unrelated untracked files.
- Use all nine official state names exactly: `working`, `searching`, `solving`, `listening`, `connecting`, `weaving`, `composing`, `breathing`, `shaping`.
- Preserve the existing `agent.state` field; add `agent.orbState` rather than replacing it.
- Errors and warnings must not impersonate an orb action.
- Web uses exact dependency version `thinking-orbs@0.3.1`.
- The animated orb remains the only dominant motion element on each surface.

## Review Focus

- Unknown or missing `orbState` from an older backend must fall back without breaking SSE decoding.
- A runtime error must preserve the last meaningful orb phase while exposing error text/status.
- Event types such as `tool.search.started` and `tool.memory.completed` must choose `searching`/`weaving` before generic `working`/`shaping` rules.
- Reduced-motion users must receive a static orb and the same textual state label.
- Small 20 px and regular 64 px renderers must stay non-empty for every geometry.

---

### Task 1: Establish the native nine-state contract and geometry parity

**Files:**
- Create: `app/Niki/Sources/Desktop/Core/NikiOrbState.swift`
- Create: `app/Niki/Tests/orbs/main.swift`
- Create: `app/Niki/Tests/orbs/correr.sh`
- Modify: `app/Niki/Sources/Desktop/Components/NikiOrbView.swift`
- Modify: `app/Niki/Sources/Desktop/Components/NikiOrbGeometry.swift`

**Interfaces:**
- Produces: `NikiThinkingOrbState`, `NikiThinkingOrbState.compatibilityState(for:)`, `NikiThinkingOrbState.runtimeEventState(for:)`, and the one-to-one `NikiOrbConfig.kind(for:)` mapping.
- Consumes: Existing `NikiAgentVisualState` and `NikiOrbBuilder` geometry functions.

- [ ] **Step 1: Write the failing native contract test**

Create `app/Niki/Tests/orbs/main.swift` with checks for the exact nine case order, non-empty labels/functions, compatibility mapping, runtime event precedence, unique geometry mapping, and non-empty frames at sizes 20 and 64.

```swift
let expected = ["working", "searching", "solving", "listening", "connecting", "weaving", "composing", "breathing", "shaping"]
check(NikiThinkingOrbState.allCases.map(\.rawValue) == expected, "nine official states")
check(Set(NikiThinkingOrbState.allCases.map { NikiOrbConfig.kind(for: $0).rawValue }).count == 9, "unique geometry per state")
check(NikiThinkingOrbState.runtimeEventState(for: "tool.search.started") == .searching, "search beats generic tool")
check(NikiThinkingOrbState.runtimeEventState(for: "tool.memory.completed") == .weaving, "memory beats completed")
for state in NikiThinkingOrbState.allCases {
    for size: CGFloat in [20, 64] {
        let kind = NikiOrbConfig.kind(for: state)
        let (options, _) = NikiOrbConfig.options(for: kind, size: size)
        let frame = NikiOrbBuilder.build(kind: kind, size: size, time: 0.72, opts: options)
        check(!frame.dots.isEmpty || !frame.lines.isEmpty, "\(state.rawValue) renders at \(Int(size))")
    }
}
```

Create `correr.sh` to compile only the pure state/geometry sources and execute `/tmp/niki-orbs`.

- [ ] **Step 2: Run the test and verify RED**

Run: `./app/Niki/Tests/orbs/correr.sh`

Expected: FAIL because `NikiOrbState.swift` and the semantic APIs do not exist and the current mapping yields only two geometry kinds.

- [ ] **Step 3: Implement the core enum and one-to-one geometry mapping**

Move `NikiThinkingOrbState` out of the View file. Add Spanish `label`, concise `functionDescription`, compatibility mapping that returns `nil` for warning/error, and keyword-first runtime event classification. Replace `NikiOrbConfig.kind(for:)` with the exact nine-way mapping from the spec.

- [ ] **Step 4: Run the native test and verify GREEN**

Run: `./app/Niki/Tests/orbs/correr.sh`

Expected: `TODO OK`, with every state rendering at both sizes.

- [ ] **Step 5: Commit Task 1**

```bash
git add app/Niki/Sources/Desktop/Core/NikiOrbState.swift app/Niki/Sources/Desktop/Components/NikiOrbView.swift app/Niki/Sources/Desktop/Components/NikiOrbGeometry.swift app/Niki/Tests/orbs
git commit -m "feat: restore all native thinking orb states"
```

### Task 2: Carry real orb phases from runtime to shell and notch

**Files:**
- Modify: `app/backend/src/modules/runtime/runtime-events.ts`
- Modify: `app/backend/src/modules/runtime/runtime-events.test.ts`
- Modify: `app/backend/src/modules/runtime/runtime.service.ts`
- Modify: `app/Niki/Sources/Desktop/Core/NikiModels.swift`
- Modify: `app/Niki/Sources/Desktop/Core/NikiAppModel.swift`
- Modify: `app/Niki/Sources/Desktop/Shell/NikiShellView.swift`
- Modify: `app/Niki/Sources/Notch/NikiNotchContentView.swift`

**Interfaces:**
- Consumes: `NikiThinkingOrbState` and its fallback/event classifiers from Task 1.
- Produces: `RuntimeOrbState`, `orbStateForConnection`, `orbStateForRuntimeEvent`, optional SSE `agent.orbState`, and `NikiAppModel.orbState`.

- [ ] **Step 1: Write failing backend routing tests**

Add assertions to `runtime-events.test.ts`:

```ts
assert.equal(orbStateForConnection("ready"), "breathing");
assert.equal(orbStateForConnection("connecting"), "connecting");
assert.equal(orbStateForRuntimeEvent("tool.search.started"), "searching");
assert.equal(orbStateForRuntimeEvent("tool.memory.completed"), "weaving");
assert.equal(orbStateForRuntimeEvent("tool.started"), "working");
assert.equal(orbStateForRuntimeEvent("response.delta"), "composing");
assert.equal(orbStateForRuntimeEvent("run.completed"), "shaping");
assert.equal(orbStateForRuntimeEvent("run.failed"), null);
```

Also assert the initial ready patch contains `orbState: "breathing"` and a disconnected patch contains `orbState: "connecting"`.

- [ ] **Step 2: Run the backend test and verify RED**

Run from `app/backend`: `node --import tsx --test src/modules/runtime/runtime-events.test.ts`

Expected: FAIL because the orb state helpers and patch field do not exist.

- [ ] **Step 3: Implement the backend orb phase channel**

Define the exact nine-value `RuntimeOrbState` union and optional `orbState` on `RuntimePatch.agent`. Implement the two pure routing functions with this precedence: error → no phase, search/retrieval → searching, memory/context/merge → weaving, tool/action → working, response/delta → composing, completed/finished → shaping, queued/started → solving.

Populate `orbState` in initial/broadcast connection patches, chat start, runtime event patches, streamed text, successful completion, and fast voice path. Do not set it in error patches.

- [ ] **Step 4: Run backend test and typecheck**

Run from `app/backend`: `node --import tsx --test src/modules/runtime/runtime-events.test.ts && npm run typecheck`

Expected: all tests pass and TypeScript exits 0.

- [ ] **Step 5: Add the app model phase and consume SSE**

Add `orbState` to `NikiRuntimeAgentPatch` and publish `NikiAppModel.orbState = .breathing`. The `agentState` observer applies compatibility state only when one exists. An explicit SSE `orbState` then overrides the fallback. Voice capture sets `listening`; context refresh sets `weaving`; runtime connection checks set `connecting`.

Update the shell and notch to render `appModel.orbState`. Derive notch mission copy from the semantic label unless error/voice-specific copy takes priority.

- [ ] **Step 6: Verify native routing and build**

Run: `./app/Niki/Tests/orbs/correr.sh`

Run from `app/Niki`: `xcodebuild -project Niki.xcodeproj -scheme Niki -configuration Debug -derivedDataPath /tmp/niki-thinking-orbs-derived CODE_SIGNING_ALLOWED=NO build`

Expected: native tests print `TODO OK`; Xcode build ends with `BUILD SUCCEEDED`.

- [ ] **Step 7: Commit Task 2**

```bash
git add app/backend/src/modules/runtime/runtime-events.ts app/backend/src/modules/runtime/runtime-events.test.ts app/backend/src/modules/runtime/runtime.service.ts app/Niki/Sources/Desktop/Core/NikiModels.swift app/Niki/Sources/Desktop/Core/NikiAppModel.swift app/Niki/Sources/Desktop/Shell/NikiShellView.swift app/Niki/Sources/Notch/NikiNotchContentView.swift
git commit -m "feat: connect orb phases to runtime events"
```

### Task 3: Replace the web canvas with the official package

**Files:**
- Modify: `niki-web/package.json`
- Modify: `niki-web/package-lock.json`
- Replace: `niki-web/src/components/landing/niki-orb.tsx`
- Create: `niki-web/src/components/landing/niki-orb.test.tsx`
- Modify: `niki-web/src/components/landing/product-demo.tsx`
- Modify: `niki-web/src/components/landing/product-demo.test.tsx`
- Modify: `niki-web/src/app/page.tsx`
- Modify: `niki-web/src/app/page.test.tsx`

**Interfaces:**
- Consumes: `ThinkingOrb`, `OrbState`, and `OrbSize` from `thinking-orbs@0.3.1`.
- Produces: `NikiOrb`, `NikiOrbState`, and `NIKI_ORB_STATES` metadata used by the demo and landing.

- [ ] **Step 1: Install the exact official dependency**

Run from `niki-web`: `npm install --save-exact thinking-orbs@0.3.1`

Expected: `package.json` and `package-lock.json` contain exact version `0.3.1`; the user-owned untracked `bun.lock` remains untouched.

- [ ] **Step 2: Write failing wrapper and nine-state demo tests**

Mock the package renderer as a canvas and assert that `NikiOrb` forwards `state`, `size`, `theme="dark"`, a Spanish `aria-label`, and no custom animation layers. Update `product-demo.test.tsx` to assert nine buttons and click at least `Buscar`, `Integrar`, and `Finalizar`, checking `data-presence-state` and visible explanatory copy.

- [ ] **Step 3: Run web tests and verify RED**

Run from `niki-web`: `npm test -- src/components/landing/niki-orb.test.tsx src/components/landing/product-demo.test.tsx`

Expected: FAIL because the custom four-state component does not expose the official states or package renderer.

- [ ] **Step 4: Implement the official wrapper and polished demo**

Replace the canvas implementation with a leaf client wrapper:

```tsx
<ThinkingOrb
  aria-label={meta.ariaLabel}
  data-state={state}
  paused={paused}
  size={size}
  speed={speed}
  theme="dark"
/>
```

Expose metadata for all nine states. Render the demo as one 64 px orb, one stable live-copy region, and a responsive 3×3 control grid using Tailwind. Integrate one `weaving` orb into the active landing's dark context card; mock it in `page.test.tsx` so page flow tests remain deterministic.

- [ ] **Step 5: Run web tests and static checks**

Run from `niki-web`: `npm test -- src/components/landing/niki-orb.test.tsx src/components/landing/product-demo.test.tsx src/app/page.test.tsx && npm run typecheck && npm run build`

Expected: tests pass, TypeScript exits 0, and Next build succeeds.

- [ ] **Step 6: Commit Task 3**

```bash
git add niki-web/package.json niki-web/package-lock.json niki-web/src/components/landing/niki-orb.tsx niki-web/src/components/landing/niki-orb.test.tsx niki-web/src/components/landing/product-demo.tsx niki-web/src/components/landing/product-demo.test.tsx niki-web/src/app/page.tsx niki-web/src/app/page.test.tsx
git commit -m "feat: use official thinking orbs on web"
```

### Task 4: Remove alternate orb renderers and verify the complete system

**Files:**
- Modify: `app/Niki/Sources/Notch/NikiNotchShellView.swift`
- Modify: `app/Niki/Sources/Desktop/Components/NikiOrbView.swift`
- Create: `app/Niki/Tests/orbs/no-custom-renderers.sh`

**Interfaces:**
- Consumes: Native `NikiThinkingOrbView` and web `ThinkingOrb` wrapper from prior tasks.
- Produces: A repository invariant that no competing custom orb renderer remains.

- [ ] **Step 1: Write the failing renderer inventory check**

Create `no-custom-renderers.sh` that fails if it finds `NikiOrbHero`, the old `niki-orb__` layers, or a `getContext("2d")` call inside `niki-orb.tsx`; it must also assert all intended native usages point to `NikiThinkingOrbView`/`NikiOrbView`.

- [ ] **Step 2: Run the inventory check and verify RED**

Run: `./app/Niki/Tests/orbs/no-custom-renderers.sh`

Expected: FAIL on `NikiOrbHero` before cleanup.

- [ ] **Step 3: Replace the legacy notch prototype renderer and polish native ink**

Replace both `NikiOrbHero` calls with `NikiThinkingOrbView` using truthful fixed states and remove the custom TimelineView/Canvas implementation. Keep the Thinking Orbs dots monochrome; use `accentHex` only for a subtle external radial halo in the compatibility wrapper.

- [ ] **Step 4: Run complete validation without servers**

Run:

```bash
./app/Niki/Tests/orbs/no-custom-renderers.sh
./app/Niki/Tests/orbs/correr.sh
cd app/backend && node --import tsx --test src/modules/runtime/runtime-events.test.ts && npm run typecheck && npm run build
cd niki-web && npm test && npm run typecheck && npm run build
cd app/Niki && xcodebuild -project Niki.xcodeproj -scheme Niki -configuration Debug -derivedDataPath /tmp/niki-thinking-orbs-derived CODE_SIGNING_ALLOWED=NO build
git diff --check
```

Expected: every command exits 0, all nine states are covered, and no frontend/backend server process is started.

- [ ] **Step 5: Commit Task 4**

```bash
git add app/Niki/Sources/Notch/NikiNotchShellView.swift app/Niki/Sources/Desktop/Components/NikiOrbView.swift app/Niki/Tests/orbs/no-custom-renderers.sh docs/superpowers/specs/2026-10-06-niki-thinking-orbs-design.md docs/superpowers/plans/2026-10-06-niki-thinking-orbs.md
git commit -m "refactor: unify niki orb renderers"
```
