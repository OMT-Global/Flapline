import AppKit

@main private enum RuntimeTests {
    @MainActor static func main() async throws {
        let midnight = Calendar(identifier: .gregorian).date(from: DateComponents(
            year: 2026, month: 1, day: 1, hour: 0))!
        var options = BoardProgram()
        options.playlist = "messages 5\nweather 8\nrss 7\nholiday 10"
        options.rssURL = "https://example.invalid/feed"
        options.eventName = "PRIVATE"
        var config = SplitFlapConfiguration(displayMode: .playlist, messageSource: .localFile,
                                             fetchedMessageText: "local", program: options)
        precondition(config.resolved(at: midnight).messageSource == .localFile)
        let weather = config.resolved(at: midnight, elapsed: 6)
        precondition(weather.displayMode == .messages && weather.messageSource == .weather)
        precondition(weather.fetchedMessageText.isEmpty)
        let rss = config.resolved(at: midnight, elapsed: 73)
        precondition(rss.messageSource == .rss && rss.fetchedMessageText.isEmpty)
        precondition(config.resolved(at: midnight, elapsed: 29).theme == .neon)
        precondition(config.appearanceDelay(at: midnight, elapsed: 74.5) == 5.5)
        precondition(config.resolved(at: midnight, elapsed: 90).fetchedMessageText == "local")
        precondition(config.theme == .classic)
        for mode in [SplitFlapDisplayMode.playlist, .countdown, .departures] {
            config.displayMode = mode
            precondition((try? PortableLayout(config).encoded()) == nil)
        }

        config.displayMode = .departures
        config.program?.departures = "10:45|LIMA|X1|OPEN"
        let frame = SplitFlapContentProvider(configuration: config, now: { midnight })
            .immediateTargets(rows: 4, cols: 30)
        let rendered = frame.map { $0.map(\.displayString).joined() }.joined()
        precondition(rendered.contains("LIMA") && rendered.contains("10:45") && rendered.contains("OPEN"))
        precondition(DisplaySchedule.afterFrame(config, wallTime: midnight.addingTimeInterval(7), elapsed: 0).delay == 3)

        config.displayMode = .date
        precondition(config.appearanceDelay(at: midnight, elapsed: 0) == nil)
        config.program?.nightEnabled = true
        precondition(config.appearanceDelay(at: midnight.addingTimeInterval(20), elapsed: 0) == 40)
        let layer = CALayer()
        config.applyAppearance(to: layer, at: midnight)
        precondition(layer.opacity < 0.5 && CATransform3DIsIdentity(layer.sublayerTransform))
        let noon = midnight.addingTimeInterval(12 * 3600)
        config.applyAppearance(to: layer, at: noon)
        precondition(layer.opacity == 1)
        config.program?.protection = true
        config.applyAppearance(to: layer, at: noon)
        let prior = layer.sublayerTransform
        let brightness = layer.opacity
        config.applyAppearance(to: layer, at: noon.addingTimeInterval(60))
        precondition(abs(layer.sublayerTransform.m41) <= 1 && abs(layer.sublayerTransform.m42) <= 1)
        precondition(!CATransform3DEqualToTransform(prior, layer.sublayerTransform) && brightness != layer.opacity)
        config.layout.reducedMotion = true
        config.applyAppearance(to: layer, at: noon)
        precondition(CATransform3DIsIdentity(layer.sublayerTransform))
        config.program?.speed = "rapid"
        precondition(config.instantTransitions)
        config.layout.reducedMotion = false
        precondition(!config.instantTransitions)
        config.messageSource = .manual
        config.displayMode = .messages
        config.messageText = "A\nB"
        config.program?.speed = "instant"
        precondition(DisplaySchedule.afterFrame(config, wallTime: noon, elapsed: 0).action == .wave)
        let grid = CharacterGrid(bounds: CGRect(x: 0, y: 0, width: 250, height: 130),
                                 isPreview: false, scale: 1, configuration: config)
        let clock = DisplayClock(grid: grid, configuration: config, isPreview: false)
        clock.start(screen: nil)
        clock.ticker?.fire()
        precondition(grid.allPanelsFlat.allSatisfy { !$0.isFlipping })
        precondition(grid.allPanelsFlat.contains { $0.currentCharacter.displayString == "B" })
        clock.stop()
        precondition(clock.ticker == nil)
        config.program?.speed = "rapid"
        config.idleShuffleEnabled = false
        let fast = DisplayClock(grid: grid, configuration: config, isPreview: false)
        fast.start(screen: nil)
        fast.ticker?.fire()
        // Headless hosts may snap synchronously if no IOSurface is available.
        for panel in grid.allPanelsFlat where panel.isFlipping {
            let top = panel.topFlapContainer.animation(forKey: "flipRotation")!
            let bottom = panel.bottomFlapContainer.animation(forKey: "flipRotation")!
            precondition(top.duration + bottom.duration < 0.08)
            precondition(panel.topFlapContainer.animation(forKey: "flipTopGlyph") == nil)
        }
        fast.stop()

        for theme in [SplitFlapTheme.railway, .airport, .diner, .white, .neon, .cyberpunk] {
            config.theme = theme
            precondition(config.palette.identifier == theme.rawValue)
            let bytes = try PortableLayout(config).encoded()
            let file = String(decoding: bytes, as: UTF8.self)
            precondition(!file.contains("example.invalid") && !file.contains("PRIVATE") && !file.contains("LIMA"))
            let restored = try PortableLayout.decode(bytes)
            precondition(restored.theme == theme && restored.program == nil)
        }
        let roundTrip = try JSONDecoder().decode(SplitFlapConfiguration.self, from: JSONEncoder().encode(config))
        precondition(roundTrip.program == config.program)
        var forecast = weather
        forecast.fetchedMessageText = "CACHED CLEAR 10°C / 50°F"
        forecast.program?.units = "celsius"
        precondition(forecast.messages.first == "CACHED CLEAR 10°C")
        forecast.program?.units = "fahrenheit"
        precondition(forecast.messages.first == "CACHED CLEAR 50°F")
        precondition(forecast.fetchedMessageText.contains("10°C"))
        try await headlines(rss)
    }

