using System;
using System.IO;
using System.Text.Json;

namespace Flapline.Windows;

internal static class SettingsStore
{
    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true
    };

    private static string SettingsPath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "Flapline",
        "settings.json"
    );

    public static WindowsSettings Load()
    {
        try
        {
            if (File.Exists(SettingsPath))
            {
                return WindowsSettings.Parse(File.ReadAllText(SettingsPath));
            }
        }
        catch (JsonException)
        {
            // A corrupt local preference file should not prevent the saver from starting.
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            // Fall back to defaults when the profile is temporarily unavailable.
        }

        return new WindowsSettings();
    }

    public static void Save(WindowsSettings settings)
    {
        var directory = Path.GetDirectoryName(SettingsPath)!;
        Directory.CreateDirectory(directory);

        var temporaryPath = SettingsPath + ".tmp";
        File.WriteAllText(temporaryPath, JsonSerializer.Serialize(settings, JsonOptions));
        File.Move(temporaryPath, SettingsPath, overwrite: true);
    }
}
