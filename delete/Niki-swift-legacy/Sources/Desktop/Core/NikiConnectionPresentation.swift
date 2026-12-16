import Foundation

struct NikiConnectionPresentation: Equatable {
    let title: String
    let detail: String
    let action: String?

    static func offline(backendURL: String) -> Self {
        Self(
            title: "Niki necesita el backend",
            detail: "No encuentro el servicio en \(backendURL). En una Terminal: cd app/backend && npm run dev. Después tocá Revisar conexión.",
            action: "Revisar conexión"
        )
    }

    static func online(summary: String) -> Self {
        Self(title: summary, detail: "Hermes está listo para ayudarte.", action: nil)
    }
}
