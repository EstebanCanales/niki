import Foundation

var failures = 0

func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    print((condition() ? "✔ " : "✘ ") + label)
    if !condition() { failures += 1 }
}

let persona = NikiPersonaProfile.default
check(persona.operationalRules.localizedCaseInsensitiveContains("incertidumbre"), "Niki nombra la incertidumbre")
check(persona.responseStyle == .friendly, "Niki responde en español cercano")
check(persona.forbiddenBehaviors.localizedCaseInsensitiveContains("no inventes"), "Niki no inventa resultados")

exit(failures == 0 ? 0 : 1)
