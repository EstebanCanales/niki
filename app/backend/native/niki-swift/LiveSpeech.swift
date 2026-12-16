@preconcurrency import AVFoundation
import Speech

@MainActor
final class LiveSpeech {
    private var engine = AVAudioEngine()
    private var player = AVAudioPlayerNode()
    private(set) var protectsAgainstEcho = false
    private let synthesizer = AVSpeechSynthesizer()
    private let playbackFormat = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    private var playbackID = 0
    private var pendingBuffers = 0
    private var synthesisFinished = false
    private var playbackCompleted: (() -> Void)?
    private(set) var isSpeaking = false
    private let recognizers = ["es-MX", "es-ES"].compactMap {
        SFSpeechRecognizer(locale: Locale(identifier: $0))
    }
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var tapped = false
    private var generation = 0
    private var samples: [Float] = []
    private var appleRevision = 0
    private var appleHasText = false
    private var whisperRunning = false
    private var segmentIsVoiced = false
    private var samplesAtLastDecode = 0
    private var recognitionError: String?
    private var whisperModel: URL {
        let root = Bundle.main.bundleURL.deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return ProcessInfo.processInfo.environment["NIKI_WHISPER_MODEL"].map { URL(fileURLWithPath: $0) }
            ?? root.appending(path: "whisper/models/ggml-base.bin")
    }

    static func authorize() async -> Bool {
        guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") is String,
              Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") is String,
              await AVCaptureDevice.requestAccess(for: .audio) else { return false }
        _ = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        return true
    }

