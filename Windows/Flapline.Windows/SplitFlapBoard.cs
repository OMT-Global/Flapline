using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Media;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media;
using System.Windows.Threading;

namespace Flapline.Windows;

internal sealed class SplitFlapBoard : FrameworkElement
{
    private const double Gap = 2;

    private readonly FlaplineSettings saved;
    private FlaplineSettings settings;
    private readonly Stopwatch elapsed = new();
    private readonly DispatcherTimer programTimer = new(DispatcherPriority.Background);
    private readonly SourceCache cache = new();
    private bool requested;
    private readonly Random random = new();
    private readonly DispatcherTimer scheduler;
    private readonly DispatcherTimer animationTimer;
    private readonly Dictionary<TextCacheKey, FormattedText> textCache = new();
    private Palette palette;
    private readonly VisualCollection visuals;
    private CellState[,] cells = new CellState[0, 0];
    private DrawingVisual[,] cellVisuals = new DrawingVisual[0, 0];
    private BoardSchedule schedule;
    private BoardClock clock;
    private readonly MessagePager pager = new();
    private bool started;
    private readonly bool preview;
    private CancellationTokenSource? refresh;
    private string[]? externalMessages;
    private SoundPlayer? click;
    private static readonly FlipClick ClickGate = new();
    private int rows;
    private int columns;
    private double panelWidth;
    private double panelHeight;
    private double originX;
    private double originY;
    private double pixelsPerDip = 1;

    internal SplitFlapBoard(FlaplineSettings settings, bool preview = true)
    {
        this.preview = preview;
        settings.Normalize();
        saved = settings;
        this.settings = settings;
        programTimer.Tick += (_, _) => UpdateProgram();
        IsVisibleChanged += (_, _) => UpdateVisibility();
        schedule = new BoardSchedule(settings);
        clock = new BoardClock(settings);
        palette = Palette.For(settings);
        visuals = new VisualCollection(this);
        SnapsToDevicePixels = true;

        scheduler = new DispatcherTimer(DispatcherPriority.Background)
        {
            IsEnabled = false
        };
        scheduler.Tick += HandleSchedule;

        animationTimer = new DispatcherTimer(DispatcherPriority.Render)
        {
            Interval = BoardSchedule.FrameCadence,
            IsEnabled = false
        };
        animationTimer.Tick += HandleAnimationFrame;
        SizeChanged += (_, _) => RebuildGrid();
    }

    internal void Start()
    {
        requested = true;
        UpdateVisibility();
    }

    internal void Stop()
    {
        requested = false;
        UpdateVisibility();
    }

    private void UpdateVisibility()
    {
        var visible = requested && IsVisible;
        if (started == visible) return;
        started = visible;
        if (!visible)
        {
            elapsed.Stop();
            programTimer.Stop();
            StopRefresh();
            if (click != null)
            {
                click.Stop();
                click.Stream?.Dispose();
                click.Dispose();
                click = null;
            }
            SystemParameters.StaticPropertyChanged -= SystemPreferenceChanged;
            scheduler.Stop();
            animationTimer.Stop();
            return;
        }

        elapsed.Start();
        SystemParameters.StaticPropertyChanged += SystemPreferenceChanged;
        UpdateProgram(force: true);
        if (FlipClick.Enabled(settings, preview))
            click = new SoundPlayer(new MemoryStream(FlipClick.Wave(settings.SoundVolume)));
    }

    private void UpdateProgram(bool force = false)
    {
        programTimer.Stop();
        if (!started) return;
        var now = DateTimeOffset.Now;
        var (active, delay) = BoardRuntime.Resolve(saved, elapsed.Elapsed.TotalSeconds, now);
        if (delay is { } interval)
        {
            programTimer.Interval = TimeSpan.FromMilliseconds(Math.Max(10, interval.TotalMilliseconds));
            programTimer.Start();
        }
        if (force || active.DisplayMode != settings.DisplayMode || active.Source != settings.Source ||
            active.Theme != settings.Theme)
        {
            StopRefresh();
            settings = active;
            schedule = new BoardSchedule(settings) { SystemReducedMotion = !SystemParameters.ClientAreaAnimation };
            clock = new BoardClock(settings);
            palette = Palette.For(settings);
            externalMessages = cache.Get(settings.Source);
            RebuildGrid();
            if (MessageSources.RefreshPeriod(settings, preview) is { } period)
            {
                refresh = new CancellationTokenSource();
                _ = RefreshMessages(period, refresh.Token);
            }
        }
        UpdateEffects(now);
    }

    private void UpdateEffects(DateTimeOffset now)
    {
        var (opacity, x, y) = BoardRuntime.Effects(settings.Program, now, schedule.ReducedMotion);
        Opacity = opacity;
        RenderTransform = x == 0 && y == 0 ? Transform.Identity : new TranslateTransform(x, y);
    }

