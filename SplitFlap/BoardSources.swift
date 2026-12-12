import AppKit

/// Optional in legacy profiles. These fields never enter PortableLayout.
struct BoardSources: Codable, Equatable {
    var filePath = ""
    var coordinates = ""
    var clickEnabled = false
    var volume = 0.25
}

enum MessageWindow {
    // ISO weekdays. A Monday night window remains active on Tuesday morning.
    static func visible(_ line: String, at date: Date, calendar: Calendar = .autoupdatingCurrent) -> String? {
        guard line.first == "[", let end = line.firstIndex(of: "]") else { return line }
        let payload = line[line.index(after: end)...]
        let fields = line[..<end].dropFirst().split(separator: " ", omittingEmptySubsequences: false)
        guard payload.first == " ", payload.contains(where: { !$0.isWhitespace }),
              fields.count == 2, (1...7).contains(fields[0].count), fields[0].allSatisfy({ "1234567".contains($0) }) else { return line }
        let times = fields[1].split(separator: "-", omittingEmptySubsequences: false)
        func minute(_ stamp: Substring) -> Int? {
            let parts = stamp.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, parts.allSatisfy({ $0.count == 2 && $0.allSatisfy(\.isNumber) }),
                  let hour = Int(parts[0]), let minute = Int(parts[1]),
                  (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
            return hour * 60 + minute
        }
        guard times.count == 2, let start = minute(times[0]), let stop = minute(times[1]), start != stop else { return line }
        let components = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        let current = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        let today = ((components.weekday ?? 1) + 5) % 7 + 1
        let activeDay: Int
        if start < stop {
            guard current >= start && current < stop else { return nil }
            activeDay = today
        } else {
            guard current >= start || current < stop else { return nil }
            activeDay = current < stop ? (today == 1 ? 7 : today - 1) : today
        }
        guard fields[0].contains(Character(String(activeDay))) else { return nil }
        return payload.trimmingCharacters(in: .whitespaces)
    }
}

enum LocalMessages {
    enum Problem: Error { case invalid }
    private struct Collection: Decodable { let messages: [String] }

    static func read(_ path: String) throws -> [String] {
        let limit = SplitFlapMessageFeedLoader.byteLimit
        let url = URL(fileURLWithPath: path)
        guard path.hasPrefix("/"), try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
        else { throw Problem.invalid }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let bytes = try file.read(upToCount: limit + 1), bytes.count <= limit,
              let text = String(data: bytes, encoding: .utf8) else { throw Problem.invalid }
        let lines: [String]
        if url.pathExtension.lowercased() == "json" {
            let decoder = JSONDecoder()
            if let array = try? decoder.decode([String].self, from: bytes) { lines = array }
            else { lines = try decoder.decode(Collection.self, from: bytes).messages }
        } else {
            lines = text.split(whereSeparator: \.isNewline).map(String.init)
        }
        let clean = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !clean.isEmpty else { throw Problem.invalid }
        return clean
    }
}

final class FlipClick {
    private var sound: NSSound?
    private var last = -Double.infinity

    func shouldPlay(_ settings: BoardSources, preview: Bool, now: TimeInterval) -> Bool {
        guard settings.clickEnabled, settings.volume > 0, !preview, now - last >= 0.25 else { return false }
        last = now
        return true
    }

    func play(_ settings: BoardSources, preview: Bool) {
        guard shouldPlay(settings, preview: preview, now: ProcessInfo.processInfo.systemUptime) else { return }
        if sound == nil { sound = NSSound(data: Self.wave()) }
        sound?.volume = Float(min(settings.volume, 1))
        sound?.play()
    }

    func stop() { sound?.stop() }

    // Original 40 ms mono PCM click: a damped impact with a softer second tap.
    static func wave() -> Data {
        let rate = 22050
        let count = rate / 25
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        append(UInt32(36 + 2 * count))
        data.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(rate))
        append(UInt32(rate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: "data".utf8)
        append(UInt32(count * 2))
        for index in 0..<count {
            let t = Double(index) / Double(rate)
            let snap = sin(2 * Double.pi * 1640 * t) * exp(-380 * t)
            let echo = t - 0.012
            let tap = echo > 0 ? sin(2 * Double.pi * 720 * echo) * exp(-230 * echo) : 0
            append(Int16(20000 * snap + 9000 * tap))
        }
        return data
    }
}
