# Niki Rust Native Voice I/O Design

## Goal

Replace the temporary microphone diagnostic with a real native push-to-talk loop: capture microphone audio, transcribe it through the local backend, send it through Niki's normal chat path, and play Qwen3-TTS audio.

## Flow

1. `Start listening` opens the macOS default input device and stores mono PCM16 frames in memory.
2. `Stop and send` drops the input stream, encodes a RIFF/WAV buffer, and posts it as multipart field `audio` to `/voice/transcribe`.
3. Niki puts the returned transcript in the composer and immediately performs the normal chat request.
4. The final assistant reply is sent to `/voice/synthesize` and its returned audio is played using native Rust audio output.
5. Any device, permission, transcription, or playback error appears in the existing copyable error area with direct recovery wording.

## Constraints

- Native Rust only: `cpal` for input/output and `rodio` for decoding/playback; no Swift, browser, Tauri, or WebView.
- Capture is explicit push-to-talk; no background or always-on recording.
- Audio remains in memory only and is never written to a permanent file.
- Mono PCM16 WAV at the device sample rate is accepted by the existing backend endpoint.
- Do not start, stop, or alter the backend/frontend processes while implementing.

## Acceptance criteria

1. Start/stop controls use the actual default microphone instead of a placeholder.
2. Valid PCM samples encode as a valid RIFF/WAV buffer.
3. A successful STT result enters the standard chat flow.
4. A successful Qwen3 response is audibly played through the default output device.
5. Empty STT text, missing microphone, denied permission, malformed payload, and playback failures become copyable errors.
6. `cargo test`, `cargo fmt --check`, and `cargo build --release` pass.
