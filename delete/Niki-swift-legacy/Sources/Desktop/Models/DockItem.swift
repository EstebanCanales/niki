import Foundation

enum DockItem: String, CaseIterable, Identifiable {
    case chat
    case call        // Voz: inicia/detiene la conversación con Niki
    case verme       // Conversación con la cámara prendida: Niki te ve mientras hablan
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chat: return "Chat"
        case .call: return "Voz"
        case .verme: return "Que me vea"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .chat: return "message"
        case .call: return "waveform"
        case .verme: return "video.fill"
        case .settings: return "gearshape.2"
        }
    }
}
