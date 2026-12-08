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
}

/// <summary>
/// One conflict as shown: <see cref="Original"/> holds the shared version,
/// <see cref="Copy"/> holds this device's version.
/// </summary>
public sealed record ConflictPair(ConflictInfo Info, NoteContent Original, NoteContent Copy);

/// <summary>Applies the user's choice using ordinary saves and deletes.</summary>
public sealed class ConflictResolver(AppPaths paths, NoteStore store)
{
    /// <summary>Both texts as they are now, or null if either file is not there.</summary>
    public ConflictPair? Open(ConflictInfo conflict)
    {
        try
        {
            var listed = store.List();
            var original = Find(listed, conflict.path);
            var copy = Find(listed, conflict.copyPath);
            return original is null || copy is null ? null : new ConflictPair(conflict, original, copy);
        }
        catch (UniffiException)
        {
            return null;
        }
    }

    public Resolution Apply(ConflictPair shown, ConflictChoice choice)
    {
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
                var kept = SyncSettings.Load<HashSet<string>>(paths.KeptConflicts) ?? [];
                kept.Add(shown.Info.copyPath);
                SyncSettings.Store(paths.KeptConflicts, kept);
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
            return Resolution.Done;
        }
        catch (Exception error) when (error is UniffiException or LibraryBusyException
            or IOException or UnauthorizedAccessException)
        {
            return Resolution.Failed;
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
