import Foundation

enum SpokenReply {
    static func sources(in text: String) -> [URL] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
        var seen: Set<URL> = []
        return Array(matches.compactMap { match -> URL? in
            guard let url = match.url, let range = Range(match.range, in: text),
                  text[range].lowercased().hasPrefix("https://"), url.scheme == "https",
                  url.user == nil, url.password == nil, url.host != nil,
                  seen.insert(url).inserted else { return nil }
            return url
        }.prefix(4))
    }

    static func clean(_ text: String) -> String {
        text
            .replacingOccurrences(of: #"(?s)```.*?```"#, with: " El código está en el chat. ", options: .regularExpression)
            .replacingOccurrences(of: #"!?\[([^\]]+)\]\([^\n)]+\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"https?://[^\s<>]+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?m)^\s{0,3}(?:#{1,6}|[-*•]|>)\s+|[`*_]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\n+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
