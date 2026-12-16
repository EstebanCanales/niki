import Foundation

final class NoRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct HermesApproval: Decodable, Identifiable {
    let id: String
    let runId: String
    let title: String
    let detail: String
    let choices: [String]
}

struct HermesStep: Decodable {
    enum Phase: String, Decodable { case empieza, termina }
    let estado: Phase
    let etiqueta: String
    let error: Bool?
}

@MainActor
struct HermesBridge {
    private let base: URL
    private let key: String
    private let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)

    init?(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let checkout = Bundle.main.bundleURL.deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let settings = try? String(contentsOf: checkout.appending(path: ".env"), encoding: .utf8)
        let localPort = Self.setting("PORT", in: settings).flatMap(Int.init)
        let fallbackAddress = localPort.map { "http://127.0.0.1:" + String($0) }
        let keyFile = environment["NIKI_API_KEY_FILE"].map { URL(fileURLWithPath: $0) }
            ?? checkout.appending(path: ".niki/api-key")
        let generatedKey = try? String(contentsOf: keyFile, encoding: .utf8)
        let localKey = [environment["NIKI_BRIDGE_API_KEY"], environment["NIKI_API_KEY"],
                        Self.setting("WRAPPER_API_KEY", in: settings),
                        Self.setting("CLAWBOT_API_KEY", in: settings), generatedKey]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty })
        guard let address = environment["NIKI_BRIDGE_URL"] ?? fallbackAddress,
              let url = URL(string: address), url.scheme == "http", url.host == "127.0.0.1",
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.path.isEmpty || url.path == "/",
              let key = localKey else { return nil }
        self.base = url
        self.key = key
    }

    private static func setting(_ name: String, in text: String?) -> String? {
        let prefix = name + "="
        guard let line = text?.split(separator: "\n").first(where: { $0.hasPrefix(prefix) }) else { return nil }
        return String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func request(_ path: String, body: [String: Any]? = nil) throws -> URLRequest {
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.timeoutInterval = 120
        request.setValue(key, forHTTPHeaderField: "x-niki-api-key")
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    func reply(
        input: String, messages: [[String: String]], sessionID: String, voice: Bool, webSearch: Bool = false,
        onApproval: (HermesApproval?) -> Void, onProgress: (HermesStep) -> Void,
        onText: (String) -> Void
    ) async throws -> String {
        let (health, healthResponse) = try await session.data(for: request("healthz"))
        guard (healthResponse as? HTTPURLResponse)?.statusCode == 200,
              let service = try JSONSerialization.jsonObject(with: health) as? [String: Any],
              service["transport"] as? String == "nestjs-hermes-wrapper" else {
            throw BridgeError.message("No encontré el puente autenticado de Niki.")
        }

        let (bytes, response) = try await session.bytes(for: request("chat/stream", body: [
            "input": input, "messages": messages, "sessionId": sessionID,
            "webSearch": webSearch,
            "channel": voice ? "niki-swift-voice" : "niki-swift",
        ]))
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.mimeType == "text/event-stream" else {
            throw BridgeError.message("El puente de Hermes rechazó el turno.")
        }
        var answer = ""
        var complete = false
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data:") else { continue }
            let value = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if value == "[DONE]" {
                complete = true
                break
            }
            let data = Data(value.utf8)
            guard let event = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let payload = event["niki_paso"], JSONSerialization.isValidJSONObject(payload),
               let step = try? JSONDecoder().decode(HermesStep.self, from: JSONSerialization.data(withJSONObject: payload)) {
                onProgress(step)
                continue
            }
            switch event["kind"] as? String {
            case "approval_request":
                if let payload = event["payload"], JSONSerialization.isValidJSONObject(payload) {
                    onApproval(try JSONDecoder().decode(HermesApproval.self, from: JSONSerialization.data(withJSONObject: payload)))
                }
            case "approval_resolved": onApproval(nil)
            default:
                if let choices = event["choices"] as? [[String: Any]],
                   let delta = choices.first?["delta"] as? [String: Any],
                   let text = delta["content"] as? String {
                    answer += text
                    if !answer.contains("[[exec_status:") { onText(answer) }
                }
            }
        }
        guard complete else { throw BridgeError.message("Se cortó la conexión con Hermes.") }
        return answer
    }

    func resolve(_ approval: HermesApproval, allow: Bool) async throws {
        let choice = allow ? "once" : "deny"
        guard approval.choices.contains(choice) else { throw BridgeError.message("Hermes no admite esa decisión.") }
        let (_, response) = try await session.data(for: request("runtime/approvals/respond", body: [
            "runId": approval.runId, "choice": choice, "all": false,
        ]))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw BridgeError.message("Hermes no confirmó la decisión.")
        }
    }

    enum BridgeError: LocalizedError {
        case message(String)
        var errorDescription: String? {
            switch self { case .message(let text): text }
        }
    }
}
