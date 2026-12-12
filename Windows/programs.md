# Board programs on Windows

Open Flapline Options (`/c`) and choose a display or the default layout. Pick the display mode on **Board**. Save applies your edits. Cancel discards them.

## Make a loop

Select **Playlist** and paste these lines into **Program** for a one-minute loop that works offline.

```text
clock 20
departures 20
countdown 10
messages 10
```

Each line is a lowercase mode and its duration in seconds, from 5 to 3600. Use up to 64 lines (4 KiB total). You can repeat modes. The playlist follows elapsed time, so a delayed update goes straight to the current slot.

- Use `clock`, `date`, `combined` or `world` with your clock settings. Use `random` for changing letters.
- `messages` uses the selected message source. Use `weather` or `rss` to switch sources for just that slot.
- `countdown`, `departures` and `holiday` also work as standalone display modes.

## Set up local content

**Countdown** uses the event name and local date and time in **Program**. Enter a 24-hour time such as `2028-01-01 00:00`. The board rounds up to the next minute and shows ARRIVED once the event begins.

**Departures** shows your own timetable. The sample rows are fictional. There is no connection to a travel service. On **Program**, enter up to 100 lines (64 KiB total) in time, destination, gate and status order. Keep all four fields.

```text
08:30|Lisbon|A2|BOARDING
09:15|Tokyo|B7|ON TIME
10:40|Lima|C3|DELAYED
```

On small boards, long lines wrap and extra content pages every ten seconds. Allow a long enough slot to see multiple pages.

**Holiday** selects a greeting and palette by local date on January 1, February 14, October 31, December 24–25 and December 31. Other dates use a general greeting. Your usual colors return when the slot ends.

## Optional online content

On **Source**, enter a direct public HTTPS RSS or Atom URL or weather coordinates. Choose the corresponding source in Messages mode or add its slot to the playlist. Leave manual messages for offline use. Previews use local content only.

The feed provider sees your IP address. Keep credentials and private links out of the URL. Redirects are rejected. Feeds must fit in 256 KiB, and the board reads up to 50 titles. A running board requests headlines at most once every 15 minutes. Weather sends coordinates to Open-Meteo and can show Celsius, Fahrenheit or both (default).

## Appearance and comfort

- Try Railway, Airport, Diner, White, Neon or Cyberpunk on **Appearance**. Check the preview with your own messages.
- Choose Mechanical, Rapid or Instant on **Motion**. Reduced motion suppresses flips and movement.
- On **Appearance**, enable night hours with different local start and end times. A range like `22:00` to `07:00` crosses midnight. The board dims and clicks stop until the end time.
- Optional burn-in protection on **Motion** shifts the board slightly and varies brightness. It cannot guarantee against image retention. Neither setting changes your monitor controls.

Playlist, Countdown and Departures stay on this machine. Choose a portable mode before exporting a version 1 layout. Feed URLs, night hours and other program settings stay local.

## Review on a device

1. Save the example loop, reopen Options and check the saved entries. Watch a full cycle, then stop and restart the saver. Try `clock 4` and confirm that Save explains the error.
2. Set a countdown two minutes ahead and watch it reach ARRIVED. Reduce the row count to check departure paging. Switch displays and cancel an edit.
3. Try a night range spanning the current minute with sound enabled. Check the transition back to normal. Compare Rapid and Instant, then enable system reduced motion with protection on.
4. Try a public feed in full screen and check the fallback after an offline restart. Confirm previews make no requests. Switch weather units and check the next weather display.
