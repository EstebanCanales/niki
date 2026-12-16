import Foundation

/// Estado visual mínimo del sistema de voz. Mantener esta decisión fuera de las vistas
/// evita que las vistas de la app inventen reglas distintas para el mismo turno.
enum NikiVoicePresentation: Equatable {
    case hidden
    case setup
    case listening
    case working
    case approval
}

enum NikiVoiceRuntimePolicy {
    static func presentation(
        speechReady: Bool,
        isListening: Bool,
        isThinking: Bool,
        hasApproval: Bool
    ) -> NikiVoicePresentation {
        if hasApproval { return .approval }
        if !speechReady { return .setup }
        if isListening { return .listening }
        if isThinking { return .working }
        return .hidden
    }

    static func cleanText(_ text: String) -> String {
        text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
