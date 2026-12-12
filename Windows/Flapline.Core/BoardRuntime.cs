using System;
using System.Collections.Generic;

namespace Flapline.Windows;

// Resolve from the saved settings each time. An RSS, weather or holiday slot
// must never overwrite the user's normal source or colors.
public static class BoardRuntime
{
    public static (FlaplineSettings Active, TimeSpan? Delay) Resolve(
        FlaplineSettings saved, double elapsed, DateTimeOffset now)
    {
        var active = saved.Copy();
        var program = active.Program;
        TimeSpan? delay = null;
        if (saved.DisplayMode == FlaplineDisplayMode.Playlist)
        {
            var (mode, remaining) = program.Slot(elapsed);
            delay = TimeSpan.FromSeconds(remaining);
            active.DisplayMode = mode switch
            {
                "weather" or "rss" => FlaplineDisplayMode.Messages,
                _ => Enum.Parse<FlaplineDisplayMode>(mode, ignoreCase: true)
            };
            if (mode == "weather") active.Source = MessageSource.Weather;
            if (mode == "rss") active.Source = MessageSource.Rss;
        }
        if (active.DisplayMode == FlaplineDisplayMode.Holiday)
            active.Theme = Enum.Parse<FlaplineTheme>(program.HolidayTheme(now), ignoreCase: true);

        if (program.NightEnabled || program.Protection)
        {
            var next = TimeSpan.FromTicks(TimeSpan.TicksPerMinute - now.Ticks % TimeSpan.TicksPerMinute);
            if (delay is null || next < delay) delay = next;
        }
        return (active, delay);
    }

    public static (double Opacity, int X, int Y) Effects(BoardProgram program, DateTimeOffset now, bool reduced)
    {
        var opacity = program.IsNight(now) ? 0.45 : 1;
        if (!program.Protection || reduced) return (opacity, 0, 0);
        var phase = now.UtcTicks / TimeSpan.TicksPerMinute % 4;
        return phase switch
        {
            0 => (opacity, -1, 0),
            1 => (opacity * 0.95, 0, -1),
            2 => (opacity * 0.90, 1, 0),
            _ => (opacity * 0.95, 0, 1)
        };
    }

    public static string[,] Targets(FlaplineSettings active, DateTimeOffset now, int rows, int columns)
    {
        var area = FlaplineCore.ContentArea(rows, columns);
        var mode = active.DisplayMode.ToString().ToLowerInvariant();
        return FlaplineCore.TextTargets(active.Program.Lines(mode, now, area.Rows, area.Columns), rows, columns);
    }

    public static (string Screen, string Panel, string Character, string Divider) Colors(FlaplineSettings settings) =>
        settings.Theme switch
        {
            FlaplineTheme.Custom => ("#080808", settings.Background, settings.Foreground, "#000000"),
            FlaplineTheme.Terminal => ("#030706", "#050D0A", "#59FF94", "#000504"),
            FlaplineTheme.Monochrome => ("#090909", "#141416", "#F0F0E6", "#040405"),
            FlaplineTheme.Railway => ("#09140F", "#243B31", "#FFE6A1", "#0A1710"),
            FlaplineTheme.Airport => ("#050B11", "#121A24", "#FFC244", "#050911"),
            FlaplineTheme.Diner => ("#230B10", "#B22D3B", "#FFEFE4", "#4B121B"),
            FlaplineTheme.White => ("#BFC4CA", "#E8EBF0", "#151C26", "#92979D"),
            FlaplineTheme.Neon => ("#000711", "#04203A", "#54DFFF", "#000918"),
            FlaplineTheme.Cyberpunk => ("#0D051A", "#25143F", "#FF69D2", "#10061C"),
            _ => ("#0D0B08", "#191713", "#F6B73C", "#050403")
        };
}

// One instance per board. Reserve the interval before I/O, including requests
// cancelled by a short playlist slot. Use monotonic time across source changes.
public sealed class SourceCache
{
    private readonly Dictionary<MessageSource, TimeSpan> deadlines = new();
    private readonly Dictionary<MessageSource, string[]?> messages = new();

    public string[]? Get(MessageSource source) => messages.GetValueOrDefault(source);
    public void Store(MessageSource source, string[]? value) => messages[source] = value;

    public TimeSpan Reserve(MessageSource source, TimeSpan now, TimeSpan period)
    {
        if (deadlines.TryGetValue(source, out var deadline) && now < deadline) return deadline - now;
        deadlines[source] = now + period;
        return TimeSpan.Zero;
    }
}
