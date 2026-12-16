import Foundation

var failures = 0

func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    print((condition() ? "✔ " : "✘ ") + label)
    if !condition() { failures += 1 }
}

let history = [
    NikiHermesMessage(role: "user", content: "mensaje uno"),
    NikiHermesMessage(role: "assistant", content: "respuesta uno"),
    NikiHermesMessage(role: "user", content: "mensaje dos"),
    NikiHermesMessage(role: "assistant", content: "respuesta dos"),
    NikiHermesMessage(role: "user", content: "necesito el plan final con este archivo"),
]

let messages = NikiConversationContext.makeMessages(
    history: history,
    persona: .default,
    maximumHistory: 3
)

check(messages.first?.role == "system", "la personalidad de Niki se envía primero")
check(messages.first?.content.localizedCaseInsensitiveContains("incertidumbre") == true, "el sistema conserva honestidad ante incertidumbre")
check(messages.count == 4, "el historial se limita al presupuesto reciente")
check(messages.last?.content == "necesito el plan final con este archivo", "nunca pierde el último pedido del usuario")

check(NikiStreamPresentation.shouldPublish(previous: "", next: "Hola", isFinal: false), "el primer texto aparece de inmediato")
check(!NikiStreamPresentation.shouldPublish(previous: "Hola", next: "Hola a", isFinal: false), "fragmentos diminutos no fuerzan otro dibujo")
check(NikiStreamPresentation.shouldPublish(previous: "Hola", next: "Hola, ¿cómo estás?", isFinal: false), "una pausa natural actualiza la respuesta")
check(NikiStreamPresentation.shouldPublish(previous: "Hola", next: "Hola a ti", isFinal: true), "el texto final siempre llega completo")

exit(failures == 0 ? 0 : 1)
