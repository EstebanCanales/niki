import Foundation
import Synchronization

/// Exactly one writer (the input tap) and one reader (the main queue).
final class CaptureFrameInbox: @unchecked Sendable {
    struct Frame {
        let samples: [Float]
        let level: Double
    }

    private struct Metadata {
        var frames = 0
        var level = 0.0
    }

    private let capacity: Int
    private let maxFrames: Int
    private let storage: UnsafeMutablePointer<Float>
    private let metadata: UnsafeMutablePointer<Metadata>
    private let readIndex = Atomic(0)
    private let writeIndex = Atomic(0)
    private let dropped = Atomic(0)

    var droppedBlocks: Int { dropped.load(ordering: .relaxed) }

    init(slots: Int = 16, maxFrames: Int) {
        precondition(slots > 1 && maxFrames > 0)
        self.capacity = slots
        self.maxFrames = maxFrames
        storage = .allocate(capacity: slots * maxFrames)
        storage.initialize(repeating: 0, count: slots * maxFrames)
        metadata = .allocate(capacity: slots)
        metadata.initialize(repeating: Metadata(), count: slots)
    }

    deinit {
        storage.deinitialize(count: capacity * maxFrames)
        storage.deallocate()
        metadata.deinitialize(count: capacity)
        metadata.deallocate()
    }

    @discardableResult
    func push(_ samples: UnsafePointer<Float>, count: Int, level: Double) -> Bool {
        let write = writeIndex.load(ordering: .relaxed)
        let next = (write + 1) % capacity
        guard count > 0, count <= maxFrames, next != readIndex.load(ordering: .acquiring) else {
            dropped.wrappingAdd(1, ordering: .relaxed)
            return false
        }
        storage.advanced(by: write * maxFrames).update(from: samples, count: count)
        metadata[write] = Metadata(frames: count, level: level)
        writeIndex.store(next, ordering: .releasing)
        return true
    }

    func pop() -> Frame? {
        let read = readIndex.load(ordering: .relaxed)
        guard read != writeIndex.load(ordering: .acquiring) else { return nil }
        let info = metadata[read]
        let buffer = UnsafeBufferPointer(start: storage.advanced(by: read * maxFrames), count: info.frames)
        let frame = Frame(samples: Array(buffer), level: info.level)
        readIndex.store((read + 1) % capacity, ordering: .releasing)
        return frame
    }
}
