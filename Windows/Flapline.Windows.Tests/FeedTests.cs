using System;
using System.Text;
using System.Threading;
using Flapline.Windows;

internal static class FeedTests
{
    public static void Run()
    {
        const string address = "https://news.example.test/feed?q=world";
        if (Headlines.RequestUri(" " + address + " ")?.AbsoluteUri != address ||
            Headlines.RefreshInterval.TotalMinutes < 15) throw new Exception("Unexpected feed request.");
        foreach (var invalid in new[] { "", "file:///tmp/feed", "http://example.test", "https:///feed",
            "https://name:secret@example.test/feed", "https://example.test/#title",
            "https://bad host.test", "https://bad%20host.test", "https://example.test:99999" })
            if (Headlines.RequestUri(invalid) != null) throw new Exception("Invalid feed URL accepted.");

        static string[]? Titles(string xml) => Headlines.Titles(Encoding.UTF8.GetBytes(xml));
        const string rss = """
            <rss><channel><title>Channel</title>
              <item><title>One &amp; two</title><media:title xmlns:media="urn:media">Ignore</media:title><description>Ignore</description></item>
              <item><title>  </title></item>
              <item><title><![CDATA[Hi  <b>there</b>]]></title></item>
            </channel></rss>
            """;
        if (Titles(rss) is not ["One & two", "Hi there"]) throw new Exception("Unexpected RSS headlines.");
        const string atom = """
            <?xml version="1.0" encoding="UTF-8"?>
            <feed xmlns="http://www.w3.org/2005/Atom"><title>Feed</title>
              <entry><title>Day <b>one</b></title></entry>
              <entry><title>Café</title></entry>
            </feed>
            """;
        if (Titles(atom) is not ["Day one", "Café"]) throw new Exception("Unexpected Atom headlines.");
        foreach (var invalid in new[] { "<!DOCTYPE rss>" + rss, rss + "<broken>", "<feed><title>Feed</title></feed>",
            new string(' ', 256 * 1024) + rss, rss.Replace("Ignore", string.Concat(Enumerable.Repeat("<a>", 40)) +
                string.Concat(Enumerable.Repeat("</a>", 40))) })
            if (Titles(invalid) != null) throw new Exception("Invalid feed accepted.");
        var entry = "<entry><title>" + new string('X', 300) + "</title></entry>";
        var many = Titles("<feed>" + string.Concat(Enumerable.Repeat(entry, 60)) + "</feed>");
        if (many?.Length != 50 || many[0].Length != 256) throw new Exception("Unbounded headlines.");

        const string json = """{"current":{"temperature_2m":-20.5,"weather_code":71},"daily":{"temperature_2m_max":[10.5],"temperature_2m_min":[-30.25]}}""";
        var cached = "CACHED " + WeatherBoard.Message(Encoding.UTF8.GetBytes(json));
        if (WeatherBoard.Format(cached, "both") != cached ||
            WeatherBoard.Format(cached, "celsius") != "CACHED SNOW -21°C  TODAY LOW -30°C  HIGH 11°C  OPEN-METEO.COM" ||
            WeatherBoard.Format(cached, "fahrenheit") != "CACHED SNOW -5°F  TODAY LOW -22°F  HIGH 51°F  OPEN-METEO.COM")
            throw new Exception("Incorrect temperature units or rounding.");

        // Cancel before attempting the request so this test stays offline.
        try
        {
            Headlines.LoadAsync(address, new CancellationToken(true)).GetAwaiter().GetResult();
            throw new Exception("Expected cancellation.");
        }
        catch (OperationCanceledException) { }
    }
}
