import Foundation

@MainActor
final class VoiceTurnTrace {
    enum Event: String {
        case firstVoiceEvidence, firstPartial, asrFinal, endpoint, dispatch, firstText, firstPhrase, firstWAV, playbackHandoff
    }

    enum Trigger: String, Encodable { case manual, silence, recognizer }
    enum Route: String, Encodable { case local, hermes, calendar }
    enum Outcome: String, Encodable { case scheduled, systemRequested, cancelled, failed, calendar }

    struct Record: Encodable {
        let schema = 1
        let turn = UUID()
        let trigger: Trigger
        let route: Route?
        let outcome: Outcome
        let ms: [String: Double]
    }

    private static let writer = DispatchQueue(label: "niki.voice-metrics")
    private let path: String?
    private let origin: ContinuousClock.Instant
    private let trigger: Trigger
    private var route: Route?
    private(set) var marks: [String: Double] = [:]
    private var finished = false

    static func start(trigger: Trigger, evidence: ContinuousClock.Instant, visible: Bool = false) -> VoiceTurnTrace? {
        let value = ProcessInfo.processInfo.environment["NIKI_VOICE_METRICS_PATH"]
        let path = value?.hasPrefix("/") == true ? value : nil
        guard path != nil || visible else { return nil }
        return VoiceTurnTrace(path: path, origin: evidence, trigger: trigger)
    }

    init(path: String?, origin: ContinuousClock.Instant, trigger: Trigger) {
        self.path = path
        self.origin = origin
        self.trigger = trigger
    }

    func dispatch(_ route: Route) {
        self.route = route
        mark(.dispatch)
    }

    func mark(_ event: Event, at now: ContinuousClock.Instant = .now) {
        guard !finished, marks[event.rawValue] == nil else { return }
        let elapsed = origin.duration(to: now).components
        marks[event.rawValue] = Double(elapsed.seconds) * 1_000 + Double(elapsed.attoseconds) / 1e15
    }

    @discardableResult
    func finish(_ outcome: Outcome) -> Record? {
        guard !finished else { return nil }
        finished = true
        let record = Record(trigger: trigger, route: route, outcome: outcome, ms: marks)
        guard let path else { return record }
        Self.writer.async {
            guard var data = try? JSONEncoder().encode(record),
                  let file = FileHandle(forWritingAtPath: path) else { return }
            defer { try? file.close() }
            data.append(0x0A)
            do {
                try file.seekToEnd()
                try file.write(contentsOf: data)
            } catch {
                NSLog("Niki could not append voice metrics")
            }
        }
        return record
    }
}
