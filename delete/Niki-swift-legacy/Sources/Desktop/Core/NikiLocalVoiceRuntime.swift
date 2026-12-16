import Foundation

#if canImport(WhisperKit) && canImport(TTSKit)
import WhisperKit
import TTSKit
#endif

/// Voz privada de Niki. Los modelos viven y ejecutan en el Mac; la red solo participa
/// durante la descarga inicial autorizada de los assets.
@MainActor
final class NikiLocalVoiceRuntime: ObservableObject {
    enum State: Equatable {
        case unavailable
        case preparing
        case ready
        case speaking
        case failed(String)
    }

    @Published private(set) var state: State = .unavailable

    var isReady: Bool {
        if case .ready = state { return true }
        if case .speaking = state { return true }
        return false
    }

    #if canImport(WhisperKit) && canImport(TTSKit)
    private var whisper: WhisperKit?
    private var tts: TTSKit?
    #endif

    func prepare() async {
        guard !isReady else { return }
        state = .preparing

        #if canImport(WhisperKit) && canImport(TTSKit)
        do {
            async let whisperModel = WhisperKit(
                WhisperKitConfig(model: "large-v3-v20240930_626MB")
            )
            async let voiceModel = TTSKit(
                TTSKitConfig(model: .qwen3TTS_1_7b)
            )
            whisper = try await whisperModel
            tts = try await voiceModel
            state = .ready
        } catch {
            state = .failed(error.localizedDescription)
        }
        #else
        state = .failed("La voz local de Niki todavía no está instalada.")
        #endif
    }

    func transcribe(wav: Data) async throws -> String {
        #if canImport(WhisperKit) && canImport(TTSKit)
        if whisper == nil { await prepare() }
        guard let whisper else { throw VoiceError.notReady }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("niki-stt-\(UUID().uuidString).wav")
        try wav.write(to: url, options: .atomic)
        defer { try? FileManager.default.removeItem(at: url) }

        let results = try await whisper.transcribe(audioPath: url.path)
        return NikiVoiceRuntimePolicy.cleanText(results.map(\.text).joined(separator: " "))
        #else
        throw VoiceError.notInstalled
        #endif
    }

    func speak(_ rawText: String) async throws {
        let text = NikiVoiceRuntimePolicy.cleanText(rawText)
        guard !text.isEmpty else { return }

        #if canImport(WhisperKit) && canImport(TTSKit)
        if tts == nil { await prepare() }
        guard let tts else { throw VoiceError.notReady }
        state = .speaking
        do {
            var options = GenerationOptions()
            options.instruction = "Habla en español con calma, claridad y calidez. Sé precisa y natural."
            try await tts.play(
                text: text,
                voice: "serena",
                language: "spanish",
                options: options,
                playbackStrategy: .auto
            )
            if !Task.isCancelled { state = .ready }
        } catch is CancellationError {
            state = .ready
            throw CancellationError()
        } catch {
            state = .failed(error.localizedDescription)
            throw error
        }
        #else
        throw VoiceError.notInstalled
        #endif
    }

    func stopSpeaking() {
        #if canImport(WhisperKit) && canImport(TTSKit)
        if let tts {
            Task { await tts.audioOutput.stopPlayback(waitForCompletion: false) }
        }
        if isReady { state = .ready }
        #endif
    }

    enum VoiceError: LocalizedError {
        case notInstalled
        case notReady

        var errorDescription: String? {
            switch self {
            case .notInstalled: return "La voz local de Niki no está instalada."
            case .notReady: return "Los modelos de voz de Niki todavía se están preparando."
            }
        }
    }
}
