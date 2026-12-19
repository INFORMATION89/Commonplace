namespace Commonplace.Notes;

public enum NoticeKind
{
    Information,
    Warning,
    Error,
}

/// <summary>Something the user needs to be told.</summary>
public sealed record Notice(NoticeKind Kind, string Title, string Message)
{
    /// <summary>A sync is what the user needs next: offer the button.</summary>
    public bool OffersSync { get; init; }
}

public enum SaveState
{
    None,
    Saved,
    Saving,
    Failed,
    Conflict,

    /// <summary>The text is in memory and is saved as soon as the sync ends.</summary>
    Waiting,
}

public enum SaveOutcome
{
    /// <summary>There was nothing to save.</summary>
    Clean,
    Saved,

    /// <summary>The file had changed elsewhere; the text went into a copy.</summary>
    Conflict,
    Failed,

    /// <summary>A sync holds the library. The text is still in the editor, unsaved.</summary>
    Deferred,
}
