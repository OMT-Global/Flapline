using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;

namespace Flapline.Windows;

/// <summary>Local per-display options. Playlist slots are timed from the start of playback.</summary>
public sealed record BoardProgram
{
    public string Playlist { get; set; } = "clock 30\nmessages 15\nrandom 10";
    public string EventName { get; set; } = "New Year";
    public string EventTime { get; set; } = $"{DateTime.Now.Year + 1:D4}-01-01 00:00";
    public string Departures { get; set; } = "08:30|Lisbon|A2|BOARDING\n09:15|Tokyo|B7|ON TIME\n10:40|Lima|C3|DELAYED";
    public bool NightEnabled { get; set; }
    public string NightStart { get; set; } = "22:00";
    public string NightEnd { get; set; } = "07:00";
    public bool Protection { get; set; }
    public string Speed { get; set; } = "mechanical";
    public string RssUrl { get; set; } = "";
    public string Units { get; set; } = "both";

    private static readonly HashSet<string> Modes = new(StringComparer.Ordinal)
    {
        "random", "messages", "clock", "date", "combined", "world",
        "countdown", "departures", "holiday", "weather", "rss"
    };

    private static string[] Entries(string source) =>
        source.ReplaceLineEndings("\n").Split('\n', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries);

    private List<(string Mode, int Duration)> Slots()
    {
        if (Playlist is null || Encoding.UTF8.GetByteCount(Playlist) > 4096) return [];
        var result = new List<(string, int)>();
        foreach (var line in Entries(Playlist))
        {
            var fields = line.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
            if (result.Count == 64 || fields.Length != 2 || !Modes.Contains(fields[0]) ||
                !fields[1].All(char.IsAsciiDigit) ||
                !int.TryParse(fields[1], NumberStyles.None, CultureInfo.InvariantCulture, out var duration) ||
                duration is < 5 or > 3600)
                return [];
            result.Add((fields[0], duration));
        }
        return result;
    }

    public bool Includes(string mode) => Slots().Any(item => item.Mode.Equals(mode, StringComparison.OrdinalIgnoreCase));

    public (string Mode, double Remaining) Slot(double elapsed)
    {
        var slots = Slots();
        var period = slots.Sum(item => item.Duration);
        if (period == 0) return ("clock", 30);
        var offset = double.IsFinite(elapsed) ? Math.Max(0, elapsed) % period : 0;
        foreach (var item in slots)
        {
            if (offset < item.Duration) return (item.Mode, item.Duration - offset);
            offset -= item.Duration;
        }
        return ("clock", 30);
    }

