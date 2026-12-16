import AVFoundation
import Foundation

@main
struct StreamingTests {
    static func main() throws {
        let start = ContinuousClock.now
        var paint = StreamPaint()
        precondition(paint.shouldPaint(at: start), "The first token must render immediately")
        precondition(!paint.shouldPaint(at: start + .milliseconds(5)))
        precondition(paint.shouldPaint(at: start + .milliseconds(16)))
        let fragment = try ChatStream.decode(#"data: {"choices":[{"delta":{"content":"¡Hola "}}]}"#)
        precondition(fragment == .text("¡Hola "))
        let metadata = try ChatStream.decode(#"data: {"choices":[{"delta":{"role":"assistant"}}]}"#)
        precondition(metadata == .ignored)
        let done = try ChatStream.decode("data: [DONE]")
        precondition(done == .done)
        do {
            _ = try ChatStream.decode(#"data: {"error":{"message":"El modelo se detuvo."}}"#)
            preconditionFailure("An upstream error must terminate the stream")
        } catch let failure as ChatStream.Failure {
            precondition(failure.message == "El modelo se detuvo.")
        }

        if CommandLine.arguments.count == 3 {
            let audio = try AVAudioFile(forReading: URL(fileURLWithPath: CommandLine.arguments[1]))
            let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length))!
            try audio.read(into: buffer)
            let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
            let text = try WhisperDraft.transcribe(samples, sampleRate: audio.processingFormat.sampleRate,
                                                   model: URL(fileURLWithPath: CommandLine.arguments[2]))
            precondition(text.lowercased().contains("nota"), "Expected a recognizable transcription")
            print("Whisper decoded: \(text)")
        }
        print("Streaming tests passed")
    }
}
