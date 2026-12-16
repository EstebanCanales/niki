import Foundation

enum VoiceStyle: String, CaseIterable, Identifiable {
    case conversation
    case studio
    case system

    var id: String { rawValue }
    var title: String {
        switch self {
        case .conversation: "Daniela · conversación"
        case .studio: "Serena · expresiva"
        case .system: "Voz de macOS"
        }
    }
}

actor NeuralVoice {
    static let shared = NeuralVoice()
    private var studio: Worker?
    private let root: URL

    init(root: URL = Bundle.main.bundleURL.deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()) {
        self.root = root
    }

    private final class Worker {
        let process = Process()
        private let input = Pipe()
        private let output = Pipe()
        private var buffered = Data()

        init(python: URL, script: URL, environment: [String: String]) throws {
            guard FileManager.default.isExecutableFile(atPath: python.path),
                  FileManager.default.fileExists(atPath: script.path) else { throw VoiceError.unavailable }
            process.executableURL = python
            process.arguments = [script.path]
            process.environment = environment
            process.standardInput = input
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
        }

        func synthesize(text: String, voice: String, timeout: TimeInterval, closeInput: Bool = false) throws -> Data {
            var line = try JSONSerialization.data(withJSONObject: ["text": text, "voice": voice, "language": "es"])
            line.append(10)
            let process = self.process
            let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
            defer { deadline.cancel() }
            try input.fileHandleForWriting.write(contentsOf: line)
            if closeInput { try input.fileHandleForWriting.close() }
            while true {
                if let end = buffered.firstIndex(of: 10) {
                    let data = Data(buffered[..<end])
                    buffered.removeSubrange(...end)
                    let response = try JSONDecoder().decode(VoiceResponse.self, from: data)
                    guard response.ok, let encoded = response.audio,
                          let wav = Data(base64Encoded: encoded), wav.count > 44 else { throw VoiceError.failed }
                    return wav
                }
                guard buffered.count < 12_000_000,
                      let chunk = try output.fileHandleForReading.read(upToCount: 16_384),
                      !chunk.isEmpty else { throw VoiceError.failed }
                buffered.append(chunk)
            }
        }

        func stop() {
            if process.isRunning { process.terminate() }
        }

        deinit { stop() }
    }

    private struct VoiceResponse: Decodable {
        let ok: Bool
        let audio: String?
    }

    func synthesize(_ text: String, style: VoiceStyle) throws -> Data {
        try Task.checkCancellation()
        var environment = ProcessInfo.processInfo.environment
        environment["HF_HUB_OFFLINE"] = "1"
        environment["TRANSFORMERS_OFFLINE"] = "1"
        switch style {
        case .conversation:
            let worker = try Worker(python: root.appending(path: "venv-piper/bin/python"),
                                    script: root.appending(path: "piper/synthesize.py"), environment: environment)
            return try worker.synthesize(text: text, voice: "es_AR-daniela", timeout: 12, closeInput: true)
        case .studio:
            do {
                if studio?.process.isRunning != true {
                    environment["QWEN3_TTS_MODEL"] = try studioCheckpoint(environment: environment)
                    studio = try Worker(python: root.appending(path: "venv-qwen3-tts/bin/python"),
                                        script: root.appending(path: "qwen3-tts/synthesize.py"), environment: environment)
                }
                guard let studio else { throw VoiceError.unavailable }
                return try studio.synthesize(text: text, voice: "Serena", timeout: 65)
            } catch {
                studio?.stop()
                studio = nil
                throw error
            }
        case .system: throw VoiceError.unavailable
        }
    }

    private func studioCheckpoint(environment: [String: String]) throws -> String {
        if let supplied = environment["QWEN3_TTS_MODEL"], supplied.hasPrefix("/") { return supplied }
        let cache = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".cache/huggingface/hub/models--Qwen--Qwen3-TTS-12Hz-0.6B-CustomVoice")
        let revision = try String(contentsOf: cache.appending(path: "refs/main"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !revision.isEmpty, !revision.contains("/") else { throw VoiceError.unavailable }
        return cache.appending(path: "snapshots").appending(path: revision).path
    }

    enum VoiceError: LocalizedError {
        case unavailable
        case failed
        var errorDescription: String? {
            switch self {
            case .unavailable: "La voz elegida no está instalada."
            case .failed: "La voz elegida no pudo generar audio local."
            }
        }
    }
}
