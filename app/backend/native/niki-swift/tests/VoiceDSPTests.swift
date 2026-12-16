import AVFoundation
import Foundation

@main
struct VoiceDSPTests {
    @MainActor static func main() throws {
        let radiansPerFrame = 2 * Double.pi * 440 / 48_000
        let source = (0..<48_000).map { Float(sin(Double($0) * radiansPerFrame) * 0.6) }
        let wave = WhisperDraft.wavData(source, sampleRate: 48_000)
        guard let decoded = PCMVoiceWAV.decode(wave) else { preconditionFailure("Expected valid PCM16") }
        precondition(decoded.format.sampleRate == 16_000)
        precondition(decoded.format.channelCount == 1)
        precondition(decoded.frameLength == 16_000)
        precondition(decoded.int16ChannelData![0][0] == 0)
        precondition(decoded.int16ChannelData![0][9] > 19_000)
        precondition(PCMVoiceWAV.decode(wave.dropLast()) == nil)
        var invalid = wave
        invalid[34] = 8
        precondition(PCMVoiceWAV.decode(invalid) == nil)
        var padded = wave
        padded.insert(contentsOf: [74, 85, 78, 75, 1, 0, 0, 0, 123, 0], at: 36)
        let size = UInt32(padded.count - 8).littleEndian
        withUnsafeBytes(of: size) { padded.replaceSubrange(4..<8, with: $0) }
        precondition(PCMVoiceWAV.decode(padded)?.frameLength == 16_000)

        let inbox = CaptureFrameInbox(slots: 3, maxFrames: 3)
        let samples: [Float] = [0.2, -0.4, 0.6]
        samples.withUnsafeBufferPointer { frames in
            precondition(inbox.push(frames.baseAddress!, count: 3, level: 0.4))
            precondition(inbox.push(frames.baseAddress!, count: 2, level: 0.3))
            precondition(!inbox.push(frames.baseAddress!, count: 1, level: 0.2))
            precondition(inbox.pop()?.samples == samples)
            precondition(inbox.push(frames.baseAddress!, count: 1, level: 0.2))
        }
        precondition(inbox.droppedBlocks == 1)
        precondition(inbox.pop()?.samples == [0.2, -0.4])
        precondition(inbox.pop()?.level == 0.2)
        precondition(inbox.pop() == nil)

        var draft = TranscriptDraft()
        draft.update("abre la", final: false)
        precondition(draft.stable.isEmpty && draft.provisional == "abre la")
        draft.update("abre la nota", final: false)
        precondition(draft.stable == "abre la" && draft.provisional == "nota")
        draft.update("abre el calendario", final: false)
        precondition(draft.stable == "abre" && draft.provisional == "el calendario")
        draft.update("abre el calendario", final: true)
        precondition(draft.stable == "abre el calendario" && draft.provisional.isEmpty)

        let start = ContinuousClock.now
        var detector = VoiceInterruption()
        detector.observe(0.04, duringReply: true, at: start)
        precondition(!detector.consumeTranscriptEvidence(at: start + .milliseconds(40)))
        detector.observe(0.04, duringReply: true, at: start + .milliseconds(65))
        precondition(detector.consumeTranscriptEvidence(at: start + .milliseconds(80)))
        precondition(!detector.consumeTranscriptEvidence(at: start + .milliseconds(81)))
        detector.observe(0.004, duringReply: true, at: start + .milliseconds(100))
        detector.observe(0.004, duringReply: true, at: start + .milliseconds(165))
        precondition(!detector.consumeTranscriptEvidence(at: start + .milliseconds(180)))
        detector.observe(0.04, duringReply: true, at: start + .milliseconds(200))
        detector.observe(0.04, duringReply: true, at: start + .milliseconds(270))
        precondition(!detector.consumeTranscriptEvidence(at: start + .milliseconds(650)))

        precondition(HestiaRoute.useHermes("¡Abrí Safari!", enabled: true, hybrid: true))
        precondition(HestiaRoute.useHermes("Look up daylight savings", enabled: true, hybrid: true))
        precondition(!HestiaRoute.useHermes("No abras Safari", enabled: true, hybrid: true))
        precondition(!HestiaRoute.useHermes("Hola, ¿cómo estás?", enabled: true, hybrid: true))
        precondition(HestiaRoute.useHermes("Hola", enabled: true, hybrid: false))
        precondition(!HestiaRoute.useHermes("Ejecutá esta tarea", enabled: false, hybrid: true))

        precondition(HestiaRoute.requiresWeb("¡Buscá en internet quién ganó!"))
        precondition(HestiaRoute.requiresWeb("¿Cuál es el precio del dólar hoy?"))
        precondition(HestiaRoute.requiresWeb("What are the latest news?"))
        precondition(!HestiaRoute.requiresWeb("Buscá en mis notas"))
        precondition(!HestiaRoute.requiresWeb("Buscá mi contraseña en internet"))
        precondition(!HestiaRoute.requiresWeb("Busca en este repo la configuración"))
        precondition(!HestiaRoute.requiresWeb("No busques en internet"))
        precondition(!HestiaRoute.requiresWeb("Hola, ¿cómo estás?"))
        precondition(SpokenReply.sources(in: "[Apple](https://developer.apple.com/documentation/) https://malicious@invalid.example").map(\.host) == ["developer.apple.com"])
        precondition(SpokenReply.clean("Lo encontré. https://developer.apple.com/documentation/") == "Lo encontré.")

        print("PCM16, padded and invalid chunks, bounded capture, revised ASR drafts and interruption evidence passed")
        if CommandLine.arguments.contains("--benchmark") { try benchmarkDecode(wave) }
    }

