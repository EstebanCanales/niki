import Foundation

/// Un paso del agente, tal como lo manda el backend en el cuadro `niki_paso`
/// ("Corriendo un comando · git status").
struct AgentStep: Equatable, Identifiable {
    enum State: Equatable { case running, done, failed }

    let id = UUID()
    let label: String
    let detail: String
    var state: State
    var seconds: Double?

    /// Una línea por paso: "Corriendo un comando · git status (1.2 s)".
    var line: String {
        let detailText = detail.isEmpty ? "" : " · " + detail
        guard let seconds, seconds >= 0.1 else { return label + detailText }
        return label + detailText + " (" + String(format: "%.1f", seconds) + " s)"
    }

    static func == (lhs: AgentStep, rhs: AgentStep) -> Bool {
        lhs.label == rhs.label && lhs.detail == rhs.detail && lhs.state == rhs.state && lhs.seconds == rhs.seconds
    }
}

/// Los pasos de un turno. Sin interfaz: Niki.swift los dibuja. Un "termina" cierra el
/// último paso abierto con la misma etiqueta; si no encuentra ninguno (llegó solo el
/// final), lo agrega ya cerrado. Es la misma regla que `ListaPasos` de la ventana de Tauri.
struct AgentSteps: Equatable {
    private(set) var items: [AgentStep] = []

    var isEmpty: Bool { items.isEmpty }

    /// Aplica un evento del stream. Devuelve false si el evento no trae un paso.
    @discardableResult
    mutating func apply(_ event: [String: Any]) -> Bool {
        guard let step = event["niki_paso"] as? [String: Any],
              let state = step["estado"] as? String,
              let label = step["etiqueta"] as? String, !label.isEmpty else { return false }
        let detail = step["detalle"] as? String ?? ""
        switch state {
        case "empieza":
            items.append(AgentStep(label: label, detail: detail, state: .running, seconds: nil))
        case "termina":
            let failed = step["error"] as? Bool ?? false
            let seconds = (step["segundos"] as? NSNumber)?.doubleValue
            if let index = items.lastIndex(where: { $0.state == .running && $0.label == label }) {
                items[index].state = failed ? .failed : .done
                items[index].seconds = seconds
            } else {
                items.append(AgentStep(label: label, detail: "", state: failed ? .failed : .done, seconds: seconds))
            }
        default:
            return false
        }
        return true
    }

    /// Lo que dice el resumen cuando la respuesta ya terminó: "Hizo 2 pasos, 1 falló".
    var summary: String {
        let count = items.count
        let failures = items.filter { $0.state == .failed }.count
        let base = count == 1 ? "Hizo 1 paso" : "Hizo \(count) pasos"
        guard failures > 0 else { return base }
        return base + ", " + (failures == 1 ? "1 falló" : "\(failures) fallaron")
    }
}

/// Las marcas que el backend agrega al final de una respuesta de Hermes.
enum ExecStatus {
    static let verified = "[[exec_status:verificada|hermes]]"
    static let partial = "[[exec_status:parcial|hermes]]"
    static let noActions = "[[exec_status:sin_acciones|hermes]]"

    /// Si la respuesta terminó sin errores. Solo cuenta si la marca de verificado llegó
    /// y no hubo ninguna de parcial.
    static func isVerified(_ answer: String) -> Bool {
        answer.contains(verified) && !answer.contains(partial)
    }

    /// El texto sin marcas, para mostrar y para leer en voz alta.
    static func visible(_ answer: String) -> String {
        answer
            .replacingOccurrences(of: verified, with: "")
            .replacingOccurrences(of: partial, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
