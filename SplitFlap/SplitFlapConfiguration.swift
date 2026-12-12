import AppKit
import Foundation
import ScreenSaver

enum SplitFlapDisplayMode: String, CaseIterable, Codable {
    case random
    case messages
    case clock
    case date, combined, world, playlist, countdown, departures, holiday

    var title: String {
        switch self {
        case .random: return "Random"
        case .messages: return "Messages"
        case .clock: return "Clock"
        case .date: return "Date"
        case .combined: return "Clock & Date"
        case .world: return "World Clocks"
        case .playlist: return "Playlist"
        case .countdown: return "Countdown"
        case .departures: return "Departures"
        case .holiday: return "Holiday"
        }
    }
}

enum SplitFlapMessageOrder: String, CaseIterable, Codable {
    case sequential
    case random

    var title: String {
        switch self {
        case .sequential: return "Sequential"
        case .random: return "Random"
        }
    }
}

enum SplitFlapMessageSource: String, CaseIterable, Codable {
    case manual
    case quoteFeed
    case customURL, localFile, weather, rss

    var title: String {
        switch self {
        case .manual: return "Manual"
        case .quoteFeed: return "Quote Feed"
        case .customURL: return "Custom URL"
        case .localFile: return "Local File"
        case .weather: return "Weather"
        case .rss: return "RSS / Atom"
        }
    }
}

enum SplitFlapRandomAlphabet: String, CaseIterable, Codable {
    case classic
    case latinExtended
    case cyrillic
    case greek
    case arabic
    case mixedWorld

    var title: String {
        switch self {
        case .classic: return "Classic"
        case .latinExtended: return "Latin Extended"
        case .cyrillic: return "Cyrillic"
        case .greek: return "Greek"
        case .arabic: return "Arabic"
        case .mixedWorld: return "Mixed World"
        }
    }

    // Lazy immutable lists avoid rebuilding and deduplicating per panel.
    private static let latinExtendedList = makeCharacters(
        " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,-/:"
        + "ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÑÒÓÔÕÖØÙÚÛÜÝ"
        + "àáâãäåæçèéêëìíîïñòóôõöøùúûüýÿ"
    )
    private static let cyrillicList = makeCharacters(
        " АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ"
        + "абвгдеёжзийклмнопрстуфхцчшщъыьэюя"
    )
    private static let greekList = makeCharacters(
        " ΑΒΓΔΕΖΗΘΙΚΛΜΝΞΟΠΡΣΤΥΦΧΨΩ"
        + "αβγδεζηθικλμνξοπρστυφχψω"
        + "άέήίόύώϊϋΐΰ"
    )
    private static let arabicList = makeCharacters(" ابتثجحخدذرزسشصضطظعغفقكلمنهويءآأؤإئىة")
    private static let mixedWorldList = unique(
        SplitFlapCharacter.drumCharacters
        + latinExtendedList
        + cyrillicList
        + greekList
        + arabicList
    )

    var characters: [SplitFlapCharacter] {
        switch self {
        case .classic: return SplitFlapCharacter.drumCharacters
        case .latinExtended: return Self.latinExtendedList
        case .cyrillic: return Self.cyrillicList
        case .greek: return Self.greekList
        case .arabic: return Self.arabicList
        case .mixedWorld: return Self.mixedWorldList
        }
    }

    private static func makeCharacters(_ string: String) -> [SplitFlapCharacter] {
        unique(string.map { SplitFlapCharacter(String($0)) })
    }

    private static func unique(_ characters: [SplitFlapCharacter]) -> [SplitFlapCharacter] {
        var seen = Set<SplitFlapCharacter>()
        return characters.filter { seen.insert($0).inserted }
    }
}

struct SplitFlapPalette {
    let identifier: String
    let panelBackground: CGColor
    let character: CGColor
    let divider: CGColor
    let screenBg: CGColor
}

enum SplitFlapTheme: String, CaseIterable, Codable {
    case classic
    case terminal
    case monochrome, custom, railway, airport, diner, white, neon, cyberpunk

    var title: String {
        switch self {
        case .classic: return "Classic Amber"
        case .terminal: return "Terminal Green"
        case .monochrome: return "Monochrome"
        case .custom: return "Custom"
        case .railway, .airport, .diner, .white, .neon, .cyberpunk: return rawValue.capitalized
        }
    }

    private func preset(_ foreground: String, _ background: String) -> SplitFlapPalette {
        SplitFlapPalette(identifier: rawValue,
                         panelBackground: BoardLayout.color(background)!.cgColor,
                         character: BoardLayout.color(foreground)!.cgColor,
                         divider: NSColor.black.cgColor, screenBg: NSColor.black.cgColor)
    }

