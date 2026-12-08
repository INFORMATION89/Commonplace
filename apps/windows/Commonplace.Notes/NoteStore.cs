using System.Text;
using Commonplace.Core;
using PSC;

namespace Commonplace.Notes;

/// <summary>A sync holds the library right now. Nothing was changed; try again.</summary>
public sealed class LibraryBusyException : Exception
{
    public LibraryBusyException()
        : base("The note library is in use by a sync.")
    {
    }
}

/// <summary>
/// The only door to the note library. Every call that can change a file goes
/// through <see cref="Write{T}"/>, which holds the same lease PSC holds while
/// it syncs.
/// </summary>
public sealed class NoteStore : IDisposable
{
    private readonly Vault vault;
    private readonly AppPaths paths;

    /// <param name="paths">Where notes and private data live.</param>
    /// <param name="testSharedFolders">
    /// Extra folders for the folder route, which only automated tests use.
    /// </param>
    public NoteStore(AppPaths paths, params string[] testSharedFolders)
    {
        this.paths = paths;
        Directory.CreateDirectory(paths.Library);
        Directory.CreateDirectory(paths.PscData);
        ManagedDirectories = [paths.Library, paths.PscData, .. testSharedFolders];
        Files = new ManagedFileCoordinator(ManagedDirectories);
        // Opening can move a leftover temporary file, so it counts as a write.
        vault = Write(() => Vault.Open(paths.Library, paths.State));
    }

    /// <summary>The one coordinator of this process. PSC must be given this one.</summary>
    public ManagedFileCoordinator Files { get; }

    public IReadOnlyList<string> ManagedDirectories { get; }

    public IReadOnlyList<NoteMeta> List() => vault.ListNotes();

    public NoteContent Read(string id) => vault.ReadNote(id);

    public NoteContent Create(string? title = null) => Write(() => vault.CreateNote(title));

    public SaveResult Save(string id, string text, string baseHash) =>
        Write(() => vault.SaveNote(id, text, baseHash));

    public NoteMeta Rename(string id, string title) => Write(() => vault.RenameNote(id, title));

    public void Trash(string id) => Write(() =>
    {
        vault.TrashNote(id);
        return true;
    });

    /// <summary>
    /// Keeps text that could not be saved to its note, outside the library.
    /// Returns the new file's path.
    /// </summary>
    public string KeepRecoveryCopy(string text)
    {
        Directory.CreateDirectory(paths.Recovered);
        var name = $"unsaved-{DateTime.UtcNow:yyyyMMdd-HHmmss}-{Guid.NewGuid():N}.md";
        var path = Path.Combine(paths.Recovered, name);
        using var file = new FileStream(path, FileMode.CreateNew);
        file.Write(Encoding.UTF8.GetBytes(text));
        file.Flush(flushToDisk: true);
        return path;
    }

    public void Dispose() => vault.Dispose();

    private T Write<T>(Func<T> operation)
    {
        // Acquire never waits: a refusal means "busy", and nothing has happened.
        var lease = Files.Acquire([paths.Library]) ?? throw new LibraryBusyException();
        try
        {
            return operation();
        }
        finally
        {
            Files.Release(lease);
        }
    }
}
