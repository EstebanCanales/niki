import Foundation

enum VoiceStyle: String, CaseIterable, Identifiable {
    case conversation
    case studio
    case system

    var id: String { rawValue }
    var title: String {
        switch self {
        case .conversation: "Piper · conversación"
        case .studio: "Serena · expresiva"
        case .system: "Voz de macOS"
        }
    }
}

actor NeuralVoice {
    static let shared = NeuralVoice()
    private var studio: Worker?
    private var conversation: Worker?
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

        init(python: URL, script: URL, environment: [String: String], arguments: [String] = []) throws {
            guard FileManager.default.isExecutableFile(atPath: python.path),
                  FileManager.default.fileExists(atPath: script.path) else { throw VoiceError.unavailable }
            process.executableURL = python
            process.arguments = [script.path] + arguments
            process.environment = environment
            process.standardInput = input
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
        }

        func synthesize(text: String, voice: String, language: SpeechLanguage, timeout: TimeInterval) throws -> Data {
            let response = try exchange(["text": text, "voice": voice, "language": language.rawValue], timeout: timeout)
            guard let encoded = response.audio,
                  let wav = Data(base64Encoded: encoded), wav.count > 44 else { throw VoiceError.failed }
            return wav
        }

        func warm(_ voice: String) throws {
            _ = try exchange(["voice": voice, "warm": true], timeout: 12)
        }

        private func exchange(_ payload: [String: Any], timeout: TimeInterval) throws -> VoiceResponse {
            var line = try JSONSerialization.data(withJSONObject: payload)
            line.append(10)
            let process = self.process
            let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
            defer { deadline.cancel() }
            try input.fileHandleForWriting.write(contentsOf: line)
            while true {
                if let end = buffered.firstIndex(of: 10) {
                    let data = Data(buffered[..<end])
                    buffered.removeSubrange(...end)
                    let response = try JSONDecoder().decode(VoiceResponse.self, from: data)
                    guard response.ok else { throw VoiceError.failed }
                    return response
                }
                guard buffered.count < 12_000_000 else { throw VoiceError.failed }
                // A persistent pipe stays open after each reply. Read the next available
                // bytes rather than waiting for a fixed count or process termination.
                let chunk = output.fileHandleForReading.availableData
                guard !chunk.isEmpty else { throw VoiceError.failed }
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

    private var warmedVoice: SpeechLanguage?

    func warmConversation(language: SpeechLanguage) {
        guard !Task.isCancelled, warmedVoice != language || conversation?.process.isRunning != true else { return }
        do {
            let worker = try conversationWorker()
            try worker.warm(piperVoice(language))
            warmedVoice = language
        } catch {
            conversation?.stop()
            conversation = nil
            warmedVoice = nil
        }
    }

    private func conversationWorker() throws -> Worker {
        if let conversation, conversation.process.isRunning { return conversation }
        var environment = ProcessInfo.processInfo.environment
        environment["HF_HUB_OFFLINE"] = "1"
        environment["TRANSFORMERS_OFFLINE"] = "1"
        let worker = try Worker(python: root.appending(path: "venv-piper/bin/python"),
                                script: root.appending(path: "piper/synthesize.py"),
                                environment: environment, arguments: ["--worker"])
        conversation = worker
        return worker
    }

    private func piperVoice(_ language: SpeechLanguage) -> String {
        language == .spanish ? "es_AR-daniela" : "en_US-amy"
    }

    func synthesize(_ text: String, style: VoiceStyle, language: SpeechLanguage = .spanish) throws -> Data {
        try Task.checkCancellation()
        var environment = ProcessInfo.processInfo.environment
        environment["HF_HUB_OFFLINE"] = "1"
        environment["TRANSFORMERS_OFFLINE"] = "1"
        switch style {
        case .conversation:
            do {
                let worker = try conversationWorker()
                let audio = try worker.synthesize(text: text, voice: piperVoice(language), language: language, timeout: 12)
                warmedVoice = language
                return audio
            } catch {
                conversation?.stop()
                conversation = nil
                warmedVoice = nil
                throw error
            }
        case .studio:
            do {
                if studio?.process.isRunning != true {
                    environment["QWEN3_TTS_MODEL"] = try studioCheckpoint(environment: environment)
                    studio = try Worker(python: root.appending(path: "venv-qwen3-tts/bin/python"),
                                        script: root.appending(path: "qwen3-tts/synthesize.py"), environment: environment)
                }
                guard let studio else { throw VoiceError.unavailable }
                return try studio.synthesize(text: text, voice: "Serena", language: language, timeout: 65)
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
