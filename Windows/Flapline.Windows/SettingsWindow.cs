using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Threading;
using Microsoft.Win32;

namespace Flapline.Windows;

internal sealed class SettingsWindow : Window
{
    private readonly WindowsSettings drafts;
    private readonly ComboBox monitor = new();
    private readonly List<string> devices = [""];
    private readonly Button reset = new() { Content = "Use default" };
    private readonly ComboBox mode = new() { ItemsSource = Enum.GetValues<FlaplineDisplayMode>() };
    private readonly ComboBox theme = new() { ItemsSource = Enum.GetValues<FlaplineTheme>() };
    private readonly ComboBox dateStyle = new() { ItemsSource = Enum.GetValues<DateDisplay>() };
    private readonly TextBox messages = Lines(86);
    private readonly ComboBox source = new() { ItemsSource = Enum.GetValues<MessageSource>() };
    private readonly TextBox messageFile = new() { IsReadOnly = true };
    private readonly TextBox coordinates = new();
    private readonly TextBox rssUrl = new();
    private readonly ComboBox units = new() { ItemsSource = new[] { "Both", "Celsius", "Fahrenheit" } };
    private readonly TextBox playlist = Lines(72);
    private readonly TextBox eventName = new();
    private readonly TextBox eventTime = new();
    private readonly TextBox departures = Lines(72);
    private readonly CheckBox night = new() { Content = "Dim the board and mute clicks at night" };
    private readonly TextBox nightStart = new();
    private readonly TextBox nightEnd = new();
    private readonly CheckBox protection = new() { Content = "Screen protection (vary board position and brightness)" };
    private readonly ComboBox speed = new() { ItemsSource = new[] { "Mechanical", "Rapid", "Instant" } };
    private readonly CheckBox sound = new() { Content = "Play flip clicks in full-screen mode" };
    private readonly Slider volume = Slider(0, 100);
    private readonly TextBox zones = Lines(76);
    private readonly TextBox foreground = new();
    private readonly TextBox background = new();
    private readonly CheckBox idle = new() { Content = "Shuffle idle panels between waves" };
    private readonly CheckBox reduced = new() { Content = "Reduce motion (also follows Windows animations)" };
    private readonly CheckBox use24Hour = new() { Content = "24-hour time" };
    private readonly CheckBox seconds = new() { Content = "Show seconds" };
    private readonly CheckBox padding = new() { Content = "Leading zero on hour" };
    private readonly Slider hold = Slider(FlaplineSettings.MinimumMessageHoldSeconds, FlaplineSettings.MaximumMessageHoldSeconds);
    private readonly Slider interval = Slider(FlaplineSettings.MinimumInterWaveDelaySeconds, FlaplineSettings.MaximumInterWaveDelaySeconds);
    private readonly Slider rows = Slider(FlaplineSettings.MinimumTargetRows, FlaplineSettings.MaximumTargetRows);

    // Match the full-screen window behind the dimmed or shifted board.
    private readonly Border preview = new()
    {
        Background = System.Windows.Media.Brushes.Black,
        Height = 172,
        ClipToBounds = true
    };
    private readonly TextBlock status = new() { TextWrapping = TextWrapping.Wrap, MinHeight = 22 };
    private readonly DispatcherTimer refresh = new() { Interval = TimeSpan.FromMilliseconds(160) };
    private int selected;
    private bool loading;
    private bool changed;

