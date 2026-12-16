@main
struct SpeechChunksTests {
    static func main() {
        var chunks = SpeechChunks()
        precondition(chunks.push("Estoy acá, mi amor").isEmpty)
        precondition(chunks.push(".").isEmpty)
        precondition(chunks.push(" Respirá conmigo. ") == ["Estoy acá, mi amor.", "Respirá conmigo."])
        precondition(chunks.push("Tomate 2.5 minutos").isEmpty)
        precondition(chunks.finish() == "Tomate 2.5 minutos")
        precondition(chunks.finish().isEmpty)
        print("Sentence streaming: split tokens, live sentences, and final tail passed")
    }
}
