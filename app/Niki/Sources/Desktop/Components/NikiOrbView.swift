import SwiftUI

/// Reusable native renderer. `size` accepts any value so it can serve the
/// hero orb, inline message indicator, notch and voice panel.
struct NikiThinkingOrbView: View {
    let state: NikiThinkingOrbState
    let size: CGFloat
    var speed: Double = 1
    var paused: Bool = false
    /// Nivel de audio en vivo (0...1) — micrófono del usuario o reproducción de TTS de Niki.
    /// Se suma a la energía propia del estado para que el orbe reaccione al instante a la
    /// voz real, no solo al estado discreto (escuchando/hablando/...), dando sensación de
    /// conversación en vivo en vez de una animación de "modo" estática.
    var liveLevel: Double = 0
    /// Modo sereno: el orbe gira más lento, reacciona a la voz con menos amplitud y
    /// filtra el medidor de audio con más inercia. Es el que se usa en el notch durante
    /// una llamada, donde el orbe está en pantalla minutos enteros y el nerviosismo
    /// cuadro a cuadro cansa.
    var calm: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// El medidor de audio llega a saltos (un valor por buffer). Pintarlo crudo hace
    /// que el orbe tiemble. Lo pasamos por un filtro de un polo con constantes
    /// distintas para subir y bajar: sube razonablemente rápido para que se sienta
    /// en vivo, y cae despacio para que no parpadee entre sílabas.
    private final class LiveSmoother {
        var value: Double = 0
        var last: Date?
    }
    @State private var smoother = LiveSmoother()

    /// Figura de la que venimos y cuándo empezó el cambio. Mientras la transición está
    /// viva dibujamos la mezcla de ambas, así los puntos se reacomodan en vez de saltar.
    @State private var fromState: NikiThinkingOrbState?
    @State private var transitionStart: Date?

