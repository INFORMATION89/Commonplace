using Commonplace.Core;
using CommunityToolkit.Mvvm.ComponentModel;

namespace Commonplace.Notes;

/// <summary>One row of the note list.</summary>
public sealed class NoteItem : ObservableObject
{
    private string title = string.Empty;
    private string detail = string.Empty;

    public NoteItem(NoteMeta meta)
    {
        Id = meta.id;
        Update(meta);
    }

    public string Id { get; }

    public string Title
    {
        get => title;
        private set => SetProperty(ref title, value);
    }

    /// <summary>When the note changed, and its folder if it is in one.</summary>
    public string Detail
    {
        get => detail;
        private set => SetProperty(ref detail, value);
    }

    public void Update(NoteMeta meta)
    {
        Title = meta.title;
        var changed = DateTimeOffset.FromUnixTimeMilliseconds(meta.modifiedMs).LocalDateTime;
        var slash = meta.path.LastIndexOf('/');
        Detail = slash < 0 ? $"{changed:g}" : $"{changed:g} · {meta.path[..slash]}";
    }
}
