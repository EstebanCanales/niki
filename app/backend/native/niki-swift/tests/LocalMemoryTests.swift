import Foundation

@main
struct LocalMemoryTests {
    static func main() throws {
        // La ventana se pide explícita: Phi con 2K, el resto con 8K.
        precondition(OllamaChat.contextLength(for: "dolphin-phi:latest") == 2_048)
        precondition(OllamaChat.contextLength(for: "dolphin3:latest") == 8_192)
        let body = OllamaChat.body(model: "dolphin3:latest", messages: [["role": "user", "content": "hola"]], maxTokens: 150)
        let options = body["options"] as? [String: Int]
        precondition(options?["num_ctx"] == 8_192 && options?["num_predict"] == 150)
        precondition(body["keep_alive"] as? String == "10m")
        let warm = OllamaChat.warmBody(model: "dolphin3:latest")["options"] as? [String: Int]
        precondition(warm?["num_ctx"] == 8_192, "el precalentado usa la misma ventana que la charla")

        // El stream nativo de Ollama es JSON por línea.
        let piece = try OllamaChat.decode(#"{"message":{"role":"assistant","content":"Ho"},"done":false}"#)
        let end = try OllamaChat.decode(#"{"message":{"role":"assistant","content":""},"done":true}"#)
        let blank = try OllamaChat.decode("")
        precondition(piece == .text("Ho") && end == .done && blank == .ignored)
        var failed = false
        do { _ = try OllamaChat.decode(#"{"error":"model not found"}"#) } catch { failed = error.localizedDescription == "model not found" }
        precondition(failed, "un error de Ollama se muestra tal cual")

        // El historial entra hasta donde alcanza, siempre con la pregunta actual.
        let turns = [(role: "user", text: String(repeating: "a", count: 500)),
                     (role: "assistant", text: String(repeating: "b", count: 500)),
                     (role: "user", text: "¿Cómo me llamo?")]
        precondition(LocalHistory.trim(turns, budget: 10_000).count == 3)
        let short = LocalHistory.trim(turns, budget: 600)
        precondition(short.count == 1 && short[0].text == "¿Cómo me llamo?", "no empieza con una respuesta suelta")
        precondition(LocalHistory.trim([(role: "user", text: String(repeating: "x", count: 5_000))], budget: 10).count == 1)
        precondition(LocalHistory.characterBudget(contextLength: 8_192, maxTokens: 500, systemCharacters: 1_000) > 20_000)
        precondition(LocalHistory.characterBudget(contextLength: 2_048, maxTokens: 500, systemCharacters: 9_000) == 600)

        // "Recordá que…" guarda lo que sigue; una frase suelta no.
        precondition(ChatMemory.noteToRemember(in: "Recordá que me llamo Esteban.") == "me llamo Esteban")
        precondition(ChatMemory.noteToRemember(in: "Hestia, acordate de que el viernes tengo examen") == "el viernes tengo examen")
        precondition(ChatMemory.noteToRemember(in: "remember that I like coffee") == "I like coffee")
        precondition(ChatMemory.noteToRemember(in: "No recuerdo que dijiste") == nil)
        precondition(ChatMemory.noteToRemember(in: "recordá que ") == nil)
        let many = (0..<100).map { "nota número \($0) con algo de texto" }
        let capped = ChatMemory.capped(many)
        precondition(capped.last == many.last && capped.joined().utf8.count <= ChatMemory.notesLimit)
        precondition(ChatMemory.instructions(for: []) == nil)
        precondition(ChatMemory.instructions(for: ["me llamo Esteban"])?.contains("- me llamo Esteban") == true)

        // La charla y los recuerdos sobreviven a cerrar la app.
        let folder = FileManager.default.temporaryDirectory.appending(path: "hestia-memoria-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ChatMemory(folder: folder)
        precondition(store.loadConversation().isEmpty && store.loadNotes().isEmpty)
        let saved = (0..<250).map { ChatMemory.SavedLine(role: $0 % 2 == 0 ? "user" : "assistant", text: "mensaje \($0)") }
        store.saveConversation(saved)
        let loaded = ChatMemory(folder: folder).loadConversation()
        precondition(loaded.count == ChatMemory.savedLimit && loaded.last == saved.last)
        store.saveNotes(["me llamo Esteban"])
        precondition(ChatMemory(folder: folder).loadNotes() == ["me llamo Esteban"])
        print("Memoria local: ventana de contexto, stream nativo, historial, recuerdos y guardado pasaron")
    }
}
