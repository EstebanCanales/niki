import Foundation

var failures = 0
func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    print((condition() ? "✔ " : "✘ ") + label)
    if !condition() { failures += 1 }
}

let offline = NikiConnectionPresentation.offline(backendURL: "http://127.0.0.1:8000")
check(offline.title == "Niki necesita el backend", "el estado offline explica la causa")
check(offline.detail.contains("127.0.0.1:8000"), "el estado offline muestra el endpoint exacto")
check(offline.detail.contains("npm run dev"), "el estado offline indica cómo iniciar el backend")
check(offline.action == "Revisar conexión", "el estado offline ofrece una acción útil")
check(
    !offline.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !(offline.action ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
    "el espacio principal puede explicar y recuperar una conexión caída"
)

let online = NikiConnectionPresentation.online(summary: "Hermes listo")
check(online.title == "Hermes listo", "el estado conectado conserva el resumen del runtime")
check(online.action == nil, "el estado conectado no distrae con una acción")

exit(failures == 0 ? 0 : 1)
