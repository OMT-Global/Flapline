import AppKit

enum DateStyle: String, CaseIterable, Codable {
    case date, weekday, both
}

struct BoardLayout: Codable {
    var use24Hour = true
    var showSeconds = true
    var leadingZero = true
    var dateStyle: DateStyle?
    var reducedMotion = false
    var foreground = "#FAD140"
    var background = "#101012"
    var zones = ["America/New_York", "Europe/London", "Asia/Tokyo"]

    static func validZones(_ zones: [String]) -> Bool {
        (1...8).contains(zones.count) && zones.allSatisfy {
            ($0.contains("/") || $0 == "UTC") && TimeZone(identifier: $0) != nil
        }
    }

    static func color(_ hex: String) -> NSColor? {
        guard hex.utf8.count == 7, hex.first == "#",
              hex.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit }),
              let rgb = Int(hex.dropFirst(), radix: 16) else { return nil }
        return NSColor(srgbRed: CGFloat(rgb >> 16) / 255,
                       green: CGFloat(rgb >> 8 & 255) / 255,
                       blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    static func hex(_ color: NSColor) -> String {
        guard let rgb = color.usingColorSpace(.sRGB) else { return "#000000" }
        return [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].reduce("#") {
            $0 + String(format: "%02X", Int((min(1, max(0, $1)) * 255).rounded()))
        }
    }

    func time(_ date: Date, zone: TimeZone = .autoupdatingCurrent) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        let hour = parts.hour ?? 0
        let displayHour = use24Hour ? hour : (hour + 11) % 12 + 1
        var result = String(format: leadingZero ? "%02d:%02d" : "%d:%02d", displayHour, parts.minute ?? 0)
        if showSeconds { result += String(format: ":%02d", parts.second ?? 0) }
        if !use24Hour { result += hour < 12 ? " AM" : " PM" }
        return result
    }

    func lines(for mode: SplitFlapDisplayMode, at date: Date, rows: Int, columns: Int) -> [String] {
        switch mode {
        case .clock:
            return [time(date)]
        case .date, .combined:
            var lines = mode == .combined ? [time(date)] : []
            let style = dateStyle ?? (mode == .combined ? .both : .date)
            if style != .date { lines.append(date.formatted(.dateTime.weekday(.wide))) }
            if style != .weekday { lines.append(date.formatted(date: .abbreviated, time: .omitted)) }
            return lines
        case .world:
            // Retain the clock digits on narrow boards. Rotate overflow cities
            // together, independent of how often the host repaints this frame.
            let cities = zones.compactMap { id -> (String, String)? in
                guard let zone = TimeZone(identifier: id) else { return nil }
                let city = String(id.split(separator: "/").last ?? "").replacingOccurrences(of: "_", with: " ")
                return (city, time(date, zone: zone))
            }
            guard let digitsWidth = cities.map({ $0.1.count }).max() else { return [time(date)] }
            let narrow = columns < digitsWidth + 4
            let perPage = max(1, rows / (narrow ? 2 : 1))
            let pageCount = (cities.count + perPage - 1) / perPage
            let page = Int(abs(date.timeIntervalSinceReferenceDate / 10)) % pageCount
            return cities.dropFirst(page * perPage).prefix(perPage).flatMap { label, digits -> [String] in
                if narrow { return [String(label.prefix(max(1, columns))), digits] }
                let width = min(18 + digitsWidth, columns - 1) - digits.count
                return [label.padding(toLength: width, withPad: " ", startingAt: 0) + " " + digits]
            }
        case .messages, .random, .playlist, .countdown, .departures, .holiday:
            return []
        }
    }
}

extension NSScreen {
    var layoutIdentifier: String? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

struct DisplayProfiles {
    var standard: SplitFlapConfiguration
    var overrides: [String: SplitFlapConfiguration]

    func resolved(for identifier: String?) -> SplitFlapConfiguration {
        identifier.flatMap { overrides[$0] } ?? standard
    }
}

// Only the cross-platform layout fields may leave the machine. Local sources,
// credentials, display identities and cached feed responses are excluded.
struct PortableLayout: Codable {
    static let byteLimit = 1024 * 1024

    let version: Int
    let mode: SplitFlapDisplayMode
    let messages: String
    let rows: Int
    let theme: SplitFlapTheme
    let holdSeconds: Int
    let intervalSeconds: Int
    let idleShuffle: Bool
    let use24Hour: Bool
    let showSeconds: Bool
    let leadingZero: Bool
    let reducedMotion: Bool
    let foreground: String?
    let background: String?
    let zones: [String]?
    let dateStyle: DateStyle?

    enum Problem: Error { case invalid }

    init(_ config: SplitFlapConfiguration) {
        version = 1
        mode = config.displayMode
        messages = config.messageText
        rows = config.targetRows
        theme = config.theme
        holdSeconds = Int(config.messageHoldSeconds.rounded())
        intervalSeconds = Int(config.waveIntervalSeconds.rounded())
        idleShuffle = config.idleShuffleEnabled
        use24Hour = config.layout.use24Hour
        showSeconds = config.layout.showSeconds
        leadingZero = config.layout.leadingZero
        reducedMotion = config.layout.reducedMotion
        foreground = theme == .custom ? config.layout.foreground : nil
        background = theme == .custom ? config.layout.background : nil
        dateStyle = config.layout.dateStyle
        zones = mode == .world ? config.layout.zones : nil
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(self)
        _ = try Self.decode(data)
        return data
    }

    static func decode(_ data: Data) throws -> SplitFlapConfiguration {
        guard data.count <= byteLimit else { throw Problem.invalid }
        let file = try JSONDecoder().decode(Self.self, from: data)
        guard ![.playlist, .countdown, .departures].contains(file.mode),
              file.version == 1, file.messages.utf8.count <= 64 * 1024, (4...24).contains(file.rows),
              (0...30).contains(file.holdSeconds), (2...60).contains(file.intervalSeconds)
        else { throw Problem.invalid }
        var config = SplitFlapConfiguration()
        config.displayMode = file.mode
        config.layout.dateStyle = file.dateStyle
        config.messageText = file.messages
        config.targetRows = file.rows
        config.theme = file.theme
        config.messageHoldSeconds = Double(file.holdSeconds)
        config.waveIntervalSeconds = Double(file.intervalSeconds)
        config.idleShuffleEnabled = file.idleShuffle
        config.layout.use24Hour = file.use24Hour
        config.layout.showSeconds = file.showSeconds
        config.layout.leadingZero = file.leadingZero
        config.layout.reducedMotion = file.reducedMotion
        if file.theme == .custom {
            guard let fg = file.foreground, let bg = file.background,
                  BoardLayout.color(fg) != nil, BoardLayout.color(bg) != nil else { throw Problem.invalid }
            config.layout.foreground = fg
            config.layout.background = bg
        }
        if file.mode == .world {
            guard let zones = file.zones, BoardLayout.validZones(zones) else { throw Problem.invalid }
            config.layout.zones = zones
        }
        return config
    }
}
