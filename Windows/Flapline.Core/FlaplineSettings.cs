using System;
using System.Linq;
using System.Text.Json.Serialization;

namespace Flapline.Windows;

public enum FlaplineDisplayMode
{
    Messages,
    Random,
    Clock,
    Date,
    Combined,
    World,
    Playlist,
    Countdown,
    Departures,
    Holiday
}

public enum MessageSource
{
    Manual,
    File,
    Weather,
    Rss
}

public enum DateDisplay
{
    Date,
    Weekday,
    Both
}

public enum FlaplineTheme
{
    Classic,
    Terminal,
    Monochrome,
    Custom,
    Railway,
    Airport,
    Diner,
    White,
    Neon,
    Cyberpunk
}

public sealed class FlaplineSettings
{
    public const double MinimumMessageHoldSeconds = 0;
    public const double MaximumMessageHoldSeconds = 30;
    public const double MinimumInterWaveDelaySeconds = 2;
    public const double MaximumInterWaveDelaySeconds = 60;
    public const int MinimumTargetRows = 4;
    public const int MaximumTargetRows = 24;

    public FlaplineDisplayMode DisplayMode { get; set; } = FlaplineDisplayMode.Messages;
    public string MessageText { get; set; } = "Flapline\nUnicode OK\nHello World";
    public double MessageHoldSeconds { get; set; } = 4;
    public double InterWaveDelaySeconds { get; set; } = 8;
    public bool IdleShuffleEnabled { get; set; } = true;
    public int TargetRows { get; set; } = 9;
    public FlaplineTheme Theme { get; set; } = FlaplineTheme.Classic;

    public bool Use24Hour { get; set; } = true;
    public bool ShowSeconds { get; set; } = true;
    public bool LeadingZero { get; set; } = true;
    public DateDisplay DateStyle { get; set; } = DateDisplay.Both;
    public string[] Zones { get; set; } = ["America/New_York", "Europe/London", "Asia/Tokyo"];
    public string Foreground { get; set; } = "#F6B73C";
    public string Background { get; set; } = "#191713";
    public bool ReducedMotion { get; set; }
    public MessageSource Source { get; set; }
    public string MessageFile { get; set; } = "";
    public string Coordinates { get; set; } = "";
    public bool SoundEnabled { get; set; }
    public int SoundVolume { get; set; } = 30;

    public BoardProgram Program { get; set; } = new();

    public FlaplineSettings Copy()
    {
        var copy = (FlaplineSettings)MemberwiseClone();
        copy.Zones = (string[])Zones.Clone();
        copy.Program = Program with { };
        return copy;
    }

    public static bool IsColor(string? value) =>
        value is { Length: 7 } && value[0] == '#' && value.Skip(1).All(char.IsAsciiHexDigit);

    public void Normalize()
    {
        if (!Enum.IsDefined(DisplayMode)) DisplayMode = FlaplineDisplayMode.Messages;
        if (!Enum.IsDefined(Source)) Source = MessageSource.Manual;
        Program ??= new();
        Program.RssUrl ??= "";
        MessageFile ??= "";
        Coordinates ??= "";
        SoundVolume = Math.Clamp(SoundVolume, 0, 100);
        if (!Enum.IsDefined(Theme)) Theme = FlaplineTheme.Classic;
        if (!Enum.IsDefined(DateStyle)) DateStyle = DateDisplay.Date;
        if (!IsColor(Foreground)) Foreground = "#F6B73C";
        if (!IsColor(Background)) Background = "#191713";
        if (!BoardClock.ValidZones(Zones)) Zones = ["UTC"];
        MessageText = string.IsNullOrWhiteSpace(MessageText) ? "Flapline" : MessageText;
        MessageHoldSeconds = Math.Clamp(MessageHoldSeconds, MinimumMessageHoldSeconds, MaximumMessageHoldSeconds);
        InterWaveDelaySeconds = Math.Clamp(
            InterWaveDelaySeconds,
            MinimumInterWaveDelaySeconds,
            MaximumInterWaveDelaySeconds
        );
        TargetRows = Math.Clamp(TargetRows, MinimumTargetRows, MaximumTargetRows);
    }

    [JsonIgnore]
    public string[] Messages => MessageText
        .Split(new[] { "\r\n", "\n", "\r" }, StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
        .DefaultIfEmpty("Flapline")
        .ToArray();
}
