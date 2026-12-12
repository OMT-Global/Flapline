import Foundation
import QuartzCore
import AppKit

// Hold and shuffle use elapsed time. Wall-clock modes resample the current
// date on every wake, even when a busy run loop misses a second.
struct DisplaySchedule: Equatable {
    enum Action: Equatable {
        case refreshTime
        case drift(until: CFTimeInterval)
        case wave
    }

    let delay: TimeInterval
    let action: Action

    static func afterFrame(_ configuration: SplitFlapConfiguration,
                           wallTime: Date, elapsed: CFTimeInterval) -> Self {
        switch configuration.displayMode {
        case .clock, .combined, .world:
            let interval = configuration.layout.showSeconds ? 1.0 : (configuration.displayMode == .world ? 10.0 : 60.0)
            let seconds = wallTime.timeIntervalSinceReferenceDate
            return Self(delay: (floor(seconds / interval) + 1) * interval - seconds, action: .refreshTime)
        case .playlist:
            return afterFrame(configuration.resolved(at: wallTime, elapsed: elapsed), wallTime: wallTime, elapsed: elapsed)
        case .countdown, .departures, .holiday:
            // All three modes may page when the board is narrow.
            let seconds = wallTime.timeIntervalSince1970
            return Self(delay: (floor(seconds / 10) + 1) * 10 - seconds, action: .refreshTime)
        case .date:
            let midnight = Calendar.autoupdatingCurrent.dateInterval(of: .day, for: wallTime)?.end
            return Self(delay: midnight?.timeIntervalSince(wallTime) ?? 60, action: .refreshTime)
        case .messages, .random:
            let hold = configuration.messageHoldSeconds
            let interval = configuration.waveIntervalSeconds
            guard !configuration.instantTransitions, configuration.idleShuffleEnabled, configuration.idleDensity > 0 else {
                return Self(delay: hold + interval, action: .wave)
            }
            return Self(delay: hold, action: .drift(until: elapsed + hold + interval))
        }
    }

    static func afterDrift(until deadline: CFTimeInterval, elapsed: CFTimeInterval) -> Self {
        let remaining = max(0, deadline - elapsed)
        return remaining <= 0.5
            ? Self(delay: remaining, action: .wave)
            : Self(delay: 0.5, action: .drift(until: deadline))
    }
}

extension SplitFlapConfiguration {
    var instantTransitions: Bool { layout.reducedMotion || program?.speed == "instant" }
}

final class DisplayClock: NSObject {

    private weak var grid: CharacterGrid?
    private let animator = FlipAnimator()
    private let click = FlipClick()
    private let contentProvider: SplitFlapContentProvider
    private var configuration: SplitFlapConfiguration
    private let isPreview: Bool

    private let now: () -> Date
    private(set) var ticker: Timer?
    private var isRunning = false
    private var runGeneration = 0
    private let maxIdleFlipStartsPerTick = 4
    private let maxActiveIdleFlips = 12

    init(grid: CharacterGrid, configuration: SplitFlapConfiguration, isPreview: Bool,
         now: @escaping () -> Date = Date.init) {
        self.grid = grid
        self.configuration = configuration
        self.now = now
        self.contentProvider = SplitFlapContentProvider(configuration: configuration, now: now)
        self.isPreview = isPreview
        super.init()
    }

    func update(configuration: SplitFlapConfiguration) {
        self.configuration = configuration
        contentProvider.update(configuration: configuration)
    }

    func showImmediateFrame(advanceMessages: Bool = false) {
        guard let grid else { return }
        cancelPendingWork()
        if isRunning { scheduleAfterFrame() }
        applyTargets(
            contentProvider.immediateTargets(
                rows: grid.rows,
                cols: grid.cols,
                preview: isPreview,
                advanceMessages: advanceMessages
            ),
            grid: grid
        )
    }

    // MARK: - Lifecycle

    func start(screen: NSScreen? = NSScreen.main) {
        isRunning = true
        showImmediateFrame(advanceMessages: true)
    }

    func stop() {
        isRunning = false
        click.stop()
        cancelPendingWork()
    }

    private func cancelPendingWork() {
        runGeneration += 1
        ticker?.invalidate()
        ticker = nil
        grid?.allPanelsFlat.forEach { panel in
            if panel.isFlipping { panel.cancelFlip() }
        }
    }

    private func scheduleAfterFrame() {
        schedule(.afterFrame(configuration, wallTime: now(), elapsed: CACurrentMediaTime()))
    }

