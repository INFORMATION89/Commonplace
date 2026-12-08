using Commonplace.Core;
using PSC;
using UniffiException = Commonplace.Core.UniffiException;

namespace Commonplace.Notes;

public enum ConflictChoice
{
    KeepBoth,
    KeepThisDevice,
    KeepOther,
}

public enum Resolution
{
    Done,

    /// <summary>A file changed since it was shown. Show the current texts again.</summary>
    Changed,
    Failed,

    /// <summary>The copy has not been through a second sync yet.</summary>
    Held,
}

/// <summary>
/// One conflict as shown: <see cref="Original"/> holds the shared version,
/// <see cref="Copy"/> holds this device's version.
/// </summary>
public sealed record ConflictPair(Conflict Info, NoteContent Original, NoteContent Copy);

/// <summary>Applies the user's choice using ordinary saves and deletes.</summary>
public sealed class ConflictResolver(AppPaths paths, NoteStore store)
{
    /// <summary>
    /// Both texts as they are now, or null when there is no choice to offer:
    /// a file is missing or unreadable, or the copy is not written yet.
    /// </summary>
    public ConflictPair? Open(Conflict conflict)
    {
        var (original, copy) = Remaining(conflict);
        return conflict.Pending || original is null || copy is null
            ? null
            : new ConflictPair(conflict, original, copy);
    }

    /// <summary>Whichever of the two files can still be read.</summary>
    public (NoteContent? Original, NoteContent? Copy) Remaining(Conflict conflict) =>
        (TryRead(conflict.Path), TryRead(conflict.CopyPath));

    /// <summary>Stops listing a conflict that offers no choice. Changes no file.</summary>
    public Resolution Dismiss(Conflict conflict)
    {
        if (conflict.Pending || Open(conflict) is not null)
        {
            return Resolution.Changed;
        }

        try
        {
            ConflictDecisions.Record(paths, conflict);
            return Resolution.Done;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            return Resolution.Failed;
        }
    }

    /// <summary>True while no choice may be applied: sync once more first.</summary>
    public bool IsHeld(Conflict conflict) => ConflictCopies.IsHeld(paths, conflict);

    public Resolution Apply(ConflictPair shown, ConflictChoice choice)
    {
        if (IsHeld(shown.Info))
        {
            return Resolution.Held;
        }

        var current = Open(shown.Info);
        if (current is null
            || current.Original.hash != shown.Original.hash
            || current.Copy.hash != shown.Copy.hash)
        {
            return Resolution.Changed;
        }

        try
        {
            if (choice == ConflictChoice.KeepBoth)
            {
                ConflictDecisions.Record(paths, shown.Info);
                return Resolution.Done;
            }

            // The chosen text is saved first; only then does the copy go.
            if (choice == ConflictChoice.KeepThisDevice
                && store.Save(current.Original.meta.id, current.Copy.text, current.Original.hash)
                    is not SaveResult.Saved)
            {
                return Resolution.Changed;
            }

            store.Trash(current.Copy.meta.id);
            ConflictDecisions.Record(paths, shown.Info);
            return Resolution.Done;
        }
        catch (Exception error) when (error is UniffiException or LibraryBusyException
            or IOException or UnauthorizedAccessException)
        {
            return Resolution.Failed;
        }
    }

    private NoteContent? TryRead(string path)
    {
        try
        {
            return Find(store.List(), path);
        }
        catch (Exception error) when (error is UniffiException or IOException or UnauthorizedAccessException)
        {
            return null;
        }
    }

    private NoteContent? Find(IReadOnlyList<NoteMeta> listed, string path)
    {
        var meta = listed.FirstOrDefault(n => string.Equals(
            n.path.Replace('\\', '/'), path, StringComparison.OrdinalIgnoreCase));
        if (meta is null)
        {
            return null;
        }

        var content = store.Read(meta.id);
        // Two files can carry the same id line. Never act on the wrong one.
        return content.meta.path == meta.path ? content : null;
    }
}
