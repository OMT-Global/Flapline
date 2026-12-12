using System;
using System.Collections.Generic;
using System.Linq;

namespace Flapline.Windows;

public sealed class MessagePager
{
    private int messageIndex;
    private int start;
    private int end;
    private string? current;
    private string[] glyphs = Array.Empty<string>();

    public string[,] Targets(IReadOnlyList<string> messages, int rows, int columns, bool advance)
    {
        if (rows <= 0 || columns <= 0 || messages.Count == 0)
        {
            return FlaplineCore.TextTargets(Array.Empty<string>(), rows, columns);
        }

        // Retain the first grapheme of the page across resizes. Advance by the
        // length actually shown, even when the next grid has a different size.
        if (advance && current != null)
        {
            if (end == glyphs.Length)
            {
                messageIndex = (messageIndex + 1) % messages.Count;
                start = 0;
            }
            else
            {
                start = end;
            }
        }

        messageIndex %= messages.Count;
        if (current != messages[messageIndex])
        {
            current = messages[messageIndex];
            glyphs = FlaplineCore.TextElements(current).ToArray();
            start = 0;
        }

        var area = FlaplineCore.ContentArea(rows, columns);
        end = Math.Min(start + area.Rows * area.Columns, glyphs.Length);
        return FlaplineCore.Layout(new[] { glyphs[start..end] }, rows, columns);
    }
}
