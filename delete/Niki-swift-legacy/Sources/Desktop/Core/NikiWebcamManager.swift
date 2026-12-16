import AVFoundation
import AppKit

final class WebcamManager: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let shared = WebcamManager()
    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "niki.webcam")
    private var users = 0
    private var latestFrame: Data?
    private var frameObserver: ((CVPixelBuffer) -> Void)?

    func retener() {
        users += 1
        guard users == 1 else { return }
        queue.async { [weak self] in self?.start() }
    }

    func soltar() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        queue.async { [weak self] in self?.session.stopRunning() }
    }

    func capturarCuadro(_ completion: @escaping (Data?) -> Void) {
        completion(latestFrame)
    }

    func capturarCuadro(tiempoLimite: TimeInterval, _ completion: @escaping (Data?) -> Void) {
        completion(latestFrame)
    }

    func observarCuadros(_ observer: @escaping (CVPixelBuffer) -> Void) {
        frameObserver = observer
    }

    func dejarDeObservar() {
        frameObserver = nil
    }

    private func start() {
        guard !session.isRunning, let camera = AVCaptureDevice.default(for: .video) else { return }
        guard let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input), session.canAddOutput(output) else { return }
        session.addInput(input)
        output.setSampleBufferDelegate(self, queue: queue)
        output.alwaysDiscardsLateVideoFrames = true
        session.addOutput(output)
        session.startRunning()
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        frameObserver?(buffer)
        let ciImage = CIImage(cvPixelBuffer: buffer)
        let rep = NSCIImageRep(ciImage: ciImage)
        let frame = NSImage(size: rep.size)
        frame.addRepresentation(rep)
        latestFrame = frame.tiffRepresentation
    }
}