    @MainActor static func headlines(_ config: SplitFlapConfiguration) async throws {
        let suite = "test.flapline." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let url = SplitFlapMessageFeedLoader.feedURL(for: config)!
        let now = Date()
        precondition(SplitFlapConfigurationStore.reserveHeadlines(url, at: now, store: defaults))
        precondition(!SplitFlapConfigurationStore.reserveHeadlines(url, at: now.addingTimeInterval(899), store: defaults))
        precondition(SplitFlapConfigurationStore.reserveHeadlines(url, at: now.addingTimeInterval(900), store: defaults))
        var text = "PREVIOUS"
        var displayed = [String]()
        var status = ""
        let offline = SplitFlapMessageFeedLoader(
            reserveHeadlines: { _ in true }, loadHeadlines: { _ in throw URLError(.notConnectedToInternet) },
            readHeadlines: { _ in text }, writeHeadlines: { _, _ in preconditionFailure() })
        await offline.load(configuration: config, status: { status = $0 }, completion: { displayed = $0 })?.value
        precondition(displayed == ["PREVIOUS"] && status.contains("cached"))
        text = ""
        let loader = SplitFlapMessageFeedLoader(
            reserveHeadlines: { _ in true }, loadHeadlines: { _ in ["NEW"] },
            readHeadlines: { _ in text }, writeHeadlines: { lines, _ in text = lines.joined() })
        let task = loader.load(configuration: config, status: { _ in }, completion: { displayed = $0 })
        loader.cancel()
        await task?.value
        precondition(text.isEmpty && displayed.isEmpty)
        await loader.load(configuration: config, status: { _ in }, completion: { displayed = $0 })?.value
        precondition(text == "NEW" && displayed == ["NEW"])
    }
}