    internal SettingsWindow(WindowsSettings settings)
    {
        drafts = settings;
        Title = "Flapline Options";
        Width = 620;
        Height = Math.Min(720, SystemParameters.WorkArea.Height);
        MinWidth = 440;
        MinHeight = 440;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        SizeChanged += (_, _) => preview.Height = Math.Min(172, ActualHeight * 0.24);

        monitor.Items.Add("Default for all displays");
        foreach (var screen in System.Windows.Forms.Screen.AllScreens)
        {
            devices.Add(screen.DeviceName);
            monitor.Items.Add($"{screen.DeviceName} ({screen.Bounds.Width} × {screen.Bounds.Height})");
        }
        monitor.SelectedIndex = 0;
        monitor.SelectionChanged += (_, _) => SelectDisplay();
        reset.Click += (_, _) =>
        {
            drafts.Overrides.Remove(Device);
            ApplyDraft(drafts.Default);
        };

        var file = new DockPanel();
        var browse = ActionButton("Browse…", PickFile);
        DockPanel.SetDock(browse, Dock.Right);
        file.Children.Add(browse);
        file.Children.Add(Row("Local file", messageFile));

        var tabs = new TabControl();
        tabs.Items.Add(Tab("Board",
            Row("Display mode", mode),
            Hint("Edit playlists, countdowns and departures in Program. Holiday picks a greeting and colors for the local date."),
            Row("Messages", messages),
            Hint("One per line. Try [12345 09:00-17:00] OPEN for weekdays."),
            Row("Board rows", rows)));
        tabs.Items.Add(Tab("Program",
            Row("Playlist", playlist),
            Hint("Enter a mode and 5–3600 seconds per line, e.g. clock 30. Use random, messages, clock, date, combined, world, countdown, departures, holiday, weather or rss. Set the source for messages in Source."),
            Row("Countdown event", eventName),
            Row("Local date and time", eventTime),
            Hint("Use yyyy-MM-dd HH:mm in 24-hour time, e.g. 2030-01-01 00:00."),
            Row("Departures", departures),
            Hint("Enter your own schedule, one trip per line (HH:mm|City|Gate|Status). No live travel data.")));
        tabs.Items.Add(Tab("Source",
            Row("Message source", source),
            file,
            Row("RSS feed (HTTPS)", rssUrl),
            Row("Latitude, longitude", coordinates),
            Row("Weather units", units),
            Hint("For weather, enter coordinates like 51.51, -0.13. Open-Meteo receives them rounded to two decimals. Non-commercial use only."),
            Hint("Full-screen weather and RSS requests reveal your IP address to the provider. Use a public feed. Previews and unavailable sources use manual messages.")));
        tabs.Items.Add(Tab("Clock and date",
            use24Hour, seconds, padding,
            Row("Date format", dateStyle),
            Row("World cities", zones),
            Hint("One IANA zone per line, such as Europe/London. Up to eight cities.")));
        tabs.Items.Add(Tab("Appearance",
            Row("Theme", theme),
            Row("Custom lettering", foreground),
            Row("Custom panels", background),
            Hint("Choose Custom to use these colors. Enter #RRGGBB, such as #FFCC00."),
            night,
            Row("Night starts", nightStart),
            Row("Night ends", nightEnd),
            Hint("Use local 24-hour times (HH:mm). Night can run past midnight.")));
        tabs.Items.Add(Tab("Motion",
            Row("Flip speed", speed),
            Row("Message hold (s)", hold),
            Row("Idle interval (s)", interval),
            idle, reduced, protection, sound, Row("Click volume (%)", volume)));

        var buttons = new WrapPanel { HorizontalAlignment = HorizontalAlignment.Right };
        buttons.Children.Add(ActionButton("Import…", Import));
        buttons.Children.Add(ActionButton("Export…", Export));
        buttons.Children.Add(new Button { Content = "Cancel", IsCancel = true, Width = 80, Margin = new Thickness(4) });
        var save = ActionButton("Save", SaveAndClose);
        save.IsDefault = true;
        buttons.Children.Add(save);

        var root = new DockPanel { Margin = new Thickness(16) };
        var displays = new DockPanel { Margin = new Thickness(0, 0, 0, 10) };
        DockPanel.SetDock(reset, Dock.Right);
        displays.Children.Add(reset);
        displays.Children.Add(Row("Layout for", monitor));
        DockPanel.SetDock(displays, Dock.Top);
        root.Children.Add(displays);
        preview.Margin = new Thickness(0, 0, 0, 12);
        DockPanel.SetDock(preview, Dock.Top);
        root.Children.Add(preview);
        DockPanel.SetDock(buttons, Dock.Bottom);
        root.Children.Add(buttons);
        DockPanel.SetDock(status, Dock.Bottom);
        root.Children.Add(status);
        root.Children.Add(tabs);
        Content = root;

        foreach (var field in new[] { messages, zones, foreground, background, messageFile, coordinates,
            rssUrl, playlist, eventName, eventTime, departures, nightStart, nightEnd })
            field.TextChanged += (_, _) => Edit();
        foreach (var field in new[] { mode, theme, dateStyle, source, units, speed })
            field.SelectionChanged += (_, _) => Edit();
        foreach (var field in new[] { hold, interval, rows, volume })
            field.ValueChanged += (_, _) => Edit();
        foreach (var field in new[] { idle, reduced, use24Hour, seconds, padding, sound, night, protection })
            field.Click += (_, _) => Edit();

        refresh.Tick += (_, _) => RenderDraft();
        Closed += (_, _) =>
        {
            refresh.Stop();
            (preview.Child as SplitFlapBoard)?.Stop();
        };
        ApplyDraft(drafts.Default);
    }