    var palette: SplitFlapPalette {
        switch self {
        case .railway: return preset("#FFE6A1", "#243B31")
        case .airport: return preset("#FFC244", "#121A24")
        case .diner: return preset("#FFEFE4", "#B22D3B")
        case .white: return preset("#151C26", "#E8EBF0")
        case .neon: return preset("#54DFFF", "#04203A")
        case .cyberpunk: return preset("#FF69D2", "#25143F")
        case .classic, .custom:
            return SplitFlapPalette(
                identifier: rawValue,
                panelBackground: CGColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1.0),
                character: CGColor(red: 0.98, green: 0.82, blue: 0.25, alpha: 1.0),
                divider: CGColor(red: 0.01, green: 0.01, blue: 0.02, alpha: 1.0),
                screenBg: CGColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1.0)
            )
        case .terminal:
            return SplitFlapPalette(
                identifier: rawValue,
                panelBackground: CGColor(red: 0.02, green: 0.05, blue: 0.04, alpha: 1.0),
                character: CGColor(red: 0.35, green: 1.0, blue: 0.58, alpha: 1.0),
                divider: CGColor(red: 0.0, green: 0.02, blue: 0.015, alpha: 1.0),
                screenBg: CGColor(red: 0.01, green: 0.025, blue: 0.02, alpha: 1.0)
            )
        case .monochrome:
            return SplitFlapPalette(
                identifier: rawValue,
                panelBackground: CGColor(red: 0.08, green: 0.08, blue: 0.085, alpha: 1.0),
                character: CGColor(red: 0.94, green: 0.94, blue: 0.9, alpha: 1.0),
                divider: CGColor(red: 0.015, green: 0.015, blue: 0.018, alpha: 1.0),
                screenBg: CGColor(red: 0.035, green: 0.035, blue: 0.04, alpha: 1.0)
            )
        }
    }
}

struct SplitFlapConfiguration: Codable {
    var displayMode: SplitFlapDisplayMode = .messages
    var messageSource: SplitFlapMessageSource = .manual {
        didSet { if oldValue != messageSource { fetchedMessageText = "" } }
    }
    var messageText: String = "Flapline\nUnicode OK\nHello World"
    var customMessageURL: String = "" {
        didSet { if oldValue != customMessageURL { fetchedMessageText = "" } }
    }
    var contentRefreshSeconds: TimeInterval = 900
    var fetchedMessageText: String = ""
    var messageOrder: SplitFlapMessageOrder = .sequential
    var messageHoldSeconds: TimeInterval = 4
    var waveIntervalSeconds: TimeInterval = 8
    var randomAlphabet: SplitFlapRandomAlphabet = .classic
    var idleShuffleEnabled: Bool = true
    var idleDensity: Double = 0.04
    var targetRows: Int = 9
    var theme: SplitFlapTheme = .classic

    var layout = BoardLayout()
    var sources: BoardSources? {
        didSet {
            if oldValue?.filePath != sources?.filePath || oldValue?.coordinates != sources?.coordinates {
                fetchedMessageText = ""
            }
        }
    }

    var palette: SplitFlapPalette {
        guard theme == .custom, let fg = BoardLayout.color(layout.foreground),
              let bg = BoardLayout.color(layout.background) else { return theme.palette }
        return SplitFlapPalette(
            identifier: "custom-\(layout.foreground)-\(layout.background)",
            panelBackground: bg.cgColor, character: fg.cgColor,
            divider: NSColor.black.cgColor,
            screenBg: bg.blended(withFraction: 0.4, of: .black)?.cgColor ?? bg.cgColor
        )
    }

    // Absent in older per-display records. Resolve a fresh value for each slot
    // so temporary themes and sources never overwrite the saved selection.
    var program: BoardProgram? {
        didSet {
            if messageSource == .rss, oldValue?.rssURL != program?.rssURL { fetchedMessageText = "" }
        }
    }

    func resolved(at date: Date, elapsed: TimeInterval = 0) -> Self {
        var result = self
        let settings = program ?? BoardProgram()
        if displayMode == .playlist {
            let mode = settings.slot(at: elapsed).mode
            switch mode {
            case "weather", "rss":
                result.displayMode = .messages
                result.messageSource = mode == "weather" ? .weather : .rss
            default:
                result.displayMode = SplitFlapDisplayMode(rawValue: mode) ?? .clock
                if result.displayMode == .playlist { result.displayMode = .clock }
            }
        }
        if result.displayMode == .holiday {
            result.theme = SplitFlapTheme(rawValue: settings.holidayTheme(at: date)) ?? .classic
        }
        return result
    }

    func appearanceDelay(at date: Date, elapsed: TimeInterval) -> TimeInterval? {
        var delays = [TimeInterval]()
        if displayMode == .playlist {
            delays.append((program ?? BoardProgram()).slot(at: elapsed).remaining)
        }
        if program?.nightEnabled == true || program?.protection == true {
            delays.append(60 - date.timeIntervalSince1970.truncatingRemainder(dividingBy: 60))
        }
        if displayMode == .holiday || (displayMode == .playlist && program?.includes("holiday") == true),
           let end = Calendar.autoupdatingCurrent.dateInterval(of: .day, for: date)?.end {
            delays.append(end.timeIntervalSince(date))
        }
        return delays.min()
    }

