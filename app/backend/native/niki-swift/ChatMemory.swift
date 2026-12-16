import Foundation

/// Lo que Hestia guarda en la Mac entre una apertura y otra: la charla y lo que pediste
/// que recuerde. Todo queda en `~/Library/Application Support/Niki`, nada sale de la Mac.
struct ChatMemory {
    struct SavedLine: Codable, Equatable {
        let role: String
        let text: String
        var sources: [URL] = []
    }

    /// Cuántos mensajes se guardan. Al modelo se le mandan solo los que entran en su
    /// ventana; el resto queda para que la ventana muestre la charla al volver a abrir.
    static let savedLimit = 200
    /// Tope de lo que se recuerda, para que las notas no se coman la ventana del modelo.
    static let notesLimit = 1_500

    let folder: URL

    static var standard: ChatMemory {
        ChatMemory(folder: URL.applicationSupportDirectory.appending(path: "Niki"))
    }

    private var conversationFile: URL { folder.appending(path: "conversacion.json") }
    private var notesFile: URL { folder.appending(path: "recuerdos.json") }

    func loadConversation() -> [SavedLine] {
        guard let data = try? Data(contentsOf: conversationFile) else { return [] }
        return (try? JSONDecoder().decode([SavedLine].self, from: data)) ?? []
    }

    func saveConversation(_ lines: [SavedLine]) {
        write(Array(lines.suffix(Self.savedLimit)), to: conversationFile)
    }

    func loadNotes() -> [String] {
        guard let data = try? Data(contentsOf: notesFile) else { return [] }
        return (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }

    func saveNotes(_ notes: [String]) {
        write(Self.capped(notes), to: notesFile)
    }

    private func write<T: Encodable>(_ value: T, to file: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: file, options: .atomic)
    }

    /// Se quedan las notas más nuevas que entran en el tope.
    static func capped(_ notes: [String]) -> [String] {
        var kept: [String] = []
        var used = 0
        for note in notes.reversed() {
            if used + note.utf8.count > notesLimit { break }
            kept.insert(note, at: 0)
            used += note.utf8.count
        }
        return kept
    }

    /// Si el mensaje pide recordar algo ("recordá que…", "acordate de que…", "remember that…"),
    /// devuelve qué recordar. Solo cuenta si el pedido abre el mensaje, para no guardar
    /// frases sueltas como "no recuerdo que dijiste".
    static func noteToRemember(in message: String) -> String? {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = text.lowercased()
        let openers = [
            "recordá que ", "recorda que ", "recuerda que ", "acordate de que ", "acordate que ",
            "acuérdate de que ", "acuerdate de que ", "acuérdate que ", "no te olvides de que ",
            "no te olvides que ", "guardá que ", "guarda que ", "remember that ",
        ]
        for prefix in ["hestia, ", "hestia ", "niki, ", "niki ", ""] {
            for opener in openers where lowered.hasPrefix(prefix + opener) {
                guard let start = text.index(text.startIndex, offsetBy: (prefix + opener).count, limitedBy: text.endIndex)
                else { return nil }
                let note = text[start...].trimmingCharacters(in: CharacterSet(charactersIn: " .!¡?¿"))
                return note.isEmpty ? nil : String(note.prefix(300))
            }
        }
        return nil
    }

    /// Lo que se suma a las instrucciones del modelo local con lo que pediste recordar.
    static func instructions(for notes: [String]) -> String? {
        guard !notes.isEmpty else { return nil }
        return "Esto te pidió el usuario que recordaras. Usalo cuando venga al caso, sin repetirlo de memoria:\n"
            + notes.map { "- " + $0 }.joined(separator: "\n")
    }
}