    private string Device => devices[selected];

    private void Edit()
    {
        if (loading) return;
        changed = true;
        reset.IsEnabled = selected != 0;
        refresh.Stop();
        refresh.Start();
    }

    private void SelectDisplay()
    {
        if (loading || monitor.SelectedIndex < 0) return;
        if (!RememberDraft())
        {
            loading = true;
            monitor.SelectedIndex = selected;
            loading = false;
            return;
        }
        selected = monitor.SelectedIndex;
        ApplyDraft(drafts.ForDisplay(Device));
    }

    private void ApplyDraft(FlaplineSettings settings, bool imported = false)
    {
        loading = true;
        mode.SelectedItem = settings.DisplayMode;
        theme.SelectedItem = settings.Theme;
        dateStyle.SelectedItem = settings.DateStyle;
        messages.Text = settings.MessageText;
        source.SelectedItem = settings.Source;
        messageFile.Text = settings.MessageFile;
        coordinates.Text = settings.Coordinates;
        var program = settings.Program;
        rssUrl.Text = program.RssUrl;
        units.SelectedItem = program.Units switch { "celsius" => "Celsius", "fahrenheit" => "Fahrenheit", _ => "Both" };
        playlist.Text = program.Playlist;
        eventName.Text = program.EventName;
        eventTime.Text = program.EventTime;
        departures.Text = program.Departures;
        night.IsChecked = program.NightEnabled;
        nightStart.Text = program.NightStart;
        nightEnd.Text = program.NightEnd;
        protection.IsChecked = program.Protection;
        speed.SelectedItem = program.Speed switch { "rapid" => "Rapid", "instant" => "Instant", _ => "Mechanical" };
        sound.IsChecked = settings.SoundEnabled;
        volume.Value = settings.SoundVolume;
        zones.Text = string.Join(Environment.NewLine, settings.Zones);
        foreground.Text = settings.Foreground;
        background.Text = settings.Background;
        hold.Value = settings.MessageHoldSeconds;
        interval.Value = settings.InterWaveDelaySeconds;
        rows.Value = settings.TargetRows;
        idle.IsChecked = settings.IdleShuffleEnabled;
        reduced.IsChecked = settings.ReducedMotion;
        use24Hour.IsChecked = settings.Use24Hour;
        seconds.IsChecked = settings.ShowSeconds;
        padding.IsChecked = settings.LeadingZero;
        loading = false;
        changed = imported;
        reset.IsEnabled = selected != 0 && (imported || drafts.Overrides.ContainsKey(Device));
        RenderDraft();
    }

    private bool ReadDraft(out FlaplineSettings draft)
    {
        draft = new FlaplineSettings
        {
            DisplayMode = (FlaplineDisplayMode)mode.SelectedItem,
            Theme = (FlaplineTheme)theme.SelectedItem,
            DateStyle = (DateDisplay)dateStyle.SelectedItem,
            MessageText = messages.Text,
            Source = (MessageSource)source.SelectedItem,
            MessageFile = messageFile.Text,
            Coordinates = coordinates.Text.Trim(),
            Program = new BoardProgram
            {
                RssUrl = rssUrl.Text.Trim(),
                Units = ((string)units.SelectedItem).ToLowerInvariant(),
                Playlist = playlist.Text,
                EventName = eventName.Text.Trim(),
                EventTime = eventTime.Text.Trim(),
                Departures = departures.Text,
                NightEnabled = night.IsChecked == true,
                NightStart = nightStart.Text.Trim(),
                NightEnd = nightEnd.Text.Trim(),
                Protection = protection.IsChecked == true,
                Speed = ((string)speed.SelectedItem).ToLowerInvariant()
            },
            SoundEnabled = sound.IsChecked == true,
            SoundVolume = (int)Math.Round(volume.Value),
            Zones = zones.Text.Split(['\n', '\r'], StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries),
            Foreground = foreground.Text.Trim(),
            Background = background.Text.Trim(),
            MessageHoldSeconds = Math.Round(hold.Value),
            InterWaveDelaySeconds = Math.Round(interval.Value),
            TargetRows = (int)Math.Round(rows.Value),
            IdleShuffleEnabled = idle.IsChecked == true,
            ReducedMotion = reduced.IsChecked == true,
            Use24Hour = use24Hour.IsChecked == true,
            ShowSeconds = seconds.IsChecked == true,
            LeadingZero = padding.IsChecked == true
        };
        status.Text = draft.ValidationError() ?? "";
        if (status.Text != "") return false;
        draft.Normalize();
        return true;
    }

