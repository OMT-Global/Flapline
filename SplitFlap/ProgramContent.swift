import Foundation

/// Local per-display options. Playlist slots are timed from the start of playback.
struct BoardProgram: Codable, Equatable {
    var playlist = "clock 30\nmessages 15\nrandom 10"
    var eventName = "New Year"
    var eventTime = "\(Calendar(identifier: .gregorian).component(.year, from: Date()) + 1)-01-01 00:00"
    var departures = "08:30|Lisbon|A2|BOARDING\n09:15|Tokyo|B7|ON TIME\n10:40|Lima|C3|DELAYED"
    var nightEnabled = false
    var nightStart = "22:00"
    var nightEnd = "07:00"
    var protection = false
    var speed = "mechanical"
    var rssURL = ""
    var units = "both"

    private static let modes: Set<String> = [
        "random", "messages", "clock", "date", "combined", "world",
        "countdown", "departures", "holiday", "weather", "rss"
    ]

    private static func entries(_ source: String) -> [String] {
        source.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private var slots: [(mode: String, duration: Int)] {
        guard playlist.utf8.count <= 4096 else { return [] }
        var result: [(String, Int)] = []
        for line in Self.entries(playlist) {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard result.count < 64, fields.count == 2, Self.modes.contains(String(fields[0])),
                  fields[1].allSatisfy({ $0.isASCII && $0.isNumber }),
                  let duration = Int(fields[1]), (5...3600).contains(duration) else { return [] }
            result.append((String(fields[0]), duration))
        }
        return result
    }

    func includes(_ mode: String) -> Bool { slots.contains { $0.mode == mode.lowercased() } }

    func slot(at elapsed: Double) -> (mode: String, remaining: Double) {
        let items = slots
        let period = items.reduce(0) { $0 + $1.duration }
        guard period > 0 else { return ("clock", 30) }
        var offset = (elapsed.isFinite ? max(0, elapsed) : 0)
            .truncatingRemainder(dividingBy: Double(period))
        for item in items {
            if offset < Double(item.duration) { return (item.mode, Double(item.duration) - offset) }
            offset -= Double(item.duration)
        }
        return ("clock", 30)
    }

    private static func minute(_ stamp: String) -> Int? {
        let parts = stamp.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              parts.allSatisfy({ $0.count == 2 && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let h = Int(parts[0]), let m = Int(parts[1]), h < 24, m < 60 else { return nil }
        return 60 * h + m
    }

    func isNight(at date: Date) -> Bool {
        guard nightEnabled, let start = Self.minute(nightStart),
              let end = Self.minute(nightEnd), start != end else { return false }
        let time = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: date)
        let now = (time.hour ?? 0) * 60 + (time.minute ?? 0)
        return start < end ? (start..<end).contains(now) : now >= start || now < end
    }

    private var target: Date? {
        guard eventTime.utf8.count == 16 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        guard let date = formatter.date(from: eventTime), formatter.string(from: date) == eventTime
        else { return nil }
        return date
    }

    private var records: [[String]] {
        guard departures.utf8.count <= 65536 else { return [] }
        var result: [[String]] = []
        for line in Self.entries(departures) {
            let fields = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            guard result.count < 100, fields.count == 4, Self.minute(fields[0]) != nil,
                  fields.allSatisfy({ !$0.isEmpty }) else { return [] }
            result.append(fields)
        }
        return result
    }

    func validationError(for mode: String) -> String? {
        let selected = mode.lowercased()
        if nightEnabled && (Self.minute(nightStart) == nil || Self.minute(nightEnd) == nil || nightStart == nightEnd) {
            return "Choose two different night times in HH:mm format."
        }
        if selected == "playlist" && slots.isEmpty {
            return "Use 1–64 playlist lines with a mode and 5–3600 seconds, e.g. clock 30."
        }
        if selected == "countdown" || (selected == "playlist" && includes("countdown")) {
            if eventName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || target == nil {
                return "Enter an event name and local time in yyyy-MM-dd HH:mm format."
            }
        }
        if (selected == "departures" || (selected == "playlist" && includes("departures"))) && records.isEmpty {
            return "Use 1–100 departures in HH:mm|Destination|Gate|Status format."
        }
        return nil
    }

    private func holiday(_ date: Date) -> (message: String, theme: String) {
        let day = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: date)
        switch (day.month, day.day) {
        case (1, 1): return ("HAPPY NEW YEAR", "neon")
        case (2, 14): return ("HAPPY VALENTINE'S DAY", "cyberpunk")
        case (10, 31): return ("HAPPY HALLOWEEN", "airport")
        case (12, 24), (12, 25): return ("HAPPY HOLIDAYS", "railway")
        case (12, 31): return ("NEW YEAR'S EVE", "diner")
        default: return ("HAVE A GREAT DAY", "classic")
        }
    }

    func holidayTheme(at date: Date) -> String { holiday(date).theme }

    func lines(for mode: String, at date: Date, rows: Int, columns: Int) -> [String] {
        guard rows > 0, columns > 0 else { return [] }
        var lines: [String]
        switch mode.lowercased() {
        case "countdown":
            guard let target else { return ["SET EVENT TIME"] }
            let minutes = max(0, Int(ceil(target.timeIntervalSince(date) / 60)))
            let remaining = minutes == 0 ? "ARRIVED" : "\(minutes / 1440)D \(minutes / 60 % 24)H \(minutes % 60)M"
            lines = [eventName, remaining]
        case "holiday": lines = [holiday(date).message]
        case "departures":
            let data = records
            guard !data.isEmpty else { return ["SET DEPARTURES"] }
            let labels = ["TIME", "DEST", "GATE", "STATUS"]
            let widths = labels.indices.map { index in
                max(labels[index].count, data.map { $0[index].count }.max() ?? 0)
            }
            if widths.reduce(3, +) <= columns {
                func row(_ fields: [String]) -> String {
                    fields.indices.map { index in
                        fields[index] + String(repeating: " ", count: widths[index] - fields[index].count)
                    }.joined(separator: " ")
                }
                let heading = rows > 1 ? [row(labels)] : []
                return heading + page(data.map(row), rows: rows - heading.count, at: date)
            }
            lines = data.flatMap { ["\($0[0]) \($0[1])", "GATE \($0[2]) \($0[3])"] }
        default: return []
        }
        // Narrow screens keep complete graphemes and page all overflow instead of clipping.
        let wrapped = lines.flatMap { line -> [String] in
            var rest = line[...]
            var result: [String] = []
            while !rest.isEmpty {
                let end = rest.index(rest.startIndex, offsetBy: columns, limitedBy: rest.endIndex) ?? rest.endIndex
                result.append(String(rest[..<end]))
                rest = rest[end...]
            }
            return result
        }
        return page(wrapped, rows: rows, at: date)
    }

    private func page(_ lines: [String], rows: Int, at date: Date) -> [String] {
        guard lines.count > rows else { return lines }
        let count = (lines.count - 1) / rows + 1
        let tick = Int(floor(date.timeIntervalSince1970 / 10))
        let start = ((tick % count + count) % count) * rows
        return Array(lines.dropFirst(start).prefix(rows))
    }
}
