using System.Text;

namespace Flapline.Windows;

public static class ProgramValidation
{
    // Validate before normalizing a draft. Only sources used by this board
    // should block saving, including implicit sources in playlist slots.
    public static string? ValidationError(this FlaplineSettings draft)
    {
        var mode = draft.DisplayMode.ToString().ToLowerInvariant();
        var program = draft.Program;
        if (program.ValidationError(mode) is { } error) return error;

        bool Uses(string name) => mode == name || (mode == "playlist" && program.Includes(name));
        bool UsesSource(MessageSource source) => draft.Source == source && Uses("messages");

        if ((Uses("weather") || UsesSource(MessageSource.Weather)) &&
            WeatherBoard.RequestUri(draft.Coordinates) == null)
            return "Enter latitude and longitude separated by a comma in Source.";
        if ((Uses("rss") || UsesSource(MessageSource.Rss)) && Headlines.RequestUri(program.RssUrl) == null)
            return "Enter a public HTTPS feed URL in Source.";
        if (UsesSource(MessageSource.File) && string.IsNullOrWhiteSpace(draft.MessageFile))
            return "Choose a local message file in Source.";
        if (draft.Theme == FlaplineTheme.Custom &&
            (!FlaplineSettings.IsColor(draft.Foreground) || !FlaplineSettings.IsColor(draft.Background)))
            return "Enter two custom colors in #RRGGBB format in Appearance.";
        if (Uses("world") && !BoardClock.ValidZones(draft.Zones))
            return "Enter 1 to 8 valid IANA time zones in Clock and date.";
        if (Encoding.UTF8.GetByteCount(draft.MessageText) > PortableLayout.MaxMessageBytes)
            return "Shorten messages to 64 KiB or less.";
        return null;
    }
}
