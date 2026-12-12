# Flapline for Windows

The Windows port is a native WPF screen saver with the standard Windows entry
points:

- `/s` opens the full-screen saver on every monitor.
- `/c` opens Flapline Options.
- `/p <HWND>` embeds a live preview in the Windows Screen Saver Settings pane.

Settings stay in `%LOCALAPPDATA%\Flapline\settings.json`. Existing single-board
preferences become the default layout when you next save.

## Options

See [Board programs](programs.md) for playlists, countdowns, local departures,
holiday greetings, news feeds and night hours.

The board previews edits as you make them. Choose **Save** to apply edits for
all displays, or **Cancel** to discard them. **Layout for** switches between
the default and individual displays. Editing a display creates an independent
copy. **Use default** restores inheritance. The saver follows Windows display
names, which may change if Windows reassigns a display after a hardware change.

- **Board** selects messages, random letters, a clock, a calendar, the combined
  layout, world clocks or a board program. Time layouts can add rows to fit the information.
- **Clock and date** controls 12/24-hour time, seconds, hour padding, weekdays
  and dates. For world clocks, enter one to eight IANA zones such as
  `America/New_York`, `Europe/London` and `Asia/Tokyo`, one per line.
- **Appearance** includes built-in themes and custom panel and
  lettering colors in `#RRGGBB` format.
- **Motion** adjusts message timing and idle shuffle. Select **Reduce motion**
  or turn off Windows animation effects to update content without flips.

**Export** writes the selected layout to a version 1 JSON file immediately.
This includes manual messages (up to 64 KiB), clock preferences, appearance,
timing, row count and reduced motion. It omits display IDs and other local
preferences. **Import** previews a layout up to 1 MiB on the selected display
before saving. Invalid files leave the draft unchanged.

## Build

Install the .NET 10 LTS SDK on Windows, then run:

```powershell
.\Windows\build.ps1 -Runtime win-x64
```

Use `win-arm64` for Windows on Arm. The build runs the dependency-free core
tests and publishes a self-contained single-file screen saver to:

```text
artifacts\win-x64\Flapline.scr
```

## Install

From an elevated PowerShell window:

```powershell
.\Windows\install.ps1 -Runtime win-x64
```

The installer copies the `.scr` into `%WINDIR%\System32` and opens the Windows
Screen Saver Settings pane. Double-clicking the build artifact opens the same
options window without installing it.

## Display timing

Clock digits update together every second, or every minute when seconds are hidden. Date mode updates at
local midnight. Neither mode shuffles displayed characters.

Messages that exceed one screen continue on the next wave. Each display keeps
its own place, including when the board resizes. In message and random modes,
the hold starts when the last flap settles. The time between waves follows the
hold, with optional idle shuffle during that interval only.

## CPU behavior

The content scheduler sleeps until the next clock, message, date, or idle
deadline. A separate 30 fps render timer starts only while one or more panels
are transitioning and stops as soon as they settle, so a static board does not
continuously repaint.

## Message sources and sound

Choose **Messages** on the Board tab. The Source tab offers four choices.

- **Manual** uses the text in Options. This is the default and the fallback
  if a selected file, feed or weather service becomes unavailable.
- **File** reads a local UTF-8 file up to 256 KiB once a minute while the
  saver is active. Choose a text file with one message per line or a JSON
  file containing an array of strings or an object like
  `{"messages":["Hello","Café"]}`.
- **Weather** fetches current conditions and today's low and high from
  [Open-Meteo](https://open-meteo.com/) on startup and every 30 minutes
  per active board. Enter latitude and longitude manually. The service
  receives these coordinates rounded to two decimals and your IP address.
  Use the [free service for non-commercial purposes](https://open-meteo.com/en/terms).
  Weather data is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
  Flapline summarizes weather codes and displays Celsius, Fahrenheit or both.
- **Rss** reads headlines from a direct HTTPS RSS or Atom feed at most
  once every 15 minutes per active board. The provider sees your IP address.
  See [Board programs](programs.md) for limits and offline behavior.

Prefix a manual or file message with `[12345 09:00-17:00] OPEN` to show OPEN
on weekdays. Days run from 1 (Monday) to 7 (Sunday). Start times are inclusive
and end times exclusive in local time. An overnight period belongs to its
starting day. Messages without a recognized prefix always participate.
The board checks the schedule at each message change and shows Flapline
if no scheduled lines are active.

The Motion tab can enable soft generated flip clicks and adjust their volume.
Sound is off by default. Previews stay silent and use manual messages.
Portable exports include manual text and its schedule. They omit file paths,
coordinates, feed URLs, fetched messages and sound preferences.