    private void StopRefresh()
    {
        refresh?.Cancel();
        refresh?.Dispose();
        refresh = null;
        externalMessages = null;
    }

    // A single loop per active board survives resizes and system preference changes.
    // All data, including fallback to manual text, is applied on the UI dispatcher.
    private async Task RefreshMessages(TimeSpan period, CancellationToken token)
    {
        try
        {
            while (!token.IsCancellationRequested)
            {
                var delay = cache.Reserve(settings.Source, TimeSpan.FromMilliseconds(Environment.TickCount64), period);
                if (delay > TimeSpan.Zero)
                {
                    await Task.Delay(delay, token);
                    continue;
                }
                var next = await MessageSources.RefreshAsync(settings, token);
                if (token.IsCancellationRequested) return;
                cache.Store(settings.Source, next);
                if (!(next ?? []).SequenceEqual(externalMessages ?? []))
                {
                    externalMessages = next;
                    RebuildGrid();
                }
                await Task.Delay(period, token);
            }
        }
        catch (OperationCanceledException) when (token.IsCancellationRequested) { }
    }

    private void SystemPreferenceChanged(object? sender, System.ComponentModel.PropertyChangedEventArgs e)
    {
        if (schedule.SystemReducedMotion == !SystemParameters.ClientAreaAnimation) return;
        schedule.SystemReducedMotion = !SystemParameters.ClientAreaAnimation;
        UpdateEffects(DateTimeOffset.Now);
        RebuildGrid();
    }

    protected override int VisualChildrenCount => visuals.Count;

    protected override Visual GetVisualChild(int index) => visuals[index];

    private void RebuildGrid()
    {
        scheduler.Stop();
        animationTimer.Stop();
        if (ActualWidth <= 0 || ActualHeight <= 0)
        {
            return;
        }

        rows = settings.TargetRows;
        // Let clock boards borrow extra rows when text would be clipped.
        if (settings.DisplayMode == FlaplineDisplayMode.World)
            rows = Math.Max(rows, settings.Zones.Length + 2);
        if (settings.DisplayMode == FlaplineDisplayMode.Combined)
            rows = Math.Max(rows, 5);
        panelHeight = Math.Max(4, Math.Floor((ActualHeight - Gap * (rows + 1)) / rows));
        panelWidth = Math.Max(3, Math.Floor(panelHeight * 0.62));
        if (settings.DisplayMode is FlaplineDisplayMode.Clock or FlaplineDisplayMode.Date
            or FlaplineDisplayMode.Combined or FlaplineDisplayMode.World or FlaplineDisplayMode.Countdown
            or FlaplineDisplayMode.Departures or FlaplineDisplayMode.Holiday)
        {
            int minimum = settings.DisplayMode switch
            {
                FlaplineDisplayMode.World => 26,
                FlaplineDisplayMode.Departures => 34,
                FlaplineDisplayMode.Countdown or FlaplineDisplayMode.Holiday => 24,
                _ => 16
            };
            panelWidth = Math.Clamp(Math.Floor((ActualWidth + Gap) / minimum) - Gap, 3, panelWidth);
            panelHeight = Math.Min(panelHeight, Math.Floor(panelWidth / 0.62));
        }
        columns = Math.Max(1, (int)Math.Floor((ActualWidth + Gap) / (panelWidth + Gap)));
        var totalWidth = columns * (panelWidth + Gap) - Gap;
        var totalHeight = rows * (panelHeight + Gap) - Gap;
        originX = Math.Floor((ActualWidth - totalWidth) / 2);
        originY = Math.Floor((ActualHeight - totalHeight) / 2);
        pixelsPerDip = VisualTreeHelper.GetDpi(this).PixelsPerDip;

        cells = new CellState[rows, columns];
        cellVisuals = new DrawingVisual[rows, columns];
        visuals.Clear();

        var background = new DrawingVisual();
        using (var context = background.RenderOpen())
        {
            context.DrawRectangle(palette.Screen, null, new Rect(RenderSize));
        }
        visuals.Add(background);

        for (var row = 0; row < rows; row++)
        {
            for (var column = 0; column < columns; column++)
            {
                cells[row, column] = new CellState();
                var visual = new DrawingVisual();
                cellVisuals[row, column] = visual;
                visuals.Add(visual);
            }
        }
        textCache.Clear();

        var now = DateTimeOffset.Now;
        if (started)
        {
            SetImmediate(CurrentTargets(now, advanceMessage: false), now);
            schedule.Display(now, animating: false);
            ScheduleNextWake(now);
        }
        else
        {
            RenderAllCells(now);
        }
    }

