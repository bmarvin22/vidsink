import Foundation
import os

enum SchedulerEvent: Sendable {
    case started(UUID)
    case event(UUID, EngineEvent)
    case leftQueue(UUID)
}

/// Owns scheduling: concurrency, priority order and the delay between downloads (SPEC §7.1).
actor DownloadScheduler {
    private let engine: any DownloadEngineProtocol
    private let log = Logger(subsystem: "dev.vidsink.app.engine", category: "scheduler")

    private var plans: [UUID: DownloadPlan] = [:]
    private var priorities: [UUID: Int] = [:]
    private var waiting: [UUID] = []
    private var running: [UUID: Task<Void, Never>] = [:]
    private var live: Set<UUID> = []

    private var concurrency: Int = 3
    private var delaySeconds: Int = 0
    private var isPausedAll = false
    private var sink: (@Sendable (SchedulerEvent) -> Void)?

    init(engine: any DownloadEngineProtocol) {
        self.engine = engine
    }

    func setSink(_ sink: @escaping @Sendable (SchedulerEvent) -> Void) {
        self.sink = sink
    }

    func configure(concurrency: Int, delaySeconds: Int) {
        self.concurrency = min(6, max(1, concurrency))
        self.delaySeconds = max(0, min(60, delaySeconds))
        pump()
    }

    func submit(_ plan: DownloadPlan, priority: Int) {
        plans[plan.itemID] = plan
        priorities[plan.itemID] = priority
        if !waiting.contains(plan.itemID) { waiting.append(plan.itemID) }
        pump()
    }

    func cancel(_ itemID: UUID) {
        waiting.removeAll { $0 == itemID }
        plans[itemID] = nil
        if running[itemID] != nil {
            engine.cancel(itemID: itemID)
        } else {
            sink?(.event(itemID, .failed(EngineFailure(code: .canceled, message: "Canceled", detail: nil))))
        }
    }

    func pause(_ itemID: UUID) { engine.pause(itemID: itemID) }
    func resume(_ itemID: UUID) { engine.resume(itemID: itemID) }

    func pauseAll() {
        isPausedAll = true
        for id in running.keys { engine.pause(itemID: id) }
    }

    func resumeAll() {
        isPausedAll = false
        for id in running.keys { engine.resume(itemID: id) }
        pump()
    }

    func remove(_ itemID: UUID) {
        waiting.removeAll { $0 == itemID }
        plans[itemID] = nil
        running[itemID]?.cancel()
        running[itemID] = nil
        engine.cancel(itemID: itemID)
    }

    func activeIDs() -> [UUID] { Array(running.keys) }
    func waitingIDs() -> [UUID] { waiting }

    func cancelAll() {
        for (id, task) in running {
            engine.cancel(itemID: id)
            task.cancel()
        }
        running.removeAll()
        waiting.removeAll()
        plans.removeAll()
    }

    // MARK: - Pump

    private func pump() {
        guard !isPausedAll else { return }
        while running.count < concurrency || nextLivePlan() != nil {
            guard let next = nextReady() else { return }
            start(next)
        }
    }

    private func nextLivePlan() -> UUID? {
        waiting.first { id in
            guard plans[id]?.isLive == true else { return false }
            return !running.keys.contains(id) && live.count < 2
        }
    }

    private func nextReady() -> UUID? {
        guard !waiting.isEmpty else { return nil }
        if running.count < concurrency {
            // Highest priority first, FIFO inside a priority.
            var best: (id: UUID, rank: Int, index: Int)?
            for (index, id) in waiting.enumerated() {
                let rank = priorities[id] ?? 1
                if best == nil || rank > best!.rank { best = (id, rank, index) }
            }
            guard let best else { return nil }
            waiting.remove(at: best.index)
            if live.contains(best.id) { return nextReady() }
            return best.id
        }
        // Live items do not take a normal slot.
        if let liveID = nextLivePlan(), live.count < 2 {
            waiting.removeAll { $0 == liveID }
            return liveID
        }
        return nil
    }

    private func start(_ itemID: UUID) {
        guard let plan = plans[itemID] else { return }
        if plan.isLive { live.insert(itemID) }
        running[itemID] = Task { [weak self] in
            guard let self else { return }
            await self.emit(.started(itemID))
            for await event in await self.engineEvents(for: plan) {
                await self.emit(.event(itemID, event))
                if case .finished = event { break }
                if case .failed = event { break }
            }
            await self.completed(itemID)
        }
    }

    private func engineEvents(for plan: DownloadPlan) -> AsyncStream<EngineEvent> {
        engine.start(plan)
    }

    private func emit(_ event: SchedulerEvent) {
        sink?(event)
    }

    private func completed(_ itemID: UUID) async {
        running[itemID] = nil
        live.remove(itemID)
        plans[itemID] = nil
        priorities[itemID] = nil
        emit(.leftQueue(itemID))
        if delaySeconds > 0, !waiting.isEmpty {
            try? await Task.sleep(for: .seconds(delaySeconds))
        }
        pump()
    }
}
