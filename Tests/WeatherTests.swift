import Foundation

@main enum WeatherTests {
    static func main() {
        for invalid in ["", "NaN,0", "-90.01,0", "1,2,3", "1,181", "0,0&key=bad"] {
            precondition(WeatherBoard.url(for: invalid) == nil)
        }
        let request = WeatherBoard.url(for: "51.50722, -0.12755")!
        precondition(request.host == "api.open-meteo.com" && request.scheme == "https")
        precondition(request.query!.contains("latitude=51.51&longitude=-0.13&"))
        precondition(WeatherBoard.refreshInterval >= 1800)
        let json = #"{"current":{"temperature_2m":10,"weather_code":61},"daily":{"temperature_2m_max":[20],"temperature_2m_min":[-2]}}"#
        let text = WeatherBoard.message(from: Data(json.utf8))
        precondition(text == "RAIN 10°C / 50°F  TODAY LOW -2°C / 28°F  HIGH 20°C / 68°F  OPEN-METEO.COM")
        for invalid in ["{}", "broken", json.replacingOccurrences(of: "[20]", with: "[]"),
                        json.replacingOccurrences(of: "[-2]", with: "[1e200]")] {
            precondition(WeatherBoard.message(from: Data(invalid.utf8)) == nil)
        }
    }
}
