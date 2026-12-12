using Flapline.Windows;
using System.Text;
using System.Text.Json;

internal static class RuntimeTests
{
    internal static void Run(Action<bool, string> check)
    {
        var now = new DateTimeOffset(2027, 1, 1, 0, 0, 9, TimeSpan.Zero);
        var local = WindowsSettings.Parse("""{"Default":{"Program":null}}""");
        var board = local.ForDisplay("test");
        check(board.Program.Speed == "mechanical" && board.Program.Units == "both" &&
            BoardRuntime.Resolve(board, 100, now).Delay == null &&
            BoardRuntime.Effects(board.Program, now, false) == (1d, 0, 0), "Default display changed.");
        board.DisplayMode = FlaplineDisplayMode.Playlist;
        board.Theme = FlaplineTheme.White;
        board.Source = MessageSource.File;
        board.Coordinates = "10, 15";
        board.Program.Playlist = "weather 10\nrss 5\nholiday 15\nmessages 5\nworld 5";
        board.Program.RssUrl = "https://example.com/private.xml";
        board.Program.EventName = "Private event";
        board.Program.Units = "fahrenheit";
        local.Overrides["test"] = board;
        var restored = WindowsSettings.Parse(JsonSerializer.Serialize(local));
        check(restored.ForDisplay("test").Program == board.Program && local.Default.Program.RssUrl == "",
            "Per-monitor program lost fields or changed another display.");
        var weather = BoardRuntime.Resolve(board, 0, now);
        var rss = BoardRuntime.Resolve(board, 52.5, now);
        var holiday = BoardRuntime.Resolve(board, 15, now);
        var manual = BoardRuntime.Resolve(board, 30, now);
        var world = BoardRuntime.Resolve(board, 39, now);
        check(weather.Active.DisplayMode == FlaplineDisplayMode.Messages && weather.Active.Source == MessageSource.Weather &&
            MessageSources.RefreshPeriod(weather.Active, false) == TimeSpan.FromMinutes(30) &&
            MessageSources.RefreshPeriod(weather.Active, true) == null, "Weather slot is missing or active in preview.");
        var period = TimeSpan.FromMinutes(15);
        check(rss.Active.Source == MessageSource.Rss && rss.Delay == TimeSpan.FromSeconds(2.5) &&
            MessageSources.RefreshPeriod(rss.Active, false) == period &&
            MessageSources.RefreshPeriod(rss.Active, true) == null, "RSS timing or privacy failed.");
        rss.Active.Program.RssUrl = "";
        check(MessageSources.RefreshPeriod(rss.Active, false) == null, "An unconfigured feed must stay offline.");
        check(manual.Active.Source == MessageSource.File && manual.Active.Theme == FlaplineTheme.White &&
            world.Active.DisplayMode == FlaplineDisplayMode.World && MessageSources.RefreshPeriod(world.Active, false) == null &&
            board.DisplayMode == FlaplineDisplayMode.Playlist, "Playlist did not restore the base source or theme.");
        check(holiday.Active.Theme == FlaplineTheme.Neon &&
            string.Concat(BoardRuntime.Targets(holiday.Active, now, 4, 24).Cast<string>()).Contains("HAPPY NEW YEAR"),
            "Holiday palette or calendar missing.");
        var calendar = new FlaplineSettings { DisplayMode = FlaplineDisplayMode.Holiday };
        var eve = now.AddSeconds(-10);
        var before = BoardRuntime.Resolve(calendar, 0, eve);
        var calendarSchedule = new BoardSchedule(before.Active);
        calendarSchedule.Display(eve, false);
        var midnight = eve.AddSeconds(1);
        check(before.Delay == null && calendarSchedule.NextWake == midnight &&
            before.Active.Theme == FlaplineTheme.Diner &&
            BoardRuntime.Resolve(calendar, 1, midnight).Active.Theme == FlaplineTheme.Neon,
            "Holiday colors must change at midnight without night or protection timers.");

        var cache = new SourceCache();
        check(cache.Reserve(MessageSource.Rss, TimeSpan.Zero, period) == TimeSpan.Zero &&
            cache.Reserve(MessageSource.Rss, TimeSpan.FromSeconds(5), period) == TimeSpan.FromSeconds(895),
            "Canceling a slot must not bypass feed limits.");
        cache.Store(MessageSource.Rss, ["Greeting"]);
        check(cache.Get(MessageSource.Rss)?.Single() == "Greeting" && cache.Get(MessageSource.Weather) == null &&
            cache.Reserve(MessageSource.Rss, period, period) == TimeSpan.Zero, "Cache timing or isolation failed.");

        cache.Store(MessageSource.Weather, ["CLEAR -10°C / 14°F"]);
        var raw = cache.Get(MessageSource.Weather);
        check(!MessageSources.Display(weather.Active, raw, now).Single().Contains("°C"), "Cached units ignored.");
        weather.Active.Program.Units = "celsius";
        check(MessageSources.Display(weather.Active, raw, now).Single().Contains("-10°C") &&
            !MessageSources.Display(weather.Active, raw, now).Single().Contains("°F"), "Wrong units after switching.");
        const string literal = "[1 09:00-17:00] Title";
        check(MessageSources.Display(rss.Active, [literal], now).Single() == literal &&
            MessageSources.Display(rss.Active, null, now).SequenceEqual(board.Messages),
            "Headlines should be literal and fall back to manual text when unavailable.");

        board.DisplayMode = FlaplineDisplayMode.Date;
        board.Program.NightEnabled = true;
        check(BoardRuntime.Resolve(board, 0, now).Delay == TimeSpan.FromSeconds(51) &&
            BoardRuntime.Effects(board.Program, now, false) == (0.45, 0, 0) &&
            BoardRuntime.Effects(board.Program, now.AddHours(7), false) == (1d, 0, 0),
            "Night dimming must work while date content sleeps.");
        board.Program.Protection = true;
        var phases = Enumerable.Range(0, 4).Select(i => BoardRuntime.Effects(board.Program, now.AddMinutes(i), false)).ToArray();
        check(phases.Distinct().Count() == 4 && phases.All(p => Math.Abs(p.X) + Math.Abs(p.Y) <= 1 &&
            p.Opacity is >= 0.4 and <= 0.45) && BoardRuntime.Effects(board.Program, now, true) == (0.45, 0, 0),
            "Protection exceeded limits or ignored reduced motion.");

        board.DisplayMode = FlaplineDisplayMode.Messages;
        var schedule = new BoardSchedule(board);
        var original = schedule.WaveDelay(8, 30);
        board.Program.Speed = "rapid";
        check(schedule.Duration < BoardSchedule.FlipDuration && schedule.WaveDelay(8, 30) < original,
            "Rapid must shorten both the wave and the flip.");
        schedule.SystemReducedMotion = true;
        check(!schedule.CanAnimate(now), "Rapid ignored the system setting.");
        schedule.SystemReducedMotion = false;
        board.Program.Speed = "instant";
        schedule.Display(now, false);
        check(!schedule.CanAnimate(now) && schedule.NextIdle == null, "Instant must never animate or drift.");
        foreach (var mode in new[] { FlaplineDisplayMode.Holiday, FlaplineDisplayMode.Departures, FlaplineDisplayMode.Countdown })
        {
            board.DisplayMode = mode;
            schedule.Display(now, true);
            check(schedule.NextWake == now.AddSeconds(1) && schedule.NextIdle == null,
                "Program content should follow wall-clock page boundaries.");
            check(BoardRuntime.Targets(board, now, 4, 15).Cast<string>().Any(cell => cell != " "), "Missing program content.");
        }
        foreach (var mode in new[] { FlaplineDisplayMode.Playlist, FlaplineDisplayMode.Departures, FlaplineDisplayMode.Countdown })
        {
            board.DisplayMode = mode;
            try
            {
                PortableLayout.Export(board);
                throw new InvalidOperationException("Exported local-only mode.");
            }
            catch (InvalidDataException) { }
        }
        board.DisplayMode = FlaplineDisplayMode.Holiday;
        var panels = new HashSet<string>();
        foreach (var theme in Enum.GetValues<FlaplineTheme>().Where(t => t >= FlaplineTheme.Railway))
        {
            board.Theme = theme;
            var colors = BoardRuntime.Colors(board);
            var data = PortableLayout.Export(board);
            var imported = PortableLayout.Import(data);
            check(panels.Add(colors.Panel) && FlaplineSettings.IsColor(colors.Character) &&
                imported.DisplayMode == board.DisplayMode && imported.Theme == theme &&
                !Encoding.UTF8.GetString(data).Contains("private", StringComparison.OrdinalIgnoreCase) &&
                imported.Program.RssUrl == "", "Palette or portable privacy regression.");
        }
    }
}
