# Niki Fast Context Design

## Intent

Make Niki feel immediate while producing concise, grounded replies that retain the useful part of the active conversation. Hermes remains the only reasoning runtime.

## Goals

- Render the first streamed response immediately, without publishing every network fragment to SwiftUI.
- Send Hermes a compact, deterministic conversation window so long chats do not make every turn slower or less focused.
- Apply Niki's saved persona as a real system instruction on every turn.
- Preserve the latest user request exactly, including attachment context.

## Non-goals

- Do not add another model, provider, network service, or background summarizer.
- Do not fabricate local answers when Hermes is unavailable.
- Do not change the visible conversation history or delete user messages.

## Design

`NikiConversationContext` is a pure helper. It constructs one system message from `NikiPersonaProfile`, takes the most recent bounded window of non-system messages, and always retains the newest message. The system instruction says that Niki should be concise, action-oriented, truthful about uncertainty, and avoid claiming unverified work.

`NikiStreamPresentation` is a pure helper that decides whether an accumulated visible response should be published. It emits the first non-empty text instantly; afterwards it emits on natural sentence boundaries or after a small character delta. The final response is always emitted.

`NikiAppModel` uses both helpers before and during `streamChat`. The complete text still reaches the conversation model and final history, while SwiftUI receives fewer state mutations.

## Constraints

- Keep the backend and frontend stopped; the user owns their processes.
- Preserve local WhisperKit and Qwen3 TTS.
- Keep the current Spanish-first companion persona and do not imitate a fictional character.
- Keep the helper code Foundation-only and directly testable with `swiftc`.

## Acceptance checks

- A persona instruction is the first message sent to Hermes.
- Long history is bounded and its newest user turn survives intact.
- First streamed text is emitted immediately; tiny continuation fragments do not trigger repeated publishes.
- Final stream text is emitted even when it does not reach the normal threshold.
