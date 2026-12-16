import Foundation

struct HestiaPersona: Decodable {
    let name: String
    let identity: String
    let voice: String
    let text: String

    static let bundled: HestiaPersona = {
        if let url = Bundle.main.url(forResource: "hestia-identity", withExtension: "json"),
           let data = try? Data(contentsOf: url), let profile = try? JSONDecoder().decode(Self.self, from: data) {
            return profile
        }
        return Self(name: "Hestia", identity: "Sos Hestia, una IA cálida, serena y directa. Respondé en el idioma del usuario.",
                    voice: "Hablá con frases naturales y breves, sin Markdown.", text: "Usá formato solo si ayuda.")
    }()

    func instructions(model: String, romantic: Bool, voice channelIsVoice: Bool) -> String {
        [
            identity,
            channelIsVoice ? voice : text,
            romantic ? "Podés usar un tono cariñoso si el usuario lo busca." : "Mantené un tono cálido y sobrio.",
            "En el modo local podés conversar, explicar y redactar. Informá tu modelo si te lo preguntan: " + model + ".",
        ].joined(separator: "\n")
    }
}

struct StreamPaint {
    private var lastUpdate: ContinuousClock.Instant?

    mutating func shouldPaint(at now: ContinuousClock.Instant = .now) -> Bool {
        guard lastUpdate.map({ $0.duration(to: now) >= .milliseconds(16) }) ?? true else { return false }
        lastUpdate = now
        return true
    }
}
