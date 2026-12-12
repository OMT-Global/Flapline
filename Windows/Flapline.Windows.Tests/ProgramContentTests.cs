using System;
using System.Linq;
using System.Text.Json;
using System.Globalization;
using Flapline.Windows;

internal static class ProgramContentTests
{
    public static void Run()
    {
        static void Check(bool passed, string description)
        {
            if (!passed) throw new InvalidOperationException(description);
        }

        var program = new BoardProgram();
        Check(program.ValidationError("playlist") is null && !program.NightEnabled && !program.Protection &&
            program.Speed == "mechanical" && program.Units == "both" && program.RssUrl == "", "Defaults changed");
        program.Playlist = "date 5\r\nweather 30\nrss 10\ncountdown 3600";
        Check(program.Includes("rss") && !program.Includes("clock"), "Wrong source detection");
        Check(program.Slot(4.5) == ("date", 0.5) && program.Slot(5) == ("weather", 30), "Bad boundary");
        Check(program.Slot(3645 * 9 + 36) == ("rss", 9), "Missed intervals must be skipped");
        Check(program.Slot(3645) == ("date", 5) && program.Slot(double.PositiveInfinity) == ("date", 5), "Bad wrap");
        foreach (var invalid in new[] { "", "playlist 5", "clock 4", "rss 3601", "clock 5\nbad 30", "date +9",
            "random 10 20", string.Concat(Enumerable.Repeat("clock 5\n", 65)) })
        {
            program.Playlist = invalid;
            Check(program.ValidationError("playlist") is not null && program.Slot(0) == ("clock", 30), "Invalid playlist");
        }

        var midnight = new DateTimeOffset(new DateTime(2027, 1, 1, 0, 0, 0, DateTimeKind.Local));
        program.Playlist = "clock 5\ncountdown 60";
        program.EventTime = "2026-02-29 00:00";
        Check(program.ValidationError("playlist") is not null && program.ValidationError("clock") is null, "Active validation");
        program.EventTime = "2027-01-01 24:00";
        Check(program.ValidationError("countdown") is not null, "Event time must use 00 through 23");
        program.EventTime = "2027-01-01 00:00";
        program.EventName = "TRIP";
        Check(program.ValidationError("playlist") is null, "Valid event rejected");
        string[] Countdown(double seconds) => program.Lines("countdown", midnight.AddSeconds(seconds), 2, 30);
        Check(Countdown(-90060).SequenceEqual(["TRIP", "1D 1H 1M"]), "Countdown units");
        Check(Countdown(-1).SequenceEqual(["TRIP", "0D 0H 1M"]), "Premature arrival");
        Check(Countdown(0).SequenceEqual(["TRIP", "ARRIVED"]) && Countdown(3600).SequenceEqual(Countdown(0)), "Stable end");

        program.NightEnabled = true;
        Check(program.IsNight(midnight) && !program.IsNight(midnight.AddSeconds(-7201)) &&
            program.IsNight(midnight.AddHours(-2)) && !program.IsNight(midnight.AddHours(7)), "Overnight interval");
        program.NightStart = "06:00";
        Check(!program.IsNight(midnight) && program.IsNight(midnight.AddHours(6)), "Same day interval");
        foreach (var invalid in new[] { "07:00", "24:00", "6:00", "05:60" })
        {
            program.NightStart = invalid;
            Check(program.ValidationError("clock") is not null, $"Invalid night range accepted for {invalid}");
        }
        program.NightEnabled = false;
        Check(program.HolidayTheme(midnight.AddSeconds(-1)) == "diner" && program.HolidayTheme(midnight) == "neon" &&
            program.HolidayTheme(midnight.AddDays(1)) == "classic", "Local holiday boundaries");
        Check(program.Lines("holiday", midnight, 1, 20).Single() == "HAPPY NEW YEAR", "Holiday message");

        program.Playlist = "departures 10";
        foreach (var invalid in new[] { "24:00|Oslo|A1|READY", "12:30||A2|LATE", "09:00|Lyon|B" })
        {
            program.Departures = invalid;
            Check(program.ValidationError("playlist") is not null, "Invalid departure");
        }
        program.Departures = "09:30|Lima|A|GO\n10:20|Lisbon|D1|LATE";
        Check(program.ValidationError("playlist") is null, "Valid departures rejected");
        string[] Page(int tick, int rows = 2, int columns = 30) =>
            program.Lines("departures", DateTimeOffset.FromUnixTimeSeconds(tick * 10), rows, columns);
        Check(Page(0)[0] == Page(1)[0] && Page(0).SequenceEqual(Page(2)), "Heading and paging");
        Check(Page(0)[1].StartsWith("09:30 Lima   A    GO") && Page(1)[1].StartsWith("10:20 Lisbon D1   LATE"), "Alignment");
        Check(Page(1, 1).Single() == Page(1)[1], "Single row must prioritize data");
        Check(Page(0, 0).Length == 0 && Page(0, 1, 0).Length == 0, "Missing space");
        program.Departures = "09:30|🚆|A|GO";
        var tiny = Enumerable.Range(0, 9).SelectMany(tick => Page(tick, 1, 2)).ToArray();
        Check(tiny.All(line => StringInfo.ParseCombiningCharacters(line).Length <= 2) &&
            string.Concat(tiny) == "09:30 🚆GATE A GO", "Tiny board lost text");
        Check(JsonSerializer.Deserialize<BoardProgram>(JsonSerializer.Serialize(program)) == program, "Round trip failed");
        Console.WriteLine("Board program tests passed.");
    }
}
