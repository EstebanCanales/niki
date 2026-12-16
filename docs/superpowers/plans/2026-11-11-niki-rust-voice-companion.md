# Niki Rust Voice Companion Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a trustworthy native Rust companion state and manual voice diagnostics to the Niki desktop shell.

**Architecture:** Extract companion-state and TTS-response validation into pure Rust library modules so behavior is testable without a backend. The Iced shell consumes those modules to render persistent presence and dispatch health, TTS, and chat test requests. STT is a transparent unavailable diagnostic until native capture is implemented.

**Tech Stack:** Rust 2024, Iced 0.13, reqwest, serde_json.

**Spec:** `docs/superpowers/specs/2026-11-11-niki-rust-voice-companion-design.md`

## Global Constraints

- Keep the native Iced implementation; do not add Tauri, WebView, Swift, or browser audio APIs.
- Do not start, stop, or alter the backend/frontend processes.
- Do not modify `delete/Niki-swift-legacy`.
- Write and observe a failing test before each production behavior.
- Preserve existing chat stream and clipboard behavior.

## Review Focus

- A malformed TTS payload must become a visible diagnostic rather than panic or report success.
- `{ ok: false }` from TTS must preserve the backend error text for copying.
- Empty but valid base64 audio must fail rather than claim voice is ready.
- Buttons must be disabled while their request is pending and explain unavailable STT.
- A failed voice test must not alter a successful chat transcript.

---

### Task 1: Voice protocol and companion state library

**Files:**
- Create: `app/niki-rust/src/voice.rs`
- Modify: `app/niki-rust/src/lib.rs`
- Create: `app/niki-rust/tests/voice.rs`

**Interfaces:**
- Produces: `CompanionState`, `parse_tts_response(payload: &str) -> Result<VoiceAudio, String>`, `voice_lab_hint(state: CompanionState) -> &'static str`.
- Consumes: JSON returned by `POST /voice/synthesize`.

- [x] **Step 1: Write failing voice-parser and state tests**

Test successful nonempty base64 audio, backend-declared failure, malformed JSON, empty audio, and state hints.

- [x] **Step 2: Run the voice test to verify it fails**

Run: `cargo test --test voice`

Expected: FAIL because module `voice` and its public interfaces do not exist.

- [x] **Step 3: Implement the pure voice module**

Add strict JSON and base64 validation with the interfaces above. Add the minimum `base64` dependency.

- [x] **Step 4: Run voice tests to verify they pass**

Run: `cargo test --test voice`

Expected: PASS.

### Task 2: HTTP voice diagnostic operations

**Files:**
- Modify: `app/niki-rust/src/main.rs`
- Modify: `app/niki-rust/tests/architecture.rs`

**Interfaces:**
- Consumes: `parse_tts_response`, `CompanionState` from Task 1.
- Produces: asynchronous `test_tts(backend: String) -> Result<VoiceAudio, String>` and a state-safe Iced message flow.

- [x] **Step 1: Write failing architecture assertions**

Require `Test voice`, `Test listen`, `Test companion`, `CompanionState`, and `voice/synthesize` in the shell source.

- [x] **Step 2: Run the architecture test to verify it fails**

Run: `cargo test --test architecture`

Expected: FAIL because the testing controls and voice protocol request are absent.

- [x] **Step 3: Implement request messages and diagnostic operations**

Wire health retry, a TTS request with the spec’s Spanish payload, a transparent STT placeholder, and a compact chat diagnostic. Store results as normal visible diagnostics; do not add audio playback yet.

- [x] **Step 4: Run architecture and library tests**

Run: `cargo test --test architecture --test voice`

Expected: PASS.

### Task 3: Persistent companion and voice-lab UI

**Files:**
- Modify: `app/niki-rust/src/main.rs`
- Modify: `app/niki-rust/tests/architecture.rs`

**Interfaces:**
- Consumes: `CompanionState` and all Task 2 messages.
- Produces: a top-level companion status block and a readable `Voice lab` control strip.

- [x] **Step 1: Write failing source-level UI contract assertions**

Require all five state labels and `Voice lab` in the app source.

- [x] **Step 2: Run the architecture test to verify it fails**

Run: `cargo test --test architecture`

Expected: FAIL because state labels and the voice-lab section are absent.

- [x] **Step 3: Implement the focused Iced layout**

Render persistent state before chat, group the diagnostic controls, use state-specific labels, and keep failures copyable. Maintain the existing composer and transcript behavior.

- [x] **Step 4: Run full Rust validation**

Run: `cargo test && cargo build --release`

Expected: all tests pass and the release binary builds.
