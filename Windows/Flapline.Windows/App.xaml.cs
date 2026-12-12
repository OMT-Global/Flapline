using System;
using System.Collections.Generic;
using System.Windows;
using Microsoft.Win32;

namespace Flapline.Windows;

public partial class App : System.Windows.Application
{
    private readonly List<ScreenSaverWindow> windows = new();

    private bool fullScreen;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        var command = ScreenSaverCommand.Parse(e.Args);
        var settings = SettingsStore.Load();

        switch (command.Mode)
        {
            case ScreenSaverMode.Configure:
                new SettingsWindow(settings).ShowDialog();
                Shutdown();
                break;

            case ScreenSaverMode.Preview when command.PreviewHandle != 0:
                ShowWindow(new ScreenSaverWindow(settings.Default.Copy(), command.PreviewHandle));
                break;

            case ScreenSaverMode.FullScreen:
                fullScreen = true;
                SystemEvents.DisplaySettingsChanged += DisplaysChanged;
                RebuildWindows(settings);
                break;

            default:
                new SettingsWindow(settings).ShowDialog();
                Shutdown();
                break;
        }
    }

    private void DisplaysChanged(object? sender, EventArgs args) =>
        Dispatcher.InvokeAsync(() =>
        {
            if (fullScreen) RebuildWindows(SettingsStore.Load());
        });

    private void RebuildWindows(WindowsSettings settings)
    {
        // Close old windows first so their cursor cleanup cannot undo the
        // cursor suppression in the replacement windows.
        var previous = windows.ToArray();
        windows.Clear();
        foreach (var window in previous) window.Close();
        foreach (var screen in System.Windows.Forms.Screen.AllScreens)
            ShowWindow(new ScreenSaverWindow(settings.ForDisplay(screen.DeviceName), screen.Bounds));
        if (windows.Count == 0) Shutdown();
    }

    protected override void OnExit(ExitEventArgs e)
    {
        if (fullScreen) SystemEvents.DisplaySettingsChanged -= DisplaysChanged;
        fullScreen = false;
        base.OnExit(e);
    }

    private void ShowWindow(ScreenSaverWindow window)
    {
        window.ExitRequested += ExitScreenSaver;
        window.Closed += (_, _) =>
        {
            if (windows.Remove(window) && windows.Count == 0)
            {
                Shutdown();
            }
        };
        windows.Add(window);
        window.Show();
    }

    private void ExitScreenSaver()
    {
        foreach (var window in windows.ToArray())
        {
            window.Close();
        }
    }
}