    private static int? Minute(string stamp) =>
        stamp is { Length: 5 } && TimeOnly.TryParseExact(stamp, "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out var time) &&
        time.ToString("HH:mm", CultureInfo.InvariantCulture) == stamp
            ? time.Hour * 60 + time.Minute : null;

    public bool IsNight(DateTimeOffset date)
    {
        if (!NightEnabled || Minute(NightStart) is not int start ||
            Minute(NightEnd) is not int end || start == end) return false;
        var now = date.Hour * 60 + date.Minute;
        return start < end ? now >= start && now < end : now >= start || now < end;
    }

    private DateTimeOffset? Target()
    {
        if (EventTime is not { Length: 16 } || Minute(EventTime[11..]) is null ||
            !DateTime.TryParseExact(EventTime, "yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture,
            DateTimeStyles.None, out var time) || TimeZoneInfo.Local.IsInvalidTime(time)) return null;
        try { return new DateTimeOffset(time); }
        catch (ArgumentOutOfRangeException) { return null; }
    }

    private List<string[]> Records()
    {
        if (Departures is null || Encoding.UTF8.GetByteCount(Departures) > 65536) return [];
        var result = new List<string[]>();
        foreach (var line in Entries(Departures))
        {
            var fields = line.Split('|', StringSplitOptions.TrimEntries);
            if (result.Count == 100 || fields.Length != 4 || Minute(fields[0]) is null || fields.Any(string.IsNullOrEmpty))
                return [];
            result.Add(fields);
        }
        return result;
    }

    public string? ValidationError(string mode)
    {
        var selected = mode.ToLowerInvariant();
        if (NightEnabled && (Minute(NightStart) is null || Minute(NightEnd) is null || NightStart == NightEnd))
            return "Choose two different night times in HH:mm format.";
        if (selected == "playlist" && Slots().Count == 0)
            return "Use 1–64 playlist lines with a mode and 5–3600 seconds, e.g. clock 30.";
        if ((selected == "countdown" || selected == "playlist" && Includes("countdown")) &&
            (string.IsNullOrWhiteSpace(EventName) || Target() is null))
            return "Enter an event name and local time in yyyy-MM-dd HH:mm format.";
        if ((selected == "departures" || selected == "playlist" && Includes("departures")) && Records().Count == 0)
            return "Use 1–100 departures in HH:mm|Destination|Gate|Status format.";
        return null;
    }

    private static (string Message, string Theme) Holiday(DateTimeOffset date) => (date.Month, date.Day) switch
    {
        (1, 1) => ("HAPPY NEW YEAR", "neon"),
        (2, 14) => ("HAPPY VALENTINE'S DAY", "cyberpunk"),
        (10, 31) => ("HAPPY HALLOWEEN", "airport"),
        (12, 24) or (12, 25) => ("HAPPY HOLIDAYS", "railway"),
        (12, 31) => ("NEW YEAR'S EVE", "diner"),
        _ => ("HAVE A GREAT DAY", "classic")
    };

    public string HolidayTheme(DateTimeOffset date) => Holiday(date).Theme;

    public string[] Lines(string mode, DateTimeOffset date, int rows, int columns)
    {
        if (rows < 1 || columns < 1) return [];
        string[] lines;
        switch (mode.ToLowerInvariant())
        {
            case "countdown":
                if (Target() is not DateTimeOffset target) return ["SET EVENT TIME"];
                var minutes = Math.Max(0L, (long)Math.Ceiling((target - date).TotalMinutes));
                var remaining = minutes == 0 ? "ARRIVED" : $"{minutes / 1440}D {minutes / 60 % 24}H {minutes % 60}M";
                lines = [EventName ?? "", remaining];
                break;
            case "holiday":
                lines = [Holiday(date).Message];
                break;
            case "departures":
                var data = Records();
                if (data.Count == 0) return ["SET DEPARTURES"];
                string[] labels = ["TIME", "DEST", "GATE", "STATUS"];
                static int Length(string value) => StringInfo.ParseCombiningCharacters(value).Length;
                var widths = labels.Select((label, i) => Math.Max(label.Length, data.Max(row => Length(row[i])))).ToArray();
                if (widths.Sum() + 3 <= columns)
                {
                    string Row(string[] fields) => string.Join(" ",
                        fields.Select((value, i) => value + new string(' ', widths[i] - Length(value))));
                    string[] heading = rows > 1 ? [Row(labels)] : [];
                    return [.. heading, .. Page(data.Select(Row).ToArray(), rows - heading.Length, date)];
                }
                lines = data.SelectMany(row => new[] { $"{row[0]} {row[1]}", $"GATE {row[2]} {row[3]}" }).ToArray();
                break;
            default: return [];
        }
        // Narrow screens keep complete graphemes and page all overflow instead of clipping.
        var wrapped = new List<string>();
        foreach (var line in lines)
        {
            var indices = StringInfo.ParseCombiningCharacters(line);
            for (var start = 0; start < indices.Length; start += columns)
            {
                var end = columns >= indices.Length - start ? line.Length : indices[start + columns];
                wrapped.Add(line[indices[start]..end]);
            }
        }
        return Page(wrapped.ToArray(), rows, date);
    }

    private static string[] Page(string[] lines, int rows, DateTimeOffset date)
    {
        if (lines.Length <= rows) return lines;
        var count = (lines.Length - 1) / rows + 1;
        var tick = (long)Math.Floor(date.ToUnixTimeSeconds() / 10d);
        var start = (int)((tick % count + count) % count) * rows;
        return lines.Skip(start).Take(rows).ToArray();
    }
}