    func applyAppearance(to layer: CALayer, at date: Date) {
        let night = program?.isNight(at: date) == true
        let protect = program?.protection == true
        let phase = Int(abs(date.timeIntervalSince1970 / 60)) % 4
        let offset: CGFloat = protect && !layout.reducedMotion ? 1 : 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = (night ? 0.4 : 1) * (protect ? 0.94 - Float(phase) * 0.02 : 1)
        layer.sublayerTransform = CATransform3DMakeTranslation(
            phase < 2 ? offset : -offset, phase % 2 == 0 ? offset : -offset, 0)
        CATransaction.commit()
    }

    var messages: [String] { messages(at: Date()) }

    func messages(at date: Date) -> [String] {
        let sourceText: String
        switch messageSource {
        case .manual:
            sourceText = messageText
        case .weather:
            sourceText = fetchedMessageText.isEmpty ? messageText
                : WeatherBoard.format(fetchedMessageText, units: program?.units ?? "both")
        case .quoteFeed, .customURL, .localFile, .rss:
            sourceText = fetchedMessageText.isEmpty ? messageText : fetchedMessageText
        }

        let lines = sourceText
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .compactMap { MessageWindow.visible($0, at: date) }
            .filter { !$0.isEmpty }
        return lines.isEmpty ? ["Flapline"] : lines
    }

    func rowCount(isPreview: Bool) -> Int {
        if isPreview {
            return min(max(3, targetRows), 5)
        }
        return min(max(4, targetRows), 24)
    }
}

enum SplitFlapConfigurationStore {
    private static let moduleName = "app.flapline.screensaver"
    private static let legacyModuleName = "com.omt.SplitFlap"
    private static let cachedFeedMessagesKey = "cachedFeedMessages"
    private static let cachedFeedURLKey = "cachedFeedURL"

    private enum Key {
        static let displayMode = "displayMode"
        static let messageSource = "messageSource"
        static let messageText = "messageText"
        static let customMessageURL = "customMessageURL"
        static let contentRefreshSeconds = "contentRefreshSeconds"
        static let messageOrder = "messageOrder"
        static let messageHoldSeconds = "messageHoldSeconds"
        static let waveIntervalSeconds = "waveIntervalSeconds"
        static let randomAlphabet = "randomAlphabet"
        static let idleShuffleEnabled = "idleShuffleEnabled"
        static let idleDensity = "idleDensity"
        static let targetRows = "targetRows"
        static let theme = "theme"

        static let all = [
            displayMode,
            messageSource,
            messageText,
            customMessageURL,
            contentRefreshSeconds,
            messageOrder,
            messageHoldSeconds,
            waveIntervalSeconds,
            randomAlphabet,
            idleShuffleEnabled,
            idleDensity,
            targetRows,
            theme
        ]
    }

    private static var defaults: UserDefaults {
        ScreenSaverDefaults(forModuleWithName: moduleName) ?? .standard
    }

    static func profiles() -> DisplayProfiles {
        let overrides = defaults.data(forKey: "screenOverrides")
            .flatMap { try? JSONDecoder().decode([String: SplitFlapConfiguration].self, from: $0) } ?? [:]
        return DisplayProfiles(standard: load(), overrides: overrides)
    }

    static func saveProfiles(_ profiles: DisplayProfiles) {
        let local = profiles.overrides.mapValues { original in
            var config = original
            config.fetchedMessageText = ""
            return config
        }
        defaults.set(try? JSONEncoder().encode(local), forKey: "screenOverrides")
        save(profiles.standard)
    }

