namespace Commonplace.Notes;

/// <summary>
/// The WinUI text box turns every line break into a single "\r". These keep the
/// file's own line breaks everywhere the user did not type.
/// </summary>
public static class LineEndings
{
    private const string DefaultBreak = "\n";

    /// <summary>The text as the editor holds it.</summary>
    public static string ForEditor(string text) => text.Replace("\r\n", "\r").Replace('\n', '\r');

    /// <summary>
    /// The text to save: <paramref name="original"/> with only the part the user
    /// changed replaced. Unchanged text keeps its exact bytes.
    /// </summary>
    public static string ForFile(string original, string edited)
    {
        var before = ForEditor(original);
        var after = ForEditor(edited);
        if (before == after)
        {
            return original;
        }

        var shortest = Math.Min(before.Length, after.Length);
        var prefix = 0;
        while (prefix < shortest && before[prefix] == after[prefix])
        {
            prefix++;
        }

        var suffix = 0;
        while (suffix < shortest - prefix && before[^(suffix + 1)] == after[^(suffix + 1)])
        {
            suffix++;
        }

        var lineBreak = MainBreak(original);
        var result = string.Concat(
            original.AsSpan(0, OriginalIndex(original, prefix)),
            after[prefix..^suffix].Replace("\r", lineBreak),
            original.AsSpan(OriginalIndex(original, before.Length - suffix)));

        // A "\r" next to a kept "\n" would merge two breaks into one.
        return ForEditor(result) == after ? result : after.Replace("\r", lineBreak);
    }

    private static int OriginalIndex(string original, int editorIndex)
    {
        var index = 0;
        for (var seen = 0; seen < editorIndex; seen++)
        {
            index += original.AsSpan(index).StartsWith("\r\n") ? 2 : 1;
        }

        return index;
    }

    private static string MainBreak(string text)
    {
        int crlf = 0, lf = 0, cr = 0;
        for (var i = 0; i < text.Length; i++)
        {
            if (text[i] == '\r' && i + 1 < text.Length && text[i + 1] == '\n')
            {
                crlf++;
                i++;
            }
            else if (text[i] == '\n')
            {
                lf++;
            }
            else if (text[i] == '\r')
            {
                cr++;
            }
        }

        if (crlf > 0 && crlf >= lf && crlf >= cr)
        {
            return "\r\n";
        }

        return cr > lf ? "\r" : DefaultBreak;
    }
}
