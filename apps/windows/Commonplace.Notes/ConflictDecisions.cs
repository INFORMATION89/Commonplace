using System.Security.Cryptography;
using PSC;

namespace Commonplace.Notes;

/// <summary>A conflict that still waits for the user.</summary>
/// <param name="Path">Where the shared version was.</param>
/// <param name="CopyPath">Where this device's version was put.</param>
/// <param name="Pending">PSC has not written the copy yet.</param>
/// <param name="Records">How many times PSC has recorded this pair of paths.</param>
public sealed record Conflict(string Path, string CopyPath, bool Pending, int Records);

/// <summary>
/// What the user decided, kept in the private state folder: paths and hashes,
/// never note text. PSC never clears its conflict records, so a conflict waits
/// until a decision here still matches it (D-026). Any doubt counts it.
/// </summary>
internal static class ConflictDecisions
{
    private const string Absent = "absent";
    private const string Unreadable = "unreadable";

    private sealed record Decision(string Path, string CopyPath, int Records, string Copy);

    internal static IReadOnlyList<Conflict> Waiting(AppPaths paths, IEnumerable<ConflictInfo> records)
    {
        var decided = Load(paths);
        return Recorded(records)
            .Where(c => c.Pending
                || !decided.Contains(new Decision(c.Path, c.CopyPath, c.Records, Fingerprint(paths, c.CopyPath))))
            .ToList();
    }

    /// <summary>Every conflict PSC recorded, decided or not.</summary>
    internal static IEnumerable<Conflict> Recorded(IEnumerable<ConflictInfo> records) =>
        records
            .GroupBy(r => (r.path, r.copyPath))
            .Select(g => new Conflict(g.Key.path, g.Key.copyPath, g.Any(r => r.pending), g.Count()));

    /// <summary>
    /// Holds while PSC records no further conflict for these paths and the file
    /// at the copy's path stays as it is now (or stays absent).
    /// </summary>
    internal static void Record(AppPaths paths, Conflict conflict)
    {
        var decided = Load(paths);
        decided.RemoveWhere(d => d.Path == conflict.Path && d.CopyPath == conflict.CopyPath);
        decided.Add(new Decision(
            conflict.Path, conflict.CopyPath, conflict.Records, Fingerprint(paths, conflict.CopyPath)));
        SyncSettings.Store(paths.ConflictDecisions, decided);
    }

    // A file that cannot be read loads as no decisions, so every conflict counts.
    private static HashSet<Decision> Load(AppPaths paths) =>
        SyncSettings.Load<HashSet<Decision>>(paths.ConflictDecisions) ?? [];

    private static string Fingerprint(AppPaths paths, string name)
    {
        try
        {
            using var file = File.OpenRead(System.IO.Path.Combine(paths.Library, name));
            return Convert.ToHexString(SHA256.HashData(file));
        }
        catch (Exception error) when (error is FileNotFoundException or DirectoryNotFoundException)
        {
            return Absent;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            return Unreadable;
        }
    }
}
