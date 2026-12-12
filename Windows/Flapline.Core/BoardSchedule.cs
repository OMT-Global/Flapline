using System;

namespace Flapline.Windows;

// The dispatcher sleeps through a message wave. Its last frame starts the
// hold. Wall-clock displays instead keep their deadlines while animating.
public sealed class BoardSchedule(FlaplineSettings settings)
{
    public static readonly TimeSpan FlipDuration = TimeSpan.FromMilliseconds(160);
    public static readonly TimeSpan FrameCadence = TimeSpan.FromMilliseconds(33);
    private static readonly TimeSpan IdleCadence = TimeSpan.FromMilliseconds(500);

    public DateTimeOffset? NextContent { get; private set; }
    public DateTimeOffset? NextIdle { get; private set; }
    public DateTimeOffset? NextWake => NextIdle < NextContent ? NextIdle : NextContent;

    public bool SystemReducedMotion { get; set; }
    public bool ReducedMotion => settings.ReducedMotion || SystemReducedMotion || settings.Program.Speed == "instant";
    public TimeSpan Duration => settings.Program.Speed == "rapid" ? FlipDuration / 2 : FlipDuration;
    private bool ClockMode => settings.DisplayMode is FlaplineDisplayMode.Clock
        or FlaplineDisplayMode.Combined or FlaplineDisplayMode.World
        or FlaplineDisplayMode.Departures or FlaplineDisplayMode.Countdown or FlaplineDisplayMode.Holiday;

    // A late tick should show the current time immediately if a flip could
    // still be in progress when the next second arrives.
    public bool CanAnimate(DateTimeOffset now) =>
        !ReducedMotion && (!ClockMode || NextTick(now) - now > Duration + FrameCadence);

    private DateTimeOffset NextTick(DateTimeOffset now)
    {
        // Overflow cities rotate every ten seconds, even with seconds hidden.
        var period = settings.DisplayMode is FlaplineDisplayMode.Countdown or FlaplineDisplayMode.Departures
            or FlaplineDisplayMode.Holiday ? 10 * TimeSpan.TicksPerSecond
            : settings.ShowSeconds ? TimeSpan.TicksPerSecond
            : settings.DisplayMode == FlaplineDisplayMode.World ? 10 * TimeSpan.TicksPerSecond
            : TimeSpan.TicksPerMinute;
        return now.AddTicks(period - now.Ticks % period);
    }

    public TimeSpan WaveDelay(int column, int jitterMilliseconds) =>
        ClockMode
            ? TimeSpan.Zero
            : TimeSpan.FromMilliseconds((column * 60 + jitterMilliseconds) * (settings.Program.Speed == "rapid" ? 0.5 : 1));

    public void Display(DateTimeOffset now, bool animating)
    {
        NextIdle = null;
        switch (settings.DisplayMode)
        {
            case FlaplineDisplayMode.Clock:
            case FlaplineDisplayMode.Combined:
            case FlaplineDisplayMode.World:
            case FlaplineDisplayMode.Departures:
            case FlaplineDisplayMode.Countdown:
            case FlaplineDisplayMode.Holiday:
                NextContent = NextTick(now);
                break;
            case FlaplineDisplayMode.Date:
                // Resolve the local offset at midnight, which may differ after a DST change.
                NextContent = now.Date.AddDays(1);
                break;
            default:
                if (animating)
                {
                    NextContent = null;
                    return;
                }
                var holdUntil = now.AddSeconds(settings.MessageHoldSeconds);
                NextContent = holdUntil.AddSeconds(settings.InterWaveDelaySeconds);
                if (settings.IdleShuffleEnabled && !ReducedMotion)
                {
                    ScheduleIdle(holdUntil);
                }
                break;
        }
    }

    public bool TakeIdleTick(DateTimeOffset now)
    {
        if (ReducedMotion || !(now >= NextIdle))
        {
            return false;
        }
        ScheduleIdle(now);
        return now + Duration + FrameCadence < NextContent;
    }

    private void ScheduleIdle(DateTimeOffset now)
    {
        var next = now + IdleCadence;
        NextIdle = next + Duration + FrameCadence < NextContent ? next : null;
    }
}
