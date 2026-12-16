import Darwin
import SwiftUI

struct HestiaDiagnostics: View {
    struct Snapshot {
        var input: [Double] = []
        var playback = false
        var echoProtection = false
        var dropped = 0
        var phrases = 0
        var buffers = 0
        var marks: [String: Double] = [:]
        var residentBytes: UInt64?
    }

    static func residentBytes() -> UInt64? {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { integers in
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), integers, &count)
            }
        }
        return status == KERN_SUCCESS ? info.resident_size : nil
    }

    @ObservedObject var model: NikiModel
    private let refresh = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()

    var body: some View {
        let state = model.diagnostics
        Form {
            Toggle("Medir durante la llamada", isOn: $model.diagnosticsEnabled)
            if model.diagnosticsEnabled {
                Section("Micrófono") {
                    Canvas { context, size in
                        var graph = Path()
                        for (index, level) in state.input.enumerated() {
                            let point = CGPoint(x: Double(index) * size.width / 59, y: size.height * (1 - min(1, level * 18)))
                            if index == 0 { graph.move(to: point) }
                            else { graph.addLine(to: point) }
                        }
                        context.stroke(graph, with: .color(.pink), lineWidth: 1.5)
                    }
                    .frame(height: 40)
                    .accessibilityLabel("Historial del nivel del micrófono")
                    LabeledContent("Captura", value: model.recording ? "Activa" : "Pausada")
                    LabeledContent("Nivel sobre umbral", value: (state.input.last ?? 0) > 0.0035 ? "Sí" : "No")
                    LabeledContent("Cancelación de eco", value: state.echoProtection && model.recording ? "Activa" : "Sin confirmar")
                    LabeledContent("Bloques descartados", value: String(state.dropped))
                }
                Section("Respuesta") {
                    LabeledContent("Inferencia", value: model.busy ? "Activa" : "En espera")
                    LabeledContent("Reproducción", value: state.playback ? "Activa" : "En espera")
                    LabeledContent("Colas", value: "\(state.phrases) frases · \(state.buffers) buffers")
                    if let bytes = state.residentBytes {
                        LabeledContent("RAM de Hestia", value: ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .memory))
                    }
                    ForEach(state.marks.sorted { $0.value < $1.value }, id: \.key) { item in
                        LabeledContent(item.key, value: "\(item.value.formatted(.number.precision(.fractionLength(1)))) ms")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(refresh) { _ in model.refreshDiagnostics() }
        .onDisappear { model.diagnosticsEnabled = false }
    }
}
