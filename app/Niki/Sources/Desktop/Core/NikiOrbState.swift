import Foundation

/// Las nueve acciones visuales publicadas por Thinking Orbs.
///
/// Este tipo vive en Core porque es un dato del runtime, no una decisión de una View.
/// La lista y el orden se mantienen iguales al paquete oficial para que backend, web,
/// notch y shell hablen exactamente el mismo idioma.
enum NikiThinkingOrbState: String, CaseIterable, Codable, Equatable {
    case working
    case searching
    case solving
    case listening
    case connecting
    case weaving
    case composing
    case breathing
    case shaping

    var label: String {
        switch self {
        case .working: return "Trabajando"
        case .searching: return "Buscando"
        case .solving: return "Pensando"
        case .listening: return "Escuchando"
        case .connecting: return "Conectando"
        case .weaving: return "Integrando"
        case .composing: return "Respondiendo"
        case .breathing: return "Disponible"
        case .shaping: return "Finalizando"
        }
    }

    var functionDescription: String {
        switch self {
        case .working: return "Ejecuta herramientas y acciones."
        case .searching: return "Busca en web, archivos y fuentes."
        case .solving: return "Razona y organiza un plan."
        case .listening: return "Recibe la voz del usuario."
        case .connecting: return "Conecta y sincroniza servicios."
        case .weaving: return "Une memoria, contexto y resultados."
        case .composing: return "Redacta o pronuncia la respuesta."
        case .breathing: return "Espera disponible para una petición."
        case .shaping: return "Cierra y presenta el resultado."
        }
    }

    /// Traducción para backends anteriores al campo `orbState`.
    ///
    /// Warning y error son severidades, no acciones. Devolver `nil` hace que el modelo
    /// conserve el último movimiento con significado en vez de mostrar una mentira.
    static func compatibilityState(for agentState: NikiAgentVisualState) -> Self? {
        switch agentState {
        case .idle: return .breathing
        case .listening: return .listening
        case .thinking: return .solving
        case .acting: return .working
        case .speaking: return .composing
        case .success: return .shaping
        case .warning, .error: return nil
        }
    }

    /// Adaptador temporal para superficies que todavía reciben el estado heredado.
    /// Task 2 conecta esas superficies a `NikiAppModel.orbState` directamente.
    static func from(agentState: NikiAgentVisualState) -> Self {
        compatibilityState(for: agentState) ?? .breathing
    }

    /// Clasifica eventos de Hermes por su trabajo observable.
    ///
    /// El orden es parte del contrato: `tool.search.started` debe ser búsqueda antes
    /// que herramienta; `tool.memory.completed` debe ser integración antes que cierre.
    static func runtimeEventState(for eventType: String) -> Self? {
        let event = eventType.lowercased()

        if containsAny(event, ["error", "failed", "failure", "cancelled", "canceled"]) {
            return nil
        }
        if containsAny(event, ["search", "lookup", "retriev", "browser", "browse", "web.", "web_"]) {
            return .searching
        }
        if containsAny(event, ["memory", "context", "merge", "compact", "recall", "synthesi"]) {
            return .weaving
        }
        if containsAny(event, ["tool", "action", "execute", "command", "computer"]) {
            return .working
        }
        if containsAny(event, ["response", "delta", "token", "speech", "tts", "message.partial"]) {
            return .composing
        }
        if containsAny(event, ["completed", "finished", "success", "done"]) {
            return .shaping
        }
        if containsAny(event, ["queued", "started", "planning", "reasoning", "solving"]) {
            return .solving
        }
        if containsAny(event, ["connect", "pairing", "syncing"]) {
            return .connecting
        }
        return nil
    }

    private static func containsAny(_ value: String, _ needles: [String]) -> Bool {
        needles.contains { value.contains($0) }
    }
}

