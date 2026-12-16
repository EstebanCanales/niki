# Niki Pure Rust Desktop Design

## Intent

Replace the SwiftUI desktop client with a macOS-native Niki application implemented entirely in Rust. Niki remains a personal companion and sends all reasoning work to the existing local backend and Hermes runtime.

## Decisions

- UI: Iced, a native Rust GUI framework. No Tauri, WebView, HTML, JavaScript, Swift or Objective-C application code.
- Networking: `reqwest` for HTTP and SSE parsing; the Rust client connects only to the Niki backend at `http://127.0.0.1:8000` by default.
- Runtime: Hermes stays behind the backend. A model/provider failure must be rendered as a clear runtime error, never as a fabricated answer.
- State: Rust structs own chat history, connection state, local settings and active stream cancellation.
- Migration: Build under `app/niki-rust/` alongside the existing Swift project. Do not delete Swift until the Rust app covers the accepted companion path.

## First usable companion path

1. Open a single native window without authentication.
2. Show backend/Hermes availability and an exact recovery command when localhost is unavailable.
3. Send text to `/chat/stream`, decode SSE `data:` chunks, and render partial and final assistant messages.
4. Preserve the active local conversation; let the user retry a failed turn.

## Later phases

- Native microphone capture/STT and Qwen3 TTS bridge.
- Incremental SSE rendering and cancellation for long Hermes replies. The initial shell parses complete SSE payloads correctly and surfaces terminal errors; live token-by-token rendering belongs to the next transport slice.
- Camera and identity panels.
- Local settings persistence and backend endpoint configuration.
- Delete the Swift desktop client only after a user-run backend/Hermes E2E pass, voice parity, and accessibility review.

## Non-goals

- No replacement LLM provider embedded in the desktop app.
- No local fake answers when Hermes or credentials fail.
- No web frontend embedded through Tauri or another WebView.

## Acceptance criteria

- `cargo test` passes for connection and SSE parsing logic.
- `cargo build --release` produces a macOS executable without Swift/Tauri/JavaScript dependencies.
- When `127.0.0.1:8000` is absent, Niki states the exact endpoint and `cd app/backend && npm run dev`.
- When Hermes emits a terminal failure or no content, Niki preserves the user turn and exposes the runtime error.
