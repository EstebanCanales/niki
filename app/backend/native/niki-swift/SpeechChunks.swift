import Foundation

struct SpeechChunks {
    private var pending = ""

    mutating func push(_ delta: String) -> [String] {
        pending += delta
        var result: [String] = []
        // Trailing whitespace disambiguates a completed sentence from a split token.
        let boundary = #"[.!?…]+[”"»)]*\s+"#
        while let match = pending.range(of: boundary, options: .regularExpression) {
            let phrase = String(pending[..<match.upperBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            pending.removeSubrange(..<match.upperBound)
            if !phrase.isEmpty { result.append(phrase) }
        }
        if pending.count > 155,
           let space = pending.prefix(155).lastIndex(where: \.isWhitespace) {
            result.append(String(pending[..<space]))
            pending.removeSubrange(...space)
        }
        return result
    }

    mutating func finish() -> String {
        defer { pending = "" }
        return pending.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
