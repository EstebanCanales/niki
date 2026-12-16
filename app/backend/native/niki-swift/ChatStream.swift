import Foundation

struct ChatStream {
    enum Event: Equatable {
        case text(String)
        case done
        case ignored
    }

    private struct Chunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable { let content: String? }
            let delta: Delta
        }
        struct Issue: Decodable { let message: String }
        let choices: [Choice]?
        let error: Issue?
    }

    static func decode(_ line: String) throws -> Event {
        guard line.hasPrefix("data:") else { return .ignored }
        let value = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if value == "[DONE]" { return .done }
        let chunk = try JSONDecoder().decode(Chunk.self, from: Data(value.utf8))
        if let error = chunk.error { throw Failure(message: error.message) }
        guard let content = chunk.choices?.first?.delta.content, !content.isEmpty else { return .ignored }
        return .text(content)
    }

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}
