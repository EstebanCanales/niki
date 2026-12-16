# Niki Hermes Companion Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship Niki as a single-window, Hermes-only macOS companion with an intimate chat and voice workspace.

**Architecture:** `NikiAppModel` remains the one app state owner. The app keeps the local backend solely as an invisible SSE/HTTP transport to Hermes; the shell exposes only chat, in-window voice/camera and private settings. Legacy operator/provider surfaces are deleted from the desktop target and no longer load during bootstrap.

**Tech Stack:** SwiftUI, AppKit, AVFoundation, local WhisperKit/TTSKit, `NikiAPIClient` backend wrapper and Hermes SSE.

**Spec:** `docs/superpowers/specs/2026-11-05-niki-hermes-companion-design.md`

## Global Constraints

- Hermes is the only agent runtime presented to the user.
- Do not start backend or frontend services; the user controls those processes.
- Keep voice, camera and identity entirely inside the Niki app window.
- Do not generate an assistant reply while Hermes/the backend is unavailable.
- Do not copy a fictional character's dialogue, name or exact mannerisms.
- Keep `NikiAppModel` as the single source of truth and honor `accessibilityReduceMotion`.

## Review Focus

- Offline launch must retain the active composer/history and show the exact endpoint plus one retry action.
- Narrow macOS windows must retain a usable composer and the voice/camera controls.
- A running voice call must remain visible and endable after Settings opens and closes.
- A pending Hermes approval must appear inline with its originating conversation rather than create a destination.
- No removed operator surface may reappear from a runtime capability event or persisted dock selection.

---

### Task 1: Reduce navigation to the companion roles

**Files:**
- Modify: `app/Niki/Sources/Desktop/Models/DockItem.swift`
- Modify: `app/Niki/Sources/Desktop/Core/NikiFeatureRegistry.swift`
- Modify: `app/Niki/Sources/Desktop/Core/NikiAppModel.swift`
- Modify: `app/Niki/Sources/Desktop/Components/NikiDockView.swift`
- Modify: `app/Niki/Sources/Desktop/Components/NikiSidebarPanels.swift`
- Test: `app/Niki/Tests/companion-navigation/correr.sh`

**Interfaces:**
- Produces: `DockItem` cases `.chat`, `.call`, `.verme`, `.settings` only.
- Produces: `NikiAppModel.availableDockItems` in the order chat, voice, camera, settings.
- Consumes: existing `toggleSttLab()`, `startVideollamada()`, `endCall()` and settings panel.

- [ ] **Step 1: Write the failing navigation test**

Create `Tests/companion-navigation/main.swift` that asserts `DockItem.allCases.map(\.rawValue)` equals `["chat", "call", "verme", "settings"]` and that `DockItem.title` names those four roles.

- [ ] **Step 2: Run the navigation test to verify it fails**

Run: `bash app/Niki/Tests/companion-navigation/correr.sh`

Expected: FAIL because the legacy destinations remain.

- [ ] **Step 3: Reduce `DockItem` and its consumers**

Remove provider, MCP, terminal, operator, discovery, remote-session, diagnostics, console, standalone mic and STT-lab destination cases. Simplify `availableDockItems`, `NikiDockView` separators/handlers and `NikiSidebarPanels` so only Settings opens a secondary panel.

- [ ] **Step 4: Run the navigation test to verify it passes**

