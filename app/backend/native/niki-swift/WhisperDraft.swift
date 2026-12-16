import Foundation

enum WhisperDraft {
    static func transcribe(_ samples: [Float], sampleRate: Double, model: URL, language: SpeechLanguage = .spanish) throws -> String {
        guard sampleRate > 0, samples.count > 1 else { return "" }
        let env = ProcessInfo.processInfo.environment
        let executable = env["NIKI_WHISPER_CLI"] ?? "/opt/homebrew/bin/whisper-cli"
        guard FileManager.default.isExecutableFile(atPath: executable),
              FileManager.default.fileExists(atPath: model.path) else {
            throw ChatStream.Failure(message: "No encontré Whisper local o su modelo.")
        }

        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let wav = directory.appending(path: "utterance.wav")
        let output = directory.appending(path: "transcript")
        try wavData(samples, sampleRate: sampleRate).write(to: wav)

        let command = Process()
        command.executableURL = URL(fileURLWithPath: executable)
        command.arguments = ["-ng", "-m", model.path, "-f", wav.path, "-l", language.rawValue, "-nt", "-np", "-otxt", "-of", output.path]
        command.standardOutput = FileHandle.nullDevice
        command.standardError = FileHandle.nullDevice
        try command.run()
        command.waitUntilExit()
        guard command.terminationStatus == 0 else {
            throw ChatStream.Failure(message: "Whisper no pudo leer el segmento de audio.")
        }
        let text = try String(contentsOf: output.appendingPathExtension("txt"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let simplified = text.lowercased().trimmingCharacters(in: .punctuationCharacters)
        if ["gracias por ver el video", "subtítulos por la comunidad de amara.org", "[música]"].contains(simplified) {
            return ""
        }
        return text
    }

    static func wavData(_ samples: [Float], sampleRate: Double) -> Data {
        let ratio = sampleRate / 16_000
        let count = Int(Double(samples.count) / ratio)
        var wav = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            var value = value.littleEndian
            withUnsafeBytes(of: &value) { wav.append(contentsOf: $0) }
        }
        wav.append(contentsOf: "RIFF".utf8)
        append(UInt32(36 + count * 2))
        wav.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(16_000))
        append(UInt32(32_000))
        append(UInt16(2))
        append(UInt16(16))
        wav.append(contentsOf: "data".utf8)
        append(UInt32(count * 2))
        for index in 0..<count {
            let position = Double(index) * ratio
            let left = min(Int(position), samples.count - 1)
            let right = min(left + 1, samples.count - 1)
            let sample = samples[left] + (samples[right] - samples[left]) * Float(position - Double(left))
            append(Int16(max(-1, min(1, sample.isFinite ? sample : 0)) * 32_767))
        }
        return wav
    }
}
