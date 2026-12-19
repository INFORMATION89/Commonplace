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

    // Sync, per docs/specs/SYNC_CONTRACT.md.
    public const string SyncAppId = "commonplace";
    public const string SyncAppName = "Commonplace";
    public const string SyncFolderName = "commonplace";
    public const uint SyncFormat = 1;
    public const string AppVersion = "0.1.0";
    public const string DefaultDeviceLabel = "Windows PC";
    public const string CredentialService = "org.commonplace.windows";

    /// <summary>The longest one sync may run before it stops safely.</summary>
    public const ulong SyncBudgetMilliseconds = 120_000;

    /// <summary>How long closing waits for a sync to stop safely.</summary>
    public static readonly TimeSpan SyncStopTimeout = TimeSpan.FromSeconds(10);

    public static readonly string[] SyncExtensions = [".md"];

    /// <summary>This list replaces PSC's, so PSC's own defaults are repeated.</summary>
    public static readonly string[] SyncIgnoredNames =
        [".DS_Store", "Thumbs.db", "desktop.ini", "~$*", "*.tmp", ".~lock.*", ".cp-tmp-*"];
}
