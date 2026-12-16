import Foundation

var failures = 0

func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    print((condition() ? "✔ " : "✘ ") + label)
    if !condition() { failures += 1 }
}

let expectedRoles = ["chat", "call", "verme", "settings"]
let expectedTitles = ["Chat", "Voz", "Que me vea", "Settings"]

check(
    DockItem.allCases.map(\.rawValue) == expectedRoles,
    "la navegación solo contiene conversación, voz, cámara y ajustes"
)

check(
    DockItem.allCases.map(\.title) == expectedTitles,
    "cada rol conserva un nombre claro"
)

exit(failures == 0 ? 0 : 1)