    /// Un poco más larga que un fundido simple: el escalonado reparte las salidas de
    /// los puntos dentro de esta ventana, y se necesita aire para que la ola se lea.
    private static let transitionDuration: Double = 1.15

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            Canvas { context, canvasSize in
                let side = min(canvasSize.width, canvasSize.height)
                let now = timeline.date

                // Filtro del nivel de audio. `smoother` es una clase, no estado de
                // SwiftUI: mutarla acá no invalida la vista (el TimelineView ya repinta).
                let target = min(1, max(0, liveLevel))
                let dt = min(0.25, smoother.last.map { now.timeIntervalSince($0) } ?? (1.0 / 60))
                smoother.last = now
                let rising = target > smoother.value
                let tau = calm ? (rising ? 0.16 : 0.42) : (rising ? 0.05 : 0.14)
                smoother.value += (target - smoother.value) * (1 - exp(-dt / tau))
                let live = smoother.value
                // Cuánto de ese nivel llega a la geometría (vibración del anillo).
                let liveGain = calm ? 0.42 : 1.0

                func frame(for s: NikiThinkingOrbState) -> NikiOrbFrame {
                    let kind = NikiOrbConfig.kind(for: s)
                    var (opts, baseSpeed) = NikiOrbConfig.options(for: kind, size: side)
                    opts.live = live * liveGain
                    let phase = reduceMotion || paused
                        ? 0.72
                        : now.timeIntervalSinceReferenceDate
                            * max(0.1, speed) * baseSpeed * 0.1 * (1 + (calm ? 0.16 : 0.45) * live)
                    return NikiOrbBuilder.build(kind: kind, size: side, time: phase, opts: opts)
                }

                var rendered = frame(for: state)
                if !reduceMotion,
                   let from = fromState,
                   let start = transitionStart,
                   NikiOrbConfig.kind(for: from) != NikiOrbConfig.kind(for: state) {
                    let elapsed = now.timeIntervalSince(start)
                    if elapsed < Self.transitionDuration {
                        // Progreso lineal a propósito: el suavizado va por punto dentro
                        // de `blend`, junto con su retardo. Aplicarlo también acá haría
                        // el cambio pastoso.
                        let raw = max(0, min(1, elapsed / Self.transitionDuration))
                        let center = CGPoint(x: side / 2, y: side / 2)
                        rendered = NikiOrbMath.blend(frame(for: from), rendered, raw, center: center)
                    }
                }
                draw(frame: rendered, context: &context, size: canvasSize, side: side)
            }
            .accessibilityLabel(state.label)
        }
        .frame(width: size, height: size)
        .drawingGroup()
        .onChange(of: state) { old, new in
            guard NikiOrbConfig.kind(for: old) != NikiOrbConfig.kind(for: new) else {
                // Mismo dibujo con otro nombre de estado: no hay nada que transicionar.
                // Reiniciar acá era lo que hacía titilar el orbe cuando el agente pasaba
                // por varios estados que comparten figura.
                return
            }
            // Si ya había una transición a medias, no se puede simplemente decir "vengo
            // de `old`": los puntos están a mitad de camino. Antes de la mitad seguimos
            // considerando origen la figura original (volver ahí es el camino corto);
            // pasada la mitad, el origen real es la figura a la que casi habíamos
            // llegado. Sin esto el orbe pegaba un salto al encadenar cambios.
            if let start = transitionStart,
               let previousFrom = fromState,
               Date().timeIntervalSince(start) < Self.transitionDuration {
                let progress = Date().timeIntervalSince(start) / Self.transitionDuration
                fromState = progress < 0.5 ? previousFrom : old
            } else {
                fromState = old
            }
            transitionStart = Date()
        }
    }

    /// Dibuja el frame ya proyectado en tinta monocromática, igual que el sistema
    /// Thinking Orbs original. El acento de Niki vive fuera del dibujo y nunca altera
    /// la profundidad relativa de líneas o puntos.
    private func draw(frame: NikiOrbFrame, context: inout GraphicsContext, size: CGSize, side: CGFloat) {
        // El builder proyecta en un lienzo de lado `side`; centramos si el canvas no es cuadrado.
        let dx = (size.width - side) / 2
        let dy = (size.height - side) / 2

        for line in frame.lines {
            let b = 1 - min(1, max(0, line.white))
            var path = Path()
            path.move(to: CGPoint(x: line.x1 + dx, y: line.y1 + dy))
            path.addLine(to: CGPoint(x: line.x2 + dx, y: line.y2 + dy))
            context.stroke(path,
                           with: .color(Color(white: b).opacity(line.a)),
                           lineWidth: line.w)
        }

        context.blendMode = .screen
        for dot in frame.dots {
            let b = 1 - min(1, max(0, dot.white))
            let cx = dot.x + dx, cy = dot.y + dy
            let color = Color(white: min(1, b + 0.14 * b * b))
            // Halo suave en los puntos más brillantes — da el glow del original.
            if b > 0.62 {
                let g = dot.r * 3.0
                context.fill(Path(ellipseIn: CGRect(x: cx - g, y: cy - g, width: g * 2, height: g * 2)),
                             with: .color(color.opacity(dot.a * 0.05 * (b - 0.62) / 0.38)))
            }
            context.fill(Path(ellipseIn: CGRect(x: cx - dot.r, y: cy - dot.r,
                                                width: dot.r * 2, height: dot.r * 2)),
                         with: .color(color.opacity(dot.a)))
        }
    }

}

/// Shared surface wrapper. The geometry stays monochrome; the product accent is a
/// deliberately quiet halo outside the renderer so every state remains legible.
struct NikiOrbView: View {
    let state: NikiThinkingOrbState
    let accentHex: String
    var size: CGFloat = 840
    var speed: Double = 1
    var paused: Bool = false
    var liveLevel: Double = 0
    var calm: Bool = false

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(hex: accentHex).opacity(0.14),
                            Color(hex: accentHex).opacity(0.04),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: size * 0.52
                    )
                )
                .frame(width: size * 1.04, height: size * 1.04)
                .blur(radius: max(1.5, size * 0.025))
                .accessibilityHidden(true)

            NikiThinkingOrbView(
                state: state,
                size: size,
                speed: speed,
                paused: paused,
                liveLevel: liveLevel,
                calm: calm
            )
        }
        .frame(width: size, height: size)
    }
}
