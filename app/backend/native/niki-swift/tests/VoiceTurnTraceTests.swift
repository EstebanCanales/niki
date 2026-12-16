import Foundation

@main
struct VoiceTurnTraceTests {
    @MainActor static func main() throws {
        let origin = ContinuousClock.now
        let trace = VoiceTurnTrace(path: "/dev/null", origin: origin, trigger: .silence)
        trace.mark(.endpoint, at: origin + .milliseconds(650))
        trace.mark(.firstText, at: origin + .milliseconds(710))
        trace.mark(.firstText, at: origin + .milliseconds(730))
        let record = trace.finish(.cancelled)!
        precondition(trace.finish(.scheduled) == nil)
        precondition(abs(record.ms["endpoint"]! - 650) < 0.001)
        precondition(abs(record.ms["firstText"]! - 710) < 0.001)
        precondition(record.ms["playbackHandoff"] == nil)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as! [String: Any]
        precondition(json["schema"] as? Int == 1)
        precondition(json["trigger"] as? String == "silence")
        precondition(json["outcome"] as? String == "cancelled")
        print("Voice turn trace: first observation, monotonic timing, schema, and terminal state passed")
    }
}
