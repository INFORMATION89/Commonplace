using PSC;

namespace Commonplace.Notes;

/// <summary>
/// What the user reads about sync. Built only from PSC's error types and from
/// counts, never from an exception's text, a path or a name: those can carry
/// tokens or note titles.
/// </summary>
public static class SyncMessages
{
    public const string SignInAgain = "Sign in again.";

    public const string SyncBeforeDeletion = "Sync once first, so this deletion reaches your other devices.";

    public const string SyncBeforeChange = "Sync once first, so this change reaches your other devices.";

    public const string NothingToJoin =
        "There is nothing to join yet. Set up your first device first, then connect this one. Your notes are safe.";

    public const string Stopping = "Stopping… If the last upload has already started, it will finish first.";

    public static string Describe(PscException error) => error switch
    {
        PscException.Offline => "You're offline. Your notes are safe; sync when you're back online.",
        PscException.AuthExpired => SignInAgain,
        PscException.CredentialStorage =>
            "Windows Credential Manager could not be used, so the sign-in cannot be kept.",
        PscException.GuardUnavailable or PscException.SyncInProgress => "Busy, try again.",
        PscException.ConfirmationRequired => "Many deletions are waiting for your approval.",
        PscException.StaleDeletionBatch => "The deletions changed. Sync again to review them.",
        PscException.UpdateRequired => "Update Commonplace: the shared copy uses a newer format.",
        PscException.RouteMismatch =>
            "These notes are set up for another connection. Reconnect to the same one, or disconnect first.",
        PscException.WrongScope =>
            "This sync data belongs to another shared copy. Reconnect to that one, or disconnect first.",
        PscException.PendingRecovery => "An earlier sync must finish first. Press Sync now.",
        PscException.RateLimited => "GitHub is limiting requests. Wait a while, then sync again.",
        PscException.QuotaExceeded => "The shared storage is full.",
        PscException.PermissionDenied =>
            "GitHub refused access. Check that the app is installed on this repository.",
        PscException.PublicRepoRejected => "That repository is public. Use a private repository.",
        PscException.FileTooLarge => "A note is too large to sync.",
        PscException.FolderNameConflict => "That place is already used by another app.",
        PscException.InvalidConfig => "Check the connection details and try again.",
        PscException.NotConnected => "Not connected. Connect first.",
        PscException.Cancelled => "The sync was stopped before it finished. Your notes are safe.",
        PscException.CorruptMetadata => "The shared copy's sync records are damaged. Nothing was changed.",
        PscException.StorageException => "Sync could not read or write on this device. Your notes are safe.",
        PscException.LocalCleanupFailed => "Some sync data could not be removed from this device.",
        PscException.ProviderException => "GitHub returned an error. Try again later.",
        _ => "Sync failed. Your notes are safe on this device.",
    };

    /// <summary>
    /// PSC says "cancelled" although nobody pressed Stop: its time limit, or
    /// something it does not tell apart.
    /// </summary>
    public static string StoppedOnItsOwn(TimeSpan after)
    {
        var seconds = Math.Max(1, (long)Math.Ceiling(after.TotalSeconds));
        var unit = seconds == 1 ? "second" : "seconds";
        return $"The sync stopped on its own after {seconds} {unit}. Your notes are safe. Try again.";
    }

    public static string Summarize(SyncReport report)
    {
        var parts = new List<string>
        {
            $"Sent {report.uploaded}, received {report.downloaded}, "
            + $"removed {report.deleted}, renamed {report.renamed}.",
        };
        if (report.conflicts.Length > 0)
        {
            parts.Add($"Conflicts: {report.conflicts.Length}. Both versions were kept.");
        }

        if (report.unavailableFiles.Length > 0)
        {
            parts.Add("Shared copy disappeared; your copy was kept.");
        }

        if (report.unsupportedFiles.Length > 0)
        {
            parts.Add($"Files not synced: {report.unsupportedFiles.Length}.");
        }

        if (report.incompleteListing || report.staleFullReconcile)
        {
            parts.Add("Not everything could be checked. Sync again.");
        }

        return string.Join(" ", parts);
    }
}
