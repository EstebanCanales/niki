import Foundation

struct TranscriptDraft {
    private var words: [Substring] = []
    private(set) var stable = ""
    private(set) var provisional = ""

    mutating func update(_ hypothesis: String, final: Bool) {
        let next = hypothesis.split(whereSeparator: \.isWhitespace)
        var matching = 0
        if final {
            matching = next.count
        } else {
            for (previous, current) in zip(words, next) {
                guard previous == current else { break }
                matching += 1
            }
        }
        stable = next.prefix(matching).joined(separator: " ")
        provisional = next.dropFirst(matching).joined(separator: " ")
        words = next
    }
}

enum SpeechLanguage: String, CaseIterable, Identifiable {
    case spanish = "es"
    case english = "en"

    var id: String { rawValue }
    var title: String { self == .spanish ? "Español" : "English" }
    var locales: [String] { self == .spanish ? ["es-MX", "es-ES"] : ["en-US", "en-GB"] }
}
