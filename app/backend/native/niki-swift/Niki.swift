import SwiftUI
import AppKit
import AVFoundation

struct ChatLine: Identifiable {
    var id = UUID()
    let role: String
    var text: String
    var sources: [URL] = []
}

@MainActor final class NikiModel: NSObject, ObservableObject {
    @Published var lines: [ChatLine] = []
    /// Lo que pediste que Hestia recuerde ("recordá que…"). Se guarda en la Mac.
    @Published var memoryNotes: [String] = []
    private let memory = ChatMemory.standard
    @Published var input = ""
    @Published var busy = false
    @Published private(set) var liveReply = ""
    @Published var recording = false
    @Published var voiceLevel: Double = 0
    @Published var error: String?
    @Published var expanded = false
    @Published var inCall = false
    @Published var useHermes = false
    @Published var webSearchEnabled = true {
        didSet { UserDefaults.standard.set(webSearchEnabled, forKey: "hestia.webSearch") }
    }
    @Published var hybridRouting = false {
        didSet { UserDefaults.standard.set(hybridRouting, forKey: "hestia.hybridRouting") }
    }
    @Published private(set) var approval: HermesApproval?
    @Published private(set) var calendarDay: Date?
    private var reopenChatAfterCall = false
    private let hermes = HermesBridge()
    private let sessionID = UUID().uuidString
    var canUseHermes: Bool { hermes != nil }
    var resizePanel: ((Bool, Bool) -> Void)?
    @Published private(set) var transcript = ""
    @Published private(set) var stableCaption = ""
    @Published private(set) var provisionalCaption = ""
    private var draft = TranscriptDraft()
    private var voiceEvidenceAt: ContinuousClock.Instant?
    private var firstPartialAt: ContinuousClock.Instant?
    private var finalTranscriptAt: ContinuousClock.Instant?
    @Published var speechLanguage: SpeechLanguage = .spanish {
        didSet { UserDefaults.standard.set(speechLanguage.rawValue, forKey: "hestia.speechLanguage") }
    }
    @Published private(set) var muted = false
    private let capture = LiveSpeech()
    private var endpointTimer: Timer?
    private var endpoint = VoiceEndpoint()
    private var latestLevel = 0.0
    @Published var diagnosticsEnabled = false
    @Published private(set) var diagnostics = HestiaDiagnostics.Snapshot()
    private var interruption = VoiceInterruption()
    private let assumeHeadphones = ProcessInfo.processInfo.environment["NIKI_ASSUME_HEADPHONES"] == "1"
    private var duplexCapture: Bool { capture.protectsAgainstEcho || assumeHeadphones }
    private var mayInterruptReply: Bool {
        guard isVoiceReply, busy || speakingChunk || preparingVoice || speaker.isSpeaking || capture.isSpeaking else { return false }
        return (!capture.isSpeaking && !speaker.isSpeaking) || duplexCapture
    }
    private var replyTask: Task<Void, Never>?
    private var isVoiceReply = false
    private var pendingVoice: [String] = []
    private var pendingVoiceTrace: VoiceTurnTrace?
    private var activeVoiceTrace: VoiceTurnTrace?
    private let adaptiveEndpoint = ProcessInfo.processInfo.environment["HESTIA_ADAPTIVE_TURNS"] == "1"
    private let earlyEndpoint = ProcessInfo.processInfo.environment["NIKI_EXPERIMENT_EARLY_ENDPOINT"] == "1"
    private var captureGeneration = 0
    private var callGeneration = 0
    private let speaker = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?
    private var voiceSynthesis: Task<Void, Never>?
    private var queuedSpeech: [String] = []
    private var prefetchedSpeech: (text: String, language: SpeechLanguage, work: Task<Data, Error>)?
    private var spokenLineID: UUID?
    private var spokenSources: [URL] = []
    private var speakingChunk = false
    @Published private(set) var preparingVoice = false
    @Published var voiceStyle: VoiceStyle = .conversation {
        didSet { UserDefaults.standard.set(voiceStyle.rawValue, forKey: "niki.voiceStyle") }
    }
    private let base = URL(string: ProcessInfo.processInfo.environment["NIKI_AI_URL"] ?? "http://127.0.0.1:11434")!
    private let modelOverride = ProcessInfo.processInfo.environment["NIKI_AI_MODEL"]
    @Published private(set) var installedModels: Set<String> = []
    private var lastModelRefresh: ContinuousClock.Instant?
    private var warmingModel: String?
    private var lastWarm: (model: String, time: ContinuousClock.Instant)?
    @Published var preferredModel = "" {
        didSet { UserDefaults.standard.set(preferredModel, forKey: "niki.localModel") }
    }
    @Published var romanticTone = true {
        didSet { UserDefaults.standard.set(romanticTone, forKey: "niki.romanticTone") }
    }
    @Published var readTextReplies = false {
        didSet { UserDefaults.standard.set(readTextReplies, forKey: "niki.readTextReplies") }
    }

    static let localChoices: [(id: String, name: String)] = [
        ("dolphin3:latest", "Dolphin 3 · 8B"),
        ("dolphin-phi:latest", "Dolphin Phi · 2,7B"),
        ("llama3.2:3b", "Llama 3.2 · 3B"),
    ]
    var model: String {
        if let modelOverride { return modelOverride }
        if !preferredModel.isEmpty { return preferredModel }
        return installedModels.contains("dolphin3:latest") ? "dolphin3:latest" : "dolphin-phi:latest"
    }