    private void HandleSchedule(object? sender, EventArgs e)
    {
        scheduler.Stop();
        if (!started)
        {
            return;
        }

        var now = DateTimeOffset.Now;
        if (now >= schedule.NextContent)
        {
            if (settings.DisplayMode == FlaplineDisplayMode.Holiday &&
                !settings.Theme.ToString().Equals(settings.Program.HolidayTheme(now), StringComparison.OrdinalIgnoreCase))
            {
                UpdateProgram();
                return;
            }
            var targets = CurrentTargets(now, advanceMessage: true);
            if (schedule.CanAnimate(now))
            {
                StartWave(targets, now);
            }
            else
            {
                animationTimer.Stop();
                SetImmediate(targets, now);
            }
            schedule.Display(now, animationTimer.IsEnabled);
        }
        else if (schedule.TakeIdleTick(now))
        {
            StartIdleDrift(now);
        }

        ScheduleNextWake(now);
    }

    private void ScheduleNextWake(DateTimeOffset now)
    {
        if (!started || schedule.NextWake is not { } deadline)
        {
            return;
        }

        scheduler.Interval = TimeSpan.FromMilliseconds(Math.Max(10, (deadline - now).TotalMilliseconds));
        scheduler.Start();
    }

    private string[,] CurrentTargets(DateTimeOffset now, bool advanceMessage)
    {
        switch (settings.DisplayMode)
        {
            case FlaplineDisplayMode.Countdown:
            case FlaplineDisplayMode.Departures:
            case FlaplineDisplayMode.Holiday:
                return BoardRuntime.Targets(settings, now, rows, columns);
            case FlaplineDisplayMode.Random:
                return FlaplineCore.RandomTargets(rows, columns, random);
            case FlaplineDisplayMode.Clock:
            case FlaplineDisplayMode.Date:
            case FlaplineDisplayMode.Combined:
            case FlaplineDisplayMode.World:
                return FlaplineCore.TextTargets(clock.Lines(now, Math.Max(1, columns - 2)), rows, columns);
            default:
                var messages = MessageSources.Display(settings, externalMessages, now);
                return pager.Targets(messages, rows, columns, advanceMessage);
        }
    }

    private void SetImmediate(string[,] targets, DateTimeOffset now)
    {
        for (var row = 0; row < rows; row++)
        {
            for (var column = 0; column < columns; column++)
            {
                cells[row, column].SetImmediate(targets[row, column]);
            }
        }
        RenderAllCells(now);
    }

    private void StartWave(string[,] targets, DateTimeOffset now)
    {
        for (var column = 0; column < columns; column++)
        {
            for (var row = 0; row < rows; row++)
            {
                var delay = schedule.WaveDelay(column, random.Next(0, 41));
                cells[row, column].Begin(targets[row, column], now + delay, schedule.Duration);
            }
        }
        StartAnimationTimerIfNeeded();
    }

    private void StartIdleDrift(DateTimeOffset now)
    {
        var available = rows * columns;
        var count = Math.Clamp((int)Math.Ceiling(available * 0.01), 1, 4);
        var selected = new HashSet<int>();
        var attempts = 0;

        while (selected.Count < count && attempts < available * 2)
        {
            attempts++;
            var index = random.Next(available);
            if (!selected.Add(index))
            {
                continue;
            }

            var row = index / columns;
            var column = index % columns;
            var cell = cells[row, column];
            if (cell.IsTransitioning)
            {
                continue;
            }
            cell.Begin(FlaplineCore.IdleSuccessor(cell.Current), now, schedule.Duration);
        }
        StartAnimationTimerIfNeeded();
    }

    private void StartAnimationTimerIfNeeded()
    {
        if (!animationTimer.IsEnabled && HasTransitions())
        {
            animationTimer.Start();
            // The dispatcher is shared by all screens. One click per batch
            // avoids layering hundreds of simultaneous flap sounds.
            if (click != null && !settings.Program.IsNight(DateTimeOffset.Now) && ClickGate.TryPlay(Environment.TickCount64))
            {
                try
                {
                    click.Stream!.Position = 0;
                    click.Play();
                }
                catch (Exception ex) when (ex is InvalidOperationException or TimeoutException or IOException)
                {
                    click.Stream?.Dispose();
                    click.Dispose();
                    click = null;
                }
            }
        }
    }

    private void HandleAnimationFrame(object? sender, EventArgs e)
    {
        var now = DateTimeOffset.Now;
        var active = false;
        for (var row = 0; row < rows; row++)
        {
            for (var column = 0; column < columns; column++)
            {
                var cell = cells[row, column];
                if (!cell.IsTransitioning)
                {
                    continue;
                }

                cell.CompleteIfNeeded(now);
                RenderCell(row, column, now);
                active |= cell.IsTransitioning;
            }
        }
        if (!active)
        {
            animationTimer.Stop();
            if (started && schedule.NextContent is null)
            {
                schedule.Display(now, animating: false);
                ScheduleNextWake(now);
            }
        }
    }

