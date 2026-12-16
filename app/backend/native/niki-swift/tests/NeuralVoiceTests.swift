import Foundation

@main
struct NeuralVoiceTests {
    static func main() async throws {
        let engine = NeuralVoice(root: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
        let wav = try await engine.synthesize("Estoy aquí contigo. Vamos de a poco.", style: .conversation)
        precondition(wav.starts(with: Data("RIFF".utf8)) && wav.count > 10_000)
        print("Piper produced \(wav.count) bytes through Niki's Swift client")
    }
}
