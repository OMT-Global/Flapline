using System.Text;
using System.Text.Json;
using Flapline.Windows;

internal static class LayoutTests
{
    internal static void Run(Action<bool, string> check)
    {
        var settings = new FlaplineSettings { DisplayMode = FlaplineDisplayMode.Combined };
        var midnight = new DateTimeOffset(2026, 1, 1, 0, 5, 6, TimeSpan.Zero);
        var clock = new BoardClock(settings);
        check(clock.Time(midnight) == "00:05:06", "Keep the original clock format by default.");
        settings.Use24Hour = false;
        settings.ShowSeconds = false;
        settings.LeadingZero = false;
        check(clock.Time(midnight) == "12:05 AM" && clock.Time(midnight.AddHours(12)) == "12:05 PM",
            "Midnight and noon require different meridiems.");
        check(clock.Time(midnight.AddHours(13)) == "1:05 PM", "Unpadded 12-hour time failed.");
        var lines = clock.Lines(midnight, 24);
        check(lines.Length == 3 && lines[0] == "12:05 AM" && lines[1] == midnight.ToString("dddd") &&
            lines[2] == midnight.ToString("d"), "Combined clock should include the local weekday and date.");
        settings.DateStyle = DateDisplay.Weekday;
        check(clock.Lines(midnight, 24).Length == 2, "A weekday-only calendar needs one row.");
        var schedule = new BoardSchedule(settings);
        schedule.Display(midnight, false);
        check(schedule.NextWake == midnight.AddSeconds(54) && schedule.NextIdle == null,
            "An hours-and-minutes clock should sleep until the next minute.");
        settings.DisplayMode = FlaplineDisplayMode.World;
        settings.Zones = ["America/New_York", "Asia/Tokyo"];
        settings.Use24Hour = true;
        settings.LeadingZero = true;
        clock = new BoardClock(settings);
        var dst = new DateTimeOffset(2026, 3, 8, 6, 59, 0, TimeSpan.Zero);
        var before = clock.Lines(dst, 18);
        var after = clock.Lines(dst.AddMinutes(1), 18);
        check(before[0] == "New York     01:59" && after[0].EndsWith("03:00") && after[1].EndsWith("16:00"),
            "World time must account for daylight saving independently for each zone.");
        check(!BoardClock.ValidZones([""]) && !BoardClock.ValidZones(["Bogus/Zone"]) &&
            !BoardClock.ValidZones(new string[9]) && BoardClock.ValidZones(["UTC"]), "Invalid zone handling failed.");
        schedule.Display(midnight, true);
        check(schedule.NextWake == midnight.AddSeconds(4) && schedule.WaveDelay(44, 12) == TimeSpan.Zero,
            "World clock should not stagger or idle.");
        settings.TargetRows = 4;
        settings.Zones = ["UTC", "Europe/London", "Asia/Tokyo"];
        clock = new BoardClock(settings);
        var cities = clock.Lines(dst, 18).Concat(clock.Lines(dst.AddSeconds(10), 18)).ToArray();
        check(cities.Length == 3 && cities.Any(c => c.StartsWith("Tokyo")),
            "All cities should be reachable on a two-line board.");
        var narrow = clock.Lines(dst, 8);
        check(narrow.Length == 2 && narrow[1].Contains(':') &&
            narrow[0] != clock.Lines(dst.AddSeconds(10), 8)[0], "Separate narrow labels and rotate overflow.");
        settings.DisplayMode = FlaplineDisplayMode.Messages;
        foreach (var system in new[] { true, false })
        {
            schedule.SystemReducedMotion = system;
            settings.ReducedMotion = !system;
            schedule.Display(midnight, false);
            check(!schedule.CanAnimate(midnight) && schedule.NextIdle == null &&
                schedule.NextWake == midnight.AddSeconds(12), "Reduced motion must maintain message updates.");
        }

        var local = WindowsSettings.Parse("""{"DisplayMode":3,"Theme":1,"TargetRows":6}""");
        check(local.Default.DisplayMode == FlaplineDisplayMode.Date && local.Default.DateStyle == DateDisplay.Date &&
            local.Default.Theme == FlaplineTheme.Terminal, "Legacy enum values or calendar settings changed.");
        var draft = local.ForDisplay("display1");
        draft.Zones[0] = "UTC";
        draft.TargetRows = 11;
        check(local.Default.TargetRows == 6 && local.Default.Zones[0] != "UTC", "Editing a draft mutated defaults.");
        local.Overrides["display1"] = draft;
        var reloaded = WindowsSettings.Parse(JsonSerializer.Serialize(local));
        check(reloaded.ForDisplay("display1").TargetRows == 11 && reloaded.ForDisplay("another").TargetRows == 6,
            "Reconnect must retain a saved layout, and new displays should inherit the default.");
        reloaded.Overrides.Clear();
        check(reloaded.ForDisplay("display1").TargetRows == 6, "Reset did not restore the default.");

        const string fixture = """
            {"version":1,"mode":"clock","messages":"HELLO","rows":9,"theme":"classic","holdSeconds":4,
            "intervalSeconds":8,"idleShuffle":true,"use24Hour":true,"showSeconds":true,"leadingZero":true,"reducedMotion":false}
            """;
        var fromMac = PortableLayout.Import(Encoding.UTF8.GetBytes(fixture));
        check(fromMac.DisplayMode == FlaplineDisplayMode.Clock && fromMac.MessageText == "HELLO",
            "The shared version 1 layout did not import.");
        var blank = PortableLayout.Import(Encoding.UTF8.GetBytes(fixture.Replace("HELLO", "")));
        check(blank.MessageText == "Flapline", "Blank messages should import with a readable fallback.");
        blank.MessageHoldSeconds = 4.1;
        blank.InterWaveDelaySeconds = 8.9;
        var whole = PortableLayout.Import(PortableLayout.Export(blank));
        check(whole.MessageHoldSeconds == 4 && whole.InterWaveDelaySeconds == 9, "Export whole seconds.");
        foreach (var invalid in new[] {
            fixture.Replace("\"holdSeconds\":4", "\"holdSeconds\":4.5"),
            fixture.Replace("\"version\":1", "\"version\":2"),
            fixture.Replace("\"rows\":9", "\"rows\":3"),
            fixture.Replace("\"intervalSeconds\":8", "\"intervalSeconds\":61"),
            fixture.Replace("\"leadingZero\":true,", ""),
            fixture.Replace("\"clock\"", "\"2\""),
            fixture.Replace("\"classic\"", "\"custom\""),
            fixture.Replace("\"clock\"", "\"world\""),
            fixture.Replace("HELLO", new string('x', PortableLayout.MaxMessageBytes + 1)),
            fixture.Replace("\"showSeconds\":true", "\"showSeconds\":0")
        })
        {
            try
            {
                PortableLayout.Import(Encoding.UTF8.GetBytes(invalid));
                throw new InvalidOperationException("Invalid layout accepted.");
            }
            catch (Exception ex) when (ex is JsonException or InvalidDataException) { }
        }
        settings.DisplayMode = FlaplineDisplayMode.World;
        settings.Theme = FlaplineTheme.Custom;
        settings.Foreground = "#aB01f0";
        settings.Background = "#123456";
        settings.MessageText = "🚆\nCafé";
        local.Overrides["display3"] = settings;
        var exported = PortableLayout.Export(local.ForDisplay("display3"));
        var snapshot = PortableLayout.Import(exported);
        check(!Encoding.UTF8.GetString(exported).Contains("display3") && snapshot.MessageText == settings.MessageText &&
            snapshot.Zones.SequenceEqual(settings.Zones) && snapshot.Foreground == settings.Foreground &&
            snapshot.Background == settings.Background, "Portable export lost a field or included device data.");
        check(!FlaplineSettings.IsColor("#1234567") && !FlaplineSettings.IsColor("#12xyz0"),
            "Invalid colors must be rejected before WPF rendering.");
    }
}
