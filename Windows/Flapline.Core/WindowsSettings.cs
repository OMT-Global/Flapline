using System.Collections.Generic;
using System.Text.Json;

namespace Flapline.Windows;

// Display names stay in the local preferences file. Always edit and render
// copies so a monitor inheriting the default cannot mutate another display.
public sealed class WindowsSettings
{
    public FlaplineSettings Default { get; set; } = new();
    public Dictionary<string, FlaplineSettings> Overrides { get; set; } = new();

    public FlaplineSettings ForDisplay(string device) =>
        (Overrides.GetValueOrDefault(device) ?? Default).Copy();

    public static WindowsSettings Parse(string json)
    {
        using var document = JsonDocument.Parse(json);
        if (document.RootElement.ValueKind != JsonValueKind.Object) throw new JsonException();
        if (!document.RootElement.TryGetProperty("Default", out _))
        {
            var legacy = document.Deserialize<FlaplineSettings>() ?? throw new JsonException();
            // Earlier versions displayed only the date.
            if (legacy.DisplayMode == FlaplineDisplayMode.Date) legacy.DateStyle = DateDisplay.Date;
            legacy.Normalize();
            return new WindowsSettings { Default = legacy };
        }
        var result = document.Deserialize<WindowsSettings>() ?? throw new JsonException();
        result.Default ??= new();
        result.Overrides ??= new();
        result.Default.Normalize();
        foreach (var pair in result.Overrides)
        {
            if (pair.Value is null) result.Overrides.Remove(pair.Key);
            else pair.Value.Normalize();
        }
        return result;
    }
}
