using System;
using System.Globalization;
using System.Net.Http;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

namespace Flapline.Windows;

public static class WeatherBoard
{
    public static readonly TimeSpan RefreshInterval = TimeSpan.FromMinutes(30);
    private static readonly HttpClient Client = new(new HttpClientHandler
    {
        AllowAutoRedirect = false,
        UseCookies = false
    })
    {
        Timeout = TimeSpan.FromSeconds(10),
        MaxResponseContentBufferSize = 64 * 1024
    };

    public static Uri? RequestUri(string location)
    {
        var parts = location.Split(',', StringSplitOptions.TrimEntries);
        if (parts.Length != 2 ||
            !double.TryParse(parts[0], NumberStyles.Float, CultureInfo.InvariantCulture, out var latitude) ||
            !double.TryParse(parts[1], NumberStyles.Float, CultureInfo.InvariantCulture, out var longitude) ||
            !(Math.Abs(latitude) <= 90 && Math.Abs(longitude) <= 180)) return null;

        // A forecast does not need street-level precision.
        var coordinates = FormattableString.Invariant($"latitude={latitude:F2}&longitude={longitude:F2}");
        return new Uri("https://api.open-meteo.com/v1/forecast?" + coordinates
            + "&current=temperature_2m,weather_code&daily=temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=1");
    }

    // Only the explicit Weather source should call this. The host owns the refresh timer.
    public static async Task<string?> LoadAsync(string location, CancellationToken token)
    {
        if (RequestUri(location) is not { } uri) return null;
        try
        {
            using var response = await Client.GetAsync(uri, token).ConfigureAwait(false);
            if (!response.IsSuccessStatusCode) return null;
            return Message(await response.Content.ReadAsByteArrayAsync(token).ConfigureAwait(false));
        }
        catch (HttpRequestException) { return null; }
        catch (OperationCanceledException) when (!token.IsCancellationRequested) { return null; }
    }

    // Keep both scales in the cache so changing units works offline.
    public static string Format(string message, string units) =>
        units is "celsius" or "fahrenheit"
            ? Regex.Replace(message, "(-?[0-9]+°C) / (-?[0-9]+°F)", units == "celsius" ? "$1" : "$2")
            : message;

    private sealed record Current(double temperature_2m, int weather_code);
    private sealed record Daily(double[] temperature_2m_max, double[] temperature_2m_min);
    private sealed record Forecast(Current current, Daily daily);
    private static readonly JsonSerializerOptions Json = new() { RespectRequiredConstructorParameters = true };

    public static string? Message(byte[] bytes)
    {
        Forecast? report;
        try { report = JsonSerializer.Deserialize<Forecast>(bytes, Json); }
        catch (JsonException) { return null; }
        if (report?.current is not { } current || report.daily?.temperature_2m_max is not [var high, ..] ||
            report.daily.temperature_2m_min is not [var low, ..] || low > high || low < -120 || high > 80 ||
            current.temperature_2m is < -120 or > 80) return null;
        var sky = current.weather_code switch
        {
            0 => "CLEAR",
            1 or 2 => "PARTLY CLOUDY",
            3 => "OVERCAST",
            45 or 48 => "FOG",
            >= 51 and <= 57 => "DRIZZLE",
            >= 61 and <= 67 or >= 80 and <= 82 => "RAIN",
            >= 71 and <= 77 or 85 or 86 => "SNOW",
            >= 95 and <= 99 => "STORMS",
            _ => null
        };
        if (sky is null) return null;
        static int Round(double value) => (int)Math.Round(value, MidpointRounding.AwayFromZero);
        static string Degrees(double c) => FormattableString.Invariant($"{Round(c)}°C / {Round(c * 1.8 + 32)}°F");
        return $"{sky} {Degrees(current.temperature_2m)}  TODAY LOW {Degrees(low)}  HIGH {Degrees(high)}  OPEN-METEO.COM";
    }
}
