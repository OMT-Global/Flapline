using Flapline.Windows;

internal static class ProgramValidationTests
{
    public static void Run()
    {
        var draft = new FlaplineSettings { Source = MessageSource.Rss };
        void Check(bool valid, string context)
        {
            var error = draft.ValidationError();
            if (valid != (error == null))
                throw new InvalidOperationException($"{context} reported {error ?? "no error"}.");
        }

        draft.Program.RssUrl = "http://example.org/feed.xml";
        Check(false, "Insecure feed");
        draft.DisplayMode = FlaplineDisplayMode.Clock;
        Check(true, "Clock with unused RSS");
        draft.DisplayMode = FlaplineDisplayMode.Playlist;
        draft.Program.Playlist = "clock 30\r\nmessages 15";
        Check(false, "Messages slot with insecure RSS");
        draft.Source = MessageSource.File;
        Check(false, "Messages slot without a file");
        draft.Source = MessageSource.Weather;
        Check(false, "Messages slot without coordinates");
        draft.Source = MessageSource.Manual;
        Check(true, "Manual messages slot");

        draft.Program.Playlist = "rss 15\r\nweather 15\r\nworld 60";
        Check(false, "Forced sources missing settings");
        draft.Coordinates = "51.51, -0.13";
        Check(false, "Forced RSS without a secure feed");
        draft.Program.RssUrl = "https://example.org/feed.xml";
        draft.Zones = ["UTC"];
        Check(true, "Combined playlist");
        draft.Coordinates = "110,0";
        Check(false, "Forced weather with invalid coordinates");
        draft.Coordinates = "0,0";
        draft.Zones = [];
        Check(false, "World slot without cities");
        draft.Program.Playlist = "countdown 15";
        draft.Program.EventTime = "tomorrow";
        Check(false, "Unusable countdown in playlist");

        draft.DisplayMode = FlaplineDisplayMode.Holiday;
        Check(true, "Holiday with inactive playlist");
        draft.Program.NightEnabled = true;
        draft.Program.NightEnd = draft.Program.NightStart;
        Check(false, "Empty night interval outside playlist");
        draft.Program.NightEnabled = false;
        draft.Theme = FlaplineTheme.Custom;
        draft.Background = "bad";
        Check(false, "Invalid custom color");
        draft.Theme = FlaplineTheme.Neon;
        draft.MessageText = new string('é', PortableLayout.MaxMessageBytes / 2 + 1);
        Check(false, "Oversized UTF-8 messages");
    }
}
