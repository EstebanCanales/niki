# Niki Rust Voice Companion Design

## Goal

Turn the native Rust Niki shell into the first dependable layer of a persistent personal companion: visibly present, able to test the complete voice path, and never pretending that unavailable voice services work.

## Product behavior

- Niki is always visually present at the top of the desktop window with one explicit state: `Ready`, `Listening`, `Thinking`, `Speaking`, or `Needs attention`.
- The first release does **not** continuously record. The microphone remains off unless the user presses a test control. This avoids an accidental always-listening implementation while preserving the Capri/Jarvis feeling through presence and state feedback.
- A compact, explicitly temporary `Voice lab` section exposes four manual diagnostics:
  - `Test connection` checks the existing backend health endpoint.
  - `Test voice` calls `POST /voice/synthesize` with a short Spanish line and reports whether Qwen3 returned playable audio.
  - `Test listen` records no audio yet; it reports that microphone capture is the next native integration instead of faking a result.
  - `Test companion` runs the normal chat request with a compact prompt, then marks the state as speaking-ready when a response arrives.
- Every failed diagnostic is copyable and has direct, human-readable recovery text. No error is shown as a successful assistant message.

## Backend protocol

- Health: `GET /healthz`.
- Chat: `POST /chat/stream`, returning Server-Sent Events already parsed by `StreamAssembler`.
- TTS: `POST /voice/synthesize` JSON body `{ text, language: "es-ES", voice: "serena" }`.
- TTS success requires `{ ok: true, audio: <base64>, format?: string, mime?: string }` and a nonempty decoded audio payload.
- STT remains intentionally deferred until native audio capture is added. The existing backend endpoint accepts a multipart WAV field named `audio`.

## Native UI

- Keep the Iced desktop app: no Tauri, WebView, Swift, or browser audio APIs.
- Visual direction: dark near-black foundation, restrained blue state accent, one-column hierarchy, no dashboard chrome. The companion state must be readable before the chat transcript.
- The voice lab is a narrow control strip with state-aware labels. It is engineering UI, not the eventual primary experience.
- Disabled actions remain explained; buttons must never silently do nothing.

## Constraints

- Do not start, stop, or modify runtime behavior of the backend or frontend processes.
- Do not restore or modify `delete/Niki-swift-legacy`.
- Tests must be written and observed failing before each production behavior is added.
- The Rust crate must continue to build and test on macOS without a browser runtime.

## Acceptance criteria

1. The Rust UI exposes the five companion states and a readable current state label.
2. It contains buttons for connection, TTS, STT placeholder, and companion chat diagnostics.
3. A TTS response is accepted only when `ok` is true and base64 audio decodes to nonempty bytes.
4. Bad TTS JSON, `{ ok: false }`, and empty audio produce copyable errors.
5. Existing chat and copy-message behavior remains intact.
6. `cargo test` and `cargo build --release` pass.
