# Mac message sources and sound

Choose **Messages** as the display mode. In **Sources**, select Manual, Local File, Quote Feed, Custom URL, Weather or RSS / Atom. Save to activate your choice. The Options preview uses typed messages and makes no network requests. The macOS thumbnail also stays offline. File reads and network requests run only during full-screen playback. Full-screen playback loads the selected source on start and refreshes while visible.

## Local schedules

Prefix a line with weekdays and local times. Monday is 1 and Sunday is 7. Start is inclusive, end exclusive. Overnight windows belong to the starting day. Flapline checks eligibility when choosing the next page. Unprefixed lines and malformed prefixes appear literally. If no lines qualify, the board shows Flapline.

    [12345 09:00-17:00] Office hours
    [56 21:30-06:00] Night train
    Welcome

## Local files

Choose a readable UTF-8 text or JSON file up to 256 KiB. Text files use one message per line. JSON accepts an array of strings or an object such as the following.

    {"messages":["First train","Last train"]}

If the screen saver host cannot read the file, it uses the manual messages. Check permissions and avoid deleting or moving the file. Flapline stores the selected path locally. Layout exports omit the path and file contents.

## RSS and Atom

Enter a public HTTPS feed URL. The provider sees your IP address. Use the final address because Flapline rejects redirects. The board reads titles only, stores them locally and checks for updates at most once every 15 minutes. See [Board programs](mac-programs.md) for feed limits and mixing sources in a playlist.

## Weather

Enter latitude and longitude as decimal numbers separated by a comma. Choosing Weather sends the coordinates rounded to two decimal places to Open-Meteo, which also receives the requesting IP address. Flapline does not request device location. It keeps the entered location and the latest feed cache locally and excludes them from portable layouts.

Use the free forecast service only for non-commercial purposes under the [Open-Meteo terms](https://open-meteo.com/en/terms). Data from [Open-Meteo](https://open-meteo.com/) is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Flapline formats and rounds temperatures in Celsius, Fahrenheit or both and converts weather codes into descriptions.

The minimum interval per location is 30 minutes. During outages the board can display cached conditions labeled CACHED for up to two hours at refresh time. If none are available, it shows manual messages. The forecast uses the location’s local day. Cached conditions may be out of date.

## Sound

In **Timing**, opt in to a short synthesized click and adjust its volume. The default is silent. Each board plays at most one click per wave, with a minimum gap of 250 ms. Previews and reduced-motion updates stay silent. Stopping the saver stops playback.
