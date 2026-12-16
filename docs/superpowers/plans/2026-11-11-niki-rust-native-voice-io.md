# Niki Rust Native Voice I/O Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Niki's Rust app capture microphone input, transcribe it, chat, and play Qwen3-TTS responses.

**Architecture:** A library audio module owns pure WAV encoding and STT response parsing plus a native cpal capture object. The Iced shell owns push-to-talk lifecycle and backend orchestration; Rodio playback runs in a task after validated Qwen3 audio arrives.

**Tech Stack:** Rust 2024, Iced 0.13, cpal, rodio, reqwest, serde_json.

**Spec:** `docs/superpowers/specs/2026-11-11-niki-rust-native-voice-io-design.md`

## Global Constraints

- Native Rust only; no Swift, browser audio, Tauri, or WebView.
- Explicit push-to-talk only; never start background recording.
- Keep audio in memory only.
- Do not start, stop, or change backend/frontend processes.
- Write and observe failing tests before production behavior.

## Review Focus

- A device with more than one channel must produce mono WAV suitable for STT.
- No default input device must show a recovery message instead of panic.
- A valid but empty transcription must not produce a chat call.
- Playback errors must not remove the displayed assistant answer.
- Starting or stopping twice must remain safe.

---

### Task 1: Native audio library

**Files:**
- Create: `app/niki-rust/src/audio.rs`
- Modify: `app/niki-rust/src/lib.rs`, `app/niki-rust/Cargo.toml`
- Create: `app/niki-rust/tests/audio.rs`

**Interfaces:**
- Produces: `encode_pcm16_wav(samples: &[i16], sample_rate: u32) -> Vec<u8>`, `parse_stt_response(payload: &str) -> Result<String, String>`, `MicrophoneCapture`.

- [x] Write and run failing tests for WAV headers, sample bytes, good/empty/error STT payloads.
- [x] Add pure parser/encoder, then cpal microphone capture and Rodio playback helpers.
- [x] Run `cargo test --test audio` green.

### Task 2: Push-to-talk orchestration

**Files:**
- Modify: `app/niki-rust/src/main.rs`, `app/niki-rust/tests/architecture.rs`

**Interfaces:**
- Consumes: Task 1 audio interfaces and existing `send_chat`, `test_tts`.
- Produces: Start/stop/send speech flow and automatic playback after assistant responses.

- [x] Write and run failing architecture assertions for start/stop, transcription endpoint, and playback.
- [x] Implement native Iced messages, multipart STT request, normal chat continuation, and non-blocking playback task.
- [x] Run `cargo test && cargo fmt --check && cargo build --release` green.