    private static func benchmarkDecode(_ wave: Data) throws {
        let input = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: input) }
        func diskPath() throws -> AVAudioPCMBuffer {
            try wave.write(to: input)
            defer { try? FileManager.default.removeItem(at: input) }
            let file = try AVAudioFile(forReading: input)
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                          frameCapacity: AVAudioFrameCount(file.length))!
            try file.read(into: buffer)
            return buffer
        }
        func toPlayback(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer {
            let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
            let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_064)!
            let converter = AVAudioConverter(from: buffer.format, to: format)!
            var delivered = false
            let status = converter.convert(to: converted, error: nil) { _, signal in
                if delivered { signal.pointee = .endOfStream; return nil }
                delivered = true
                signal.pointee = .haveData
                return buffer
            }
            precondition(status != .error && converted.frameLength == 48_000)
            return converted
        }
        func measure(_ body: () throws -> AVAudioPCMBuffer) rethrows -> Double {
            let clock = ContinuousClock.now
            _ = toPlayback(try body())
            let duration = clock.duration(to: .now).components
            return Double(duration.seconds) * 1000 + Double(duration.attoseconds) / 1e15
        }
        let oldOutput = toPlayback(try diskPath())
        let newOutput = toPlayback(PCMVoiceWAV.decode(wave)!)
        for frame in 0..<Int(oldOutput.frameLength) {
            precondition(abs(oldOutput.floatChannelData![0][frame] - newOutput.floatChannelData![0][frame]) < 0.001)
        }

        var disk: [Double] = [], memory: [Double] = []
        for trial in 0..<105 {
            let original: () throws -> Double = { try measure(diskPath) }
            let optimized = { measure { PCMVoiceWAV.decode(wave)! } }
            var a = 0.0, b = 0.0
            if trial.isMultiple(of: 2) { a = try original(); b = optimized() }
            else { b = optimized(); a = try original() }
            if trial >= 5 { disk.append(a); memory.append(b) }
        }
        for (name, results) in [("temporary WAV + resample", disk), ("PCM in memory + resample", memory)] {
            let sorted = results.sorted()
            let timings = [50, 95, 99].map { p in
                "p\(p)=\(String(format: "%.3f", sorted[(sorted.count * p + 99) / 100 - 1])) ms"
            }
            print("\(name), n=\(sorted.count): \(timings.joined(separator: ", "))")
        }
    }
}
