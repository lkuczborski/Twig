import Foundation

/// Bounded CPU/filesystem fan-out for independent, synchronous checkout work.
/// Results keep the input order, so callers stay deterministic.
enum Parallel {
    static func map<Element: Sendable, Result: Sendable>(
        _ elements: [Element], _ transform: @Sendable (Element) -> Result
    ) -> [Result] {
        guard elements.count > 1 else { return elements.map(transform) }
        let storage = ResultStorage<Result>(count: elements.count)
        DispatchQueue.concurrentPerform(iterations: elements.count) { index in
            storage.set(transform(elements[index]), at: index)
        }
        return storage.values()
    }
}

/// Each index is written exactly once by one worker, then read after all workers finish.
private final class ResultStorage<Value>: @unchecked Sendable {
    private var slots: [Value?]
    private let lock = NSLock()

    init(count: Int) { slots = Array(repeating: nil, count: count) }

    func set(_ value: Value, at index: Int) {
        lock.lock(); slots[index] = value; lock.unlock()
    }

    func values() -> [Value] {
        lock.lock(); defer { lock.unlock() }
        return slots.map { $0! }
    }
}
