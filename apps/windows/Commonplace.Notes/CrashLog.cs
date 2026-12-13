using System.Globalization;
using System.Text;

namespace Commonplace.Notes;

/// <summary>
/// Records where the app failed. Exception messages are left out because they
/// can contain note titles or text.
/// </summary>
public static class CrashLog
{
    public static void Write(AppPaths paths, Exception error)
    {
        var report = new StringBuilder();
        for (var current = error; current is not null; current = current.InnerException)
        {
            report.AppendLine(current.GetType().FullName).AppendLine(current.StackTrace);
        }

        var folder = Path.Combine(paths.State, AppConfig.LogFolderName);
        Directory.CreateDirectory(folder);
        var name = string.Create(CultureInfo.InvariantCulture, $"crash-{DateTime.UtcNow:yyyyMMdd-HHmmssfff}.txt");
        File.WriteAllText(Path.Combine(folder, name), report.ToString());
    }
}
