import Foundation

/// Only manually supplied coordinates go to Open-Meteo. Two decimals are
/// sufficient for a forecast and avoid transmitting a precise street address.
enum WeatherBoard {
    static let refreshInterval: TimeInterval = 30 * 60

    static func url(for location: String) -> URL? {
        let values = location.components(separatedBy: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard values.count == 2, let latitude = Double(values[0]), let longitude = Double(values[1]),
              (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        let posix = Locale(identifier: "en_US_POSIX")
        parts.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", locale: posix, latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", locale: posix, longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1")
        ]
        return parts.url
    }

    // Keep both scales in the cache so changing units works offline.
    static func format(_ message: String, units: String) -> String {
        guard units == "celsius" || units == "fahrenheit" else { return message }
        return message.replacingOccurrences(of: "(-?[0-9]+°C) / (-?[0-9]+°F)",
                                            with: units == "celsius" ? "$1" : "$2",
                                            options: .regularExpression)
    }

    private struct Forecast: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let weather_code: Int
        }
        struct Daily: Decodable {
            let temperature_2m_max: [Double]
            let temperature_2m_min: [Double]
        }
        let current: Current
        let daily: Daily
    }

    static func message(from data: Data) -> String? {
        guard let report = try? JSONDecoder().decode(Forecast.self, from: data),
              let high = report.daily.temperature_2m_max.first,
              let low = report.daily.temperature_2m_min.first,
              low <= high, [low, high, report.current.temperature_2m].allSatisfy({ (-120...80).contains($0) })
        else { return nil }
        let sky: String
        switch report.current.weather_code {
        case 0: sky = "CLEAR"
        case 1, 2: sky = "PARTLY CLOUDY"
        case 3: sky = "OVERCAST"
        case 45, 48: sky = "FOG"
        case 51...57: sky = "DRIZZLE"
        case 61...67, 80...82: sky = "RAIN"
        case 71...77, 85, 86: sky = "SNOW"
        case 95...99: sky = "STORMS"
        default: return nil
        }
        func degrees(_ c: Double) -> String {
            "\(Int(c.rounded()))°C / \(Int((c * 1.8 + 32).rounded()))°F"
        }
        return "\(sky) \(degrees(report.current.temperature_2m))  TODAY LOW \(degrees(low))  HIGH \(degrees(high))  OPEN-METEO.COM"
    }
}
