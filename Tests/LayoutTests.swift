import AppKit

@main
private enum LayoutTests {
    static func main() throws {
        let utc = TimeZone(secondsFromGMT: 0)!
        let midnight = Date(timeIntervalSince1970: 0)
        var layout = BoardLayout()
        precondition(layout.time(midnight, zone: utc) == "00:00:00")
        layout.use24Hour = false
        layout.leadingZero = false
        layout.showSeconds = false
        precondition(layout.time(midnight, zone: utc) == "12:00 AM")
        precondition(layout.time(midnight.addingTimeInterval(43200), zone: utc) == "12:00 PM")
        precondition(layout.time(midnight.addingTimeInterval(46800), zone: utc) == "1:00 PM")
        precondition(layout.lines(for: .combined, at: midnight, rows: 4, columns: 12).count == 3)
        layout.dateStyle = .weekday
        precondition(layout.lines(for: .combined, at: midnight, rows: 4, columns: 12).count == 2)

        layout.zones = ["America/New_York", "Europe/London"]
        let winter = ISO8601DateFormatter().date(from: "2026-01-01T12:00:00Z")!
        let summer = ISO8601DateFormatter().date(from: "2026-07-01T12:00:00Z")!
        let cold = layout.lines(for: .world, at: winter, rows: 6, columns: 24)
        let warm = layout.lines(for: .world, at: summer, rows: 6, columns: 24)
        precondition(cold.first!.count == cold.last!.count)
        precondition(cold.first!.contains("New York") && cold.first!.hasSuffix("7:00 AM"))
        precondition(warm.first!.hasSuffix("8:00 AM") && warm.last!.hasSuffix("1:00 PM"))
        let narrow = layout.lines(for: .world, at: winter, rows: 2, columns: 8)
        precondition(narrow != layout.lines(for: .world, at: winter.addingTimeInterval(10), rows: 2, columns: 8))
        precondition(!BoardLayout.validZones(["MadeUp/Place"]))
        precondition(!BoardLayout.validZones([]))

        var draft = SplitFlapConfiguration(displayMode: .world, messageSource: .customURL,
                                           customMessageURL: "https://invalid.example/source",
                                           fetchedMessageText: "PRIVATE", theme: .custom, layout: layout)
        precondition(BoardLayout.hex(BoardLayout.color(layout.foreground)!) == "#FAD140")
        precondition(BoardLayout.hex(BoardLayout.color(layout.background)!) == "#101012")
        let initial = draft.palette.identifier
        draft.layout.background = "#EEFFAA"
        precondition(initial != draft.palette.identifier)
        let data = try PortableLayout(draft).encoded()
        let text = String(decoding: data, as: UTF8.self)
        precondition(!text.contains("PRIVATE") && !text.contains("invalid.example"))
        let imported = try PortableLayout.decode(data)
        precondition(imported.layout.zones == layout.zones && imported.messageSource == .manual)
        precondition(imported.palette.identifier == draft.palette.identifier)
        precondition(imported.layout.dateStyle == .weekday)
        var invalid = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        for (key, value) in ["version": 2, "rows": 0, "theme": "unknown", "zones": ["bad"],
                             "foreground": "#GGFF00", "holdSeconds": "0"] as [String: Any] {
            var rejected = invalid
            rejected[key] = value
            let bytes = try JSONSerialization.data(withJSONObject: rejected)
            precondition((try? PortableLayout.decode(bytes)) == nil)
        }
        invalid["showSeconds"] = nil
        let incomplete = try JSONSerialization.data(withJSONObject: invalid)
        precondition((try? PortableLayout.decode(incomplete)) == nil)

        let profiles = DisplayProfiles(standard: .init(), overrides: ["left": draft])
        precondition(profiles.resolved(for: "left").displayMode == .world)
        precondition(profiles.resolved(for: nil).displayMode == .messages)
        precondition(profiles.resolved(for: "new").displayMode == .messages)

        draft.displayMode = .combined
        let delayed = midnight.addingTimeInterval(8)
        precondition(DisplaySchedule.afterFrame(draft, wallTime: delayed, elapsed: 0).delay == 52)
        draft.displayMode = .messages
        draft.messageSource = .manual
        draft.messageText = "A\nB"
        draft.layout.reducedMotion = true
        precondition(DisplaySchedule.afterFrame(draft, wallTime: midnight, elapsed: 0).action == .wave)
        let grid = CharacterGrid(bounds: CGRect(x: 0, y: 0, width: 240, height: 120),
                                 isPreview: false, scale: 1, configuration: draft)
        let clock = DisplayClock(grid: grid, configuration: draft, isPreview: false)
        clock.start(screen: nil)
        clock.ticker?.fire()
        precondition(grid.allPanelsFlat.allSatisfy { !$0.isFlipping })
        precondition(grid.allPanelsFlat.contains { $0.currentCharacter.displayString == "B" })
        clock.stop()
    }
}
