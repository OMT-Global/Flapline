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
            var times = zones.Select(zone => Time(TimeZoneInfo.ConvertTime(now, zone))).ToArray();
            var width = columns - times.Max(t => t.Length) - 1;
            var narrow = width < 3;
            var capacity = Math.Max(1, (settings.TargetRows - 2) / (narrow ? 2 : 1));
            var pages = (zones.Length + capacity - 1) / capacity;
            var page = (int)(now.UtcTicks / (10 * TimeSpan.TicksPerSecond) % pages);
            return settings.Zones.Select((id, i) => (id, time: times[i]))
                .Skip(page * capacity).Take(capacity).SelectMany(city =>
                {
                    var label = city.id[(city.id.LastIndexOf('/') + 1)..].Replace('_', ' ');
                    if (narrow) return new[] { label[..Math.Min(label.Length, columns)], city.time };
                    return new[] { label[..Math.Min(label.Length, width)].PadRight(columns - city.time.Length - 1)
                        + " " + city.time };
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