    static func load() -> SplitFlapConfiguration {
        let fallback = SplitFlapConfiguration()
        let defaults = defaults
        migrateLegacyDefaultsIfNeeded(to: defaults)
        defaults.register(defaults: [
            Key.displayMode: fallback.displayMode.rawValue,
            Key.messageSource: fallback.messageSource.rawValue,
            Key.messageText: fallback.messageText,
            Key.customMessageURL: fallback.customMessageURL,
            Key.contentRefreshSeconds: fallback.contentRefreshSeconds,
            Key.messageOrder: fallback.messageOrder.rawValue,
            Key.messageHoldSeconds: fallback.messageHoldSeconds,
            Key.waveIntervalSeconds: fallback.waveIntervalSeconds,
            Key.randomAlphabet: fallback.randomAlphabet.rawValue,
            Key.idleShuffleEnabled: fallback.idleShuffleEnabled,
            Key.idleDensity: fallback.idleDensity,
            Key.targetRows: fallback.targetRows,
            Key.theme: fallback.theme.rawValue
        ])

        return SplitFlapConfiguration(
            displayMode: SplitFlapDisplayMode(rawValue: defaults.string(forKey: Key.displayMode) ?? "") ?? fallback.displayMode,
            messageSource: SplitFlapMessageSource(rawValue: defaults.string(forKey: Key.messageSource) ?? "") ?? fallback.messageSource,
            messageText: defaults.string(forKey: Key.messageText) ?? fallback.messageText,
            customMessageURL: defaults.string(forKey: Key.customMessageURL) ?? fallback.customMessageURL,
            contentRefreshSeconds: bounded(defaults.double(forKey: Key.contentRefreshSeconds), min: 60, max: 86_400, fallback: fallback.contentRefreshSeconds),
            messageOrder: SplitFlapMessageOrder(rawValue: defaults.string(forKey: Key.messageOrder) ?? "") ?? fallback.messageOrder,
            messageHoldSeconds: bounded(defaults.double(forKey: Key.messageHoldSeconds), min: 0, max: 30, fallback: fallback.messageHoldSeconds),
            waveIntervalSeconds: bounded(defaults.double(forKey: Key.waveIntervalSeconds), min: 2, max: 60, fallback: fallback.waveIntervalSeconds),
            randomAlphabet: SplitFlapRandomAlphabet(rawValue: defaults.string(forKey: Key.randomAlphabet) ?? "") ?? fallback.randomAlphabet,
            idleShuffleEnabled: defaults.object(forKey: Key.idleShuffleEnabled) as? Bool ?? fallback.idleShuffleEnabled,
            idleDensity: bounded(defaults.double(forKey: Key.idleDensity), min: 0, max: 0.2, fallback: fallback.idleDensity),
            targetRows: min(max(defaults.integer(forKey: Key.targetRows), 4), 24),
            theme: SplitFlapTheme(rawValue: defaults.string(forKey: Key.theme) ?? "") ?? fallback.theme,
            layout: defaults.data(forKey: "boardLayout")
                .flatMap { try? JSONDecoder().decode(BoardLayout.self, from: $0) } ?? BoardLayout(),
            sources: defaults.data(forKey: "boardSources")
                .flatMap { try? JSONDecoder().decode(BoardSources.self, from: $0) },
            program: defaults.data(forKey: "boardProgram")
                .flatMap { try? JSONDecoder().decode(BoardProgram.self, from: $0) }
        )
    }

    static func save(_ configuration: SplitFlapConfiguration) {
        let defaults = defaults
        defaults.set(configuration.displayMode.rawValue, forKey: Key.displayMode)
        defaults.set(configuration.messageSource.rawValue, forKey: Key.messageSource)
        defaults.set(configuration.messageText, forKey: Key.messageText)
        defaults.set(configuration.customMessageURL, forKey: Key.customMessageURL)
        defaults.set(configuration.contentRefreshSeconds, forKey: Key.contentRefreshSeconds)
        defaults.set(configuration.messageOrder.rawValue, forKey: Key.messageOrder)
        defaults.set(configuration.messageHoldSeconds, forKey: Key.messageHoldSeconds)
        defaults.set(configuration.waveIntervalSeconds, forKey: Key.waveIntervalSeconds)
        defaults.set(configuration.randomAlphabet.rawValue, forKey: Key.randomAlphabet)
        defaults.set(configuration.idleShuffleEnabled, forKey: Key.idleShuffleEnabled)
        defaults.set(configuration.idleDensity, forKey: Key.idleDensity)
        defaults.set(configuration.targetRows, forKey: Key.targetRows)
        defaults.set(configuration.program.flatMap { try? JSONEncoder().encode($0) }, forKey: "boardProgram")
        defaults.set(configuration.sources.flatMap { try? JSONEncoder().encode($0) }, forKey: "boardSources")
        defaults.set(try? JSONEncoder().encode(configuration.layout), forKey: "boardLayout")
        defaults.set(configuration.theme.rawValue, forKey: Key.theme)
        defaults.synchronize()
    }

    static func reserveWeatherRefresh(_ url: URL, at now: Date = Date(), store: UserDefaults? = nil) -> Bool {
        reserve(url, key: "recentForecasts", interval: WeatherBoard.refreshInterval, at: now, store: store ?? defaults)
    }

    static func reserveHeadlines(_ url: URL, at now: Date = Date(), store: UserDefaults? = nil) -> Bool {
        reserve(url, key: "recentHeadlineFeeds", interval: Headlines.refreshInterval, at: now, store: store ?? defaults)
    }

