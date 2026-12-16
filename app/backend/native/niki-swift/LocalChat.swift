import Foundation

/// La charla local con Ollama, por su API nativa (`/api/chat`).
///
/// Antes iba por `/v1/chat/completions`, que no deja elegir la ventana de contexto: Ollama
/// usaba la suya por defecto (4K, o 2K en versiones viejas) y cortaba en silencio los turnos
/// más viejos. Por eso Hestia "se olvidaba" de lo que se acababa de hablar. Acá la ventana
/// se pide explícita (`num_ctx`) y el historial se recorta antes de mandarlo, sabiendo
/// cuánto entra, en vez de dejar que Ollama tire lo que no cabe.
enum OllamaChat {
    /// Contexto que se pide para cada modelo. Phi se entrenó con 2K; el resto aguanta más
    /// y 8K alcanza para una charla larga sin cargar de más la memoria de la Mac.
    static func contextLength(for model: String) -> Int {
        model.hasPrefix("dolphin-phi") ? 2_048 : 8_192
    }

    /// El cuerpo de `/api/chat`. `keep_alive` igual que el precalentado, para que el modelo
    /// no se recargue entre turnos; `num_ctx` también igual, porque si cambia Ollama recarga.
    static func body(model: String, messages: [[String: String]], maxTokens: Int) -> [String: Any] {
        [
            "model": model,
            "messages": messages,
            "stream": true,
            "keep_alive": "10m",
            "options": ["num_ctx": contextLength(for: model), "num_predict": maxTokens],
        ]
    }

    /// El cuerpo del precalentado (`/api/generate` sin prompt), con la misma ventana.
    static func warmBody(model: String) -> [String: Any] {
        ["model": model, "prompt": "", "stream": false, "keep_alive": "10m",
         "options": ["num_ctx": contextLength(for: model)]]
    }

    private struct Chunk: Decodable {
        struct Message: Decodable { let content: String? }
        let message: Message?
        let done: Bool?
        let error: String?
    }

    /// Una línea del stream de `/api/chat` (JSON por línea, no SSE).
    static func decode(_ line: String) throws -> ChatStream.Event {
        let value = line.trimmingCharacters(in: .whitespaces)
        guard value.hasPrefix("{") else { return .ignored }
        let chunk = try JSONDecoder().decode(Chunk.self, from: Data(value.utf8))
        if let error = chunk.error { throw ChatStream.Failure(message: error) }
        if let content = chunk.message?.content, !content.isEmpty {
            // El último trozo puede traer texto y `done` a la vez; el texto va primero y el
            // final lo marca la línea siguiente o el fin del stream.
            return .text(content)
        }
        return chunk.done == true ? .done : .ignored
    }
}

/// Qué parte de la charla se manda al modelo local.
enum LocalHistory {
    /// Lo que se reserva de la ventana para las instrucciones y la respuesta. El resto es
    /// para el historial. Unos 3 caracteres por token es una cuenta conservadora en español.
    static func characterBudget(contextLength: Int, maxTokens: Int, systemCharacters: Int) -> Int {
        max(600, (contextLength - maxTokens - 200) * 3 - systemCharacters)
    }

    /// Los turnos más recientes que entran en el presupuesto, siempre con la pregunta actual
    /// y sin empezar con una respuesta suelta.
    static func trim(_ turns: [(role: String, text: String)], budget: Int) -> [(role: String, text: String)] {
        var kept: [(role: String, text: String)] = []
        var used = 0
        for turn in turns.reversed() {
            let size = turn.text.utf8.count
            if !kept.isEmpty && used + size > budget { break }
            kept.insert(turn, at: 0)
            used += size
        }
        while kept.count > 1 && kept.first?.role == "assistant" { kept.removeFirst() }
        return kept
    }
}