    private var usesLocalOllama: Bool {
        base.scheme == "http" && base.host == "127.0.0.1" && base.port == 11434
    }

    func refreshLocalModels(force: Bool = false) async {
        guard modelOverride == nil, usesLocalOllama else { return }
        if !force, let lastModelRefresh, lastModelRefresh.duration(to: .now) < .seconds(30) { return }
        lastModelRefresh = .now
        struct Tags: Decodable {
            struct Model: Decodable { let name: String }
            let models: [Model]
        }
        var request = URLRequest(url: base.appending(path: "api/tags"))
        request.timeoutInterval = 2
        if let (data, response) = try? await URLSession.shared.data(for: request),
           (response as? HTTPURLResponse)?.statusCode == 200,
           let tags = try? JSONDecoder().decode(Tags.self, from: data) {
            installedModels = Set(tags.models.map(\.name))
        }
    }

    func warmLocalModel() async {
        guard usesLocalOllama, (!useHermes || hybridRouting), !busy, warmingModel == nil else { return }
        await refreshLocalModels()
        guard (!useHermes || hybridRouting), !busy, warmingModel == nil else { return }
        let name = model
        guard Self.localChoices.contains(where: { $0.id == name }) else { return }
        if let lastWarm, lastWarm.model == name, lastWarm.time.duration(to: .now) < .seconds(240) { return }
        var request = URLRequest(url: base.appending(path: "api/generate"))
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Misma ventana y mismo keep_alive que la charla: si cambian, Ollama recarga el modelo.
        request.httpBody = try? JSONSerialization.data(withJSONObject: OllamaChat.warmBody(model: name))
        warmingModel = name
        defer { warmingModel = nil }
        if let (_, response) = try? await URLSession.shared.data(for: request),
           (response as? HTTPURLResponse)?.statusCode == 200 {
            lastWarm = (name, .now)
        }
    }

    override init() {
        super.init()
        if let value = UserDefaults.standard.string(forKey: "hestia.speechLanguage"),
           let language = SpeechLanguage(rawValue: value) { speechLanguage = language }
        webSearchEnabled = UserDefaults.standard.object(forKey: "hestia.webSearch") as? Bool ?? true
        hybridRouting = UserDefaults.standard.bool(forKey: "hestia.hybridRouting")
        romanticTone = UserDefaults.standard.object(forKey: "niki.romanticTone") as? Bool ?? true
        preferredModel = UserDefaults.standard.string(forKey: "niki.localModel") ?? ""
        readTextReplies = UserDefaults.standard.bool(forKey: "niki.readTextReplies")
        if let saved = UserDefaults.standard.string(forKey: "niki.voiceStyle"),
           let style = VoiceStyle(rawValue: saved) { voiceStyle = style }
        lines = memory.loadConversation().map { ChatLine(role: $0.role, text: $0.text, sources: $0.sources) }
        memoryNotes = memory.loadNotes()
    }

    /// Guarda la charla en la Mac para que siga ahí al volver a abrir Hestia.
    private func persistConversation() {
        memory.saveConversation(lines.map { ChatMemory.SavedLine(role: $0.role, text: $0.text, sources: $0.sources) })
    }

    func newConversation() {
        guard !busy else { return }
        lines = []
        error = nil
        persistConversation()
    }

    func forgetNotes() {
        memoryNotes = []
        memory.saveNotes([])
    }

    func speakText(_ text: String) {
        speakText(text, trace: nil)
    }

    private func speakText(
        _ text: String, trace: VoiceTurnTrace?, prepared: Task<Data, Error>? = nil,
        onComplete: (() -> Void)? = nil
    ) {
        let text = SpokenReply.clean(text)
        guard !text.isEmpty else { trace?.finish(.failed); onComplete?(); return }
        voiceSynthesis?.cancel()
        capture.stopSpeaking()
        speaker.stopSpeaking(at: .immediate)
        audioPlayer?.stop()
        preparingVoice = false
        let style = voiceStyle
        let language = speechLanguage
        guard style != .system else { speakSystem(text, trace: trace, onComplete: onComplete); return }
        preparingVoice = true
        voiceSynthesis = Task {
            do {
                let data: Data
                if let prepared {
                    data = try await withTaskCancellationHandler {
                        try await prepared.value
                    } onCancel: {
                        prepared.cancel()
                    }
                } else {
                    data = try await NeuralVoice.shared.synthesize(text, style: style, language: language)
                }
                try Task.checkCancellation()
                trace?.mark(.firstWAV)
                preparingVoice = false
                if inCall {
                    let resume = recording && !duplexCapture
                    if resume { stopCapture(keepTranscript: true) }
                    if capture.speakWav(data, onComplete: { [weak self] in
                        guard let self else { return }
                        if resume && self.inCall && !self.muted { self.startCapture() }
                        onComplete?()
                        self.sendPendingVoice()
                    }) {
                        trace?.mark(.playbackHandoff)
                        trace?.finish(.scheduled)
                        prepareNextSpeechChunk()
                        return
                    }
                    if resume { startCapture() }
                    speakSystem(text, trace: trace, onComplete: onComplete)
                    return
                }
                let player = try AVAudioPlayer(data: data)
                guard player.play() else { throw NeuralVoice.VoiceError.failed }
                audioPlayer = player
            } catch {
                guard !Task.isCancelled else { return }
                preparingVoice = false
                self.error = "No se pudo usar \(style.title). Se usó la voz de macOS."
                if inCall && !muted && !recording { startCapture() }
                speakSystem(text, trace: trace, onComplete: onComplete)
            }
        }
    }

