import Foundation

@main
struct NeuralVoiceTests {
    static func main() async throws {
        let engine = NeuralVoice(root: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
        let variants: [(SpeechLanguage, String)] = [
            (.spanish, "Estoy acá. Contame qué pasó."),
            (.english, "Let's put a note on the calendar."),
        ]
        for (language, text) in variants {
            let preload = ContinuousClock.now
            await engine.warmConversation(language: language)
            let warmTime = preload.duration(to: .now)
            let start = ContinuousClock.now
            let wav = try await engine.synthesize(text, style: .conversation, language: language)
            precondition(wav.starts(with: Data("RIFF".utf8)) && wav.count > 10_000)
            print("Piper \(language.rawValue): preload \(warmTime), first WAV \(start.duration(to: .now)), \(wav.count) bytes")
        }
    }
}
