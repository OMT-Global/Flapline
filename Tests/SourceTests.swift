import Foundation

private final class ForecastStub: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let body = #"{"current":{"temperature_2m":0,"weather_code":0},"daily":{"temperature_2m_max":[4],"temperature_2m_min":[-5]}}"#
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main private enum SourceTests {
    @MainActor static func main() async throws {
        let monday = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 9))!
        var config = SplitFlapConfiguration(messageText: "[12345 09:00-17:00] Office\n[1 21:30-06:00] Night")
        precondition(config.messages(at: monday) == ["Office"])
        precondition(config.messages(at: monday.addingTimeInterval(-1)) == ["Flapline"])
        precondition(config.messages(at: monday.addingTimeInterval(8 * 3600)) == ["Flapline"])
        precondition(config.messages(at: monday.addingTimeInterval(16 * 3600)) == ["Night"])
        precondition(config.messages(at: monday.addingTimeInterval(21 * 3600)) == ["Flapline"])
        precondition(config.messages(at: monday.addingTimeInterval(40 * 3600)) == ["Flapline"])
        config.messageText = "[1 25:00-06:00] Invalid\nAny time"
        precondition(config.messages(at: monday) == ["[1 25:00-06:00] Invalid", "Any time"])

        for malformed in ["[1 09:00-09:00] A", "[1  09:00-17:00] A", "[1 09:00-17:00]A",
                          "[1 09:00-17:00]", "[12345678 09:00-17:00] A"] {
            precondition(MessageWindow.visible(malformed, at: monday) == malformed)
        }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("sample.json")
        for json in [#"["🚆","café"]"#, #"{"messages":["🚆","café"]}"#] {
            try Data(json.utf8).write(to: file)
            let contents = try LocalMessages.read(file.path)
            precondition(contents == ["🚆", "café"])
        }
        for bytes in [Data([0xff]), Data("{}".utf8), Data(repeating: 65, count: 262145)] {
            try bytes.write(to: file)
            precondition((try? LocalMessages.read(file.path)) == nil)
        }
        let text = directory.appendingPathComponent("local.txt")
        try Data("  開始\n \n🚆".utf8).write(to: text)
        let lines = try LocalMessages.read(text.path)
        precondition(lines == ["開始", "🚆"])
        config.sources = BoardSources(filePath: text.path, coordinates: "0.01, 0.02")
        config.messageSource = .localFile
        precondition(SplitFlapMessageFeedLoader.feedURL(for: config) == nil)
        let options = URLSessionConfiguration.ephemeral
        options.protocolClasses = [ForecastStub.self]
        var cached = ""
        var reserved = false
        let loader = SplitFlapMessageFeedLoader(session: URLSession(configuration: options), reserveForecast: { _ in
            defer { reserved = true }
            return !reserved
        }, readCache: { _ in cached }, writeCache: { lines, _ in cached = lines.joined(separator: "\n") })
        var output: [String] = []
        func refresh() async {
            await loader.load(configuration: config, status: { _ in }, completion: { output = $0 })?.value
        }
        await refresh()
        precondition(output == lines)
        try FileManager.default.removeItem(at: text)
        await refresh()
        precondition(output.isEmpty)
        config.messageSource = .weather
        await refresh()
        precondition(output.first?.hasPrefix("CLEAR 0°C") == true)
        output = []
        let cooldown = loader.load(configuration: config, status: { _ in }, completion: { output = $0 })
        precondition(output.first?.hasPrefix("CACHED ") == true && !output[0].contains("TODAY"))
        cooldown?.cancel()
        cached = ""
        let otherScreen = loader.load(configuration: config, status: { _ in }, completion: { output = $0 })
        precondition(output.isEmpty)
        cached = "RAIN"
        await otherScreen?.value
        precondition(output == ["CACHED RAIN"])
        let suite = "test.flapline." + UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let url = SplitFlapMessageFeedLoader.feedURL(for: config)!
        precondition(SplitFlapConfigurationStore.reserveWeatherRefresh(url, at: monday, store: store))
        precondition(!SplitFlapConfigurationStore.reserveWeatherRefresh(url, at: monday.addingTimeInterval(1799), store: store))
        precondition(SplitFlapConfigurationStore.reserveWeatherRefresh(url, at: monday.addingTimeInterval(1800), store: store))
        let portable = try PortableLayout(config).encoded()
        let payload = String(decoding: portable, as: UTF8.self)
        precondition(!payload.contains("0.01") && !payload.contains("local.txt") && !payload.contains("clickEnabled"))
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(config)) as! [String: Any]
        old["sources"] = nil
        old["messageSource"] = "manual"
        let legacy = try JSONDecoder().decode(SplitFlapConfiguration.self, from: JSONSerialization.data(withJSONObject: old))
        precondition(legacy.sources == nil)

        let click = FlipClick()
        var settings = BoardSources()
        precondition(!click.shouldPlay(settings, preview: false, now: 0))
        settings.clickEnabled = true
        precondition(!click.shouldPlay(settings, preview: true, now: 0))
        precondition(click.shouldPlay(settings, preview: false, now: 0))
        precondition(!click.shouldPlay(settings, preview: false, now: 0.1))
        precondition(click.shouldPlay(settings, preview: false, now: 0.25))
        settings.volume = 0
        precondition(!click.shouldPlay(settings, preview: false, now: 1))
        let wave = FlipClick.wave()
        precondition(wave.prefix(4) == Data("RIFF".utf8) && wave.count == 44 + 882 * 2)
    }
}
