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

    // A late tick should show the current time immediately if a flip could
    // still be in progress when the next second arrives.
    public bool CanAnimate(DateTimeOffset now) =>
        settings.DisplayMode != FlaplineDisplayMode.Clock || NextSecond(now) - now > FlipDuration + FrameCadence;

    private static DateTimeOffset NextSecond(DateTimeOffset now) =>
        now.AddTicks(TimeSpan.TicksPerSecond - now.Ticks % TimeSpan.TicksPerSecond);

    public TimeSpan WaveDelay(int column, int jitterMilliseconds) =>
        settings.DisplayMode == FlaplineDisplayMode.Clock
            ? TimeSpan.Zero
            : TimeSpan.FromMilliseconds(column * 60 + jitterMilliseconds);

    public void Display(DateTimeOffset now, bool animating)
    {
        NextIdle = null;
        switch (settings.DisplayMode)
        {
            case FlaplineDisplayMode.Clock:
                NextContent = NextSecond(now);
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
                if (settings.IdleShuffleEnabled)
                {
                    ScheduleIdle(holdUntil);
                }
                break;
        }
    }

    public bool TakeIdleTick(DateTimeOffset now)
    {
        if (!(now >= NextIdle))
        {
            return false;
        }
        ScheduleIdle(now);
        return now + FlipDuration + FrameCadence < NextContent;
    }

    private void ScheduleIdle(DateTimeOffset now)
    {
        var next = now + IdleCadence;
        NextIdle = next + FlipDuration + FrameCadence < NextContent ? next : null;
    }
}
