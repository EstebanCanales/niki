import Foundation
import CoreGraphics
import Darwin

@MainActor
final class LocalTraining: ObservableObject {
    @Published private(set) var status = ""
    @Published private(set) var running = false
    @Published var idleTraining = false {
        didSet { UserDefaults.standard.set(idleTraining, forKey: "niki.idleTraining") }
    }
    private var process: Process?
    private var automaticRun = false
    private var paused = false
    private var timer: Timer?
    private var lastAttempt: String?

    func watchIdle(isCallActive: @escaping @MainActor () -> Bool) {
        idleTraining = UserDefaults.standard.bool(forKey: "niki.idleTraining")
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkIdle(isCallActive: isCallActive())
            }
        }
    }

    private func checkIdle(isCallActive: Bool) {
        let activity: [CGEventType] = [.keyDown, .flagsChanged, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel]
        let idleFor = activity.map {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
        }.min() ?? 0
        let eligible = idleTraining && !isCallActive && idleFor >= 300
            && ProcessInfo.processInfo.thermalState.rawValue <= ProcessInfo.ThermalState.fair.rawValue
        if let process, automaticRun, process.isRunning, eligible == paused {
            let pid = process.processIdentifier
            if getpgid(pid) == pid, kill(-pid, eligible ? SIGCONT : SIGSTOP) == 0 {
                paused = !eligible
                status = paused ? "Entrenamiento en pausa." : "Entrenando adaptador local…"
            }
        }
        guard eligible, process == nil,
              let directory = environment["NIKI_TRAIN_DATA"],
              let model = environment["NIKI_TRAIN_MODEL"],
              environment["NIKI_TRAIN_PYTHON"] != nil else { return }
        let files = ["train", "valid", "test"].map {
            URL(fileURLWithPath: directory).appending(path: $0 + ".jsonl")
        }
        let versions = files.compactMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        guard versions.count == files.count else { return }
        let attempt = ([directory, model] + versions.map { String($0.timeIntervalSince1970) }).joined(separator: "|")
        guard attempt != lastAttempt, attempt != UserDefaults.standard.string(forKey: "niki.lastIdleTraining") else { return }
        lastAttempt = attempt
        start(automatic: true, attempt: attempt)
    }
    private let environment = ProcessInfo.processInfo.environment

    func cancel() {
        guard let process, process.isRunning else { return }
        let pid = process.processIdentifier
        if getpgid(pid) == pid {
            _ = kill(-pid, SIGTERM)
            _ = kill(-pid, SIGCONT)
        } else { process.terminate() }
    }

    func start(automatic: Bool = false, attempt: String? = nil) {
        guard process == nil else { return }
        guard let python = environment["NIKI_TRAIN_PYTHON"],
              let model = environment["NIKI_TRAIN_MODEL"],
              let dataset = environment["NIKI_TRAIN_DATA"],
              FileManager.default.isExecutableFile(atPath: python),
              let script = Bundle.main.url(forResource: "train", withExtension: "py") else {
            status = "Configurá el entorno MLX, el modelo y la carpeta de ejemplos revisados."
            return
        }
        let directory = URL.applicationSupportDirectory.appending(path: "Niki/Training", directoryHint: .isDirectory)
        let output = directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let job = Process()
        job.executableURL = URL(fileURLWithPath: python)
        job.arguments = [script.path, "--data", dataset, "--model", model, "--output", output.path] + ["--isolated-process-group"]
        job.standardOutput = FileHandle.nullDevice
        job.standardError = FileHandle.nullDevice
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            job.terminationHandler = { [weak self] finished in
                let success = finished.terminationStatus == 0
                Task { @MainActor in
                    self?.process = nil
                    self?.running = false
                    self?.paused = false
                    if success, let attempt { UserDefaults.standard.set(attempt, forKey: "niki.lastIdleTraining") }
                    self?.status = success
                        ? "Ajuste terminado. Resultados en Application Support/Niki/Training."
                        : "El ajuste falló. Revisá los ejemplos, el modelo y los registros de entrenamiento."
                }
            }
            try job.run()
            process = job
            automaticRun = automatic
            running = true
            status = "Entrenando adaptador local…"
        } catch {
            status = error.localizedDescription
        }
    }
}
