using System.Security.Cryptography;
using System.Text;

namespace Commonplace.Notes;

/// <summary>
/// Where notes live (<see cref="Library"/>) and where private app data lives
/// (<see cref="State"/>). Nothing private is ever written into the library.
/// </summary>
public sealed record AppPaths(string Root)
{
    public string Library => Path.Combine(Root, AppConfig.LibraryFolderName);

    public string State => Path.Combine(Root, AppConfig.StateFolderName);

    /// <summary>The core also moves unfinished writes here.</summary>
    public string Recovered => Path.Combine(State, "recovered");

    /// <summary>PSC's private data. Never synced; same volume as the library.</summary>
    public string PscData => Path.Combine(State, "psc");

    /// <summary>The repository and sign-in settings the user chose.</summary>
    public string SyncSettings => Path.Combine(State, "sync.json");

    /// <summary>Optional developer file that prefills the connect screen.</summary>
    public string SyncDefaults => Path.Combine(State, "sync-defaults.json");

    /// <summary>What the user decided about conflicts: paths and hashes only.</summary>
    public string ConflictDecisions => Path.Combine(State, "sync-decisions.json");

    /// <summary>The conflict copies a finished sync has seen: paths and counts only.</summary>
    public string SeenCopies => Path.Combine(State, "sync-copies.json");

    /// <summary>The same for every process that uses this data folder.</summary>
    public string InstanceKey =>
        "Commonplace-" + Convert.ToHexString(
            SHA256.HashData(Encoding.UTF8.GetBytes(Root.ToUpperInvariant())))[..16];

    public static AppPaths FromEnvironment()
    {
        var chosen = Environment.GetEnvironmentVariable(AppConfig.DataDirectoryVariable);
        var root = string.IsNullOrWhiteSpace(chosen)
            ? Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                AppConfig.DataFolderName)
            : chosen;
        return new AppPaths(Path.TrimEndingDirectorySeparator(Path.GetFullPath(root)));
    }
}
