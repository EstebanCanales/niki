import Foundation

var failures = 0

func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    print((condition() ? "✔ " : "✘ ") + label)
    if !condition() { failures += 1 }
}

check(NikiQuickPrompt.task.isEmpty == false, "la acción rápida de tarea tiene un texto inicial")
check(NikiQuickPrompt.task.localizedCaseInsensitiveContains("recuérdame"), "la tarea usa lenguaje natural para Hermes")
check(NikiQuickPrompt.day.localizedCaseInsensitiveContains("día"), "la acción diaria conserva contexto personal")

exit(failures == 0 ? 0 : 1)
