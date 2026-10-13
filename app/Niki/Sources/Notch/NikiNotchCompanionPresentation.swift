import Foundation

/// La presencia del companion es independiente de la navegación de Niki.
///
/// La app mantiene su chat, memoria, tareas y modos dedicados; el notch solo
/// decide cuánta señal visual merece el trabajo que ya está ocurriendo.
enum NikiNotchCompanionPresentation: Equatable {
    case resting
    case active
    case needsAttention

    var showsActivityTicker: Bool {
        self != .resting
    }

    var usesIntermediatePeek: Bool {
        self != .resting
    }

    static func resolve(
        orbState: NikiThinkingOrbState,
        voiceRecording: Bool,
        voiceProcessing: Bool,
        speaking: Bool,
        hasError: Bool,
        needsApproval: Bool = false
    ) -> Self {
        if hasError || needsApproval {
            return .needsAttention
        }

        if voiceRecording || voiceProcessing || speaking || orbState != .breathing {
            return .active
        }

        return .resting
    }
}

enum NikiNotchCompanionApproval {
    static func visibleChoices(_ choices: [String]) -> [String] {
        Array(choices.prefix(2))
    }
}
