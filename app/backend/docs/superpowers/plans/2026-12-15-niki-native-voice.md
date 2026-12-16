# Niki Native Voice Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans to implement tasks sequentially. Do not start backend or frontend services; the user runs them separately.

**Goal:** Make Niki a native macOS companion with a real 3D orb, readable live speech, reliable voice turns, and explicitly secured Hermes tools.

**Architecture:** A SwiftUI/AppKit floating panel owns presentation. A single audio engine feeds metering and live transcription; a turn coordinator owns microphone, playback, cancellation and session state. A dedicated authenticated Hermes bridge handles tool requests and approvals; the local Ollama chat remains an explicitly labeled fallback without tools. Each subsystem exposes testable interfaces and reports actual availability.

**Tech Stack:** Swift, SwiftUI, AppKit, Metal/RealityKit, AVFoundation, on-device streaming ASR, NestJS/Hermes, Ollama.

**Spec:** User request in conversation, 2026-12-15: three floating controls, small pink ASCII/dot 3D orb, live transcription, send and mute, interruption, companion personality, Hermes tools, security.

## Global Constraints

- Do not start backend or frontend services; user runs them.
- Keep existing user changes and configurations; never disable authentication or approval for convenience.
- No simulated success; identify offline, permission and provider errors accurately.
- Preserve native accessibility, reduced-motion preference and existing single-instance behavior.
- Spanish speech input by default; do not translate into another language without a chosen target.

## Review Focus

- A user mutes or ends the call while ASR, network or synthesis is still running: discard late results and keep microphone off.
- A voice pause, noisy room or Niki's own speaker must not be treated as a new user turn.
- A tool requests approval, fails, or connection drops: show its real status and never execute or claim success implicitly.
- Speech permission denied or on-device model unavailable: explain recovery; never silently send audio to a remote service.
- Panel moves, displays change, reduced motion is enabled or VoiceOver is active: remain usable and do not occlude the screen.

## Task 1: Reproducible native app and regression harness

**Files:** split `native/niki-swift/Niki.swift` into `App`, `UI`, `Voice`, and `Runtime` under `native/niki-swift/Sources/`; add `native/niki-swift/Package.swift` and `Tests/`.

- [ ] Preserve the existing signed app bundle and build entry point. Add a SwiftPM test target and injectable network/audio interfaces.
- [ ] Verify builds and unit tests without launching services; exercise opening, typing, closing chat and restarting only one instance manually on macOS.
- [ ] Verify errors remain visible when chat is closed and stale responses do not modify an ended session.

## Task 2: Real 3D orb

**Files:** `Sources/UI/Orb3DView.swift`, `Tests/OrbGeometryTests.swift`.

- [ ] Render an actual sphere of pink dot/ASCII sprites with 3D coordinates, perspective, depth and occlusion via Metal or RealityKit. Keep the view transparent within its floating glass control.
- [ ] Rotate in 3 axes; connect visual states to idle, listening, thinking and speaking. Drive audio response from smoothed microphone or playback levels, not fabricated movement.
- [ ] Test point radius and projection numerically; manually verify depth and rotation from different angles, reduced motion and low resource usage.

## Task 3: One audio pipeline and live transcript

**Files:** `Sources/Voice/AudioCapture.swift`, `Sources/Voice/StreamingTranscriber.swift`, `Tests/AudioCaptureTests.swift`, `Tests/TranscriberTests.swift`.

- [ ] Capture microphone once through AVAudioEngine; distribute PCM to recording, metering and streaming ASR, avoiding multiple competing microphone sessions.
- [ ] Evaluate Apple on-device Speech or WhisperKit using Spanish on this Mac; explicitly check on-device availability and privacy. Show partial text as provisional and replace it with final text at end of turn.
- [ ] Offer visible mute and send controls. Manual send works when endpoint detection is uncertain. Delete temporary audio after use.
- [ ] Test partial revisions, dropped frames, device change, permission denial, mute and end-call while callbacks are pending. Measure first partial and final latency with consented Spanish samples.

## Task 4: Voice turn state and interruption

**Files:** `Sources/Voice/TurnCoordinator.swift`, `Tests/TurnCoordinatorTests.swift`.

- [ ] Define states idle, listening, processing, speaking, muted and ending, with a session generation token and cancellable tasks.
- [ ] Provide a calibrated VAD threshold and adjustable silence window; do not finalize before detected speech. Preserve manual send and mute. Suppress playback feedback and test headphones and speakers before enabling barge-in by default.
- [ ] Implement stop playback and cancel in-flight inference on user interruption where transport supports it; otherwise discard late output. Rearm only when the call is active and unmuted.
- [ ] Test silence, short speech, noisy input, intermittent pauses, interruption, synthesis failure and end during every asynchronous phase.

## Task 5: Hermes tools and security

**Files:** `Sources/Runtime/HermesClient.swift`, `Sources/Runtime/ToolApprovalView.swift`, `Tests/HermesClientTests.swift`, existing `src/wrapper/` and `agent-home/config.yaml` only as needed.

- [ ] Detect the dedicated Niki backend using its authenticated health signature; never infer availability from an arbitrary HTTP 200 or redirect. Keep Ollama fallback visibly labeled as conversation-only.
- [ ] Connect chat streaming, tool progress, explicit approval requests and decisions to the existing wrapper contracts. Keep local binding and configured authentication; validate trusted origins and do not expose credentials in logs or UI.
- [ ] Enable only reviewed toolsets for the dedicated Niki runtime after confirming model context and tool-call reliability. Never modify the user's personal Hermes instance. Provide an action to stop a running task.
- [ ] Mock SSE frames, authorization failures, approval-required flows, reconnection, cancellation and tools that fail. Test an actual harmless read-only tool with the user's already-running backend, and separately test approval without performing a destructive operation.

## Task 6: Personality and model evaluation

**Files:** `Sources/Runtime/Persona.swift`, `Tests/PersonaTests.swift`, `docs/niki-model-evaluation.md`.

- [ ] Use one shared versioned personality for chat and voice, with capability-aware instructions and short spoken responses. Allow warmth and affection without inventing actions or claiming human feelings.
- [ ] Compare installed <=8B models on Spanish conversation, instruction following, tool selection, latency and context. Report hardware, model versions and actual results; do not label prompt configuration as training.
- [ ] Add consented examples for future LoRA only after a dataset/privacy review, holdout evaluation and rollback plan; do not train on private conversations by default.

## Task 7: Real-device acceptance

- [ ] With user-run backend and Hermes, test speech -> partial transcript -> final -> tool approval or answer -> audible speech -> next turn, then mute, interrupt and end.
- [ ] Record first partial, time to final, time to first audible answer, false starts and peak CPU/memory with multiple short and long Spanish samples. Set performance targets after baseline measurement.
- [ ] Check the panel on multiple displays and fullscreen spaces, restart behavior, mic permissions, headphones and speakers; disclose any unsupported behavior.
