using System;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

namespace Flapline.Windows;

public static partial class MessageSources
{
    public const int MaxFileBytes = 256 * 1024;

    [GeneratedRegex(@"^\[([1-7]{1,7}) ([0-9]{2}:[0-9]{2})-([0-9]{2}:[0-9]{2})\]\s+(.+)$")]
    private static partial Regex Prefix();

    private static string? Visible(string line, DateTimeOffset now)
    {
        var match = Prefix().Match(line);
        if (!match.Success ||
            !TimeOnly.TryParseExact(match.Groups[2].Value, "HH:mm", CultureInfo.InvariantCulture,
                DateTimeStyles.None, out var start) ||
            !TimeOnly.TryParseExact(match.Groups[3].Value, "HH:mm", CultureInfo.InvariantCulture,
                DateTimeStyles.None, out var end) || start == end) return line;
        var time = TimeOnly.FromDateTime(now.DateTime);
        if (!time.IsBetween(start, end)) return null;
        // A Tuesday 01:00 reading of a 22:00–02:00 interval belongs to Monday.
        int day = now.DayOfWeek == DayOfWeek.Sunday ? 7 : (int)now.DayOfWeek;
        if (start > end && time < end) day = day == 1 ? 7 : day - 1;
        return match.Groups[1].Value.Contains((char)('0' + day)) ? match.Groups[4].Value : null;
    }

    public static string[] Active(string[] lines, DateTimeOffset now) =>
        lines.Select(line => Visible(line, now)).OfType<string>().DefaultIfEmpty("Flapline").ToArray();

    public static string[]? ParseFile(byte[] bytes, bool json)
    {
        if (bytes.Length > MaxFileBytes) return null;
        try
        {
            var text = new UTF8Encoding(false, true).GetString(bytes).TrimStart('\uFEFF');
            if (json)
            {
                using var document = JsonDocument.Parse(text, new JsonDocumentOptions { MaxDepth = 4 });
                var value = document.RootElement;
                if (value.ValueKind == JsonValueKind.Object && value.TryGetProperty("messages", out var messages))
                    value = messages;
                if (value.ValueKind != JsonValueKind.Array) return null;
                var entries = value.Deserialize<string[]>();
                if (entries is null || entries.Any(item => item == null)) return null;
                text = string.Join("\n", entries);
            }
            var lines = text.Split(['\r', '\n'], StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries);
            return lines.Length == 0 ? null : lines;
        }
        catch (Exception ex) when (ex is JsonException or DecoderFallbackException) { return null; }
    }

    public static string[]? ReadFile(string path)
    {
        try
        {
            if (!Path.IsPathFullyQualified(path) || path.StartsWith(@"\\") || path.StartsWith("//") ||
                !new[] { ".txt", ".json" }.Contains(Path.GetExtension(path), StringComparer.OrdinalIgnoreCase)) return null;
            if (OperatingSystem.IsWindows() &&
                new DriveInfo(Path.GetPathRoot(path)!).DriveType is not (DriveType.Fixed or DriveType.Removable))
                return null;
            using var stream = File.OpenRead(path);
            if (stream.Length > MaxFileBytes) return null;
            var bytes = new byte[stream.Length];
            stream.ReadExactly(bytes);
            return ParseFile(bytes, string.Equals(Path.GetExtension(path), ".json", StringComparison.OrdinalIgnoreCase));
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException)
        {
            return null;
        }
    }

    public static TimeSpan? RefreshPeriod(FlaplineSettings settings, bool preview) =>
        preview || settings.DisplayMode != FlaplineDisplayMode.Messages ? null : settings.Source switch
        {
            MessageSource.Rss when Headlines.RequestUri(settings.Program.RssUrl) != null => Headlines.RefreshInterval,
            MessageSource.File => TimeSpan.FromMinutes(1),
            MessageSource.Weather => WeatherBoard.RefreshInterval,
            _ => null
        };

    // Keep the raw forecast in memory. Unit changes must apply even when
    // revisiting a cached slot. Feed titles are text, never schedule rules.
    public static string[] Display(FlaplineSettings settings, string[]? cached, DateTimeOffset now)
    {
        if (cached is not { Length: > 0 }) return Active(settings.Messages, now);
        return settings.Source switch
        {
            MessageSource.Rss => cached,
            MessageSource.Weather => [WeatherBoard.Format(cached[0], settings.Program.Units)],
            _ => Active(cached, now)
        };
    }

    public static async Task<string[]?> RefreshAsync(FlaplineSettings settings, CancellationToken token)
    {
        if (settings.Source == MessageSource.Rss) return await Headlines.LoadAsync(settings.Program.RssUrl, token);
        if (settings.Source == MessageSource.File) return await Task.Run(() => ReadFile(settings.MessageFile), token);
        if (settings.Source == MessageSource.Weather &&
            await WeatherBoard.LoadAsync(settings.Coordinates, token) is { } forecast)
            return [forecast];
        return null;
    }
}
