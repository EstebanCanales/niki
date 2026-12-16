import Foundation

enum NikiConversationContext {
    static func makeMessages(
        history: [NikiHermesMessage],
        persona: NikiPersonaProfile,
        maximumHistory: Int = 18
    ) -> [NikiHermesMessage] {
        let recentHistory = Array(
            history
                .filter { $0.role != "system" }
                .suffix(max(1, maximumHistory))
        )

        return [NikiHermesMessage(role: "system", content: systemInstruction(for: persona))] + recentHistory
    }

    private static func systemInstruction(for persona: NikiPersonaProfile) -> String {
        """
        Sos \(persona.assistantName), una compañera personal para Mac.
        \(persona.operationalRules)
        Estilo: \(persona.responseStyle.rawValue). Tono: \(persona.tone.rawValue). Brevedad: \(persona.brevity.rawValue).
        \(persona.forbiddenBehaviors)
        Si falta información, preguntá lo mínimo necesario. Priorizá una respuesta útil y una siguiente acción clara.
        """
    }
}

enum NikiStreamPresentation {
    private static let minimumCharacterDelta = 24
    private static let naturalBreaks: Set<Character> = [".", "!", "?", "…", "\n"]

    static func shouldPublish(previous: String, next: String, isFinal: Bool) -> Bool {
        guard next != previous, !next.isEmpty else { return false }
        if previous.isEmpty || isFinal { return true }
        if next.count - previous.count >= minimumCharacterDelta { return true }
        return next.last.map { naturalBreaks.contains($0) } ?? false
    }
}
