using System;
using System.IO;

namespace Flapline.Windows;

public sealed class FlipClick
{
    private long next;

    public bool TryPlay(long milliseconds)
    {
        if (milliseconds < next) return false;
        next = milliseconds + 350;
        return true;
    }

    public static bool Enabled(FlaplineSettings settings, bool preview) =>
        !preview && settings.SoundEnabled && settings.SoundVolume > 0;

    // A short, decaying pair of resonances with an initial mechanical tap.
    // Apply gain to 16-bit PCM directly, leaving system audio levels alone.
    public static byte[] Wave(int volume)
    {
        const int rate = 22050;
        const int samples = rate / 24;
        using var stream = new MemoryStream();
        using var writer = new BinaryWriter(stream);
        writer.Write("RIFF"u8);
        writer.Write(36 + 2 * samples);
        writer.Write("WAVEfmt "u8);
        writer.Write(16);
        writer.Write((short)1);
        writer.Write((short)1);
        writer.Write(rate);
        writer.Write(rate * 2);
        writer.Write((short)2);
        writer.Write((short)16);
        writer.Write("data"u8);
        writer.Write(samples * 2);
        var random = new Random(41);
        var gain = Math.Clamp(volume, 0, 100) * 155;
        for (int i = 0; i < samples; ++i)
        {
            var t = (double)i / rate;
            var tap = (random.NextDouble() - 0.5) * Math.Exp(-t * 520);
            var ring = (Math.Sin(t * 4980) + 0.4 * Math.Sin(t * 11540)) * Math.Exp(-t * 148);
            writer.Write((short)(gain * (tap + ring)));
        }
        return stream.ToArray();
    }
}