    private void RenderDraft()
    {
        refresh.Stop();
        if (!ReadDraft(out var draft)) return;
        (preview.Child as SplitFlapBoard)?.Stop();
        var board = new SplitFlapBoard(draft);
        preview.Child = board;
        board.Start();
        status.Text = selected != 0 && !reset.IsEnabled
            ? "Using the default layout. Editing creates a separate layout for this display."
            : "Preview only. Save applies changes to all edited layouts.";
    }

    private bool RememberDraft()
    {
        if (!changed) return true;
        if (!ReadDraft(out var draft)) return false;
        if (selected == 0) drafts.Default = draft;
        else drafts.Overrides[Device] = draft;
        return true;
    }

    private void SaveAndClose()
    {
        if (!RememberDraft()) return;
        TryFileAction(() =>
        {
            SettingsStore.Save(drafts);
            Close();
        });
    }

    private void PickFile()
    {
        var dialog = new OpenFileDialog { Filter = "Local messages (*.txt, *.json)|*.txt;*.json" };
        if (dialog.ShowDialog(this) != true) return;
        if (MessageSources.ReadFile(dialog.FileName) is null)
        {
            status.Text = "Select a local UTF-8 text or JSON message file up to 256 KiB.";
            return;
        }
        messageFile.Text = dialog.FileName;
        source.SelectedItem = MessageSource.File;
    }

    private void Import()
    {
        var dialog = new OpenFileDialog { Filter = "Flapline layouts (*.json)|*.json" };
        if (dialog.ShowDialog(this) == true)
            TryFileAction(() => ApplyDraft(PortableLayout.Read(dialog.FileName), imported: true));
    }

    private void Export()
    {
        if (!ReadDraft(out var draft)) return;
        TryFileAction(() =>
        {
            var data = PortableLayout.Export(draft);
            var dialog = new SaveFileDialog
            {
                Filter = "Flapline layouts (*.json)|*.json",
                FileName = "Flapline.json",
                Title = "Export layout including manual messages"
            };
            if (dialog.ShowDialog(this) == true) File.WriteAllBytes(dialog.FileName, data);
        });
    }

    private void TryFileAction(Action action)
    {
        try { action(); }
        catch (Exception ex) when (ex is JsonException or InvalidDataException or IOException or UnauthorizedAccessException)
        {
            MessageBox.Show(this, ex is JsonException ? "Choose a valid Flapline layout JSON file." : ex.Message,
                "Flapline", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
    }

    private static Button ActionButton(string label, Action action)
    {
        var button = new Button { Content = label, Margin = new Thickness(4), Width = 80 };
        button.Click += (_, _) => action();
        return button;
    }

    private static TabItem Tab(string label, params FrameworkElement[] fields)
    {
        var form = new StackPanel { Margin = new Thickness(12) };
        foreach (var field in fields)
        {
            field.Margin = new Thickness(0, 5, 0, 5);
            form.Children.Add(field);
        }
        return new TabItem
        {
            Header = label,
            Content = new ScrollViewer { Content = form, VerticalScrollBarVisibility = ScrollBarVisibility.Auto }
        };
    }

    private static TextBlock Hint(string text) => new() { Text = text, TextWrapping = TextWrapping.Wrap };

    private static FrameworkElement Row(string label, Control control)
    {
        var row = new DockPanel();
        var caption = new Label { Content = label, Width = 136, Target = control };
        AutomationProperties.SetLabeledBy(control, caption);
        row.Children.Add(caption);
        if (control is Slider slider)
        {
            var value = new TextBlock { Width = 32, VerticalAlignment = VerticalAlignment.Center };
            value.SetBinding(TextBlock.TextProperty, new System.Windows.Data.Binding("Value") { Source = slider, StringFormat = "0" });
            DockPanel.SetDock(value, Dock.Right);
            row.Children.Add(value);
        }
        row.Children.Add(control);
        return row;
    }

    private static TextBox Lines(double height) => new()
    {
        AcceptsReturn = true,
        Height = height,
        VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
        TextWrapping = TextWrapping.Wrap
    };

    private static Slider Slider(double minimum, double maximum) => new()
    {
        Minimum = minimum,
        Maximum = maximum,
        TickFrequency = 1,
        IsSnapToTickEnabled = true
    };
}
