using System;
using System.Globalization;
using System.Linq;

namespace Flapline.Windows;

public sealed class BoardClock(FlaplineSettings settings)
{
    private readonly TimeZoneInfo[] zones = settings.DisplayMode == FlaplineDisplayMode.World
        ? settings.Zones.Select(TimeZoneInfo.FindSystemTimeZoneById).ToArray()
        : [];

    public static bool ValidZones(string[]? identifiers) =>
        identifiers is { Length: >= 1 and <= 8 } &&
        identifiers.All(id => !string.IsNullOrWhiteSpace(id) && id.Length <= 128 &&
            (id == "UTC" || TimeZoneInfo.TryConvertIanaIdToWindowsId(id, out _)) &&
            TimeZoneInfo.TryFindSystemTimeZoneById(id, out _));

    public string Time(DateTimeOffset now)
    {
        var hour = settings.Use24Hour ? "H" : "h";
        var format = (settings.LeadingZero ? hour + hour : hour) + ":mm"
            + (settings.ShowSeconds ? ":ss" : "")
            + (settings.Use24Hour ? "" : " tt");
        return now.ToString(format, CultureInfo.InvariantCulture);
    }

    public string[] Lines(DateTimeOffset now, int columns)
    {
        if (settings.DisplayMode == FlaplineDisplayMode.World)
        {
            return zones.Select((zone, index) =>
            {
                var identifier = settings.Zones[index];
                var label = identifier[(identifier.LastIndexOf('/') + 1)..].Replace('_', ' ');
                var time = Time(TimeZoneInfo.ConvertTime(now, zone));
                var width = Math.Max(1, columns - time.Length - 1);
                return label[..Math.Min(label.Length, width)].PadRight(width) + " " + time;
            }).ToArray();
        }
        if (settings.DisplayMode == FlaplineDisplayMode.Clock) return [Time(now)];

        var weekday = now.ToString("dddd", CultureInfo.CurrentCulture);
        var date = now.ToString("d", CultureInfo.CurrentCulture);
        string[] lines = settings.DateStyle switch
        {
            DateDisplay.Date => [date],
            DateDisplay.Weekday => [weekday],
            _ => [weekday, date]
        };
        return settings.DisplayMode == FlaplineDisplayMode.Combined ? [Time(now), .. lines] : lines;
    }
}
