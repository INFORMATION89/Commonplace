using System.Text.Json;

namespace Commonplace.Notes;

/// <summary>
/// What the user entered to connect, plus the last sync shown. Kept in the
/// private state folder. It holds no secret: tokens stay in Credential Manager.
/// </summary>
public sealed record SyncSettings
{
    public string Owner { get; init; } = string.Empty;

    public string Repository { get; init; } = string.Empty;

    /// <summary>Empty means the repository's default branch.</summary>
    public string Branch { get; init; } = string.Empty;

    public string ClientId { get; init; } = string.Empty;

    public string DeviceLabel { get; init; } = AppConfig.DefaultDeviceLabel;

    /// <summary>Set only by automated tests, which share a folder instead of GitHub.</summary>
    public string? SharedFolder { get; init; }

    public DateTimeOffset? LastSync { get; init; }

    public string? LastResult { get; init; }

    public bool IsComplete =>
        !string.IsNullOrWhiteSpace(DeviceLabel)
        && (SharedFolder is not null
            || (!string.IsNullOrWhiteSpace(Owner)
                && !string.IsNullOrWhiteSpace(Repository)
                && !string.IsNullOrWhiteSpace(ClientId)));

    public SyncSettings Trimmed() => this with
    {
        Owner = Owner.Trim(),
        Repository = Repository.Trim(),
        Branch = Branch.Trim(),
        ClientId = ClientId.Trim(),
        DeviceLabel = DeviceLabel.Trim(),
    };

    internal static T? Load<T>(string path)
        where T : class
    {
        try
        {
            return File.Exists(path) ? JsonSerializer.Deserialize<T>(File.ReadAllText(path)) : null;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or JsonException)
        {
            return null;
        }
    }

    /// <summary>Replaces the file whole, so a crash cannot leave half of it.</summary>
    internal static void Store<T>(string path, T value)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        var temporary = path + ".new";
        File.WriteAllText(temporary, JsonSerializer.Serialize(value));
        File.Move(temporary, path, overwrite: true);
    }
}
