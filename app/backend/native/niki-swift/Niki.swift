import SwiftUI
import AppKit
import AVFoundation

struct ChatLine: Identifiable {
    let id = UUID()
    let role: String
    let text: String
    /// Los pasos que dio el agente para esta respuesta.
    var steps = AgentSteps()
    /// Hermes terminó el turno sin errores ("Hecho y verificado").
    var verified = false
    /// La respuesta vino del botón "Pensar más".
    var thoughtThrough = false
}

@MainActor final class NikiModel: NSObject, ObservableObject {
    @Published var lines: [ChatLine] = []
    @Published var input = ""
    @Published var busy = false
    @Published private(set) var liveReply = ""
    @Published var recording = false
    @Published var voiceLevel: Double = 0
    @Published var error: String?
    @Published var expanded = false
    @Published var inCall = false
    @Published var useHermes = false
    @Published private(set) var approval: HermesApproval?
    @Published private(set) var toolProgress: String?
    @Published private(set) var liveSteps = AgentSteps()
    private let hermes = HermesBridge()
    private let sessionID = UUID().uuidString
    var canUseHermes: Bool { hermes != nil }
    var resizePanel: ((Bool, Bool) -> Void)?
    @Published private(set) var transcript = ""
    @Published private(set) var muted = false
    private let capture = LiveSpeech()
    private var endpointTimer: Timer?
    private var endpoint = VoiceEndpoint()
    private var latestLevel = 0.0
    private var replyTask: Task<Void, Never>?
    private var isVoiceReply = false
    private var pendingVoice: [String] = []
    private var captureGeneration = 0
    private var callGeneration = 0
    private let speaker = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?
    private var voiceSynthesis: Task<Void, Never>?
    @Published private(set) var preparingVoice = false
    @Published var voiceStyle: VoiceStyle = .conversation {
        didSet { UserDefaults.standard.set(voiceStyle.rawValue, forKey: "niki.voiceStyle") }
    }
    private let base = URL(string: ProcessInfo.processInfo.environment["NIKI_AI_URL"] ?? "http://127.0.0.1:11434")!
    private let model = ProcessInfo.processInfo.environment["NIKI_AI_MODEL"] ?? "llama3.2:3b"

    override init() {
        super.init()
        if let saved = UserDefaults.standard.string(forKey: "niki.voiceStyle"),
           let style = VoiceStyle(rawValue: saved) { voiceStyle = style }
    }

    func speakText(_ text: String) {
        voiceSynthesis?.cancel()
        capture.stopSpeaking()
        speaker.stopSpeaking(at: .immediate)
        audioPlayer?.stop()
        preparingVoice = false
        guard voiceStyle != .system else { speakSystem(text); return }
        let style = voiceStyle
        preparingVoice = true
        voiceSynthesis = Task {
            do {
                let data = try await NeuralVoice.shared.synthesize(text, style: style)
                try Task.checkCancellation()
                preparingVoice = false
                if inCall {
                    let resume = recording && !capture.protectsAgainstEcho
                    if resume { stopCapture(keepTranscript: true) }
                    if try capture.speakWav(data, onComplete: { [weak self] in
                        guard let self else { return }
                        if resume && self.inCall && !self.muted { self.startCapture() }
                        self.sendPendingVoice()
                    }) { return }
                    if resume { startCapture() }
                    speakSystem(text)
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
                speakSystem(text)
            }
        }
    }

    private func speakSystem(_ text: String) {
        speaker.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "es-MX") ?? AVSpeechSynthesisVoice(language: "es-ES")
        utterance.rate = 0.48
        if inCall {
            let resumeCapture = recording && !capture.protectsAgainstEcho
            if resumeCapture { stopCapture(keepTranscript: true) }
            if capture.speak(utterance, onComplete: { [weak self] in
                guard let self else { return }
                if resumeCapture && self.inCall && !self.muted { self.startCapture() }
                self.sendPendingVoice()
            }) { return }
            if resumeCapture { startCapture() }
        }
        speaker.speak(utterance)
    }

