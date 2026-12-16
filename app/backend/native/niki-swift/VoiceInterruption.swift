import Foundation

struct VoiceInterruption {
    private var floor = 0.002
    private var onset: ContinuousClock.Instant?
    private var lastVoice: ContinuousClock.Instant?
    private var confirmed = false

    mutating func observe(_ level: Double, duringReply: Bool, at now: ContinuousClock.Instant = .now) {
        guard level.isFinite else { return }
        if !duringReply {
            if level < max(0.008, floor * 2.5) { floor = 0.98 * floor + 0.02 * max(0, level) }
            reset()
            return
        }
        if level > max(0.006, floor * 3) {
            if onset == nil || (lastVoice?.duration(to: now) ?? .zero) > .milliseconds(100) {
                onset = now
                confirmed = false
            }
            if let onset, onset.duration(to: now) >= .milliseconds(55) { confirmed = true }
            lastVoice = now
        }
    }

    mutating func consumeTranscriptEvidence(at now: ContinuousClock.Instant = .now) -> Bool {
        guard confirmed, let lastVoice, lastVoice.duration(to: now) <= .milliseconds(350) else { return false }
        reset()
        return true
    }

    mutating func reset() {
        onset = nil
        lastVoice = nil
        confirmed = false
    }
}