    private bool HasTransitions()
    {
        foreach (var cell in cells)
        {
            if (cell.IsTransitioning)
            {
                return true;
            }
        }
        return false;
    }

    private void RenderAllCells(DateTimeOffset now)
    {
        for (var row = 0; row < rows; row++)
        {
            for (var column = 0; column < columns; column++)
            {
                RenderCell(row, column, now);
            }
        }
    }

    private void RenderCell(int row, int column, DateTimeOffset now)
    {
        var rect = new Rect(
            originX + column * (panelWidth + Gap),
            originY + row * (panelHeight + Gap),
            panelWidth,
            panelHeight
        );
        using var context = cellVisuals[row, column].RenderOpen();
        DrawPanel(context, rect, cells[row, column], now);
    }

    private void DrawPanel(DrawingContext context, Rect rect, CellState cell, DateTimeOffset now)
    {
        context.DrawRoundedRectangle(palette.Panel, null, rect, 1.5, 1.5);
        var progress = cell.Progress(now);
        if (!cell.IsTransitioning || progress <= 0)
        {
            DrawCharacter(context, cell.Current, rect);
        }
        else
        {
            DrawCharacter(context, cell.Target, rect);
            var half = new Rect(rect.X, rect.Y, rect.Width, rect.Height / 2);
            var scale = progress < 0.5 ? 1 - progress * 2 : 1 - (progress - 0.5) * 2;
            if (progress >= 0.5)
            {
                half.Y += rect.Height / 2;
            }

            context.PushClip(new RectangleGeometry(half));
            context.PushTransform(new ScaleTransform(1, Math.Max(0.02, scale), rect.X + rect.Width / 2, rect.Y + rect.Height / 2));
            DrawCharacter(context, cell.Current, rect);
            context.Pop();
            context.Pop();
        }

        var seamY = rect.Y + rect.Height / 2;
        context.DrawLine(palette.Divider, new Point(rect.X, seamY), new Point(rect.Right, seamY));
    }

    private void DrawCharacter(DrawingContext context, string character, Rect rect)
    {
        var fontSize = Math.Max(3, rect.Height * 0.62);
        var key = new TextCacheKey(character, (int)Math.Round(fontSize * 10), (int)Math.Round(pixelsPerDip * 100));
        if (!textCache.TryGetValue(key, out var text))
        {
            text = new FormattedText(
                character,
                CultureInfo.CurrentCulture,
                FlowDirection.LeftToRight,
                new Typeface("Consolas"),
                fontSize,
                palette.Character,
                pixelsPerDip
            );
            textCache[key] = text;
        }

        context.DrawText(
            text,
            new Point(
                rect.X + (rect.Width - text.WidthIncludingTrailingWhitespace) / 2,
                rect.Y + (rect.Height - text.Height) / 2
            )
        );
    }

    private readonly record struct TextCacheKey(string Text, int FontSize, int Dpi);

    private sealed class CellState
    {
        internal string Current { get; private set; } = " ";
        internal string Target { get; private set; } = " ";
        internal DateTimeOffset Start { get; private set; }
        internal TimeSpan Duration { get; private set; } = BoardSchedule.FlipDuration;
        internal bool IsTransitioning => Current != Target;

        internal void SetImmediate(string value)
        {
            Current = value;
            Target = value;
        }

        internal void Begin(string target, DateTimeOffset start, TimeSpan duration)
        {
            if (target == Current)
            {
                Target = Current;
                return;
            }
            Target = target;
            Start = start;
            Duration = duration;
        }

        internal double Progress(DateTimeOffset now)
        {
            if (!IsTransitioning || now <= Start)
            {
                return 0;
            }
            return Math.Clamp((now - Start).TotalMilliseconds / Duration.TotalMilliseconds, 0, 1);
        }

        internal void CompleteIfNeeded(DateTimeOffset now)
        {
            if (IsTransitioning && now >= Start + Duration)
            {
                Current = Target;
            }
        }
    }

    private sealed record Palette(Brush Screen, Brush Panel, Brush Character, Pen Divider)
    {
        internal static Palette For(FlaplineSettings settings)
        {
            var colors = BoardRuntime.Colors(settings);
            var screen = FrozenBrush(colors.Screen);
            var panel = FrozenBrush(colors.Panel);
            var character = FrozenBrush(colors.Character);
            var divider = new Pen(FrozenBrush(colors.Divider), 1);
            divider.Freeze();
            return new Palette(screen, panel, character, divider);
        }

        private static SolidColorBrush FrozenBrush(string color)
        {
            var brush = new SolidColorBrush((Color)ColorConverter.ConvertFromString(color));
            brush.Freeze();
            return brush;
        }
    }
}
