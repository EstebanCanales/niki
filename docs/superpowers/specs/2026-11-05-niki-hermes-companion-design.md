# Niki Hermes Companion — Design

## Intent

Niki becomes a private macOS companion, not an AI control center. A person opens
one window, speaks or writes, and Hermes responds through Niki. The product feels
calm, observant, sharp and protective: present without acting busy, concise before
being verbose, and direct without being cold. This is an original product voice;
it must not copy a character's dialogue, name, or exact mannerisms.

## Product decision

The user asked to start without further design rounds. This document makes the
following product calls:

- Hermes is the only agent runtime Niki presents to the user.
- The existing local backend remains the transport and SSE broker to Hermes; it is
  infrastructure, never a competing product surface.
- Voice, microphone choice, camera and identity stay inside the Niki window.
- Hermes may use its configured tools, but Niki does not expose tool/provider/MCP
  administration as consumer-facing destinations.

## Goals

1. One primary workspace: status, conversation, composer and compact in-window
   controls share one visual hierarchy.
2. A reliable primary loop: connection status is honest; failed turns preserve the
   user's text; retry does not erase a conversation.
3. An intimate voice-first feel: a subtle live orb reflects listening, thinking and
   speaking; voice controls remain reachable without replacing the conversation.
4. Niki's character is visible in copy and motion: low-noise, confident, warm when
   needed, never theatrical or falsely capable.
5. No remnant of the notch product, external-provider UX, or separate runtime
   workspaces appears in the shipped app.

## Non-goals

- Niki does not directly administer Hermes providers, OAuth flows, model switching,
  MCP servers, remote session handoff, terminal access, computer operator actions,
  discovery catalogs or debug consoles.
- The app does not fabricate an answer when the local backend or Hermes is offline.
- This iteration does not remove backend endpoints that could remain available for
  operators; it removes them from the app's model loading and user interface.
- This iteration does not change the Hermes server or start any runtime service.

## Experience

### The window

The window is a dark, quiet canvas. A narrow top presence bar shows Niki's orb,
the current state and an honest connection label. It never feels like a dashboard.
The conversation occupies the center. A short context line can show the active
conversation name or Niki's current state, but it does not expose raw runtime data.

At the bottom is one composer: typed input, attachment, a voice trigger and a
compact settings button. The voice trigger expands in place into listening/speaking
controls; it never opens a floating window or a separate app mode. Camera is an
optional in-window conversation capability, not a new workspace.

### First run and empty conversation

Niki opens with a short, original greeting and three practical prompts. The
greeting makes no claim that Hermes is ready until the connection reports ready.
If offline, the connection card identifies the local endpoint and offers exactly
one retry action while keeping input and prior history visible.

### Motion and visual language

Use graphite surfaces with desaturated electric blue as the active signal. The orb
is the only animated hero. State changes use short, damped SwiftUI springs and
respect `accessibilityReduceMotion`. Avoid neon decoration, HUD grids, glitches,
or dense control clusters: the cyberpunk influence is atmosphere, not cosplay.

### Niki's voice

Niki defaults to Spanish. Her wording is grounded, precise and brief. She calls out
uncertainty instead of pretending, asks only useful questions, and prefers a
concrete next action. The default system prompt must state these behavioral rules
without referring to fictional source material.

## Information architecture

The shipped dock has only four roles:

| Role | Behavior |
| --- | --- |
| Conversation | Returns to the active chat. |
| Voice | Starts/stops the existing in-window voice conversation. |
| Camera | Enables/disables camera context for that same conversation. |
| Settings | Opens private app preferences: connection endpoint, local voice and identity permissions. |

Approvals remain inline cards in the conversation because they are part of a Hermes
turn. Session history remains reachable from the chat sidebar, not a separate remote
session screen. Attachments, streaming, retry, copy, local STT and local/fallback
TTS remain supported.

## Technical boundaries

- `NikiAppModel` stays the single source of truth.
- `NikiAPIClient.chatStream`, health/status/config and voice endpoints remain.
- `loadShellData()` may load only runtime status, runtime config needed for the
  connection display, local identity/speaker state, and runtime events.
- Provider, operator, remote-session, MCP, discover, diagnostic and console state
  must not load during bootstrap and must not create user-facing navigation.
- The old endpoint methods/models may be removed only after no app code references
  them; keeping backend compatibility is allowed.

## Acceptance criteria

- Searching active app sources, tests and packaging configuration finds no `notch`
  reference.
- The dock exposes only Conversation, Voice, Camera and Settings.
- Launching the app without backend services reaches the companion workspace and
  gives an endpoint-specific retry path.
- When Hermes is available through the user-run backend, a text turn streams into
  the active chat and keeps all existing history/retry/copy behavior.
- Voice recording and TTS work from the main workspace and do not require another
  window or external provider selection.
- Provider/MCP/terminal/operator/remote-session/discover/console UI has no route
  or launch path from the shipped shell.
