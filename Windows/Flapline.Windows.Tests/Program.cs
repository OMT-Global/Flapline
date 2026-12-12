using Flapline.Windows;

foreach (var character in FlaplineCore.Drum)
{
    var successor = FlaplineCore.IdleSuccessor(character);
    var sourceIndex = Array.IndexOf(FlaplineCore.Drum, character);
    var targetIndex = Array.IndexOf(FlaplineCore.Drum, successor);
    Assert(targetIndex == (sourceIndex + 1) % FlaplineCore.Drum.Length, "Idle drift skipped a drum position.");
}
Assert(FlaplineCore.IdleSuccessor("🚆") == " ", "Unicode idle drift must settle to blank in one direct transition.");

var targets = FlaplineCore.TextTargets(new[] { "HI" }, 5, 7);
Assert(targets[2, 2] == "H" && targets[2, 3] == "I", "Text should be centered inside the one-cell border.");
Assert(targets[0, 0] == " ", "Text layout must preserve the one-cell border.");

Assert(ScreenSaverCommand.Parse(new[] { "/s" }).Mode == ScreenSaverMode.FullScreen, "/s parsing failed.");
var preview = ScreenSaverCommand.Parse(new[] { "/p", "1234" });
Assert(preview.Mode == ScreenSaverMode.Preview && preview.PreviewHandle == 1234, "/p parsing failed.");
Assert(ScreenSaverCommand.Parse(Array.Empty<string>()).Mode == ScreenSaverMode.Configure, "Default mode must configure.");

static void Assert(bool condition, string message)
{
    if (!condition)
    {
        throw new InvalidOperationException(message);
    }
}

var settings = new FlaplineSettings { DisplayMode = FlaplineDisplayMode.Clock };
var schedule = new BoardSchedule(settings);
var midnight = new DateTimeOffset(new DateTime(2026, 4, 10, 0, 0, 0, DateTimeKind.Local));
var justBeforeMidnight = midnight.AddMilliseconds(-900);
schedule.Display(justBeforeMidnight, animating: true);
Assert(schedule.NextWake == midnight && schedule.NextIdle is null, "Clock must wake at the next wall second.");
Assert(schedule.CanAnimate(justBeforeMidnight), "An on-time clock update should flip.");
foreach (var column in new[] { 0, 16, 80, 300 })
{
    var completion = justBeforeMidnight + schedule.WaveDelay(column, 40) + BoardSchedule.FlipDuration;
    Assert(completion < midnight, $"Clock digit in column {column} would miss rollover.");
}
Assert(!schedule.CanAnimate(midnight.AddMilliseconds(-90)), "A late clock wake must snap.");
schedule.Display(midnight.AddSeconds(5.6), animating: false);
Assert(schedule.NextWake == midnight.AddSeconds(6), "Late wake should skip missed seconds.");

settings.DisplayMode = FlaplineDisplayMode.Date;
schedule.Display(justBeforeMidnight, animating: false);
Assert(schedule.NextWake == midnight && schedule.NextIdle is null, "Date must stay readable until midnight.");
schedule.Display(midnight, animating: true);
Assert(schedule.NextWake == new DateTimeOffset(midnight.Date.AddDays(1)) && schedule.NextIdle is null,
    "Midnight update must leave idle shuffle disabled.");

foreach (var mode in new[] { FlaplineDisplayMode.Messages, FlaplineDisplayMode.Random })
{
    settings.DisplayMode = mode;
    settings.MessageHoldSeconds = 4;
    settings.InterWaveDelaySeconds = 2;
    settings.IdleShuffleEnabled = true;
    schedule.Display(midnight, animating: true);
    Assert(schedule.NextWake is null, "The scheduler must sleep until the wave settles.");
    var settled = midnight.AddSeconds(7);
    schedule.Display(settled, animating: false);
    Assert(schedule.NextIdle > settled.AddSeconds(4) && schedule.NextWake == schedule.NextIdle,
        "Shuffle must start after hold and before the next wave.");
    Assert(schedule.NextContent == settled.AddSeconds(6), "Wave duration must not consume hold time.");
    Assert(!schedule.TakeIdleTick(settled.AddSeconds(2)), "Hold must reject an early shuffle.");
    Assert(schedule.TakeIdleTick(settled.AddSeconds(4.5)), "Expected an idle flip after hold.");
    Assert(!schedule.TakeIdleTick(settled.AddSeconds(5.9)), "Late idle tick would overlap the wave.");
    Assert(schedule.NextWake == schedule.NextContent, "Avoid overlapping the last idle flip and the next wave.");
    settings.MessageHoldSeconds = 0;
    schedule.Display(settled, animating: false);
    Assert(schedule.NextIdle == settled.AddMilliseconds(500), "Zero hold should allow the first idle tick.");
    settings.IdleShuffleEnabled = false;
    schedule.Display(settled, animating: false);
    Assert(schedule.NextIdle is null && schedule.NextWake == settled.AddSeconds(2), "Disabling shuffle must preserve wave timing.");
}

var pager = new MessagePager();
string[] messages = ["ABCDEFGHIJK", "NEXT"];
static string Read(string[,] board) => string.Concat(board.Cast<string>().Where(cell => cell != " "));
Assert(Read(pager.Targets(messages, 4, 7, false)) == "ABCDEFGHIJ", "First page did not fill content area.");
Assert(Read(pager.Targets(messages, 4, 7, true)) == "K", "Final partial page was dropped.");
Assert(Read(pager.Targets(messages, 4, 7, true)) == "NEXT", "Message failed to advance after final page.");
Assert(Read(pager.Targets(messages, 4, 7, true)) == "ABCDEFGHIJ", "Message list failed to wrap.");

pager = new MessagePager();
messages = ["A👨‍👩‍👦e\u0301🚆BC"];
Assert(Read(pager.Targets(messages, 1, 2, false)) == "A👨‍👩‍👦", "A family emoji should occupy one flap.");
Assert(Read(pager.Targets(messages, 1, 2, true)) == "E\u0301🚆", "A combining mark was split from its base.");
Assert(Read(pager.Targets(messages, 1, 3, false)) == "E\u0301🚆B", "Resize must preserve the page's first character.");
Assert(Read(pager.Targets(messages, 1, 3, true)) == "C", "Resize skipped or repeated characters.");
Assert(Read(pager.Targets(messages, 1, 3, true)) == "A👨‍👩‍👦E\u0301", "Single message failed to loop.");
Assert(Read(pager.Targets(messages, 1, 3, true)) == "🚆BC", "Full final page did not render.");
Assert(Read(pager.Targets(messages, 1, 3, true)) == "A👨‍👩‍👦E\u0301", "Exact page multiple added a blank page.");
LayoutTests.Run(Assert);
WeatherTests.Run();
SourceTests.Run(Assert);
ProgramContentTests.Run();
FeedTests.Run();
ProgramValidationTests.Run();
RuntimeTests.Run(Assert);
Console.WriteLine("Flapline core tests passed.");
