import Foundation

@main
enum ProgramContentTests {
    static func main() throws {
        var program = BoardProgram()
        precondition(program.validationError(for: "playlist") == nil)
        precondition(!program.nightEnabled && !program.protection && program.speed == "mechanical")
        precondition(program.units == "both" && program.rssURL.isEmpty)
        program.playlist = "date 5\r\nweather 30\nrss 10\ncountdown 3600"
        precondition(program.includes("rss") && !program.includes("clock"))
        precondition(program.slot(at: 4.5) == ("date", 0.5))
        precondition(program.slot(at: 5) == ("weather", 30))
        precondition(program.slot(at: 3645 * 9 + 36) == ("rss", 9))
        precondition(program.slot(at: 3645) == ("date", 5))
        precondition(program.slot(at: .infinity) == ("date", 5))
        for invalid in ["", "playlist 5", "clock 4", "rss 3601", "clock 5\nbad 30", "date +9",
                        "random 10 20", String(repeating: "clock 5\n", count: 65)] {
            program.playlist = invalid
            precondition(program.validationError(for: "playlist") != nil)
            precondition(program.slot(at: 0) == ("clock", 30))
        }

        let calendar = Calendar(identifier: .gregorian)
        let midnight = calendar.date(from: DateComponents(year: 2027, month: 1, day: 1))!
        program.playlist = "clock 5\ncountdown 60"
        program.eventTime = "2026-02-29 00:00"
        precondition(program.validationError(for: "playlist") != nil)
        precondition(program.validationError(for: "clock") == nil)
        program.eventTime = "2027-01-01 00:00"
        program.eventName = "TRIP"
        precondition(program.validationError(for: "playlist") == nil)
        func countdown(_ offset: Double) -> [String] {
            program.lines(for: "countdown", at: midnight.addingTimeInterval(offset), rows: 2, columns: 30)
        }
        precondition(countdown(-90060) == ["TRIP", "1D 1H 1M"])
        precondition(countdown(-1) == ["TRIP", "0D 0H 1M"])
        precondition(countdown(0) == ["TRIP", "ARRIVED"] && countdown(3600) == countdown(0))

        program.nightEnabled = true
        precondition(program.isNight(at: midnight))
        precondition(!program.isNight(at: midnight.addingTimeInterval(-7201)))
        precondition(program.isNight(at: midnight.addingTimeInterval(-7200)))
        precondition(!program.isNight(at: midnight.addingTimeInterval(7 * 3600)))
        program.nightStart = "06:00"
        precondition(!program.isNight(at: midnight))
        precondition(program.isNight(at: midnight.addingTimeInterval(6 * 3600)))
        for invalid in ["07:00", "24:00", "6:00", "05:60"] {
            program.nightStart = invalid
            precondition(program.validationError(for: "clock") != nil)
        }
        program.nightEnabled = false
        precondition(program.holidayTheme(at: midnight.addingTimeInterval(-1)) == "diner")
        precondition(program.holidayTheme(at: midnight) == "neon")
        precondition(program.holidayTheme(at: midnight.addingTimeInterval(86400)) == "classic")
        precondition(program.lines(for: "holiday", at: midnight, rows: 1, columns: 20) == ["HAPPY NEW YEAR"])

        program.playlist = "departures 10"
        for invalid in ["24:00|Oslo|A1|READY", "12:30||A2|LATE", "09:00|Lyon|B"] {
            program.departures = invalid
            precondition(program.validationError(for: "playlist") != nil)
        }
        program.departures = "09:30|Lima|A|GO\n10:20|Lisbon|D1|LATE"
        precondition(program.validationError(for: "playlist") == nil)
        func page(_ tick: Int, rows: Int = 2, columns: Int = 30) -> [String] {
            program.lines(for: "departures", at: Date(timeIntervalSince1970: Double(tick * 10)),
                          rows: rows, columns: columns)
        }
        precondition(page(0)[0] == page(1)[0] && page(0) == page(2))
        precondition(page(0)[1].hasPrefix("09:30 Lima   A    GO"))
        precondition(page(1)[1].hasPrefix("10:20 Lisbon D1   LATE"))
        precondition(page(1, rows: 1) == [page(1)[1]])
        precondition(page(0, rows: 0).isEmpty && page(0, columns: 0).isEmpty)
        program.departures = "09:30|🚆|A|GO"
        let tiny = (0..<9).flatMap { page($0, rows: 1, columns: 2) }
        precondition(tiny.allSatisfy { $0.count <= 2 } && tiny.joined() == "09:30 🚆GATE A GO")
        let copy = try JSONDecoder().decode(BoardProgram.self, from: JSONEncoder().encode(program))
        precondition(copy == program)
        print("Board program tests passed.")
    }
}
