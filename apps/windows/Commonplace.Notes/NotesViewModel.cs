using System.Collections.ObjectModel;
using Commonplace.Core;
using CommunityToolkit.Mvvm.ComponentModel;

namespace Commonplace.Notes;

/// <summary>The note list and the one open note.</summary>
public sealed class NotesViewModel : ObservableObject
{
    private readonly NoteStore store;
    private NoteContent? open; // The open note as last read from or written to disk.
    private string editorText = string.Empty;
    private bool readOnly;
    private bool writesHeld;
    private NoteItem? selected;
    private SaveState state;
    private Notice? notice;

    public NotesViewModel(NoteStore store) => this.store = store;

    /// <summary>The editor must now show this text.</summary>
    public event Action<string>? DocumentReplaced;

    public ObservableCollection<NoteItem> Notes { get; } = [];

    public NoteItem? Selected => selected;

    public SaveState State
    {
        get => state;
        private set
        {
            if (SetProperty(ref state, value))
            {
                OnPropertyChanged(nameof(StateText));
            }
        }
    }

    public string StateText => State switch
    {
        SaveState.Saved => "Saved",
        SaveState.Saving => "Saving…",
        SaveState.Failed => "Not saved",
        SaveState.Conflict => "Conflict: saved as a copy",
        SaveState.Waiting => "Will save after sync",
        _ => string.Empty,
    };

    public Notice? Notice
    {
        get => notice;
        private set => SetProperty(ref notice, value);
    }

    public bool HasOpenNote => open is not null;

    public string OpenTitle => open?.meta.title ?? string.Empty;

    public bool IsReadOnly => readOnly;

    /// <summary>True while a sync runs: typing continues, nothing is written.</summary>
    public bool WritesHeld => writesHeld;

    public void HoldWrites()
    {
        writesHeld = true;
        OnPropertyChanged(nameof(WritesHeld));
    }

    public void ReleaseWrites()
    {
        writesHeld = false;
        if (State == SaveState.Waiting)
        {
            State = HasUnsavedChanges ? SaveState.Saving : SaveState.Saved;
        }

        OnPropertyChanged(nameof(WritesHeld));
    }

    public bool HasUnsavedChanges =>
        open is not null && !readOnly && editorText != LineEndings.ForEditor(open.text);

    public void DismissNotice() => Notice = null;

    public void Load() => Attempt("Your notes could not be listed", ReloadList);

    public bool OpenNote(string id)
    {
        if (open?.meta.id == id)
        {
            return true;
        }

        var opened = SavedForLeaving() && Attempt("The note could not be opened", () =>
        {
            Show(store.Read(id));
            State = SaveState.Saved;
        });
        SelectOpenNote();
        return opened;
    }

    public bool NewNote() =>
        !writesHeld && SavedForLeaving() && Attempt("A new note could not be created", () =>
        {
            Show(store.Create());
            State = SaveState.Saved;
            ReloadList();
        });

    /// <summary>Call whenever the editor's text may have changed.</summary>
    public void Edit(string text)
    {
        var next = LineEndings.ForEditor(text);
        if (open is null || readOnly || next == editorText)
        {
            return;
        }

        editorText = next;
        State = !HasUnsavedChanges ? SaveState.Saved
            : writesHeld ? SaveState.Waiting
            : SaveState.Saving;
    }

    /// <summary>
    /// The editor could not hold this note's text exactly, so saving it would
    /// change characters the user did not touch.
    /// </summary>
    public void MakeReadOnly()
    {
        readOnly = true;
        OnPropertyChanged(nameof(IsReadOnly));
        Notice = new Notice(
            NoticeKind.Warning,
            "Opened read-only",
            "This note has characters the editor cannot keep exactly. It is left untouched.");
    }

