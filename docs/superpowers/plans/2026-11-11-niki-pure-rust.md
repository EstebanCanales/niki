# Niki Pure Rust Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Niki's first usable desktop companion path in native Rust with Iced.

**Architecture:** `niki-rust` contains a pure Rust Iced application. Domain logic for connection status and SSE event parsing lives in dependency-light modules with tests; the Iced shell owns UI state and calls the backend with `reqwest`.

**Tech Stack:** Rust 1.96, Iced, Tokio, Reqwest, Serde.

**Spec:** `docs/superpowers/specs/2026-11-11-niki-pure-rust-design.md`

## Global Constraints

- No Swift, Tauri, JavaScript, HTML or WebView code in `app/niki-rust/`.
- Hermes is the only agent runtime; the desktop client talks only to the Niki backend.
- Do not start backend or frontend services; the user owns them.
- Retain failed user input and never synthesize a local assistant answer.

## Review Focus

- Absent backend must produce a recovery message, not a panic.
- SSE events split across arbitrary byte chunks must still reconstruct assistant text.
- A terminal runtime error must be visible even if HTTP status is 200.
- An empty final stream must not be shown as a successful assistant response.
- The first Rust window must work without authentication.

### Task 1: Create a testable Rust core

**Files:**
- Create: `app/niki-rust/Cargo.toml`
- Create: `app/niki-rust/src/lib.rs`
- Create: `app/niki-rust/src/connection.rs`
- Create: `app/niki-rust/tests/connection.rs`

**Interfaces:**
- Produces: `ConnectionStatus::offline(endpoint)` with a recovery string.

- [x] Write failing tests for offline endpoint copy and recovery command.
- [x] Run `cargo test` and observe the missing module failure.
- [x] Implement the domain type and test helpers.
- [x] Run `cargo test` successfully.

### Task 2: Add robust SSE chat parsing

**Files:**
- Create: `app/niki-rust/src/stream.rs`
- Create: `app/niki-rust/tests/stream.rs`

**Interfaces:**
- Produces: `StreamAssembler::push(&str) -> Vec<StreamEvent>` and `finish() -> Result<String, StreamError>`.

- [x] Write failing tests for partial chunks, content accumulation, explicit error events and empty completion.
- [x] Implement parser and run `cargo test` successfully.

### Task 3: Build the native Iced companion shell

**Files:**
- Create: `app/niki-rust/src/main.rs`
- Modify: `app/niki-rust/src/lib.rs`
- Test: `app/niki-rust/tests/connection.rs`
- Test: `app/niki-rust/tests/stream.rs`

**Interfaces:**
- Consumes: Task 1 connection messages and Task 2 stream state.
- Produces: a no-login Iced desktop window with chat composer, messages, connection status and retry.

- [x] Add failing source-contract coverage that rejects Tauri/Swift imports and requires the Iced application entry point.
- [x] Implement the window, asynchronous backend health check and streamed `/chat/stream` request.
- [x] Run `cargo test` and `cargo build --release` without starting services.

### Task 4: Validate migration boundary

**Files:**
- Modify: `docs/superpowers/specs/2026-11-11-niki-pure-rust-design.md`
- Test: `app/niki-rust/tests/architecture.rs`

- [x] Add a static architecture test forbidding WebView/Tauri/Swift dependencies in the new Rust app.
- [x] Run all Rust tests and release build.
- [x] Record remaining Swift-only features as migration work; do not delete the old project until user-run backend/Hermes E2E succeeds.
