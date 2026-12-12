# Flapline

**A split-flap screensaver with somewhere to be.**

Flapline brings the soft shuffle of old airport and train-station departure
boards to your Mac or Windows PC. It flips, drifts, clicks through messages, shows the time
or date, and then gets out of the way when the screen saver is not running.

Built with Swift and Core Animation on macOS, C# and WPF on Windows, and a
small affection for mechanical things that do one job beautifully.

[![Swift](https://img.shields.io/badge/Swift-5-orange?logo=swift)](https://www.swift.org/)
![Platform](https://img.shields.io/badge/macOS%20%7C%20Windows-screensaver-blue)
![License](https://img.shields.io/badge/license-MIT-green)

## What It Does

- **Custom messages**: add one phrase per line and let the board rotate through them.
- **Clock and date modes**: run it like a quiet desk clock or a calendar board.
- **Unicode support**: accents, symbols, and emoji can ride along with the classic flap alphabet.
- **Themes**: classic amber, terminal green, monochrome, and room for more.
- **Idle-friendly animation**: Core Animation drives the flip work, and the display clock stops when the saver is not visible.
- **Offline by default**. Settings and manual messages stay on your computer.
  On macOS, Quote Feed contacts ZenQuotes, and Custom URL contacts the server
  you choose. These optional requests reveal your IP address to the provider.
  The Mac caches feed messages and the source URL locally. Avoid private or
  credential-bearing URLs.
  In builds with the optional Weather source, selecting it sends manually
  entered coordinates rounded to two decimal places to Open-Meteo. The
  provider also receives your IP address. The free service is for
  [non-commercial use](https://open-meteo.com/en/terms).
  [Open-Meteo](https://open-meteo.com/) data is rounded, converted to
  Fahrenheit and summarized under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

## Install from source

For Windows x64 or Arm64, follow the [Windows guide](Windows/README.md).

### macOS

Install Xcode, then run these commands in Terminal on macOS 12 or later.
If you already have a checkout, run only the final command in the repository root.

```bash
git clone https://github.com/OMT-Global/Flapline.git
cd Flapline
make install
```

That builds a Release copy and installs it into:

```text
~/Library/Screen Savers/Flapline.saver
```

## Configure on macOS

Open **System Settings -> Screen Saver**, choose **Flapline**, then open
**Options**.

The options sheet lets you tune:

- **Display**: random board, custom messages, clock, or date
- **Messages**: one message per line, including Unicode text and emoji
- **Message order**: sequential or random
- **Wave interval**: how often the board updates
- **Idle shuffle**: whether panels drift between coordinated waves
- **Board rows**: approximate display density
- **Theme**: classic amber, terminal green, or monochrome

The original split-flap alphabet still animates through a mechanical forward
drum sequence. Other Unicode grapheme clusters render directly as valid panel
targets.

## Build

Requirements:

- macOS 12 or later
- Xcode 14 or later

Make targets:

```bash
make build         # Release build
make debug         # Debug build
make install       # Build and install to ~/Library/Screen Savers/
make install-debug # Debug install
make uninstall     # Remove the installed saver
make preview       # Open the Screen Saver settings pane
```

Xcode:

1. Open `SplitFlap.xcodeproj`.
2. Select the `SplitFlap` scheme.
3. Build.
4. Copy `Flapline.saver` from the build products into `~/Library/Screen Savers/`.

### Windows

The Windows port builds a native, self-contained `.scr` for x64 or Arm64 with
the [.NET SDK specified in the Windows guide](Windows/README.md#build).

```powershell
.\Windows\build.ps1 -Runtime win-x64
```

See [Windows/README.md](Windows/README.md) for build, install, preview, and
configuration details.

## Website

The public site is intentionally small and static:

```text
website/
```

It is configured for the single canonical domain:

```text
flapline.app
```

No `www` site is planned. For local development, run
`python3 -m http.server 8080 --bind 127.0.0.1 --directory website` and visit
[the preview](http://127.0.0.1:8080). Try the message editor with the keyboard,
including Tab, arrow keys, and Enter. The demo runs entirely in the browser.
Run `node --test scripts/ci/site.test.cjs` to check its behavior. See the
[Pages recovery guide](docs/release/public-launch.md#website) for deployment checks.

## Release Notes For Humans

For public distribution, Flapline should be Developer ID signed and notarized
before release. Unsigned local builds are fine for development, but public
downloads should avoid scary Gatekeeper warnings.

See [docs/release/public-launch.md](docs/release/public-launch.md) for the
domain, signing, website, and release checklist.

## Project Structure

| Path | Purpose |
|---|---|
| `SplitFlap/` | Screensaver source code |
| `SplitFlap/Info.plist` | Bundle metadata and principal class |
| `SplitFlap.xcodeproj` | Xcode project |
| `Windows/` | Native Windows `.scr` host, tests, and build/install scripts |
| `website/` | Static public website for `flapline.app` |
| `scripts/ci/` | Fast, extended, and release validation scripts |
| `docs/release/` | Public launch and release guidance |

## Part of [OMT Global](https://github.com/omt-global)

Flapline is a small father-and-son open-source project with an unnecessary
amount of care put into tiny moving panels.
