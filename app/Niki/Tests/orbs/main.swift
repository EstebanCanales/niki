import CoreGraphics
import Foundation

// El test compila el contrato puro sin cargar todo AppKit/NikiAppModel.
enum NikiAgentVisualState: String {
    case idle
    case listening
    case thinking
    case acting
    case speaking
    case success
    case warning
    case error
}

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

