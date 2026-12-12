# Mac board layouts

Open Flapline Options and select the default layout or one of the connected displays. Editing a specific display creates an override. Select **Use default** to remove it. Changing screens keeps pending edits in the sheet. Save applies all edits and Cancel discards them. An unrecognized display inherits the default. The macOS settings thumbnail uses the default as well.

The preview redraws locally as you edit. It uses the manual fallback for remote messages and never starts a feed. Choose **Custom** under Style to edit the lettering and panel colors, or choose any built-in theme to restore its palette. Reduce motion disables flips and idle drift while the board continues to update. The macOS accessibility preference also enables this behavior.

The Clock tab supports 12-hour and 24-hour time, leading zeros and seconds. Automatic shows the date in Date mode, and both weekday and date under the combined clock. For World Clocks, enter one to eight comma-separated time zones such as America/Chicago, Europe/London and Asia/Tokyo. Cities follow their local daylight-saving rules. Extra cities rotate in ten-second groups. Increase Board rows if the time wraps.

Export saves the selected layout as Flapline v1 JSON. The file contains the manually typed messages, display mode, theme, density, timing, clock preferences, idle shuffle and reduced motion. A custom theme adds colors and a world clock adds time zones. The file excludes monitor assignments, source URLs, feed content and machine-specific settings. Review your manual messages before sharing. Import loads a preview using the manual source and resets settings outside the portable format for the selected layout. Save to keep it.

## Verification

- Choose World Clocks, try an invalid zone, and confirm Save explains the error. Enter valid zones and check the preview.
- Change colors, rows and mode on a second display, then Cancel. Reopening Options should show the original values.
- Repeat with Save and confirm each monitor uses its own board. Disconnect the second display and verify the remaining display. Reconnect and check its assignment.
- Export a layout, import it into another display and confirm the preview changes. Cancel and verify that no settings changed.
- Enable Reduce motion in macOS Accessibility while the saver is visible. Check for static updates without idle shuffling.

See [Board programs](mac-programs.md) for playlists, countdowns, local departures, holiday greetings, news feeds and night hours.