    func start(
        onLevel: @escaping @MainActor (Double) -> Void,
        onText: @escaping @MainActor (String, Bool) -> Void,
        onError: @escaping @MainActor (String) -> Void,
        tryVoiceProcessing: Bool = true
    ) throws {
        stopListening()
        let recognizer = SFSpeechRecognizer.authorizationStatus() == .authorized
            ? recognizers.first(where: { $0.isAvailable && $0.supportsOnDeviceRecognition })
            : nil
        let request = recognizer.map { _ in
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            return request
        }
        self.request = request
        let generation = self.generation

        do {
            let input = engine.inputNode
            if !engine.isRunning {
                if tryVoiceProcessing { try input.setVoiceProcessingEnabled(true) }
                protectsAgainstEcho = input.isVoiceProcessingEnabled
                if player.engine == nil { engine.attach(player) }
                engine.connect(player, to: engine.mainMixerNode, format: playbackFormat)
            }
            if protectsAgainstEcho { input.isVoiceProcessingInputMuted = false }
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                throw CaptureError.noInput
            }

            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request?.append(buffer)
                guard buffer.frameLength > 0, let samples = buffer.floatChannelData?[0] else { return }
                var power = 0.0
                for index in 0..<Int(buffer.frameLength) {
                    let sample = Double(samples[index])
                    power += sample * sample
                }
                let rms = sqrt(power / Double(buffer.frameLength))
                let frames = Array(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)))
                let sampleRate = format.sampleRate
                Task { @MainActor [weak self] in
                    guard let self, self.generation == generation else { return }
                    onLevel(rms)
                    self.bufferForWhisper(frames, level: rms, rate: sampleRate, generation: generation,
                                          onText: onText, onError: onError)
                }
            }
            tapped = true
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
        } catch {
            stop()
            if tryVoiceProcessing {
                engine = AVAudioEngine()
                player = AVAudioPlayerNode()
                try start(onLevel: onLevel, onText: onText, onError: onError, tryVoiceProcessing: false)
                return
            }
            throw error
        }

        guard let recognizer, let request else { return }
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let final = result?.isFinal == true
            let issue = error?.localizedDescription
            Task { @MainActor in
                guard let self, self.generation == generation else { return }
                if let text, !text.isEmpty {
                    self.appleRevision += 1
                    self.appleHasText = true
                    onText(text, final)
                }
                if !final, let issue, self.generation == generation {
                    self.recognitionError = issue
                    self.appleHasText = false
                }
            }
        }
    }

    private func bufferForWhisper(
        _ buffer: [Float], level: Double, rate: Double, generation: Int,
        onText: @escaping @MainActor (String, Bool) -> Void,
        onError: @escaping @MainActor (String) -> Void
    ) {
        if level > 0.0035 { segmentIsVoiced = true }
        samples.append(contentsOf: buffer)
        samplesAtLastDecode += buffer.count
        let limit = Int(rate * (segmentIsVoiced ? 16 : 0.4))
        if samples.count > limit + Int(rate * 0.25) {
            samples.removeFirst(samples.count - limit)
        }
        if appleHasText { return }
        guard segmentIsVoiced, !whisperRunning,
              samples.count >= Int(rate * 1.45), samplesAtLastDecode >= Int(rate * 1.2) else { return }
        let snapshot = Array(samples.suffix(limit))
        let model = whisperModel
        let revision = appleRevision
        whisperRunning = true
        samplesAtLastDecode = 0
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try WhisperDraft.transcribe(snapshot, sampleRate: rate, model: model) }
            }.value
            whisperRunning = false
            guard self.generation == generation, self.appleRevision == revision, !appleHasText else { return }
            switch result {
            case .success(let text):
                if !text.isEmpty { onText(text, false) }
            case .failure(let failure):
                onError(recognitionError ?? failure.localizedDescription)
            }
        }
    }

    func stopListening() {
        generation += 1
        samples.removeAll(keepingCapacity: true)
        appleHasText = false
        segmentIsVoiced = false
        samplesAtLastDecode = 0
        recognitionError = nil
        if tapped {
            engine.inputNode.removeTap(onBus: 0)
            tapped = false
        }
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
    }

    func muteInput() {
        stopListening()
        if engine.isRunning && protectsAgainstEcho { engine.inputNode.isVoiceProcessingInputMuted = true }
    }

    func stop() {
        stopListening()
        stopSpeaking()
        engine.stop()
    }

    func speakWav(_ data: Data, onComplete: @escaping () -> Void) throws -> Bool {
        guard engine.isRunning else { return false }
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".wav")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let file = try AVAudioFile(forReading: url)
        guard file.length > 0, file.length <= Int64(UInt32.max),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                            frameCapacity: AVAudioFrameCount(file.length)) else { return false }
        try file.read(into: buffer)
        stopSpeaking()
        isSpeaking = true
        synthesisFinished = false
        playbackCompleted = onComplete
        play(buffer, id: playbackID)
        synthesisFinished = true
        finishPlaybackIfReady()
        return true
    }

    func speak(_ utterance: AVSpeechUtterance, onComplete: @escaping () -> Void) -> Bool {
        guard engine.isRunning else { return false }
        stopSpeaking()
        let id = playbackID
        isSpeaking = true
        synthesisFinished = false
        playbackCompleted = onComplete
        synthesizer.write(utterance) { [weak self] buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.playbackID == id else { return }
                self.play(pcm, id: id)
            }
        }
        return true
    }

    func stopSpeaking() {
        playbackID += 1
        player.stop()
        synthesizer.stopSpeaking(at: .immediate)
        pendingBuffers = 0
        isSpeaking = false
        playbackCompleted = nil
    }

    private func play(_ input: AVAudioPCMBuffer, id: Int) {
        guard input.frameLength > 0 else {
            synthesisFinished = true
            finishPlaybackIfReady()
            return
        }
        let capacity = AVAudioFrameCount(ceil(Double(input.frameLength) * playbackFormat.sampleRate / input.format.sampleRate)) + 64
        guard let converter = AVAudioConverter(from: input.format, to: playbackFormat),
              let output = AVAudioPCMBuffer(pcmFormat: playbackFormat, frameCapacity: capacity) else { return }
        var supplied = false
        var conversionError: NSError?
        let status = converter.convert(to: output, error: &conversionError) { _, outStatus in
            if supplied {
                outStatus.pointee = .endOfStream
                return nil
            }
            supplied = true
            outStatus.pointee = .haveData
            return input
        }
        guard status != .error, output.frameLength > 0 else { return }
        pendingBuffers += 1
        player.scheduleBuffer(output, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.playbackID == id else { return }
                self.pendingBuffers -= 1
                self.finishPlaybackIfReady()
            }
        }
        if !player.isPlaying { player.play() }
    }

    private func finishPlaybackIfReady() {
        guard synthesisFinished, pendingBuffers == 0 else { return }
        isSpeaking = false
        let completion = playbackCompleted
        playbackCompleted = nil
        completion?()
    }

    enum CaptureError: LocalizedError {
        case unavailable
        case noInput

        var errorDescription: String? {
            switch self {
            case .unavailable: "El reconocimiento de español sin conexión no está disponible en esta Mac."
            case .noInput: "No hay una entrada de micrófono activa. Revisá Sonido → Entrada en Ajustes."
            }
        }
    }
}