    /// Con `thinkMore` es el botón "Pensar más": la misma pregunta otra vez, por el agente
    /// completo y con razonamiento alto. No se repite la pregunta en el chat; la respuesta
    /// nueva queda debajo de la anterior, que sigue en el historial para que Hermes la revise.
    func send(_ value: String? = nil, speak: Bool = false, thinkMore: Bool = false) {
        let message = (value ?? input).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !busy else { return }
        if !thinkMore {
            lines.append(ChatLine(role: "user", text: message))
            input = ""
        }
        error = nil
        busy = true
        liveReply = ""
        liveSteps = AgentSteps()
        let generation = callGeneration
        isVoiceReply = speak
        replyTask = Task {
            defer {
                if !Task.isCancelled && (!speak || generation == callGeneration) {
                    replyTask = nil
                    approval = nil
                    toolProgress = nil
                    liveSteps = AgentSteps()
                    busy = false
                    liveReply = ""
                    sendPendingVoice()
                }
            }
            do {
                let answer: String
                if useHermes, let hermes {
                    answer = try await hermes.reply(input: message, messages: lines.map { ["role": $0.role, "content": $0.text] }, sessionID: sessionID, voice: speak, thinkMore: thinkMore) { [weak self] approval in
                        guard let self, !Task.isCancelled else { return }
                        self.approval = approval
                        if approval != nil {
                            expanded = true
                            resizePanel?(true, inCall)
                        }
                    } onProgress: { [weak self] progress in
                        if !Task.isCancelled { self?.toolProgress = progress }
                    } onSteps: { [weak self] steps in
                        if !Task.isCancelled { self?.liveSteps = steps }
                    } onText: { [weak self] partial in
                        if !Task.isCancelled { self?.liveReply = partial }
                    }
                } else {
                var request = URLRequest(url: base.appendingPathComponent("v1/chat/completions"))
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                if let key = ProcessInfo.processInfo.environment["NIKI_AI_API_KEY"], !key.isEmpty {
                    request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
                }
                let persona = """
                Sos Niki, la compañera y asistente personal de Esteban. Hablás español natural, con calidez, humor suave y personalidad propia. Te gusta escuchar, recordar el hilo de la charla y acompañarlo mientras trabaja. Podés ser cariñosa cuando él lo quiera, sin fingir ser humana ni exigirle atención. Si solo quiere conversar, conversá; no conviertas todo en una tarea ni hagas preguntas en cada respuesta.

                Si te pregunta qué modelo usás, el identificador de este modelo local es \(model). Tu nombre como asistente sigue siendo Niki.

                Para trabajar, ayudalo a pensar, organizar tareas, escribir y mejorar notas. Sé concreta, tomá iniciativa dentro de lo que realmente podés hacer y adaptate a su forma de hablar. Contestá brevemente salvo que pida detalle. En voz, usá frases que se escuchen naturales, sin listas ni formato.

                En esta conexión solo podés conversar: no tenés acceso a herramientas, archivos, aplicaciones, memoria persistente ni a Hermes. Nunca afirmes que ejecutaste, guardaste, viste o cambiaste algo. Si pide una acción real, explicá brevemente que necesitás la conexión de herramientas y ofrecé ayudar a preparar el siguiente paso.
                """
                let messages = [["role": "system", "content": persona]] + lines.map { ["role": $0.role, "content": $0.text] }
                request.timeoutInterval = 120
                request.httpBody = try JSONSerialization.data(withJSONObject: ["model": model, "messages": messages, "stream": true])
                let (bytes, response) = try await URLSession.shared.bytes(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.mimeType == "text/event-stream" else {
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    throw Failure.message("El modelo local no pudo abrir la respuesta (HTTP \(status)).")
                }
                var complete = false
                for try await line in bytes.lines {
                    try Task.checkCancellation()
                    let event = try ChatStream.decode(line)
                    if event == .done {
                        complete = true
                        break
                    }
                    if case .text(let fragment) = event { liveReply += fragment }
                }
                guard complete else { throw Failure.message("La respuesta del modelo se cortó antes de terminar.") }
                answer = liveReply
                }
                try Task.checkCancellation()
                guard !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.message("Hermes no devolvió una respuesta.") }
                guard !answer.contains(ExecStatus.noActions) else { throw Failure.message(answer.replacingOccurrences(of: ExecStatus.noActions, with: "").trimmingCharacters(in: .whitespacesAndNewlines)) }
                let visibleAnswer = ExecStatus.visible(answer)
                lines.append(ChatLine(role: "assistant", text: visibleAnswer, steps: liveSteps,
                                      verified: useHermes && ExecStatus.isVerified(answer), thoughtThrough: thinkMore))
                if speak { speakText(visibleAnswer) }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    /// El botón "Pensar más" de una respuesta: busca la pregunta que la originó.
    func thinkMore(about line: ChatLine) {
        guard useHermes, !busy, let index = lines.firstIndex(where: { $0.id == line.id }),
              let question = lines[..<index].last(where: { $0.role == "user" })?.text else { return }
        send(question, thinkMore: true)
    }

    func stopReply() {
        replyTask?.cancel()
        replyTask = nil
        approval = nil
        toolProgress = nil
        liveSteps = AgentSteps()
        busy = false
        liveReply = ""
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

        inCall = true
        expanded = true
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
            try capture.start(onLevel: { [weak self] level in
                guard let self, generation == captureGeneration else { return }
                latestLevel = level
            }, onText: { [weak self] text, final in
                guard let self, generation == captureGeneration else { return }
                let nextText = [priorText, VoiceEndpoint.spokenText(text)].filter { !$0.isEmpty }.joined(separator: " ")
                if nextText != transcript { endpoint.speechChanged() }
                transcript = nextText
                if final {
                    if nextText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { startCapture() }
                    else { submitVoice() }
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

    private func checkVoiceLevel() {
        guard recording else { return }
        voiceLevel = min(1, latestLevel * 14)
        if endpoint.shouldSend(level: latestLevel, hasText: !transcript.isEmpty) { submitVoice() }
        sendPendingVoice()
    }

    func submitVoice() {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard inCall, !text.isEmpty else { return }
        pendingVoice.append(text)
        transcript = ""
        if !muted { startCapture() }
        sendPendingVoice()
    }

    private func sendPendingVoice() {
        guard inCall, !busy, !preparingVoice, !speaker.isSpeaking, !capture.isSpeaking, !pendingVoice.isEmpty else { return }
        let text = pendingVoice.joined(separator: "\n")
        pendingVoice.removeAll()
        send(text, speak: true)
    }

    private func stopCapture(keepTranscript: Bool = false) {
        captureGeneration += 1
        endpointTimer?.invalidate()
        endpointTimer = nil
        capture.stopListening()
        recording = false
        voiceLevel = 0
        latestLevel = 0
        if !keepTranscript { transcript = "" }
    }

    func stopSpeaking() {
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
        if isVoiceReply { stopReply() }
        pendingVoice.removeAll()
        voiceSynthesis?.cancel()
        preparingVoice = false
        audioPlayer?.stop()
        stopCapture()
        capture.stop()
        speaker.stopSpeaking(at: .immediate)
        inCall = false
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
            .accessibilityLabel("Niki")
        }
    }
}
struct ContentView: View {
    @ObservedObject var model: NikiModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motion: Animation? { reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.82) }
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Orb(audioLevel: model.voiceLevel, listening: model.recording, thinking: model.busy).frame(width: 48, height: 48)
                    .glassEffect(.regular, in: .circle)
                Button {
                    model.expanded.toggle()
                    model.resizePanel?(model.expanded, model.inCall)
                } label: { Image(systemName: "bubble.left.and.text.bubble.right").font(.system(size: 17, weight: .medium)).frame(width: 48, height: 48).contentShape(Circle()) }
                .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).help("Conversación")
                Button { model.toggleVoice() } label: {
                    Image(systemName: model.recording ? "mic.fill" : "waveform")
                        .font(.system(size: 17, weight: .medium)).foregroundStyle(model.recording ? Color.pink : Color.primary)
                        .frame(width: 48, height: 48).contentShape(Circle())
                }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle)
                    .help(model.recording ? "Terminar mensaje de voz" : "Hablar con Niki").disabled(model.busy)
            }
            if model.inCall {
                HStack(spacing: 12) {
                    Circle().fill(model.recording ? Color.pink : Color.secondary).frame(width: 7, height: 7)
                    Text(model.preparingVoice ? "Preparando voz" : model.recording ? "Escuchando" : model.busy ? "Niki está pensando" : "En llamada").font(.system(size: 12, weight: .medium))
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
                    Button { model.stopSpeaking() } label: { Image(systemName: "speaker.slash") }.help("Interrumpir voz")
                    Button { model.endCall() } label: { Image(systemName: "phone.down.fill").foregroundStyle(.red) }.help("Terminar llamada")
                }.buttonStyle(.plain).padding(.horizontal, 16).frame(height: 44)
                    .glassEffect(.regular, in: .capsule)
            }
            if model.expanded {
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Text("Conversación").font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Menu {
                            Picker("Voz", selection: $model.voiceStyle) {
                                ForEach(VoiceStyle.allCases) { style in Text(style.title).tag(style) }
                            }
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
                                if model.lines.isEmpty { Text("Hola, estoy aquí. ¿En qué pensamos hoy?").foregroundStyle(.secondary).padding(.top, 8) }
                                ForEach(model.lines) { line in
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack {
                                            Text(line.role == "user" ? "Tú" : "Niki").font(.caption.weight(.semibold)).foregroundStyle(line.role == "user" ? Color.secondary : Color.pink)
                                            Spacer()
                                            if line.role == "assistant" {
                                                if model.useHermes && !line.thoughtThrough {
                                                    Button { model.thinkMore(about: line) } label: { Image(systemName: "brain").font(.caption) }
                                                        .buttonStyle(.plain).foregroundStyle(.secondary)
                                                        .disabled(model.busy)
                                                        .help("Pensar más: rehacer esta respuesta con el agente completo")
                                                        .accessibilityLabel("Pensar más")
                                                }
                                                Button { model.speakText(line.text) } label: { Image(systemName: "speaker.wave.2").font(.caption) }
                                                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Escuchar respuesta")
                                            }
                                            Button {
                                                NSPasteboard.general.clearContents()
                                                NSPasteboard.general.setString(line.text, forType: .string)
                                            } label: { Image(systemName: "document.on.document").font(.caption) }
                                                .buttonStyle(.plain).foregroundStyle(.secondary).help("Copiar mensaje")
                                        }
                                        if !line.steps.isEmpty {
                                            DisclosureGroup {
                                                StepsView(steps: line.steps)
                                            } label: {
                                                Text(line.steps.summary).font(.caption).foregroundStyle(.secondary)
                                            }
                                        }
                                        Text(line.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                                        if line.verified || line.thoughtThrough {
                                            HStack(spacing: 6) {
                                                if line.thoughtThrough { Chip(text: "Pensado a fondo", symbol: "brain") }
                                                if line.verified { Chip(text: "Hecho y verificado", symbol: "checkmark.seal") }
                                            }
                                        }
                                    }.id(line.id)
                                }
                                if let approval = model.approval {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(approval.title).fontWeight(.semibold)
                                        Text(approval.detail).textSelection(.enabled)
                                        HStack {
                                            Button("Rechazar") { model.resolveApproval(allow: false) }
                                            Button("Permitir una vez") { model.resolveApproval(allow: true) }
                                                .disabled(!approval.choices.contains("once"))
                                        }
                                    }.padding(12).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                                }
                                if model.inCall && !model.transcript.isEmpty {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Image(systemName: "mic.fill").font(.caption).foregroundStyle(.pink)
                                            .accessibilityHidden(true)
                                        Text(model.transcript).foregroundStyle(.secondary)
                                            .accessibilityLabel("Borrador de voz: " + model.transcript)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(10)
                                        .background(.pink.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                                }
                                if model.busy && !model.liveSteps.isEmpty {
                                    StepsView(steps: model.liveSteps)
                                }
                                if !model.liveReply.isEmpty {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text("Niki").font(.caption.weight(.semibold)).foregroundStyle(.pink)
                                        Text(model.liveReply).textSelection(.enabled)
                                    }
                                }
                                if model.busy && model.liveReply.isEmpty {
                                    HStack {
                                        ProgressView().controlSize(.small)
                                        if model.liveSteps.isEmpty, let progress = model.toolProgress { Text(progress).font(.caption) }
                                        Button("Detener") { model.stopReply() }
                                    }
                                }
                                if model.busy && !model.liveReply.isEmpty {
                                    Button("Detener") { model.stopReply() }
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
                        TextField("Escribile a Niki…", text: $model.input, axis: .vertical).textFieldStyle(.plain).lineLimit(1...4).onSubmit { model.send() }
                        Button { model.send() } label: { Image(systemName: "arrow.up.circle.fill").font(.title2).foregroundStyle(.pink) }.buttonStyle(.plain).disabled(model.busy || model.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }.padding(14).background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16)).padding(12)
                }.frame(width: 360, height: 460).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
                    
            } else if let error = model.error {
                Text(error).font(.caption).foregroundStyle(.red).padding(12).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16))
            }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 8)
            .onChange(of: model.error) { _, _ in model.resizePanel?(model.expanded, model.inCall) }
    }
}
/// Los pasos del agente, uno por línea, con un icono según cómo terminó.
struct StepsView: View {
    let steps: AgentSteps

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(steps.items) { step in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    switch step.state {
                    case .running: ProgressView().controlSize(.mini)
                    case .done: Image(systemName: "checkmark").foregroundStyle(.green)
                    case .failed: Image(systemName: "xmark").foregroundStyle(.red)
                    }
                    Text(step.line).lineLimit(1).truncationMode(.middle)
                }.font(.caption).foregroundStyle(.secondary)
                    .accessibilityElement(children: .combine)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Una marca chica debajo de una respuesta ("Hecho y verificado").
struct Chip: View {
    let text: String
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(.primary.opacity(0.06), in: Capsule())
    }
}

final class NikiPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: NikiPanel!
    private let model = NikiModel()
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
                guard let panel = self?.panel else { return }
                let height: CGFloat = chat ? (call ? 584 : 526) : (call ? 130 : (self?.model.error == nil ? 70 : 155))
                var frame = panel.frame
                frame.origin.y += frame.height - height
                frame.size.height = height
                panel.setFrame(frame, display: true, animate: false)
            }
        }
        training.watchIdle { [weak self] in self?.model.inCall ?? true }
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
        Settings { TrainingSettings(training: delegate.training) }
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
