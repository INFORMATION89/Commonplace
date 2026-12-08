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
