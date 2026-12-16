@main
struct VoiceEndpointTests {
    static func main() {
        let start = ContinuousClock.now
        var endpoint = VoiceEndpoint()
        endpoint.speechChanged(at: start)
        precondition(!endpoint.shouldSend(level: 0, hasText: false, at: start + .seconds(10)))
        precondition(!endpoint.shouldSend(level: 0, hasText: true, at: start + .milliseconds(900)))
        precondition(!endpoint.shouldSend(level: 0.012, hasText: true, at: start + .seconds(1)))
        precondition(!endpoint.shouldSend(level: 0, hasText: true, at: start + .seconds(2)))
        precondition(endpoint.shouldSend(level: 0, hasText: true, at: start + .milliseconds(2250)))
        precondition(VoiceEndpoint.spokenText("[Música] (ruido)").isEmpty)
        precondition(VoiceEndpoint.spokenText("[Música] Poné música de fondo.") == "Poné música de fondo.")
        var noisyRoom = VoiceEndpoint()
        for tick in 0..<24 {
            precondition(!noisyRoom.shouldSend(level: 0.019, hasText: false, at: start + .milliseconds(tick * 100)))
        }
        noisyRoom.speechChanged(at: start + .seconds(3))
        precondition(!noisyRoom.shouldSend(level: 0.065, hasText: true, at: start + .milliseconds(3400)))
        precondition(noisyRoom.shouldSend(level: 0.020, hasText: true, at: start + .milliseconds(4700)))

        var fanStartedDuringTurn = VoiceEndpoint()
        fanStartedDuringTurn.speechChanged(at: start)
        for tick in 0..<30 {
            precondition(!fanStartedDuringTurn.shouldSend(level: 0.025, hasText: true, at: start + .milliseconds(tick * 100)))
        }
        precondition(fanStartedDuringTurn.shouldSend(level: 0.025, hasText: true, at: start + .seconds(3)))

        var continuingSpeech = VoiceEndpoint()
        continuingSpeech.speechChanged(at: start)
        for tick in 0..<40 {
            let level = tick.isMultiple(of: 2) ? 0.06 : 0.025
            precondition(!continuingSpeech.shouldSend(level: level, hasText: true, at: start + .milliseconds(tick * 100)))
        }
        print("VoiceEndpoint: silence, pauses, speech, and changing background noise passed")
    }
}