    private static func reserve(_ url: URL, key: String, interval: TimeInterval,
                                at now: Date, store prefs: UserDefaults) -> Bool {
        var attempts = (prefs.dictionary(forKey: key) as? [String: Date] ?? [:]).filter {
            let elapsed = now.timeIntervalSince($0.value)
            return elapsed >= 0 && elapsed < interval
        }
        guard attempts[url.absoluteString] == nil else { return false }
        attempts[url.absoluteString] = now
        prefs.set(attempts, forKey: key)
        prefs.synchronize()
        return true
    }

    // RSS and JSON URLs can coincide. Keep the parsed results separate, and
    // bound the number of retained feeds even when display profiles change.
    static func cachedHeadlines(for url: URL) -> String {
        let entries = defaults.dictionary(forKey: "headlineCache") as? [String: String]
        return entries?[url.absoluteString] ?? ""
    }

    static func saveHeadlines(_ messages: [String], for url: URL) {
        var entries = defaults.dictionary(forKey: "headlineCache") as? [String: String] ?? [:]
        if entries.count >= 8, entries[url.absoluteString] == nil, let victim = entries.keys.first {
            entries.removeValue(forKey: victim)
        }
        entries[url.absoluteString] = messages.joined(separator: "\n")
        defaults.set(entries, forKey: "headlineCache")
        defaults.synchronize()
    }

    private static var recentReports: [String: [String: Any]] {
        let reports = defaults.dictionary(forKey: "weatherReports") as? [String: [String: Any]] ?? [:]
        return reports.filter {
            guard let date = $0.value["received"] as? Date else { return false }
            return (0..<7200).contains(Date().timeIntervalSince(date))
        }
    }

    static func cachedFeedMessages(for url: URL) -> String {
        let defaults = defaults
        if url.host == "api.open-meteo.com" {
            return recentReports[url.absoluteString]?["report"] as? String ?? ""
        }
        guard defaults.string(forKey: cachedFeedURLKey) == url.absoluteString else { return "" }
        return defaults.string(forKey: cachedFeedMessagesKey) ?? ""
    }

    static func saveCachedFeedMessages(_ messages: [String], for url: URL) {
        let defaults = defaults
        if url.host == "api.open-meteo.com" {
            var reports = recentReports
            reports[url.absoluteString] = ["report": messages.joined(separator: " "), "received": Date()]
            defaults.set(reports, forKey: "weatherReports")
            defaults.synchronize()
            return
        }
        defaults.set(url.absoluteString, forKey: cachedFeedURLKey)
        defaults.set(messages.joined(separator: "\n"), forKey: cachedFeedMessagesKey)
        defaults.synchronize()
    }

    private static func migrateLegacyDefaultsIfNeeded(to defaults: UserDefaults) {
        guard !hasSavedConfiguration(in: defaults),
              let legacyDefaults = ScreenSaverDefaults(forModuleWithName: legacyModuleName),
              hasSavedConfiguration(in: legacyDefaults)
        else { return }

        for key in Key.all {
            if let value = legacyDefaults.object(forKey: key) {
                defaults.set(value, forKey: key)
            }
        }
        defaults.synchronize()
    }

    private static func hasSavedConfiguration(in defaults: UserDefaults) -> Bool {
        Key.all.contains { defaults.object(forKey: $0) != nil }
    }

    private static func bounded(_ value: Double, min: Double, max: Double, fallback: Double) -> Double {
        guard value.isFinite, value >= min, value <= max else { return fallback }
        return value
    }
}

final class SplitFlapMessageFeedLoader {
    static let byteLimit = 256 * 1024

    enum FeedError: Error, Equatable {
        case invalidURL, unavailable, oversized, malformed
        case server(Int)

        var advice: String {
            switch self {
            case .invalidURL: return "Enter an HTTP or HTTPS feed URL."
            case .unavailable: return "Feed unavailable. Check the URL and connection."
            case .oversized: return "Reduce the feed to 256 KB or less."
            case .malformed: return "Provide a JSON feed with nonempty messages."
            case .server(let code): return "Feed returned HTTP \(code). Check the feed URL."
            }
        }
    }

    private var task: Task<Void, Never>?
    private let session: URLSession
    private let reserveForecast: (URL) -> Bool
    private let reserveHeadlines: (URL) -> Bool
    private let loadHeadlines: (String) async throws -> [String]
    private let readHeadlines: (URL) -> String
    private let writeHeadlines: ([String], URL) -> Void
    private let readCache: (URL) -> String
    private let writeCache: ([String], URL) -> Void

