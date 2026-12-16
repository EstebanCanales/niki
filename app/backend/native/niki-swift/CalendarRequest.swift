import Foundation

enum CalendarRequest {
    static func date(for message: String, now: Date = .now, calendar: Calendar = .current) -> Date? {
        let text = message.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines))
        let explicit = #"^(?:(?:niki|nicky)[, ]+)?(?:(?:por favor[, ]+)?(?:mostrame|muestrame|ensename|abri|abre|quiero ver|puedes mostrarme|podes mostrarme)\s+(?:el|mi)\s+(?:calendario|agenda)|(?:el|mi) calendario|calendario|que tengo (?:en (?:el|mi) (?:calendario|agenda)|(?:hoy|manana|ayer)))(?:\s+(?:de )?(?:hoy|manana|ayer|este mes))?(?:[, ]+por favor)?$"#
        guard text.range(of: explicit, options: .regularExpression) != nil else { return nil }
        let day = calendar.startOfDay(for: now)
        if text.contains("manana") { return calendar.date(byAdding: .day, value: 1, to: day) }
        if text.contains("ayer") { return calendar.date(byAdding: .day, value: -1, to: day) }
        return day
    }
}
