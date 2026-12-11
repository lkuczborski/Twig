import Foundation
import Observation
import TwigCore

/// Git runs independently from discovery so a slow checkout never delays the menu.
@MainActor
@Observable
final class WorktreeGitStatusStore {
    private(set) var results: [String: GitStatusResult] = [:] { didSet { revision &+= 1 } }
    /// Changes whenever any result changes; cheap to compare in derived caches.
    @ObservationIgnored private(set) var revision = 0
    @ObservationIgnored private var folders: [String: StatusTarget] = [:]
    /// Scan order, the fallback for checkouts the menu does not show.
    @ObservationIgnored private var order: [String] = []
    /// The menu's current row order, read when work is scheduled, so the rows a
    /// person sees first (pins, recent opens, project groups) get their status first.
    @ObservationIgnored var displayOrder: (() -> [String])?
    @ObservationIgnored private var pending: Set<String> = []
    @ObservationIgnored private var active: Set<String> = []
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()

    func update(_ items: [ScannedWorktree]) {
        let current = Dictionary(uniqueKeysWithValues: items.map {
            ($0.id, StatusTarget(folder: $0.worktree.folder, isLinked: $0.worktree.isLinked))
        })
        let ids = Set(current.keys)
        pending.formIntersection(ids)
        pending.formUnion(current.keys.filter { folders[$0] != current[$0] })
        if results.keys.contains(where: { !ids.contains($0) }) { results = results.filter { ids.contains($0.key) } }
        folders = current
        order = items.map(\.id)
    }

    func invalidate(ids: Set<String>, all: Bool) {
        pending.formUnion(all ? Set(folders.keys) : ids.intersection(folders.keys))
        schedule()
    }

    func setVisible(_ visible: Bool) {
        guard visible != isVisible else { return }
        isVisible = visible
        if visible {
            // Retry unavailable results on presentation, without an idle polling timer.
            pending.formUnion(folders.keys.filter { results[$0] == nil || results[$0] == .unavailable })
            schedule()
        } else {
            pending.formUnion(active)
            generation = UUID()
            worker?.cancel()
            worker = nil
            active = []
        }
    }

    private func schedule() {
        guard isVisible, worker == nil, !pending.isEmpty else { return }
        var seen: Set<String> = []
        let batch = ((displayOrder?() ?? []) + order).filter { pending.contains($0) && seen.insert($0).inserted }
            .compactMap { id in folders[id].map { (id, $0) } }
        pending.subtract(batch.map(\.0))
        guard !batch.isEmpty else { return }
        active = Set(batch.map(\.0))
        let token = UUID()
        generation = token
        worker = Task { [weak self] in
            await GitStatusBatch.read(batch) { [weak self] id, status in
                await self?.receive(status, for: id, generation: token)
            }
            guard let self, self.generation == token else { return }
            self.active = []
            self.worker = nil
            self.schedule()
        }
    }

    private func receive(_ status: GitStatusResult, for id: String, generation token: UUID) {
        guard token == generation, folders[id] != nil else { return }
        active.remove(id)
        // A newer filesystem event wins over an in-flight result.
        guard !pending.contains(id), results[id] != status else { return }
        results[id] = status
    }
}

private struct StatusTarget: Equatable, Sendable {
    let folder: URL
    let isLinked: Bool
}

private enum GitStatusBatch {
    /// This nonisolated async function and its child tasks execute off the main actor.
    /// Process launches dominate; a few more than four overlap well on modern Macs.
    static let concurrency = min(8, max(4, ProcessInfo.processInfo.activeProcessorCount / 2))

    static func read(_ folders: [(String, StatusTarget)],
                     onResult: @escaping @Sendable (String, GitStatusResult) async -> Void) async {
        await withTaskGroup(of: (String, GitStatusResult).self) { group in
            var remaining = folders.makeIterator()
            for _ in 0..<min(concurrency, folders.count) {
                guard let (id, target) = remaining.next() else { break }
                group.addTask { (id, GitStatusReader().read(at: target.folder, checksMerge: target.isLinked)) }
            }
            while let (id, result) = await group.next() {
                guard !Task.isCancelled else { group.cancelAll(); return }
                await onResult(id, result)
                if let (nextID, target) = remaining.next() {
                    group.addTask { (nextID, GitStatusReader().read(at: target.folder, checksMerge: target.isLinked)) }
                }
            }
        }
    }
}