    init(
        session: URLSession = URLSession(configuration: .ephemeral),
        reserveHeadlines: @escaping (URL) -> Bool = { SplitFlapConfigurationStore.reserveHeadlines($0) },
        loadHeadlines: @escaping (String) async throws -> [String] = Headlines.load,
        readHeadlines: @escaping (URL) -> String = SplitFlapConfigurationStore.cachedHeadlines,
        writeHeadlines: @escaping ([String], URL) -> Void = SplitFlapConfigurationStore.saveHeadlines,
        reserveForecast: @escaping (URL) -> Bool = { SplitFlapConfigurationStore.reserveWeatherRefresh($0) },
        readCache: @escaping (URL) -> String = SplitFlapConfigurationStore.cachedFeedMessages,
        writeCache: @escaping ([String], URL) -> Void = SplitFlapConfigurationStore.saveCachedFeedMessages
    ) {
        self.session = session
        self.reserveHeadlines = reserveHeadlines
        self.loadHeadlines = loadHeadlines
        self.readHeadlines = readHeadlines
        self.writeHeadlines = writeHeadlines
        self.reserveForecast = reserveForecast
        self.readCache = readCache
        self.writeCache = writeCache
    }

    deinit { task?.cancel() }

    func cancel() {
        task?.cancel()
        task = nil
    }

    // The view starts and stops refreshes on the main thread. Publish cache writes
    // and UI callbacks together there so a cancelled request cannot race a new one.
    @discardableResult
    func load(
        configuration: SplitFlapConfiguration,
        status: @escaping (String) -> Void,
        completion: @escaping ([String]) -> Void
    ) -> Task<Void, Never>? {
        cancel()
        if configuration.messageSource == .localFile {
            let path = configuration.sources?.filePath ?? ""
            task = Task { @MainActor in
                let result = await Task.detached(priority: .utility) { try? LocalMessages.read(path) }.value
                guard !Task.isCancelled else { return }
                status(result == nil ? "Check file access, UTF-8 and 256 KiB limit. Using manual messages." : "File loaded.")
                completion(result ?? [])
            }
            return task
        }
        guard let url = Self.feedURL(for: configuration) else {
            if configuration.messageSource == .rss {
                completion([])
                status("Enter a valid HTTPS RSS or Atom URL. Using manual messages.")
            } else if configuration.messageSource == .weather {
                completion([])
                status("Check latitude and longitude. Using manual messages.")
            } else {
                status(FeedError.invalidURL.advice)
            }
            return nil
        }
        let rss = configuration.messageSource == .rss
        let readCache = rss ? readHeadlines : self.readCache
        let writeCache = rss ? writeHeadlines : self.writeCache
        let cached = readCache(url)
        let hasCache = !cached.isEmpty && cached.utf8.count <= Self.byteLimit
        let weather = configuration.messageSource == .weather
        if weather || rss {
            let decode = weather ? Self.cachedReport : Self.lines
            let label = weather ? "weather" : "headlines"
            completion(hasCache ? decode(cached) : [])
            if !(rss ? reserveHeadlines(url) : reserveForecast(url)) {
                status(hasCache ? "Using cached \(label)." : "Waiting for \(label). Using manual messages.")
                // Another display may be refreshing this source. Pick up its
                // result without a second request, even in another saver host.
                task = Task { @MainActor [readCache] in
                    for seconds in [1, 3, 8] {
                        try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                        guard !Task.isCancelled else { return }
                        let updated = readCache(url)
                        if updated != cached, !updated.isEmpty, updated.utf8.count <= Self.byteLimit {
                            status("Using cached \(label).")
                            completion(decode(updated))
                            return
                        }
                    }
                }
                return task
            }
        } else if hasCache {
            completion(Self.lines(in: cached))
        }
        status("Refreshing feed…")
        task = Task { @MainActor [session, writeCache, loadHeadlines] in
            do {
                try Task.checkCancellation()
                let messages = rss ? try await loadHeadlines(url.absoluteString)
                    : try await Self.fetch(url, session: session, weather: weather)
                try Task.checkCancellation()
                writeCache(messages, url)
                status("Feed refreshed.")
                completion(messages)
            } catch {
                guard !Task.isCancelled else { return }
                let problem = (error as? FeedError) ?? .unavailable
                let fallback = hasCache || (!weather && !configuration.fetchedMessageText.isEmpty) ? "cached" : "manual"
                status("\(problem.advice) Using \(fallback) messages.")
            }
        }
        return task
    }

    static func cachedReport(_ text: String) -> [String] {
        ["CACHED " + text.replacingOccurrences(of: "TODAY LOW", with: "LOW")]
    }

    static func fetch(_ url: URL, session: URLSession, weather: Bool = false) async throws -> [String] {
        try Task.checkCancellation()
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        let (bytes, response) = try await session.bytes(for: request)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw FeedError.unavailable }
        guard (200..<300).contains(http.statusCode) else { throw FeedError.server(http.statusCode) }
        guard response.expectedContentLength <= byteLimit else { throw FeedError.oversized }

