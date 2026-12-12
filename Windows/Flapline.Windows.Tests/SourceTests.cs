using Flapline.Windows;
using System.Text;
using System.Text.Json;

internal static class SourceTests
{
    internal static void Run(Action<bool, string> check)
    {
        var monday = new DateTimeOffset(2026, 1, 5, 9, 0, 0, TimeSpan.FromHours(-6));
        string[] lines = ["Always", "[12345 09:00-17:00] Work", "[1 22:00-02:00] Late", "[7 23:00-03:00] Weekend"];
        check(MessageSources.Active(lines, monday).SequenceEqual(["Always", "Work"]), "Start should be inclusive.");
        check(MessageSources.Active(lines, monday.AddHours(8)).SequenceEqual(["Always"]), "End should be exclusive.");
        check(MessageSources.Active(lines, monday.AddHours(16)).SequenceEqual(["Always", "Late"]), "Missed Monday overnight.");
        check(MessageSources.Active(lines, monday.AddHours(-8)).SequenceEqual(["Always", "Weekend"]), "Missed Sunday overnight.");
        check(MessageSources.Active(lines, monday.AddHours(17)).SequenceEqual(["Always"]), "Overnight end leaked.");
        check(MessageSources.Active(lines[1..], monday.AddDays(5)).Single() == "Flapline", "Expected empty schedule fallback.");
        const string malformed = "[1 09:00-27:00] Keep me";
        check(MessageSources.Active([malformed], monday).Single() == malformed, "Malformed time must stay literal.");

        static byte[] Utf8(string value) => Encoding.UTF8.GetBytes(value);
        foreach (var json in new[] { """["🚆","Café"]""", """{"messages":["🚆","Café"]}""" })
            check(MessageSources.ParseFile(Utf8(json), true)!.SequenceEqual(["🚆", "Café"]), "JSON message loss.");
        check(MessageSources.ParseFile(Utf8("\uFEFF🚆\r\n\nCafé\r"), false)!.SequenceEqual(["🚆", "Café"]),
            "Handle UTF-8 BOM and mixed line separators.");
        foreach (var json in new[] { "{}", "[]", "[null]", "[1]", "broken" })
            check(MessageSources.ParseFile(Utf8(json), true) == null, "Malformed JSON accepted.");
        check(MessageSources.ParseFile([0xff, 0xfe], false) == null &&
            MessageSources.ParseFile(new byte[MessageSources.MaxFileBytes + 1], false) == null,
            "Invalid encoding or oversized local data accepted.");
        check(MessageSources.ReadFile("no-file.txt") == null, "Missing file should select manual fallback.");

        var layout = new FlaplineSettings();
        check(MessageSources.RefreshPeriod(layout, false) == null && !FlipClick.Enabled(layout, false),
            "Default boards must stay offline and silent.");
        layout.Source = MessageSource.Weather;
        layout.Coordinates = "50.01, 0.25";
        layout.MessageFile = "private-example.txt";
        layout.SoundEnabled = true;
        check(MessageSources.RefreshPeriod(layout, true) == null && !FlipClick.Enabled(layout, true),
            "Preview should not fetch weather or play sound.");
        check(MessageSources.RefreshPeriod(layout, false) == TimeSpan.FromMinutes(30), "Wrong weather interval.");
        layout.DisplayMode = FlaplineDisplayMode.Date;
        check(MessageSources.RefreshPeriod(layout, false) == null, "Weather leaked into date mode.");
        layout.DisplayMode = FlaplineDisplayMode.Messages;
        layout.Source = MessageSource.File;
        check(MessageSources.RefreshPeriod(layout, false) == TimeSpan.FromMinutes(1), "Wrong file interval.");
        var stored = WindowsSettings.Parse(JsonSerializer.Serialize(new WindowsSettings { Default = layout })).Default;
        check(stored.Source == MessageSource.File && stored.MessageFile == layout.MessageFile &&
            stored.Coordinates == layout.Coordinates && stored.SoundEnabled, "Local options did not persist.");
        var exported = PortableLayout.Export(layout);
        var text = Encoding.UTF8.GetString(exported);
        var imported = PortableLayout.Import(exported);
        check(!text.Contains("private-example") && !text.Contains("50.01") && !imported.SoundEnabled &&
            imported.Source == MessageSource.Manual, "Export leaked local source or audio settings.");

        var click = new FlipClick();
        check(click.TryPlay(1500) && !click.TryPlay(1501) && click.TryPlay(1850), "Click throttling failed.");
        check(FlipClick.Wave(0).Skip(44).All(b => b == 0) && FlipClick.Wave(100).Skip(44).Any(b => b != 0),
            "Volume should scale the generated PCM.");
    }
}