Run: `bash app/Niki/Tests/companion-navigation/correr.sh`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add app/Niki/Sources/Desktop/Models/DockItem.swift app/Niki/Sources/Desktop/Core/NikiFeatureRegistry.swift app/Niki/Sources/Desktop/Core/NikiAppModel.swift app/Niki/Sources/Desktop/Components/NikiDockView.swift app/Niki/Sources/Desktop/Components/NikiSidebarPanels.swift app/Niki/Tests/companion-navigation
git commit -m "refactor: reduce Niki to companion navigation"
```

### Task 2: Remove external runtime workspaces from the app target

**Files:**
- Modify: `app/Niki/Sources/Desktop/Core/NikiAppModel.swift`
- Modify: `app/Niki/Sources/Desktop/Core/NikiAPIClient.swift`
- Modify: `app/Niki/Sources/Desktop/Core/NikiModels.swift`
- Delete: `app/Niki/Sources/Desktop/Components/NikiProviderPanel.swift`
- Delete: `app/Niki/Sources/Desktop/Components/NikiComputerPanel.swift`
- Delete: `app/Niki/Sources/Desktop/Components/NikiMcpPanel.swift`
- Delete: `app/Niki/Sources/Desktop/Components/NikiDiscoverPanel.swift`
- Delete: obsolete operator/session/surface component files once no source references them
- Test: `app/Niki/Tests/companion-shell/correr.sh`

**Interfaces:**
- Consumes: Task 1's reduced `DockItem`.
- Produces: `loadShellData()` that requests only Hermes connection/config, identity/speaker state and runtime events.
- Produces: no desktop source reference to provider login, provider selection, MCP management, computer operator, remote profiles/sessions, discover, terminal, diagnostic or console UI.

- [ ] **Step 1: Write the failing app-surface test**

Create `Tests/companion-shell/correr.sh` that fails if active desktop source imports or names `NikiProviderPanel`, `NikiComputerPanel`, `NikiMcpPanel`, `NikiDiscoverPanel`, `NikiTerminalPanel`, `NikiConsolePanel`, `NikiSurfacePanel`, or provider/MCP/operator/remote-session dock cases.

- [ ] **Step 2: Run the app-surface test to verify it fails**

Run: `bash app/Niki/Tests/companion-shell/correr.sh`

Expected: FAIL listing legacy surface references.

- [ ] **Step 3: Delete unreachable surfaces and their app-facing state**

Remove the components and the corresponding `NikiAppModel` published state/actions/load calls. Keep only `healthz`, runtime status/config, chat/SSE, settings, local voice and identity APIs in app-facing client/model code. Remove stale Xcode project references with XcodeGen regeneration.

- [ ] **Step 4: Run the app-surface test to verify it passes**

Run: `bash app/Niki/Tests/companion-shell/correr.sh`

Expected: PASS with no legacy surfaces found.

- [ ] **Step 5: Commit**

```bash
git add -A app/Niki/Sources/Desktop app/Niki/Tests/companion-shell app/Niki/project.yml app/Niki/Niki.xcodeproj
git commit -m "refactor: remove external runtime workspaces"
```

### Task 3: Build the unified companion workspace

**Files:**
- Modify: `app/Niki/Sources/Desktop/Shell/NikiShellView.swift`
- Modify: `app/Niki/Sources/Desktop/Components/NikiChatSidebar.swift`
- Modify: `app/Niki/Sources/Desktop/Components/NikiDockView.swift`
- Modify: `app/Niki/Sources/Desktop/Components/NikiSidebarPanels.swift`
- Test: `app/Niki/Tests/connection/correr.sh`

**Interfaces:**
- Consumes: Task 1's four dock roles and Task 2's Hermes-focused model.
- Produces: one screen containing presence bar, connection state, chat, inline composer and compact companion controls.

- [ ] **Step 1: Extend the connection presentation test with a workspace-safe offline assertion**

In `Tests/connection/main.swift`, assert an offline presentation has a non-empty endpoint detail and a non-empty retry action while retaining the existing title/detail behavior.

- [ ] **Step 2: Run the connection test to verify the new assertion fails before implementation if necessary**

Run: `bash app/Niki/Tests/connection/correr.sh`

Expected: FAIL only if the current presentation cannot satisfy the added workspace contract.

- [ ] **Step 3: Recompose `NikiShellView` and chat chrome**

Make the chat the permanent central view. Use a narrow presence bar, in-place connection card, and one bottom composer. Keep the live orb as the sole animated signal, use graphite plus desaturated blue, and make Dock controls compact. Settings must overlay/dismiss without replacing the chat state; voice/camera must operate on the active chat.

- [ ] **Step 4: Run connection tests and build the desktop target**

Run: `bash app/Niki/Tests/connection/correr.sh && cd app/Niki && xcodebuild -project Niki.xcodeproj -scheme Niki -configuration Debug CODE_SIGNING_ALLOWED=NO build -quiet`

Expected: connection checks PASS and build succeeds.

- [ ] **Step 5: Commit**

```bash
git add app/Niki/Sources/Desktop/Shell/NikiShellView.swift app/Niki/Sources/Desktop/Components/NikiChatSidebar.swift app/Niki/Sources/Desktop/Components/NikiDockView.swift app/Niki/Sources/Desktop/Components/NikiSidebarPanels.swift app/Niki/Tests/connection
git commit -m "feat: build unified Niki companion workspace"
```

### Task 4: Give Niki an original, grounded companion voice

**Files:**
- Modify: `app/Niki/Sources/Desktop/Core/NikiModels.swift`
- Modify: `app/Niki/Sources/Desktop/Core/NikiAppModel.swift`
- Test: `app/Niki/Tests/persona/correr.sh`

**Interfaces:**
- Produces: default `NikiPersonaProfile` rules that say concise, grounded, transparent about uncertainty, Spanish-first, and action-oriented.
- Consumes: the existing persona save/load and `buildHermesMessages(for:overridingLatestUserWith:)` path.

- [ ] **Step 1: Write the failing persona test**

Create `Tests/persona/main.swift` asserting the default persona operational rules include `incertidumbre`, response style includes `español`, and forbidden behaviors include `no inventes` or equivalent exact product rule.

- [ ] **Step 2: Run the persona test to verify it fails**

Run: `bash app/Niki/Tests/persona/correr.sh`

Expected: FAIL because the old generic profile lacks the companion rules.

- [ ] **Step 3: Set the companion defaults without fictional imitation**

Update the default persona strings and any greeting copy consumed by the empty conversation. Do not add a copyrighted character name, quotes or imitation instruction.

- [ ] **Step 4: Run persona test to verify it passes**

Run: `bash app/Niki/Tests/persona/correr.sh`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add app/Niki/Sources/Desktop/Core/NikiModels.swift app/Niki/Sources/Desktop/Core/NikiAppModel.swift app/Niki/Tests/persona
git commit -m "feat: give Niki a grounded companion voice"
```