        // A compressed or chunked response may not have a useful Content-Length.
        var body = Data()
        for try await byte in bytes {
            guard body.count < byteLimit else { throw FeedError.oversized }
            body.append(byte)
        }
        if weather {
            guard let forecast = WeatherBoard.message(from: body) else { throw FeedError.malformed }
            return [forecast]
        }
        guard let messages = messages(from: body), !messages.isEmpty else { throw FeedError.malformed }
        return messages
    }

    static func feedURL(for configuration: SplitFlapConfiguration) -> URL? {
        switch configuration.messageSource {
        case .manual, .localFile:
            return nil
        case .rss:
            return Headlines.url(for: configuration.program?.rssURL ?? "")
        case .weather:
            return WeatherBoard.url(for: configuration.sources?.coordinates ?? "")
        case .quoteFeed:
            return URL(string: "https://zenquotes.io/api/quotes")
        case .customURL:
            let trimmed = configuration.customMessageURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: trimmed),
                  let host = url.host, !host.isEmpty,
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https"
            else { return nil }
            return url
        }
    }

    private static func messages(from data: Data) -> [String]? {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return messages(from: json).map { Array($0.prefix(50)) }
    }

    private static func messages(from json: Any) -> [String]? {
        if let dictionary = json as? [String: Any] {
            if let messages = dictionary["messages"] as? [String] {
                return clean(messages)
            }

            if let content = dictionary["content"] as? String {
                return clean([joinedQuote(content: content, author: dictionary["author"] as? String)])
            }

            if let quote = dictionary["quote"] as? String {
                return clean([joinedQuote(content: quote, author: dictionary["author"] as? String)])
            }

            if let text = dictionary["text"] as? String {
                return clean([text])
            }

            if let data = dictionary["data"] {
                return messages(from: data)
            }
        }

        if let array = json as? [Any] {
            let parsed = array.compactMap { item -> String? in
                if let string = item as? String {
                    return string
                }

                guard let dictionary = item as? [String: Any] else { return nil }
                if let message = dictionary["message"] as? String {
                    return message
                }
                if let content = dictionary["content"] as? String {
                    return joinedQuote(content: content, author: dictionary["author"] as? String)
                }
                if let quote = dictionary["quote"] as? String {
                    return joinedQuote(content: quote, author: dictionary["author"] as? String)
                }
                if let quote = dictionary["q"] as? String {
                    return joinedQuote(content: quote, author: dictionary["a"] as? String)
                }
                if let text = dictionary["text"] as? String {
                    return text
                }
                return nil
            }
            return clean(parsed)
        }

        return nil
    }

    private static func joinedQuote(content: String, author: String?) -> String {
        guard let author,
              !author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return content }
        return "\(content) - \(author)"
    }

    private static func clean(_ messages: [String]) -> [String] {
        messages
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func lines(in text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map(String.init)
    }
}

final class SplitFlapContentProvider {
    private var configuration: SplitFlapConfiguration
    private var messageIndex = 0
    private var messagePageIndex = 0
    private var visibleMessages: [String] = []

    private let now: () -> Date

    init(configuration: SplitFlapConfiguration, now: @escaping () -> Date = Date.init) {
        self.configuration = configuration
        self.now = now
    }

    func update(configuration: SplitFlapConfiguration) {
        self.configuration = configuration
        messageIndex = min(messageIndex, max(configuration.messages.count - 1, 0))
        messagePageIndex = 0
        if configuration.messageOrder == .random {
            messageIndex = randomMessageIndex(messageCount: configuration.messages.count)
        }
    }

    func nextTargets(rows: Int, cols: Int, preview: Bool = false) -> [[SplitFlapCharacter]] {
        targets(rows: rows, cols: cols, preview: preview, advanceMessages: true)
    }

    func immediateTargets(
        rows: Int,
        cols: Int,
        preview: Bool = false,
        advanceMessages: Bool = false
    ) -> [[SplitFlapCharacter]] {
        targets(rows: rows, cols: cols, preview: preview, advanceMessages: advanceMessages)
    }

    private func targets(
        rows: Int,
        cols: Int,
        preview: Bool,
        advanceMessages: Bool
    ) -> [[SplitFlapCharacter]] {
        switch configuration.displayMode {
        case .random:
            if preview {
                return textTargets(["Flapline"], rows: rows, cols: cols)
            }
            return randomTargets(rows: rows, cols: cols)
        case .messages:
            return textTargets(messagePage(advance: advanceMessages, rows: rows, cols: cols), rows: rows, cols: cols)
        case .playlist:
            let first = configuration.resolved(at: now())
            return SplitFlapContentProvider(configuration: first, now: now)
                .immediateTargets(rows: rows, cols: cols, preview: preview, advanceMessages: advanceMessages)
        case .countdown, .departures, .holiday:
            let inset = textInset(rows: rows, cols: cols)
            let lines = (configuration.program ?? BoardProgram()).lines(
                for: configuration.displayMode.rawValue, at: now(),
                rows: max(1, rows - 2 * inset), columns: max(1, cols - 2 * inset))
            return textTargets(lines, rows: rows, cols: cols)
        case .clock, .date, .combined, .world:
            let lines = configuration.layout.lines(for: configuration.displayMode, at: now(), rows: rows, columns: cols)
            return textTargets(lines, rows: rows, cols: cols)
        }
    }

