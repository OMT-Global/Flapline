using System;
using System.IO;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Flapline.Windows;

// This is a whitelist, separate from the local settings model. New preferences
// such as file paths, feed URLs and monitor IDs must never leak into exports.
public sealed class PortableLayout
{
    public const int MaxBytes = 1024 * 1024;
    public const int MaxMessageBytes = 64 * 1024;
    public required int Version { get; init; }
    public required string Mode { get; init; }
    public required string Messages { get; init; }
    public required int Rows { get; init; }
    public required string Theme { get; init; }
    public required int HoldSeconds { get; init; }
    public required int IntervalSeconds { get; init; }
    public required bool IdleShuffle { get; init; }
    public required bool Use24Hour { get; init; }
    public required bool ShowSeconds { get; init; }
    public required bool LeadingZero { get; init; }
    public required bool ReducedMotion { get; init; }
    public string? DateStyle { get; init; }
    public string? Foreground { get; init; }
    public string? Background { get; init; }
    public string[]? Zones { get; init; }

    private static readonly JsonSerializerOptions Options = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        WriteIndented = true,
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
        AllowDuplicateProperties = false,
        MaxDepth = 8
    };

    public static byte[] Export(FlaplineSettings settings)
    {
        var layout = new PortableLayout
        {
            Version = 1,
            Mode = settings.DisplayMode.ToString().ToLowerInvariant(),
            Messages = settings.MessageText,
            Rows = settings.TargetRows,
            Theme = settings.Theme.ToString().ToLowerInvariant(),
            HoldSeconds = (int)Math.Round(settings.MessageHoldSeconds),
            IntervalSeconds = (int)Math.Round(settings.InterWaveDelaySeconds),
            IdleShuffle = settings.IdleShuffleEnabled,
            Use24Hour = settings.Use24Hour,
            ShowSeconds = settings.ShowSeconds,
            LeadingZero = settings.LeadingZero,
            ReducedMotion = settings.ReducedMotion,
            DateStyle = settings.DateStyle.ToString().ToLowerInvariant(),
            Foreground = settings.Theme == FlaplineTheme.Custom ? settings.Foreground : null,
            Background = settings.Theme == FlaplineTheme.Custom ? settings.Background : null,
            Zones = settings.DisplayMode == FlaplineDisplayMode.World ? settings.Zones : null
        };
        layout.Validate();
        return JsonSerializer.SerializeToUtf8Bytes(layout, Options);
    }

    public static FlaplineSettings Read(string path)
    {
        using var stream = File.OpenRead(path);
        if (stream.Length > MaxBytes) throw new InvalidDataException("Choose a file up to 1 MiB.");
        var data = new byte[stream.Length];
        stream.ReadExactly(data);
        return Import(data);
    }

    public static FlaplineSettings Import(byte[] data)
    {
        if (data.Length > MaxBytes) throw new InvalidDataException("Choose a file up to 1 MiB.");
        var layout = JsonSerializer.Deserialize<PortableLayout>(data, Options) ?? throw new JsonException();
        layout.Validate();
        var result = new FlaplineSettings
        {
            DisplayMode = ParseName<FlaplineDisplayMode>(layout.Mode),
            MessageText = string.IsNullOrWhiteSpace(layout.Messages) ? "Flapline" : layout.Messages,
            TargetRows = layout.Rows,
            Theme = ParseName<FlaplineTheme>(layout.Theme),
            MessageHoldSeconds = layout.HoldSeconds,
            InterWaveDelaySeconds = layout.IntervalSeconds,
            IdleShuffleEnabled = layout.IdleShuffle,
            Use24Hour = layout.Use24Hour,
            ShowSeconds = layout.ShowSeconds,
            LeadingZero = layout.LeadingZero,
            ReducedMotion = layout.ReducedMotion,
            DateStyle = ParseName<DateDisplay>(layout.DateStyle ?? (layout.Mode == "combined" ? "both" : "date"))
        };
        if (layout.Theme == "custom")
        {
            result.Foreground = layout.Foreground!;
            result.Background = layout.Background!;
        }
        if (layout.Mode == "world") result.Zones = layout.Zones!;
        return result;
    }

    private void Validate()
    {
        if (Version != 1) throw new InvalidDataException("Choose a version 1 board layout.");
        if (Mode is "playlist" or "departures" or "countdown")
            throw new InvalidDataException("Playlists, departures and countdowns use local data. Choose a different mode to export a layout.");
        if (Messages is null || Encoding.UTF8.GetByteCount(Messages) > MaxMessageBytes)
            throw new InvalidDataException("Supply messages totaling up to 64 KiB.");
        if (Rows is < FlaplineSettings.MinimumTargetRows or > FlaplineSettings.MaximumTargetRows ||
            HoldSeconds < FlaplineSettings.MinimumMessageHoldSeconds || HoldSeconds > FlaplineSettings.MaximumMessageHoldSeconds ||
            IntervalSeconds < FlaplineSettings.MinimumInterWaveDelaySeconds || IntervalSeconds > FlaplineSettings.MaximumInterWaveDelaySeconds)
            throw new InvalidDataException("Check board density and timing values.");
        if (Theme == "custom" && (!FlaplineSettings.IsColor(Foreground) || !FlaplineSettings.IsColor(Background)))
            throw new InvalidDataException("Choose two colors in #RRGGBB format.");
        if (Mode == "world" && !BoardClock.ValidZones(Zones))
            throw new InvalidDataException("Enter 1 to 8 IANA time zones, one per line.");
    }

    private static T ParseName<T>(string name) where T : struct, Enum
    {
        foreach (var value in Enum.GetValues<T>())
            if (value.ToString().ToLowerInvariant() == name) return value;
        throw new InvalidDataException("Unknown layout option.");
    }
}