    private func speakSystem(_ text: String, trace: VoiceTurnTrace?, onComplete: (() -> Void)? = nil) {
        trace?.finish(.systemRequested)
        speaker.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = speechLanguage.locales.lazy.compactMap { AVSpeechSynthesisVoice(language: $0) }.first
        utterance.rate = 0.48
        if inCall {
            let resumeCapture = recording && !duplexCapture
            if resumeCapture { stopCapture(keepTranscript: true) }
            if capture.speak(utterance, onComplete: { [weak self] in
                guard let self else { return }
                if resumeCapture && self.inCall && !self.muted { self.startCapture() }
                onComplete?()
                self.sendPendingVoice()
            }) { return }
            if resumeCapture { startCapture() }
        }
        speaker.speak(utterance)
        if let onComplete {
            voiceSynthesis = Task {
                do {
                    try await Task.sleep(for: .milliseconds(100))
                    while speaker.isSpeaking { try await Task.sleep(for: .milliseconds(80)) }
                    onComplete()
                    sendPendingVoice()
                } catch {}
            }
        }
    }

    private func enqueueSpeech(_ phrases: [String]) {
        queuedSpeech.append(contentsOf: phrases.map(SpokenReply.clean).filter { !$0.isEmpty })
        playNextSpeechChunk()
        prepareNextSpeechChunk()
    }

    private func prepareNextSpeechChunk() {
        guard voiceStyle == .conversation, speakingChunk, capture.isSpeaking,
              prefetchedSpeech == nil, let next = queuedSpeech.first else { return }
        let language = speechLanguage
        prefetchedSpeech = (next, language, Task {
            try await NeuralVoice.shared.synthesize(next, style: .conversation, language: language)
        })
    }

    private func playNextSpeechChunk() {
        guard inCall, !speakingChunk, !queuedSpeech.isEmpty else { return }
        speakingChunk = true
        let next = queuedSpeech.removeFirst()
        let prepared = prefetchedSpeech
        prefetchedSpeech = nil
        let canReuse = voiceStyle == .conversation && prepared?.language == speechLanguage && prepared?.text == next
        let matchingWork = canReuse ? prepared?.work : nil
        if matchingWork == nil { prepared?.work.cancel() }
        activeVoiceTrace?.mark(.firstPhrase)
        speakText(next, trace: activeVoiceTrace, prepared: matchingWork) { [weak self] in
            guard let self else { return }
            recordSpokenPhrase(next)
            speakingChunk = false
            playNextSpeechChunk()
        }
    }

    private func recordSpokenPhrase(_ phrase: String) {
        if let index = lines.lastIndex(where: { $0.id == spokenLineID }) {
            lines[index].text += " " + phrase
        } else {
            let line = ChatLine(role: "assistant", text: phrase, sources: spokenSources)
            spokenLineID = line.id
            lines.append(line)
        }
        persistConversation()
    }

