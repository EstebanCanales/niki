import Foundation

struct VoiceEndpoint {
    private var lastSpeech = ContinuousClock.now
    private var lastTranscriptChange = ContinuousClock.now
    private var ambientSamples: [Double] = []
    private var recentLevels: [Double] = []

    static func spokenText(_ text: String) -> String {
        // Some recognizers emit bracketed labels for sounds instead of words.
        text.replacingOccurrences(
            of: #"(?i)[\[\(]\s*(?:música|music|ruido|noise|silencio|silence|aplausos|applause)\s*[\]\)]"#,
            with: "", options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    mutating func speechChanged(at now: ContinuousClock.Instant = .now) {
        lastSpeech = now
        lastTranscriptChange = now
    }

    mutating func shouldSend(level: Double, hasText: Bool, at now: ContinuousClock.Instant = .now) -> Bool {
        let sample = level.isFinite ? min(max(level, 0), 1) : 0
        recentLevels.append(sample)
        if recentLevels.count > 14 { recentLevels.removeFirst() }

        guard hasText else {
            ambientSamples.append(sample)
            if ambientSamples.count > 24 { ambientSamples.removeFirst() }
            return false
        }

        let sortedAmbient = ambientSamples.sorted()
        let noiseFloor = sortedAmbient.isEmpty ? 0.002 : sortedAmbient[sortedAmbient.count / 4]
        if sample > max(0.003, noiseFloor * 1.8) { lastSpeech = now }
        if lastSpeech.duration(to: now) >= .milliseconds(1250) { return true }

        // A steady fan can keep RMS above the initial noise floor after the words stop.
        guard lastTranscriptChange.duration(to: now) >= .seconds(3),
              recentLevels.count == 14,
              let low = recentLevels.min(), let high = recentLevels.max() else { return false }
        return high - low <= max(0.001, low * 0.15)
    }
}
