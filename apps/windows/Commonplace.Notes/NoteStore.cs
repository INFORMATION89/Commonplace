using Commonplace.Core;

namespace Commonplace.Notes;

/// <summary>
/// The only door to the note library. Every call that can change a file goes
/// through <see cref="Write{T}"/>.
/// </summary>
public sealed class NoteStore : IDisposable
{
    private readonly Vault vault;

    public NoteStore(AppPaths paths)
    {
        // Opening can move a leftover temporary file, so it counts as a write.
        vault = Write(() => Vault.Open(paths.Library, paths.State));
    }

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

    public void Dispose() => vault.Dispose();

    // Milestone AL-4 wraps this one method in ManagedFileCoordinator.WithAccess.
    private static T Write<T>(Func<T> operation) => operation();
}