    public SaveOutcome Save()
    {
        if (!HasUnsavedChanges)
        {
            return SaveOutcome.Clean;
        }

        if (writesHeld)
        {
            State = SaveState.Waiting;
            return SaveOutcome.Deferred;
        }

        var current = open!;
        var outcome = SaveOutcome.Failed;
        var done = Attempt("Not saved yet. Press Ctrl+S to try again", () =>
        {
            var text = LineEndings.ForFile(current.text, editorText);
            SaveResult result;
            try
            {
                result = store.Save(current.meta.id, text, current.hash);
            }
            catch (LibraryBusyException)
            {
                State = SaveState.Waiting;
                outcome = SaveOutcome.Deferred;
                return;
            }

            switch (result)
            {
                case SaveResult.Saved saved:
                    Accept(saved.note);
                    State = SaveState.Saved;
                    if (Notice?.Kind == NoticeKind.Error)
                    {
                        Notice = null;
                    }

                    outcome = SaveOutcome.Saved;
                    break;
                case SaveResult.Conflict conflict:
                    Show(conflict.copy);
                    State = SaveState.Conflict;
                    Notice = new Notice(
                        NoticeKind.Warning,
                        "This note changed outside the app",
                        $"Your version was saved as a separate note, “{conflict.copy.meta.title}” "
                        + $"(file {conflict.copy.meta.path}). “{current.meta.title}” was left as it is.");
                    outcome = SaveOutcome.Conflict;
                    break;
            }
        });

        if (!done)
        {
            State = SaveState.Failed;
        }
        else if (outcome == SaveOutcome.Conflict)
        {
            Attempt("Your notes could not be listed", ReloadList);
        }

        return outcome;
    }

    /// <summary>
    /// Last resort when closing after a failed save. False, with an error
    /// notice, if even this fails: the app must then stay open.
    /// </summary>
    public bool KeepRecoveryCopy()
    {
        if (!HasUnsavedChanges)
        {
            return true;
        }

        try
        {
            store.KeepRecoveryCopy(LineEndings.ForFile(open!.text, editorText));
            return true;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            Notice = new Notice(
                NoticeKind.Error,
                "Your text could not be kept",
                "Nothing was saved. Copy your text somewhere safe before closing.");
            return false;
        }
    }

    /// <summary>Set by sync: notes that must not be removed or renamed yet.</summary>
    internal Func<string, bool>? IsHeld { get; set; }

    /// <summary>
    /// Set by sync: connected, but no sync has finished yet. A note removed or
    /// renamed now would come back with the first sync (D-030).
    /// </summary>
    internal Func<bool>? AwaitsFirstSync { get; set; }

    private bool Held(string failureTitle, string syncFirst)
    {
        if (AwaitsFirstSync?.Invoke() == true)
        {
            Notice = null; // Shown again even if it says the same as last time.
            Notice = new Notice(NoticeKind.Warning, failureTitle, syncFirst) { OffersSync = true };
            return true;
        }

        if (IsHeld?.Invoke(open!.meta.path) != true)
        {
            return false;
        }

        Notice = new Notice(NoticeKind.Warning, failureTitle, ConflictCopies.Held);
        return true;
    }

    public bool Rename(string title)
    {
        // After a conflict the open note is the copy, not the one being renamed.
        if (open is null || writesHeld || !SavedInPlace() || Held("The note was not renamed", SyncMessages.SyncBeforeChange))
        {
            return false;
        }

        return Attempt("The note was not renamed", () =>
        {
            var meta = store.Rename(open.meta.id, title);
            open = open with { meta = meta };
            OnPropertyChanged(nameof(OpenTitle));
            ReloadList();
        });
    }

    public bool Delete()
    {
        if (open is null || writesHeld || !SavedInPlace() || Held("The note was not deleted", SyncMessages.SyncBeforeDeletion))
        {
            return false;
        }

        return Attempt("The note was not deleted", () =>
        {
            store.Trash(open.meta.id);
            Close();
            ReloadList();
        });
    }

    /// <summary>Picks up changes made outside the app.</summary>
    public void Refresh()
    {
        if (writesHeld)
        {
            return; // The sync's end refreshes.
        }

        if (HasUnsavedChanges)
        {
            Save(); // Turns an outside change into a conflict copy.
        }

        Attempt("Your notes could not be refreshed", () =>
        {
            ReloadList();
            if (open is null || HasUnsavedChanges)
            {
                return;
            }

            try
            {
                var latest = Reread(open.meta);
                if (latest.hash != open.hash)
                {
                    Show(latest);
                    State = SaveState.Saved;
                }
                else
                {
                    open = latest;
                    OnPropertyChanged(nameof(OpenTitle));
                }

                SelectOpenNote();
            }
            catch (VaultException.NotFound)
            {
                var title = open.meta.title;
                Close();
                SelectOpenNote();
                Notice = new Notice(
                    NoticeKind.Warning,
                    "The open note is gone",
                    $"“{title}” was moved or deleted outside the app.");
            }
        });
    }

