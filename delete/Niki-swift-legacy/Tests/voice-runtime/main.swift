import Foundation

var failures = 0

func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    print((condition() ? "✔ " : "✘ ") + label)
    if !condition() { failures += 1 }
}

check(
    NikiVoiceRuntimePolicy.presentation(
        speechReady: false,
        isListening: false,
        isThinking: false,
        hasApproval: false
    ) == .setup,
    "sin modelos, muestra preparación"
)

check(
    NikiVoiceRuntimePolicy.presentation(
        speechReady: true,
        isListening: true,
        isThinking: false,
        hasApproval: false
    ) == .listening,
    "escucha muestra el panel de voz"
)

check(
    NikiVoiceRuntimePolicy.presentation(
        speechReady: true,
        isListening: false,
        isThinking: false,
        hasApproval: false
    ) == .hidden,
    "idle mantiene el panel de voz oculto"
)

check(
    NikiVoiceRuntimePolicy.presentation(
        speechReady: true,
        isListening: false,
        isThinking: false,
        hasApproval: true
    ) == .approval,
    "una aprobación tiene prioridad"
)

check(
    NikiVoiceRuntimePolicy.cleanText("  Hola   Niki\n\n ¿cómo estás?  ") == "Hola Niki ¿cómo estás?",
    "limpia texto para voz"
)

exit(failures == 0 ? 0 : 1)
