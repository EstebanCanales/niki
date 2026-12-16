import Foundation

enum HestiaRoute {
    static func requiresWeb(_ input: String) -> Bool {
        let text = normalized(input)
        let local = #"\b(en mis|mis archivos|mis notas|mi calendario|en (?:el|este) (?:repo|proyecto)|en mi (?:mac|computadora|proyecto|calendario)|mi (?:contrasena|clave privada|direccion)|my (?:files|notes|calendar|mac|password|private key|address))\b"#
        if text.range(of: local, options: .regularExpression) != nil { return false }
        if text.range(of: #"^(no\b|don.t\b|do not\b)"#, options: .regularExpression) != nil { return false }
        let explicit = #"\b(busca(?:me)?|investiga(?:me)?|consulta|averigua|verifica|search|look up|research|check)\b.{0,80}\b(internet|web|online|en linea|google|fuentes publicas)\b"#
        let search = #"^(busca(?:me)?|investiga(?:me)?|averigua(?:me)?|search for|look up|research)\s+\S"#
        let current = #"\b(noticias|pronostico|clima|tipo de cambio|precio|weather|forecast|news|exchange rate)\b.{0,80}\b(hoy|ahora|actual|reciente|today|now|current|latest)\b|\b(ultimas noticias|noticias recientes|latest news|current weather|today.s forecast)\b"#
        return [explicit, search, current].contains { text.range(of: $0, options: .regularExpression) != nil }
    }

    private static func normalized(_ input: String) -> String {
        input.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es-MX"))
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "¿¡")))
    }

    static func useHermes(_ input: String, enabled: Bool, hybrid: Bool) -> Bool {
        guard enabled else { return false }
        guard hybrid else { return true }
        let text = normalized(input)
        // Route explicit requests only. Hermes still controls permissions and approvals.
        let commands = #"^(abre|abri|abrime|muestra|mostrame|busca|buscame|investiga|investigame|crea|creame|agenda|agendame|programa|programame|ejecuta|ejecutame|open|show me|search for|look up|research|create|schedule|run)\b"#
        return text.range(of: commands, options: .regularExpression) != nil
    }
}