### Task 5: Verify the app-only Hermes loop

**Files:**
- Test: `app/Niki/Tests/connection/correr.sh`
- Test: `app/Niki/Tests/companion-navigation/correr.sh`
- Test: `app/Niki/Tests/companion-shell/correr.sh`
- Test: `app/Niki/Tests/persona/correr.sh`
- Test: existing voice/audio/turn scripts

- [ ] **Step 1: Run all local behavior scripts**

Run: `for t in app/Niki/Tests/{connection,companion-navigation,companion-shell,persona,voice-runtime,audio,turnos,microfono}/correr.sh; do bash "$t"; done`

Expected: all checks PASS without starting a service.

- [ ] **Step 2: Check product-removal invariants**

Run: `! rg -n -i 'notch' app/Niki/Sources app/Niki/Configuration app/Niki/Tests app/Niki/pruebas-camara`

Expected: no matches.

- [ ] **Step 3: Build the native app**

Run: `cd app/Niki && xcodebuild -project Niki.xcodeproj -scheme Niki -configuration Debug CODE_SIGNING_ALLOWED=NO build -quiet`

Expected: build succeeds without backend/frontend services.

- [ ] **Step 4: User-run runtime validation**

With the user-run backend/Hermes available: open Niki, retry the endpoint, send a text turn, verify SSE content arrives, start/stop voice, and confirm Settings returns to the same chat.

- [ ] **Step 5: Commit verification-only changes if any**

```bash
git add app/Niki/Tests docs/superpowers
git commit -m "test: verify Hermes companion loop"
```

## Self-review

- The plan maps every acceptance criterion to a task: product removal (1–2), one workspace (3), voice/persona (3–4), offline and runtime validation (3–5).
- Task interfaces are ordered: navigation first, state/surface removal second, UI composition third, persona fourth, end-to-end validation last.
- The old backend remains deliberately untouched as transport; no task requires running it.
- Each review-focus failure mode has an owning task and a direct check or native build gate.
