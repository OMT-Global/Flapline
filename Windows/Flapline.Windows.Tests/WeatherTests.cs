using System;
using System.Text;
using Flapline.Windows;

internal static class WeatherTests
{
    public static void Run()
    {
        foreach (var value in new[] { "", "NaN,0", "-90.01,0", "0,181", "1,2,3", "0,0&key=bad" })
            if (WeatherBoard.RequestUri(value) != null) throw new Exception("Invalid coordinates accepted.");
        var uri = WeatherBoard.RequestUri("51.50722, -0.12755");
        if (uri?.Host != "api.open-meteo.com" || uri.Scheme != "https" ||
            !uri.Query.Contains("latitude=51.51&longitude=-0.13&") || WeatherBoard.RefreshInterval.TotalMinutes < 30)
            throw new Exception("Unexpected forecast request.");
        const string sample = """{"current":{"temperature_2m":10,"weather_code":61},"daily":{"temperature_2m_max":[20],"temperature_2m_min":[-2]}}""";
        if (WeatherBoard.Message(Encoding.UTF8.GetBytes(sample)) !=
            "RAIN 10°C / 50°F  TODAY LOW -2°C / 28°F  HIGH 20°C / 68°F  OPEN-METEO.COM")
            throw new Exception("Unexpected forecast.");
        foreach (var invalid in new[] { "{}", "broken", sample.Replace("[20]", "[]"), sample.Replace("[-2]", "[1e200]") })
            if (WeatherBoard.Message(Encoding.UTF8.GetBytes(invalid)) != null)
                throw new Exception("Invalid weather data accepted.");
    }
}
