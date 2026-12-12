import AppKit
import QuartzCore

@main
private enum ClockTests {
    static func main() {
        testBoundaries()
        testHoldAndShuffle()
        testRolloverAndLifecycle()
        testNoOpWave()
    }

    static func testBoundaries() {
        var config = SplitFlapConfiguration(displayMode: .clock)
        let start = Date(timeIntervalSinceReferenceDate: 100.75)
        let delayed = start.addingTimeInterval(3.375)
        precondition(DisplaySchedule.afterFrame(config, wallTime: start, elapsed: 0)
            == DisplaySchedule(delay: 0.25, action: .refreshTime))
        precondition(DisplaySchedule.afterFrame(config, wallTime: delayed, elapsed: 0)
            == DisplaySchedule(delay: 0.875, action: .refreshTime))

        config.displayMode = .date
        let midnight = Calendar.current.startOfDay(for: start)
        let before = midnight.addingTimeInterval(-0.5)
        precondition(DisplaySchedule.afterFrame(config, wallTime: before, elapsed: 0)
            == DisplaySchedule(delay: 0.5, action: .refreshTime))
    }

    static func testHoldAndShuffle() {
        var config = SplitFlapConfiguration(messageHoldSeconds: 4, waveIntervalSeconds: 8)
        let now = Date()
        // The previous wave settled at 17.25 seconds of media time.
        let settled = 17.25
        precondition(DisplaySchedule.afterFrame(config, wallTime: now, elapsed: settled)
            == DisplaySchedule(delay: 4, action: .drift(until: 29.25)))
        precondition(DisplaySchedule.afterDrift(until: 29.25, elapsed: 29)
            == DisplaySchedule(delay: 0.25, action: .wave))
        precondition(DisplaySchedule.afterDrift(until: 29.25, elapsed: 30)
            == DisplaySchedule(delay: 0, action: .wave))
        config.idleShuffleEnabled = false
        precondition(DisplaySchedule.afterFrame(config, wallTime: now, elapsed: settled)
            == DisplaySchedule(delay: 12, action: .wave))
        config.messageHoldSeconds = 0
        config.idleShuffleEnabled = true
        precondition(DisplaySchedule.afterFrame(config, wallTime: now, elapsed: settled)
            == DisplaySchedule(delay: 0, action: .drift(until: 25.25)))
    }

    static func testRolloverAndLifecycle() {
        let config = SplitFlapConfiguration(displayMode: .clock)
        let grid = CharacterGrid(bounds: CGRect(x: 0, y: 0, width: 1000, height: 240),
                                 isPreview: false, scale: 1, configuration: config)
        var time = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-1)
        let clock = DisplayClock(grid: grid, configuration: config, isPreview: false, now: { time })
        func minuteAndSecond() -> [Int] {
            grid.allPanelsFlat.compactMap { $0.currentCharacter.displayString.first?.wholeNumberValue }.suffix(4).map { $0 }
        }
        func finishFlips(started: CFTimeInterval) {
            // Simulate CA callbacks without a visible host window. A panel can
            // also settle synchronously when IOSurface is unavailable.
            for panel in grid.allPanelsFlat where panel.isFlipping {
                let rotation = panel.bottomFlapContainer.animation(forKey: "flipRotation")!
                precondition(panel.topFlapContainer.animation(forKey: "flipTopGlyph") == nil)
                precondition(rotation.beginTime + rotation.duration - started < 1)
                rotation.delegate?.animationDidStop?(rotation, finished: true)
            }
        }
        clock.start(screen: nil)
        precondition(minuteAndSecond() == [5, 9, 5, 9])
        time.addTimeInterval(1)
        let rollover = CACurrentMediaTime()
        clock.ticker!.fire()
        finishFlips(started: rollover)
        precondition(minuteAndSecond() == [0, 0, 0, 0])
        time.addTimeInterval(1)
        clock.ticker!.fire()
        // Deliver a delayed wake while the previous flip is still in flight.
        time.addTimeInterval(4)
        let delayed = CACurrentMediaTime()
        clock.ticker!.fire()
        finishFlips(started: delayed)
        precondition(minuteAndSecond() == [0, 0, 0, 5])
        let oldTimer = clock.ticker!
        clock.stop()
        precondition(!oldTimer.isValid && clock.ticker == nil)
        time.addTimeInterval(1)
        oldTimer.fire()
        precondition(minuteAndSecond() == [0, 0, 0, 5])
        clock.start(screen: nil)
        precondition(minuteAndSecond() == [0, 0, 0, 6])
        clock.stop()
    }

    static func testNoOpWave() {
        let config = SplitFlapConfiguration(messageText: "ONE", idleShuffleEnabled: false)
        let grid = CharacterGrid(bounds: CGRect(x: 0, y: 0, width: 240, height: 120),
                                 isPreview: true, scale: 1, configuration: config)
        let clock = DisplayClock(grid: grid, configuration: config, isPreview: true)
        clock.start(screen: nil)
        let firstTimer = clock.ticker!
        firstTimer.fire()
        CATransaction.flush()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(clock.ticker !== firstTimer)
        precondition(clock.ticker!.fireDate.timeIntervalSinceNow > 11)
        clock.stop()
    }
}
