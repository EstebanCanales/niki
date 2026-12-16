# Niki App-First Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn Niki into a focused macOS personal-agent app with a trustworthy chat-first workspace.

**Architecture:** Niki has one desktop window and one source of truth: `NikiAppModel`. The shell presents the current Hermes connection state, the active conversation, and a compact dock for secondary modes. Voice, identity, tasks, and provider controls remain app panels rather than separate windows.

**Tech Stack:** SwiftUI, AppKit, AVFoundation, local WhisperKit/TTSKit, backend wrapper API and Hermes SSE.

**Spec:** App-first product direction from the active user goal.

## Global Constraints

- No notch windows, overlays, status items, or notch configuration.
- Never fabricate an assistant answer while Hermes or the backend is unavailable.
- The frontend must not start backend services itself.
- Preserve local voice and camera capability inside the app window.

## Review Focus

- Backend unavailable: explain the endpoint and provide a retry action.
- Chat stream failure: preserve the user message and expose a useful recovery state.
- Small windows: primary composer and connection state remain reachable.
- Voice use: recording/speaking state stays obvious without a separate window.
- Secondary modes: do not displace the active chat unless explicitly selected.

### Task 1: Finish app-only extraction

**Files:**
- Modify: `app/Niki/Sources/App/NikiApp.swift`
- Modify: `app/Niki/Sources/App/NikiAppDelegate.swift`
- Modify: `app/Niki/Sources/Desktop/Core/NikiAppModel.swift`
- Test: build and repository search

- [x] Remove the notch module, launch hooks, entitlements, and settings bridge.
- [x] Move camera access into `NikiWebcamManager` under desktop core.
- [x] Regenerate the Xcode project and build the `Niki` scheme.

### Task 2: Make connection state product-grade

**Files:**
- Modify: `app/Niki/Sources/Desktop/Core/NikiConnectionPresentation.swift`
- Modify: `app/Niki/Sources/Desktop/Core/NikiAppModel.swift`
- Modify: `app/Niki/Sources/Desktop/Shell/NikiShellView.swift`
- Test: `app/Niki/Tests/connection/correr.sh`

- [x] Provide deterministic copy for online and offline states.
- [x] Surface the configured endpoint and a single retry action.
- [x] Make retry refresh both health and runtime status without changing chat history.

### Task 3: Consolidate the agent workspace

**Files:**
- Modify: `app/Niki/Sources/Desktop/Shell/NikiShellView.swift`
- Modify: `app/Niki/Sources/Desktop/Components/NikiChatSidebar.swift`
- Modify: `app/Niki/Sources/Desktop/Components/NikiDockView.swift`

- [x] Keep a single hierarchy: connection header, active conversation, composer, compact secondary navigation.
- [x] Replace empty-space ornament with useful first-run prompts and recent context.
- [x] Preserve keyboard composition, attachments, streaming, retry, copy, and voice playback.

### Task 4: Validate the primary loop

**Files:**
- Test: `app/Niki/Tests/connection/correr.sh`
- Test: existing voice and turn test scripts

- [ ] Run unit-style scripts for connection, voice runtime, audio and turn assembly.
- [ ] Build the macOS target without runtime services.
- [ ] With the user-run backend available, manually validate: open app, retry connection, send a chat, receive an SSE response.
