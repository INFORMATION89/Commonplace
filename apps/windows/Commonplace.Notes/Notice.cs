namespace Commonplace.Notes;

public enum NoticeKind
{
    Warning,
    Error,
}

/// <summary>Something the user needs to be told.</summary>
public sealed record Notice(NoticeKind Kind, string Title, string Message);

public enum SaveState
{
    None,
    Saved,
    Saving,
    Failed,
    Conflict,
}

public enum SaveOutcome
{
    /// <summary>There was nothing to save.</summary>
    Clean,
    Saved,

    /// <summary>The file had changed elsewhere; the text went into a copy.</summary>
    Conflict,
    Failed,
}