    private func messagePage(advance: Bool, rows: Int, cols: Int) -> [[SplitFlapCharacter]] {
        let messages = configuration.messages(at: now())
        if !visibleMessages.isEmpty && visibleMessages != messages {
            messageIndex = 0
            messagePageIndex = 0
        }
        visibleMessages = messages
        let message = messages[messageIndex % messages.count]

        let pageRows = pagedLines(message, rows: rows, cols: cols)
        let currentPage = min(messagePageIndex, max(pageRows.count - 1, 0))
        let visiblePage = pageRows.isEmpty ? [[SplitFlapCharacter.space]] : pageRows[currentPage]

        if advance {
            advanceMessageCursor(pageCount: max(pageRows.count, 1))
        }

        return visiblePage
    }

    private func advanceMessageCursor(pageCount: Int) {
        if messagePageIndex + 1 < pageCount {
            messagePageIndex += 1
            return
        }

        messagePageIndex = 0
        switch configuration.messageOrder {
        case .sequential:
            messageIndex = (messageIndex + 1) % visibleMessages.count
        case .random:
            messageIndex = randomMessageIndex(messageCount: visibleMessages.count, excluding: messageIndex)
        }
    }

    private func randomMessageIndex(messageCount: Int, excluding currentIndex: Int? = nil) -> Int {
        guard messageCount > 1 else { return 0 }
        guard let currentIndex else {
            return Int.random(in: 0..<messageCount)
        }

        var nextIndex = currentIndex
        while nextIndex == currentIndex {
            nextIndex = Int.random(in: 0..<messageCount)
        }
        return nextIndex
    }

    private func randomTargets(rows: Int, cols: Int) -> [[SplitFlapCharacter]] {
        let alphabet = configuration.randomAlphabet.characters
        return (0..<rows).map { _ in
            (0..<cols).map { _ in alphabet.randomElement() ?? .space }
        }
    }

    private func textTargets(_ textLines: [String], rows: Int, cols: Int) -> [[SplitFlapCharacter]] {
        textTargets(textLines.map { SplitFlapCharacter.characters(in: $0) }, rows: rows, cols: cols)
    }

    private func textTargets(_ textLines: [[SplitFlapCharacter]], rows: Int, cols: Int) -> [[SplitFlapCharacter]] {
        var targets = Array(
            repeating: Array(repeating: SplitFlapCharacter.space, count: cols),
            count: rows
        )
        guard rows > 0, cols > 0 else { return targets }

        let inset = textInset(rows: rows, cols: cols)
        let contentRows = max(1, rows - inset * 2)
        let contentCols = max(1, cols - inset * 2)
        let wrapped = textLines.flatMap { wrappedLines($0, maxWidth: contentCols) }
        let visibleLines = Array(wrapped.prefix(contentRows))
        let startRow = inset + max(0, (contentRows - visibleLines.count) / 2)

        for (offset, line) in visibleLines.enumerated() {
            let characters = Array(line.prefix(contentCols))
            let startCol = inset + max(0, (contentCols - characters.count) / 2)
            for (index, character) in characters.enumerated() {
                targets[startRow + offset][startCol + index] = character
            }
        }

        return targets
    }

    private func pagedLines(_ text: String, rows: Int, cols: Int) -> [[[SplitFlapCharacter]]] {
        let inset = textInset(rows: rows, cols: cols)
        let contentRows = max(1, rows - inset * 2)
        let contentCols = max(1, cols - inset * 2)
        let wrapped = wrappedLines(text, maxWidth: contentCols)
        guard !wrapped.isEmpty else { return [[[.space]]] }

        return stride(from: 0, to: wrapped.count, by: contentRows).map { start in
            Array(wrapped[start..<min(start + contentRows, wrapped.count)])
        }
    }

    private func wrappedLines(_ text: String, maxWidth: Int) -> [[SplitFlapCharacter]] {
        let characters = SplitFlapCharacter.characters(in: text)
        return wrappedLines(characters, maxWidth: maxWidth)
    }

    private func wrappedLines(_ characters: [SplitFlapCharacter], maxWidth: Int) -> [[SplitFlapCharacter]] {
        guard !characters.isEmpty else { return [[.space]] }
        guard maxWidth > 0 else { return [] }

        var lines: [[SplitFlapCharacter]] = []
        var index = 0
        while index < characters.count {
            let end = min(index + maxWidth, characters.count)
            lines.append(Array(characters[index..<end]))
            index = end
        }
        return lines
    }

    private func textInset(rows: Int, cols: Int) -> Int {
        switch configuration.displayMode {
        case .messages, .random: return rows > 2 && cols > 2 ? 1 : 0
        default: return 0
        }
    }
}
