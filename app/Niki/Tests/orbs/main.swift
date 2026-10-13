import CoreGraphics
import Foundation

private var failures = 0

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if condition() {
        print("✔ \(message)")
    } else {
        failures += 1
        print("✘ \(message)")
    }
}

let expectedStates = [
    "working",
    "searching",
    "solving",
    "listening",
    "connecting",
    "weaving",
    "composing",
    "breathing",
    "shaping",
]

check(
    NikiThinkingOrbState.allCases.map(\.rawValue) == expectedStates,
    "usa los nueve estados oficiales en orden estable"
)
check(
    NikiThinkingOrbState.allCases.allSatisfy {
        !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !$0.functionDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    },
    "cada estado explica su nombre y función"
)

let compatibility: [(NikiAgentVisualState, NikiThinkingOrbState?)] = [
    (.idle, .breathing),
    (.listening, .listening),
    (.thinking, .solving),
    (.acting, .working),
    (.speaking, .composing),
    (.success, .shaping),
    (.warning, nil),
    (.error, nil),
]
for (legacy, expected) in compatibility {
    check(
        NikiThinkingOrbState.compatibilityState(for: legacy) == expected,
        "compatibilidad \(legacy.rawValue)"
    )
}

let decoder = JSONDecoder()
let knownPatch = try? decoder.decode(
    NikiRuntimeAgentPatch.self,
    from: Data(#"{"state":"thinking","orbState":"searching"}"#.utf8)
)
check(knownPatch?.orbState == .searching, "decodifica una fase conocida")

let missingPatch = try? decoder.decode(
    NikiRuntimeAgentPatch.self,
    from: Data(#"{"state":"acting"}"#.utf8)
)
check(missingPatch?.orbState == nil, "tolera orbState ausente")

let unknownPatch = try? decoder.decode(
    NikiRuntimeAgentPatch.self,
    from: Data(#"{"state":"thinking","orbState":"future_phase"}"#.utf8)
)
check(
    unknownPatch != nil && unknownPatch?.orbState == nil,
    "tolera orbState desconocido sin perder el parche"
)

let runtimeEvents: [(String, NikiThinkingOrbState?)] = [
    ("tool.search.started", .searching),
    ("tool.web_lookup.completed", .searching),
    ("tool.memory.completed", .weaving),
    ("context.merge.finished", .weaving),
    ("tool.started", .working),
    ("action.progress", .working),
    ("response.delta", .composing),
    ("run.completed", .shaping),
    ("run.queued", .solving),
    ("run.started", .solving),
    ("service.connecting.started", .connecting),
    ("service.connection.completed", .connecting),
    ("tool.connect.started", .connecting),
    ("run.failed", nil),
    ("runtime.error", nil),
]
for (event, expected) in runtimeEvents {
    check(
        NikiThinkingOrbState.runtimeEventState(for: event) == expected,
        "evento \(event) → \(expected?.rawValue ?? "sin cambio")"
    )
}

let geometries = NikiThinkingOrbState.allCases.map { NikiOrbConfig.kind(for: $0).rawValue }
check(Set(geometries).count == 9, "cada estado tiene geometría propia")

check(
    NikiNotchCompanionPresentation.resolve(
        orbState: .breathing,
        voiceRecording: false,
        voiceProcessing: false,
        speaking: false,
        hasError: false
    ) == .resting,
    "el companion descansa cuando Niki está tranquila"
)
check(
    NikiNotchCompanionPresentation.resolve(
        orbState: .searching,
        voiceRecording: false,
        voiceProcessing: false,
        speaking: false,
        hasError: false
    ) == .active,
    "el companion muestra actividad sin reemplazar la app"
)
check(
    NikiNotchCompanionPresentation.resolve(
        orbState: .working,
        voiceRecording: false,
        voiceProcessing: false,
        speaking: false,
        hasError: true
    ) == .needsAttention,
    "el companion prioriza una atención requerida"
)
check(
    NikiNotchCompanionPresentation.resolve(
        orbState: .breathing,
        voiceRecording: false,
        voiceProcessing: false,
        speaking: false,
        hasError: false,
        needsApproval: true
    ) == .needsAttention,
    "una aprobación pendiente pide atención en el companion"
)
check(
    NikiNotchCompanionPresentation.active.showsActivityTicker,
    "el trabajo activo habilita una línea de actividad"
)
check(
    !NikiNotchCompanionPresentation.resting.showsActivityTicker,
    "el companion en reposo no añade ruido visual"
)
check(
    NikiNotchCompanionPresentation.active.usesIntermediatePeek,
    "el trabajo activo pasa primero por un vistazo del notch"
)
check(
    !NikiNotchCompanionPresentation.resting.usesIntermediatePeek,
    "Niki no abre un vistazo cuando está en reposo"
)
check(
    NikiNotchCompanionApproval.visibleChoices(["once", "deny", "always"]) == ["once", "deny"],
    "el companion limita las aprobaciones rápidas a dos decisiones"
)
check(
    NikiNotchCompanionApproval.visibleChoices([]).isEmpty,
    "el companion no inventa acciones de aprobación"
)

for state in NikiThinkingOrbState.allCases {
    for size: CGFloat in [20, 64] {
        let kind = NikiOrbConfig.kind(for: state)
        let (options, _) = NikiOrbConfig.options(for: kind, size: size)
        let frame = NikiOrbBuilder.build(
            kind: kind,
            size: size,
            time: 0.72,
            opts: options
        )
        check(
            !frame.dots.isEmpty || !frame.lines.isEmpty,
            "\(state.rawValue) dibuja a \(Int(size)) px"
        )
    }
}

if failures == 0 {
    print("\nTODO OK")
    exit(0)
}

print("\n\(failures) FALLOS")
exit(1)
