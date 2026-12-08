namespace Commonplace.Notes;

/// <summary>The app's configurable values.</summary>
public static class AppConfig
{
    /// <summary>How long typing must pause before the note is saved.</summary>
    public static readonly TimeSpan AutosaveDelay = TimeSpan.FromMilliseconds(800);

    /// <summary>Environment variable that moves all app data, for testing.</summary>
    public const string DataDirectoryVariable = "COMMONPLACE_DATA_DIR";

    public const string DataFolderName = "Commonplace";
    public const string LibraryFolderName = "Library";
    public const string StateFolderName = "State";
    public const string LogFolderName = "logs";
}