    private func schedule(_ next: DisplaySchedule) {
        ticker?.invalidate()
        let generation = runGeneration
        let fireDate = Date(timeIntervalSinceNow: next.delay)
        let timer = Timer(fire: fireDate, interval: 0, repeats: false) { [weak self] _ in
            guard let self, self.isRunning, self.isCurrentGeneration(generation),
                  let grid = self.grid else { return }
            self.ticker = nil
            if self.configuration.instantTransitions {
                self.showImmediateFrame(advanceMessages: true)
                return
            }
            switch next.action {
            case .refreshTime:
                self.startWave(grid: grid, direct: true)
            case .drift(let deadline) where CACurrentMediaTime() < deadline:
                self.idleTick(grid: grid)
                self.schedule(.afterDrift(until: deadline, elapsed: CACurrentMediaTime()))
            case .drift, .wave:
                self.startWave(grid: grid, direct: self.configuration.program?.speed == "rapid")
            }
        }
        ticker = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    // MARK: - Idle phase

    private func idleTick(grid: CharacterGrid) {
        let all = grid.allPanelsFlat
        guard !all.isEmpty else { return }

        let activeCount = all.reduce(0) { $0 + ($1.isFlipping ? 1 : 0) }
        let activeBudget = maxActiveIdleFlips - activeCount
        guard activeBudget > 0 else { return }
        guard configuration.idleDensity > 0 else { return }

        let requestedCount = max(1, Int(Double(all.count) * configuration.idleDensity))
        let flipCount = min(requestedCount, maxIdleFlipStartsPerTick, activeBudget, all.count)
        let generation = runGeneration

        // O(k) random selection instead of O(n) shuffle + allocation.
        var selectedIndices = Set<Int>()
        var started = 0
        var attempts = 0
        let maxAttempts = all.count * 2

        // Add every flip started this tick inside one transaction so the tick
        // produces a single render-server commit instead of one per panel.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        while started < flipCount && attempts < maxAttempts {
            attempts += 1
            let index = Int.random(in: 0..<all.count)
            guard selectedIndices.insert(index).inserted else { continue }

            let panel = all[index]
            guard !panel.isFlipping else { continue }
            // Idle drift is intentionally a single mechanical step. Choosing a
            // random destination averaged half the 43-position drum per panel,
            // forcing Core Animation to encode thousands of IOSurface-backed
            // keyframes every second even though the visual intent is a small
            // background shuffle.
            let target = panel.currentCharacter.idleSuccessor
            guard panel.currentCharacter != target else { continue }
            animator.animateTo(
                target,
                panel: panel,
                rapid: configuration.program?.speed == "rapid",
                batchedTransaction: true,
                shouldContinue: { [weak self] in self?.isCurrentGeneration(generation) ?? false }
            )
            started += 1
        }
        CATransaction.commit()
    }

    // MARK: - Wave phase

    private func startWave(grid: CharacterGrid, direct: Bool) {
        // A previous idle flip or a late clock transition must never suppress
        // the new target. Invalidate its completion before removing animations.
        cancelPendingWork()
        if direct { scheduleAfterFrame() }
        let targets = contentProvider.nextTargets(rows: grid.rows, cols: grid.cols)
        let generation = runGeneration

        // Stagger column-by-column by assigning Core Animation begin times in one pass.
        let columnStagger: CFTimeInterval = direct ? 0 : 0.06
        let maxRowJitter: CFTimeInterval = 0.04
        let baseTime = CACurrentMediaTime()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        if !direct {
            // Include the last column's stagger and every drum step. A no-op
            // wave completes immediately. Ignore callbacks from an old run.
            CATransaction.setCompletionBlock { [weak self] in
                guard let self, self.isRunning, self.isCurrentGeneration(generation) else { return }
                self.scheduleAfterFrame()
            }
        }

        let silent = configuration.program?.isNight(at: now()) == true
        var clicked = false
        for col in 0..<grid.cols {
            let columnOffset = CFTimeInterval(col) * columnStagger

            for row in 0..<grid.rows {
                guard let panel = grid.panel(row: row, col: col) else { continue }

                let rowJitter = direct ? 0 : CFTimeInterval.random(in: 0...maxRowJitter)
                let beginTime = baseTime + columnOffset + rowJitter
                let target = targets[row][col]
                guard panel.currentCharacter != target else { continue }
                if !silent, !clicked, let settings = configuration.sources {
                    click.play(settings, preview: isPreview)
                    clicked = true
                }
                animator.animateTo(
                    target,
                    panel: panel,
                    beginTime: beginTime,
                    direct: direct,
                    rapid: configuration.program?.speed == "rapid",
                    batchedTransaction: true,
                    shouldContinue: { [weak self] in self?.isCurrentGeneration(generation) ?? false }
                )
            }
        }
    }

    private func applyTargets(_ targets: [[SplitFlapCharacter]], grid: CharacterGrid) {
        for row in 0..<min(grid.rows, targets.count) {
            for col in 0..<min(grid.cols, targets[row].count) {
                grid.panel(row: row, col: col)?.setCharacter(targets[row][col], animated: false)
            }
        }
    }

    private func isCurrentGeneration(_ generation: Int) -> Bool {
        runGeneration == generation
    }
}