    /// <summary>False if showing another note now would drop typed text.</summary>
    private bool SavedForLeaving() => Save() is not (SaveOutcome.Failed or SaveOutcome.Deferred);

    private bool SavedInPlace() => Save() is SaveOutcome.Clean or SaveOutcome.Saved;

    /// <summary>
    /// A note that had no id line gets one when another device first edits it,
    /// so its temporary id stops matching. The same file is still the same note.
    /// </summary>
    private NoteContent Reread(NoteMeta note)
    {
        try
        {
            return store.Read(note.id);
        }
        catch (VaultException.NotFound)
        {
            var samePath = store.List().FirstOrDefault(n => n.path == note.path);
            if (samePath is null)
            {
                throw;
            }

            return store.Read(samePath.id);
        }
    }

    private void Show(NoteContent note)
    {
        open = note;
        readOnly = false;
        editorText = LineEndings.ForEditor(note.text);
        OnOpenNoteChanged();
    }

    private void Close()
    {
        open = null;
        readOnly = false;
        editorText = string.Empty;
        State = SaveState.None;
        OnOpenNoteChanged();
    }

    private void OnOpenNoteChanged()
    {
        OnPropertyChanged(nameof(HasOpenNote));
        OnPropertyChanged(nameof(OpenTitle));
        OnPropertyChanged(nameof(IsReadOnly));
        DocumentReplaced?.Invoke(editorText);
    }

    private void Accept(NoteContent saved)
    {
        // The core adds the id line on a note's first edit.
        if (LineEndings.ForEditor(saved.text) != editorText)
        {
            Show(saved);
        }
        else
        {
            open = saved;
        }

        Notes.FirstOrDefault(n => n.Id == saved.meta.id)?.Update(saved.meta);
    }

    private void ReloadList()
    {
        var latest = store.List();
        for (var i = 0; i < latest.Count; i++)
        {
            var found = i;
            while (found < Notes.Count && Notes[found].Id != latest[i].id)
            {
                found++;
            }

            if (found == Notes.Count)
            {
                Notes.Insert(i, new NoteItem(latest[i]));
                continue;
            }

            if (found != i)
            {
                Notes.Move(found, i);
            }

            Notes[i].Update(latest[i]);
        }

        while (Notes.Count > latest.Count)
        {
            Notes.RemoveAt(Notes.Count - 1);
        }

        SelectOpenNote();
    }

    private void SelectOpenNote()
    {
        selected = open is null ? null : Notes.FirstOrDefault(n => n.Id == open.meta.id);
        // Raised even when unchanged: the list control may have moved on its own.
        OnPropertyChanged(nameof(Selected));
    }

    private bool Attempt(string failureTitle, Action action)
    {
        try
        {
            action();
            return true;
        }
        catch (UniffiException error)
        {
            Notice = new Notice(NoticeKind.Error, failureTitle, Describe(error));
            return false;
        }
        catch (LibraryBusyException)
        {
            Notice = new Notice(NoticeKind.Warning, failureTitle, "A sync is running. Try again when it ends.");
            return false;
        }
    }

    private static string Describe(UniffiException error) => error switch
    {
        VaultException.InvalidName name => $"That name can't be used: {name.reason}.",
        VaultException.AlreadyExists => "A note with that name already exists.",
        VaultException.NotFound => "The note could not be found. It may have been moved or deleted.",
        VaultException.NotText => "This file isn't plain UTF-8 text, so Commonplace leaves it untouched.",
        VaultException.UnsafePath => "The path leads outside the notes folder or through a link.",
        VaultException.Io io => $"The file system refused: {io.detail}",
        _ => "The notes engine hit an unexpected problem. Restart the app.",
    };
}
