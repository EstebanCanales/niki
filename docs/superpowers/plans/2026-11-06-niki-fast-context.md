# Niki Fast Context Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reduce chat rendering churn and send Hermes concise, persona-aware conversation context.

**Architecture:** Two Foundation-only helpers own context construction and stream publication decisions. `NikiAppModel` delegates to them immediately before network streaming and when visible text is updated.

**Tech Stack:** Swift 5.10, SwiftUI, Foundation, Hermes SSE.

**Spec:** `docs/superpowers/specs/2026-11-06-niki-fast-context-design.md`

## Global Constraints

- Hermes remains Niki's only reasoning runtime.
- Do not start backend or frontend services.
- Preserve the newest user message and attachment context exactly.
- Do not create local fallback answers.

## Review Focus

- A one-word first token must render rather than wait for the threshold.
- A non-punctuated final answer must still render in full.
- A history smaller than the window must remain unchanged except for the persona instruction.
- A history larger than the window must retain its newest user message.
- Persona instructions must not be inserted repeatedly when a retry builds context again.

### Task 1: Build compact persona-aware context

**Files:**
- Create: `app/Niki/Sources/Desktop/Core/NikiConversationContext.swift`
- Create: `app/Niki/Tests/fast-context/main.swift`
- Create: `app/Niki/Tests/fast-context/correr.sh`

**Interfaces:**
- Produces: `NikiConversationContext.makeMessages(history:persona:maximumHistory:) -> [NikiHermesMessage]`.

- [ ] Write assertions for persona-first context, bounded history, and newest-user preservation.
- [ ] Run the test and observe it fail because the helper does not exist.
- [ ] Implement the pure helper with a single system message and the latest bounded non-system history.
- [ ] Run `bash app/Niki/Tests/fast-context/correr.sh` and confirm it passes.

### Task 2: Throttle stream presentation without delaying first text

**Files:**
- Modify: `app/Niki/Sources/Desktop/Core/NikiConversationContext.swift`
- Modify: `app/Niki/Tests/fast-context/main.swift`

**Interfaces:**
- Produces: `NikiStreamPresentation.shouldPublish(previous:next:isFinal:) -> Bool`.

- [ ] Add failing assertions for immediate first text, small-fragment suppression, punctuation emission, and final emission.
- [ ] Run the fast-context test and observe the expected failure.
- [ ] Implement the pure publication decision with a 24-character delta and natural sentence boundaries.
- [ ] Re-run the fast-context test and confirm it passes.

### Task 3: Wire the helpers into the Hermes turn path

**Files:**
- Modify: `app/Niki/Sources/Desktop/Core/NikiAppModel.swift`
- Test: `app/Niki/Tests/fast-context/correr.sh`

**Interfaces:**
- Consumes: Task 1 context builder and Task 2 stream presentation policy.

- [ ] Add a failing static contract assertion that `buildHermesMessages` uses `NikiConversationContext` and stream updates use `NikiStreamPresentation`.
- [ ] Run the fast-context test and observe it fail.
- [ ] Replace raw full-history construction with the context helper; retain a per-turn last-published string and only mutate the chat row when the policy permits; always apply the final answer.
- [ ] Run the focused test suite and native build without starting services.