    func send(_ value: String? = nil, speak: Bool = false, trace: VoiceTurnTrace? = nil) {
        let message = (value ?? input).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !busy else { return }
        lines.append(ChatLine(role: "user", text: message))
        input = ""
        error = nil
        if let note = ChatMemory.noteToRemember(in: message) {
            memoryNotes = ChatMemory.capped(memoryNotes.filter { $0 != note } + [note])
            memory.saveNotes(memoryNotes)
        }
        persistConversation()
        if let day = CalendarRequest.date(for: message) {
            trace?.dispatch(.calendar)
            trace?.finish(.calendar)
            calendarDay = day
            resizePanel?(false, inCall)
            return
        }
        let wantsWeb = HestiaRoute.requiresWeb(message)
        if wantsWeb && (!webSearchEnabled || hermes == nil) {
            error = webSearchEnabled ? "La búsqueda necesita el puente de Hermes." : "La búsqueda web está desactivada en Ajustes."
            trace?.finish(.failed)
            return
        }
        busy = true
        liveReply = ""
        let generation = callGeneration
        isVoiceReply = speak
        if speak {
            spokenLineID = nil
            spokenSources = []
        }
        let bridge = wantsWeb || HestiaRoute.useHermes(message, enabled: useHermes, hybrid: hybridRouting) ? hermes : nil
        trace?.dispatch(bridge == nil ? .local : .hermes)
        replyTask = Task {
            defer {
                if !Task.isCancelled && (!speak || generation == callGeneration) {
                    replyTask = nil
                    approval = nil
                    busy = false
                    liveReply = ""
                    persistConversation()
                    sendPendingVoice()
                }
            }
            do {
                let answer: String
                let streamSpokenReply = speak && bridge == nil
                var speechChunks = SpeechChunks()
                if let hermes = bridge {
                    // La charla ahora se guarda entre aperturas; a Hermes le llegan los últimos 40 mensajes.
                    let history = wantsWeb ? [] : lines.suffix(40).map { ["role": $0.role, "content": $0.text] }
                    answer = try await hermes.reply(input: message, messages: history, sessionID: sessionID, voice: speak, webSearch: wantsWeb) { [weak self] approval in
                        guard let self, !Task.isCancelled else { return }
                        self.approval = approval
                        if approval != nil {
                            expanded = true
                            resizePanel?(true, inCall)
                        }
                    } onProgress: { _ in
                    } onText: { [weak self] partial in
                        guard !Task.isCancelled else { return }
                        if !partial.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { trace?.mark(.firstText) }
                        self?.liveReply = partial
                    }
                } else {
                let model = self.model
                // Con Ollama en la Mac se usa su API nativa, que deja pedir la ventana de
                // contexto. Con otro servidor compatible con OpenAI se sigue usando /v1.
                let native = usesLocalOllama
                var request = URLRequest(url: native ? base.appending(path: "api/chat") : base.appendingPathComponent("v1/chat/completions"))
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                if let key = ProcessInfo.processInfo.environment["NIKI_AI_API_KEY"], !key.isEmpty {
                    request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
                }
                let maxTokens = speak ? 150 : 500
                let persona = ([HestiaPersona.bundled.instructions(model: model, romantic: romanticTone, voice: speak)]
                    + [ChatMemory.instructions(for: memoryNotes)].compactMap { $0 }).joined(separator: "\n\n")
                // Entra todo lo que cabe en la ventana, empezando por lo más reciente y
                // siempre con la pregunta actual, en vez de un número fijo de mensajes.
                let budget = LocalHistory.characterBudget(
                    contextLength: OllamaChat.contextLength(for: model), maxTokens: maxTokens,
                    systemCharacters: persona.utf8.count)
                let history = LocalHistory.trim(lines.map { (role: $0.role, text: $0.text) }, budget: budget)
                let messages = [["role": "system", "content": persona]] + history.map { ["role": $0.role, "content": $0.text] }
                request.timeoutInterval = 120
                request.httpBody = try JSONSerialization.data(withJSONObject: native
                    ? OllamaChat.body(model: model, messages: messages, maxTokens: maxTokens)
                    : ["model": model, "messages": messages, "stream": true, "max_tokens": maxTokens])
                let (bytes, response) = try await URLSession.shared.bytes(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                      native || http.mimeType == "text/event-stream" else {
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    throw Failure.message("El modelo local no pudo abrir la respuesta (HTTP \(status)).")
                }
                var complete = false
                var draft = ""
                var paint = StreamPaint()
                for try await line in bytes.lines {
                    try Task.checkCancellation()
                    let event = try native ? OllamaChat.decode(line) : ChatStream.decode(line)
                    if event == .done {
                        complete = true
                        break
                    }
                    if case .text(let fragment) = event {
                        if !fragment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { trace?.mark(.firstText) }
                        draft += fragment
                        if streamSpokenReply { enqueueSpeech(speechChunks.push(fragment)) }
                        if paint.shouldPaint() { liveReply = draft }
                    }
                }
                guard complete else { throw Failure.message("La respuesta del modelo se cortó antes de terminar.") }
                answer = draft
                }
                try Task.checkCancellation()
                guard !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.message("Hermes no devolvió una respuesta.") }
                guard !answer.contains("[[exec_status:sin_acciones|hermes]]") else { throw Failure.message(answer.replacingOccurrences(of: "[[exec_status:sin_acciones|hermes]]", with: "").trimmingCharacters(in: .whitespacesAndNewlines)) }
                let visibleAnswer = answer
                    .replacingOccurrences(of: "[[exec_status:verificada|hermes]]", with: "")
                    .replacingOccurrences(of: "[[exec_status:parcial|hermes]]", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let sources = wantsWeb ? SpokenReply.sources(in: visibleAnswer) : []
                if speak {
                    spokenSources = sources
                    enqueueSpeech([streamSpokenReply ? speechChunks.finish() : visibleAnswer])
                } else {
                    lines.append(ChatLine(role: "assistant", text: visibleAnswer, sources: sources))
                    if readTextReplies && !inCall { speakText(visibleAnswer) }
                }
            } catch {
                trace?.finish(Task.isCancelled ? .cancelled : .failed)
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    func closeCalendar() {
        calendarDay = nil
        resizePanel?(expanded, inCall)
    }

    func stopReply() {
        replyTask?.cancel()
        replyTask = nil
        isVoiceReply = false
        approval = nil
        busy = false
        liveReply = ""
        stopSpeaking()
    }

    func resolveApproval(allow: Bool) {
        guard let approval, let hermes else { return }
        self.approval = nil
        Task {
            do { try await hermes.resolve(approval, allow: allow) }
            catch {
                guard busy else { return }
                self.error = error.localizedDescription
                self.approval = approval
            }
        }
    }

    func toggleVoice() {
        if inCall {
            toggleMute()
            return
        }

        reopenChatAfterCall = expanded
        inCall = true
        expanded = false
        calendarDay = nil
        muted = false
        error = nil
        resizePanel?(expanded, true)
        let generation = callGeneration
        Task {
            let allowed = await LiveSpeech.authorize()
            guard generation == callGeneration, inCall, !muted else { return }
            guard allowed else {
                muted = true
                error = "Habilitá Micrófono y Reconocimiento de voz en Privacidad y seguridad."
                resizePanel?(expanded, true)
                return
            }
            startCapture()
            if recording, voiceStyle == .conversation {
                let language = speechLanguage
                Task { await NeuralVoice.shared.warmConversation(language: language) }
            }
        }
    }

    func toggleMute() {
        guard inCall else { return }
        muted.toggle()
        if muted {
            stopCapture(keepTranscript: true)
            capture.muteInput()
        } else {
            let generation = callGeneration
            Task {
                let allowed = await LiveSpeech.authorize()
                guard generation == callGeneration, inCall, !muted else { return }
                if allowed { startCapture() }
                else {
                    muted = true
                    error = "Habilitá Micrófono y Reconocimiento de voz en Privacidad y seguridad."
                    resizePanel?(expanded, true)
                }
            }
        }
    }

    private func startCapture() {
        stopCapture(keepTranscript: true)
        let priorText = transcript
        let generation = captureGeneration
        do {
            try capture.start(language: speechLanguage, onLevel: { [weak self] level in
                guard let self, generation == captureGeneration else { return }
                latestLevel = level
                if voiceEvidenceAt == nil && level > 0.0035 { voiceEvidenceAt = .now }
                interruption.observe(level, duringReply: mayInterruptReply)
            }, onText: { [weak self] text, final in
                guard let self, generation == captureGeneration else { return }
                let clean = VoiceEndpoint.spokenText(text)
                if !clean.isEmpty {
                    if final { finalTranscriptAt = .now }
                    else if firstPartialAt == nil { firstPartialAt = .now }
                }
                draft.update(clean, final: final)
                let nextText = [priorText, clean].filter { !$0.isEmpty }.joined(separator: " ")
                stableCaption = [priorText, draft.stable].filter { !$0.isEmpty }.joined(separator: " ")
                provisionalCaption = draft.provisional
                let changed = nextText != transcript
                if changed { endpoint.speechChanged() }
                transcript = nextText
                if changed && !nextText.isEmpty && mayInterruptReply && interruption.consumeTranscriptEvidence() {
                    stopReply()
                }
                if final {
                    if nextText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { startCapture() }
                    else { submitVoice(trigger: .recognizer) }
                }
            }, onError: { [weak self] issue in
                guard let self else { return }
                stopCapture(keepTranscript: true)
                capture.muteInput()
                muted = true
                error = "Reconocimiento de voz: " + issue
                resizePanel?(expanded, true)
            })
            recording = true
            endpoint.speechChanged()
            endpointTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.checkVoiceLevel() }
            }
        } catch {
            muted = true
            capture.muteInput()
            self.error = error.localizedDescription
        }
        resizePanel?(expanded, inCall)
    }

    func refreshDiagnostics() {
        guard diagnosticsEnabled else { return }
        diagnostics = HestiaDiagnostics.Snapshot(
            input: Array((diagnostics.input + [latestLevel]).suffix(60)),
            playback: capture.isSpeaking || speaker.isSpeaking,
            echoProtection: capture.protectsAgainstEcho,
            dropped: capture.inputDrops, phrases: queuedSpeech.count,
            buffers: capture.queuedOutputBuffers, marks: activeVoiceTrace?.marks ?? [:],
            residentBytes: HestiaDiagnostics.residentBytes()
        )
    }

    private func checkVoiceLevel() {
        guard recording else { return }
        voiceLevel = min(1, latestLevel * 14)
        let clearBoundary = earlyEndpoint && (transcript.hasSuffix("?") || transcript.hasSuffix("!"))
        if endpoint.shouldSend(level: latestLevel, hasText: !transcript.isEmpty,
                               clearBoundary: clearBoundary, hypothesis: adaptiveEndpoint ? transcript : nil) {
            submitVoice(trigger: .silence)
        }
        sendPendingVoice()
    }

    func submitVoice(trigger: VoiceTurnTrace.Trigger = .manual) {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard inCall, !text.isEmpty else { return }
        if pendingVoice.isEmpty {
            pendingVoiceTrace = VoiceTurnTrace.start(trigger: trigger, evidence: endpoint.lastSpeech, visible: diagnosticsEnabled)
            if let voiceEvidenceAt { pendingVoiceTrace?.mark(.firstVoiceEvidence, at: voiceEvidenceAt) }
            if let firstPartialAt { pendingVoiceTrace?.mark(.firstPartial, at: firstPartialAt) }
            if let finalTranscriptAt { pendingVoiceTrace?.mark(.asrFinal, at: finalTranscriptAt) }
            pendingVoiceTrace?.mark(.endpoint)
        }
        pendingVoice.append(text)
        clearTranscript()
        if !muted { startCapture() }
        sendPendingVoice()
    }

    private func sendPendingVoice() {
        guard inCall, !busy, !preparingVoice, !speakingChunk, !speaker.isSpeaking, !capture.isSpeaking, !pendingVoice.isEmpty else { return }
        let text = pendingVoice.joined(separator: "\n")
        pendingVoice.removeAll()
        activeVoiceTrace = pendingVoiceTrace
        pendingVoiceTrace = nil
        send(text, speak: true, trace: activeVoiceTrace)
    }

    private func stopCapture(keepTranscript: Bool = false) {
        captureGeneration += 1
        endpointTimer?.invalidate()
        endpointTimer = nil
        capture.stopListening()
        recording = false
        voiceLevel = 0
        latestLevel = 0
        interruption.reset()
        draft = TranscriptDraft()
        if !keepTranscript { clearTranscript() }
    }

    private func clearTranscript() {
        transcript = ""
        stableCaption = ""
        provisionalCaption = ""
        voiceEvidenceAt = nil
        firstPartialAt = nil
        finalTranscriptAt = nil
    }

    func stopSpeaking() {
        activeVoiceTrace?.finish(.cancelled)
        activeVoiceTrace = nil
        queuedSpeech.removeAll()
        prefetchedSpeech?.work.cancel()
        prefetchedSpeech = nil
        speakingChunk = false
        voiceSynthesis?.cancel()
        preparingVoice = false
        audioPlayer?.stop()
        capture.stopSpeaking()
        speaker.stopSpeaking(at: .immediate)
        if inCall && !muted && !recording { startCapture() }
        sendPendingVoice()
    }

    func endCall() {
        callGeneration += 1
        inCall = false
        diagnostics = HestiaDiagnostics.Snapshot()
        expanded = reopenChatAfterCall
        pendingVoice.removeAll()
        pendingVoiceTrace?.finish(.cancelled)
        pendingVoiceTrace = nil
        activeVoiceTrace?.finish(.cancelled)
        activeVoiceTrace = nil
        queuedSpeech.removeAll()
        prefetchedSpeech?.work.cancel()
        prefetchedSpeech = nil
        speakingChunk = false
        if isVoiceReply { stopReply() }
        voiceSynthesis?.cancel()
        preparingVoice = false
        audioPlayer?.stop()
        stopCapture()
        capture.stop()
        speaker.stopSpeaking(at: .immediate)
        muted = false
        resizePanel?(expanded, false)
    }
    enum Failure: LocalizedError { case message(String); var errorDescription: String? { if case .message(let text) = self { return text }; return nil } }
}

struct Orb: View {
    let audioLevel: Double
    let listening: Bool
    let thinking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { timeline in
        Canvas { context, size in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let yaw = time.truncatingRemainder(dividingBy: 40) * .pi / 20
            let pitch = 0.32 + (reduceMotion ? 0 : 0.16 * sin(yaw * 2))
            let radiusScale = reduceMotion ? 14 : 14 + audioLevel * 2
            let count = 220
            let goldenAngle = Double.pi * (3 - sqrt(5.0))
            let points = (0..<count).map { index -> (Double, Double, Double) in
                let y = 1.0 - 2.0 * (Double(index) + 0.5) / Double(count)
                let radius = sqrt(max(0, 1 - y * y))
                let angle = Double(index) * goldenAngle
                let x = cos(angle) * radius
                let z = sin(angle) * radius
                let rotatedX = x * cos(yaw) + z * sin(yaw)
                let rotatedZ = -x * sin(yaw) + z * cos(yaw)
                let rotatedY = y * cos(pitch) - rotatedZ * sin(pitch)
                let depth = y * sin(pitch) + rotatedZ * cos(pitch)
                return (rotatedX, rotatedY, depth)
            }.sorted { $0.2 < $1.2 }
            for (index, point) in points.enumerated() {
                let perspective = 2.8 / (2.8 - point.2 * 0.45)
                let opacity = 0.13 + (listening ? 0.84 : thinking ? 0.55 : 0.73) * ((point.2 + 1) / 2)
                let symbol = [".", ":", "*", "+"][index % 4]
                let label = Text(symbol).font(.system(size: 4.5 + 1.5 * ((point.2 + 1) / 2), weight: .bold, design: .monospaced)).foregroundColor(Color.pink.opacity(opacity))
                context.draw(label, at: CGPoint(x: size.width / 2 + point.0 * perspective * radiusScale, y: size.height / 2 + point.1 * perspective * radiusScale))
            }
        }
            .frame(width: 36, height: 36).shadow(color: .pink.opacity(0.4), radius: 5)
            .accessibilityLabel("Hestia")
        }
    }
}
struct ContentView: View {
    @ObservedObject var model: NikiModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motion: Animation? { reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.82) }
    private func approvalCard(_ approval: HermesApproval) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(approval.title).fontWeight(.semibold)
            Text(approval.detail).textSelection(.enabled).lineLimit(3)
            HStack {
                Button("Rechazar") { model.resolveApproval(allow: false) }
                Button("Permitir una vez") { model.resolveApproval(allow: true) }
                    .disabled(!approval.choices.contains("once"))
            }
        }.padding(12).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Orb(audioLevel: model.voiceLevel, listening: model.recording, thinking: model.busy).frame(width: 48, height: 48)
                    .glassEffect(.regular, in: .circle)
                Button {
                    if model.calendarDay != nil { model.closeCalendar() }
                    else { model.expanded.toggle() }
                    model.resizePanel?(model.expanded, model.inCall)
                } label: { Image(systemName: "bubble.left.and.text.bubble.right").font(.system(size: 17, weight: .medium)).frame(width: 48, height: 48).contentShape(Circle()) }
                .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).help("Conversación").disabled(model.inCall)
                Button { model.toggleVoice() } label: {
                    Image(systemName: model.recording ? "mic.fill" : "waveform")
                        .font(.system(size: 17, weight: .medium)).foregroundStyle(model.recording ? Color.pink : Color.primary)
                        .frame(width: 48, height: 48).contentShape(Circle())
                }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle)
                    .help(model.recording ? "Terminar mensaje de voz" : "Hablar con Hestia").disabled(model.busy)
            }
            if model.inCall {
                HStack(spacing: 12) {
                    Circle().fill(model.recording ? Color.pink : Color.secondary).frame(width: 7, height: 7)
                    if model.recording {
                        HStack(spacing: 2) {
                            ForEach(0..<5) { index in
                                Capsule().fill(Color.pink.opacity(0.8))
                                    .frame(width: 3, height: 4 + CGFloat(model.voiceLevel) * CGFloat([9, 16, 23, 16, 9][index]))
                            }
                        }.frame(height: 26).animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: model.voiceLevel)
                            .accessibilityLabel("Nivel de voz")
                    }
                    Spacer()
                    Button(model.muted ? "Activar micrófono" : "Mutear") { model.toggleMute() }
                    Button("Enviar") { model.submitVoice() }.disabled(model.transcript.isEmpty)
                    Button { model.stopReply() } label: { Image(systemName: "speaker.slash") }.help("Interrumpir a Hestia")
                    Button { model.endCall() } label: { Image(systemName: "phone.down.fill").foregroundStyle(.red) }.help("Terminar llamada")
                }.buttonStyle(.plain).padding(.horizontal, 16).frame(height: 44)
                    .glassEffect(.regular, in: .capsule)
                    .transition(.opacity.combined(with: .offset(y: -6)))
                if !model.transcript.isEmpty || !model.liveReply.isEmpty {
                    let separator = model.stableCaption.isEmpty || model.provisionalCaption.isEmpty ? "" : " "
                    VStack(alignment: .leading, spacing: 6) {
                        if !model.transcript.isEmpty {
                            Text("\(Text(model.stableCaption))\(Text(separator + model.provisionalCaption).foregroundStyle(.secondary))")
                                .lineLimit(3)
                        }
                        if !model.liveReply.isEmpty {
                            Text(model.liveReply).foregroundStyle(.pink).lineLimit(3)
                        }
                    }.font(.callout).frame(width: 322, alignment: .leading).padding(12)
                        .glassEffect(.regular, in: .rect(cornerRadius: 16))
                }
                if let approval = model.approval { approvalCard(approval).frame(width: 350) }
            }
            if let day = model.calendarDay {
                CalendarCard(day: day) { model.closeCalendar() }
                    .id(day)
                    .transition(.opacity.combined(with: .offset(y: -6)))
            } else if model.expanded && !model.inCall {
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Text("Conversación").font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Menu {
                            Picker("Modelo local", selection: $model.preferredModel) {
                                Text("Dolphin automático").tag("")
                                ForEach(NikiModel.localChoices.filter { model.installedModels.contains($0.id) }, id: \.id) { option in
                                    Text(option.name).tag(option.id)
                                }
                            }
                            Button("Actualizar modelos") { Task { await model.refreshLocalModels(force: true); await model.warmLocalModel() } }
                        } label: {
                            Image(systemName: "cpu")
                        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                            .help("Modelo local: " + model.model).accessibilityLabel("Elegir modelo local")
                            .disabled(model.busy || model.useHermes)
                        Menu {
                            Toggle("Tono romántico", isOn: $model.romanticTone)
                            Toggle("Buscar en internet cuando lo pidas", isOn: $model.webSearchEnabled)
                            Toggle("Hermes solo para solicitudes explícitas", isOn: $model.hybridRouting)
                                .disabled(!model.canUseHermes)
                            Toggle("Leer también las respuestas escritas", isOn: $model.readTextReplies)
                            Divider()
                            Picker("Idioma del micrófono", selection: $model.speechLanguage) {
                                ForEach(SpeechLanguage.allCases) { language in Text(language.title).tag(language) }
                            }
                            Picker("Voz", selection: $model.voiceStyle) {
                                ForEach(VoiceStyle.allCases) { style in Text(style.title).tag(style) }
                            }
                            Divider()
                            Button("Nueva conversación") { model.newConversation() }
                                .disabled(model.busy || model.lines.isEmpty)
                            Button("Olvidar lo que te pedí recordar (\(model.memoryNotes.count))") { model.forgetNotes() }
                                .disabled(model.memoryNotes.isEmpty)
                        } label: {
                            Image(systemName: "waveform")
                        }.menuStyle(.borderlessButton).menuIndicator(.hidden)
                            .fixedSize().help("Elegir voz").accessibilityLabel("Elegir voz")
                        Button {
                            model.useHermes.toggle()
                        } label: {
                            Image(systemName: model.useHermes ? "checkmark.circle.fill" : "xmark.circle")
                                .foregroundStyle(model.useHermes ? Color.green : Color.secondary)
                                .frame(width: 30, height: 30)
                                .contentShape(Rectangle())
                        }
                        .help(model.useHermes ? "Hermes activado" : "Hermes desactivado")
                        .accessibilityLabel(model.useHermes ? "Desactivar Hermes" : "Activar Hermes")
                        .disabled(model.busy || !model.canUseHermes)
                        Button {
                            model.expanded = false
                            model.resizePanel?(false, model.inCall)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(width: 30, height: 30)
                                .contentShape(Rectangle())
                        }.help("Cerrar conversación")
                    }.buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 8)
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 18) {
                                if model.lines.isEmpty && model.transcript.isEmpty {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(model.romanticTone ? "Hola, mi vida." : "Hola, soy Hestia.")
                                            .font(.title2.weight(.semibold))
                                        Text("Estoy acá contigo.").foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(16)
                                        .background(.pink.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
                                }
                                ForEach(model.lines) { line in
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack {
                                            Spacer()
                                            if line.role == "assistant" {
                                                Button { model.speakText(line.text) } label: { Image(systemName: "speaker.wave.2").font(.caption) }
                                                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Escuchar respuesta")
                                            }
                                            Button {
                                                NSPasteboard.general.clearContents()
                                                NSPasteboard.general.setString(line.text, forType: .string)
                                            } label: { Image(systemName: "document.on.document").font(.caption) }
                                                .buttonStyle(.plain).foregroundStyle(.secondary).help("Copiar mensaje")
                                        }
                                        Text(line.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                                        ForEach(line.sources, id: \.self) { source in
                                            Link(source.host ?? source.absoluteString, destination: source)
                                                .font(.caption)
                                                .help(source.absoluteString)
                                        }
                                    }.padding(11)
                                        .background(line.role == "user" ? Color.pink.opacity(0.10) : Color.primary.opacity(0.035),
                                                    in: RoundedRectangle(cornerRadius: 14))
                                        .id(line.id)
                                }
                                if let approval = model.approval { approvalCard(approval) }
                                if model.busy {
                                    VStack(alignment: .leading, spacing: 7) {
                                        HStack(spacing: 7) {
                                            if model.liveReply.isEmpty { ProgressView().controlSize(.mini) }
                                            Spacer()
                                            Button { model.stopReply() } label: { Image(systemName: "stop.circle") }
                                                .buttonStyle(.plain).help("Detener respuesta")
                                                .accessibilityLabel("Detener respuesta")
                                        }
                                        if !model.liveReply.isEmpty {
                                            Text(model.liveReply).textSelection(.enabled)
                                        }
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(11)
                                        .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
                                }
                                Color.clear.frame(height: 1).id("conversation-end")
                                if let error = model.error { Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled) }
                            }.padding(.horizontal, 18).padding(.bottom, 16)
                        }.onChange(of: model.transcript.count) { oldCount, newCount in
                            if oldCount == 0 || newCount / 72 > oldCount / 72 {
                                proxy.scrollTo("conversation-end", anchor: .bottom)
                            }
                        }.onChange(of: model.liveReply.count) { oldCount, newCount in
                            if oldCount == 0 || newCount / 96 > oldCount / 96 {
                                proxy.scrollTo("conversation-end", anchor: .bottom)
                            }
                        }.onChange(of: model.lines.count) { _, _ in if let id = model.lines.last?.id { withAnimation(motion) { proxy.scrollTo(id, anchor: .bottom) } } }
                    }
                    HStack(alignment: .bottom, spacing: 10) {
                        if model.preparingVoice {
                            Button { model.stopSpeaking() } label: {
                                Image(systemName: "speaker.slash")
                            }.buttonStyle(.plain).help("Cancelar voz")
                        }
                        TextField("Escribile a Hestia…", text: $model.input, axis: .vertical).textFieldStyle(.plain).lineLimit(1...4).onSubmit { model.send() }
                        Button { model.send() } label: { Image(systemName: "arrow.up.circle.fill").font(.title2).foregroundStyle(.pink) }.buttonStyle(.plain).disabled(model.busy || model.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }.padding(14).background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16)).padding(12)
                }.frame(width: 360, height: 460).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
                    .transition(.opacity.combined(with: .offset(y: -8)))
                    
            } else if let error = model.error {
                Text(error).font(.caption).foregroundStyle(.red).padding(12).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16))
            }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 8)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: model.inCall)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: model.calendarDay)
            .onChange(of: model.approval?.id) { _, _ in model.resizePanel?(model.expanded, model.inCall) }
            .onChange(of: model.preferredModel) { _, _ in Task { await model.warmLocalModel() } }
            .onChange(of: model.expanded) { _, expanded in
                if expanded { Task { await model.warmLocalModel() } }
            }
            .onChange(of: model.transcript.isEmpty && model.liveReply.isEmpty) { _, _ in
                if model.inCall { model.resizePanel?(model.expanded, true) }
            }
            .onChange(of: model.error) { _, _ in model.resizePanel?(model.expanded, model.inCall) }
    }
}
final class NikiPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: NikiPanel!
    let model = NikiModel()
    let training = LocalTraining()
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let identifier = Bundle.main.bundleIdentifier {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
                where app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                app.terminate()
            }
        }
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let frame = NSRect(x: screen.midX - 195, y: screen.maxY - 80, width: 390, height: 70)
        panel = NikiPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let hosting = NSHostingView(rootView: ContentView(model: model))
        hosting.sizingOptions = []
        panel.contentView = hosting
        model.resizePanel = { [weak self] chat, call in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                guard let self, let panel = self.panel else { return }
                let call = self.model.inCall
                let height: CGFloat
                if self.model.calendarDay != nil { height = (call ? 530 : 468) + (call && self.model.approval != nil ? 180 : 0) }
                else if call {
                    let captions: CGFloat = self.model.transcript.isEmpty && self.model.liveReply.isEmpty ? 0 : 145
                    height = (self.model.approval != nil ? 310 : self.model.error != nil ? 205 : 130) + captions
                }
                else { height = self.model.expanded ? 526 : self.model.error == nil ? 70 : 155 }
                var frame = panel.frame
                frame.origin.y += frame.height - height
                frame.size.height = height
                panel.setFrame(frame, display: true, animate: false)
            }
        }
        training.watchIdle { [weak self] in self?.model.inCall ?? true }
        Task { await model.warmLocalModel() }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationWillTerminate(_ notification: Notification) { training.cancel() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { panel?.makeKeyAndOrderFront(nil) }
        return true
    }
}
@main struct NikiApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        Settings {
            TabView {
                TrainingSettings(training: delegate.training).tabItem { Label("Entrenamiento", systemImage: "cpu") }
                HestiaDiagnostics(model: delegate.model).tabItem { Label("Diagnóstico", systemImage: "waveform.path") }
            }.frame(minWidth: 460, minHeight: 355)
        }
    }
}

struct TrainingSettings: View {
    @ObservedObject var training: LocalTraining

    var body: some View {
            Form {
                Button("Entrenar con ejemplos revisados") { training.start() }
                    .disabled(training.running)
                Toggle("Entrenar cuando la Mac esté inactiva", isOn: $training.idleTraining)
                if training.running { Button("Cancelar entrenamiento") { training.cancel() } }
                if !training.status.isEmpty { Text(training.status).font(.callout) }
            }.padding(20).frame(width: 400)
    }
}
