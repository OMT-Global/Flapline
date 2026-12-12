import Foundation

@main enum FeedTests {
    static func main() async {
        let address = "https://news.example.test/feed?q=world"
        precondition(Headlines.url(for: " \(address) ")?.absoluteString == address)
        precondition(Headlines.refreshInterval >= 900)
        for invalid in ["", "file:///tmp/feed", "http://example.test", "https:///feed",
                        "https://name:secret@example.test/feed", "https://example.test/#title",
                        "https://bad host.test", "https://bad%20host.test", "https://example.test:99999"] {
            precondition(Headlines.url(for: invalid) == nil, invalid)
        }

        func titles(_ xml: String) -> [String]? { Headlines.titles(from: Data(xml.utf8)) }
        let rss = """
        <rss><channel><title>Channel</title>
          <item><title>One &amp; two</title><media:title xmlns:media="urn:media">Ignore</media:title><description>Ignore</description></item>
          <item><title>  </title></item>
          <item><title><![CDATA[Hi  <b>there</b>]]></title></item>
        </channel></rss>
        """
        precondition(titles(rss) == ["One & two", "Hi there"])
        let atom = """
        <?xml version="1.0" encoding="UTF-8"?>
        <feed xmlns="http://www.w3.org/2005/Atom"><title>Feed</title>
          <entry><title>Day <b>one</b></title></entry>
          <entry><title>Café</title></entry>
        </feed>
        """
        precondition(titles(atom) == ["Day one", "Café"])
        for invalid in ["<!DOCTYPE rss>" + rss, rss + "<broken>", "<feed><title>Feed</title></feed>",
                        String(repeating: " ", count: 256 * 1024) + rss,
                        rss.replacingOccurrences(of: "Ignore", with: String(repeating: "<a>", count: 40)
                            + String(repeating: "</a>", count: 40))] {
            precondition(titles(invalid) == nil)
        }
        let entry = "<entry><title>" + String(repeating: "X", count: 300) + "</title></entry>"
        let many = titles("<feed>" + String(repeating: entry, count: 60) + "</feed>")
        precondition(many?.count == 50 && many?.first?.count == 256)

        let json = #"{"current":{"temperature_2m":-20.5,"weather_code":71},"daily":{"temperature_2m_max":[10.5],"temperature_2m_min":[-30.25]}}"#
        let cached = "CACHED " + WeatherBoard.message(from: Data(json.utf8))!
        precondition(WeatherBoard.format(cached, units: "both") == cached)
        precondition(WeatherBoard.format(cached, units: "celsius") ==
                     "CACHED SNOW -21°C  TODAY LOW -30°C  HIGH 11°C  OPEN-METEO.COM")
        precondition(WeatherBoard.format(cached, units: "fahrenheit") ==
                     "CACHED SNOW -5°F  TODAY LOW -22°F  HIGH 51°F  OPEN-METEO.COM")

        // Cancel before attempting the request so this test stays offline.
        withUnsafeCurrentTask { $0?.cancel() }
        do {
            _ = try await Headlines.load(address)
            preconditionFailure("Expected cancellation")
        } catch is CancellationError {} catch { preconditionFailure("Unexpected failure \(error)") }
    }
}
