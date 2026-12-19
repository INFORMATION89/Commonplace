namespace Commonplace.Notes;

/// <summary>
/// PSC does not index a new conflict copy until a later sync has seen it, so a
/// copy removed before then stays on the other devices (D-027). This keeps which
/// copies a finished sync has seen. Every other copy is held, so an absent or
/// unreadable file holds them all.
/// </summary>
internal static class ConflictCopies
{
    internal const string Held = "This copy is still being synced. Sync once more, then try again.";

    private sealed record Seen(string Path, string CopyPath, int Records);

    internal static bool IsHeld(AppPaths paths, Conflict conflict) =>
        SyncSettings.Load<HashSet<Seen>>(paths.SeenCopies)?.Contains(Key(conflict)) != true;

    internal static void Remember(AppPaths paths, IEnumerable<Conflict> seen)
    {
        try
        {
            SyncSettings.Store(paths.SeenCopies, seen.Select(Key).ToHashSet());
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            // The copies stay held until a later sync can write this.
        }
    }

    private static Seen Key(Conflict conflict) => new(conflict.Path, conflict.CopyPath, conflict.Records);
}
