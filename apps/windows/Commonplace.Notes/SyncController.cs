using System.Diagnostics;
using PSC;

namespace Commonplace.Notes;

public enum SyncStatus
{
    Done,
    NeedsConfirmation,
    SignInAgain,
    Cancelled,
    Problem,
}

/// <summary>Deletions that wait for the user's explicit approval.</summary>
public sealed record DeletionBatch(string Id, ulong Count, ulong Total);

public sealed record SyncResult(SyncStatus Status, string Message)
{
    public SyncReport? Report { get; init; }

    public DeletionBatch? Deletions { get; init; }

    /// <summary>The conflict records could not be read, so some may wait.</summary>
    public bool ConflictsUnknown { get; init; }
}

/// <summary>The code the user types on GitHub, and where to type it.</summary>
public sealed record SignInCode(Uri Page, string Code);

/// <summary>
/// All talking to PSC. Nothing here runs unless the user asks: no network on
/// launch, no upload on connect. Call it from the UI thread; PSC's work runs
/// elsewhere.
/// </summary>
public sealed class SyncController : IDisposable
{
    private readonly AppPaths paths;
    private readonly NoteStore store;
    private readonly NotesViewModel notes;
    private readonly PlatformServices? services;
    private Psc? client; // Connected in this process.
    private SyncCancellation? cancellation;
    private readonly ulong budgetMilliseconds;
    private TaskCompletionSource? running;
    private bool stopping;
    private TaskCompletionSource<SyncResult>? connectCancelled;

    public SyncController(
        AppPaths paths,
        NoteStore store,
        NotesViewModel notes,
        PlatformServices? services,
        ulong budgetMilliseconds = AppConfig.SyncBudgetMilliseconds)
    {
        this.budgetMilliseconds = budgetMilliseconds;
        this.paths = paths;
        this.store = store;
        this.notes = notes;
        this.services = services;
        notes.IsHeld = Holds;
        notes.AwaitsFirstSync = AwaitsFirstSync;
        Settings = SyncSettings.Load<SyncSettings>(paths.SyncSettings);
    }

    /// <summary>For tests: runs before the extra sync that follows a new conflict.</summary>
    internal Action? BeforeSecondPass { get; set; }

    /// <summary>For tests: stands in for a last step that Stop cannot interrupt.</summary>
    internal Action? AfterPscSync { get; set; }

    /// <summary>Raised when what the screen shows about sync changed.</summary>
    public event Action? Changed;

    /// <summary>The saved connection, or null when not connected.</summary>
    public SyncSettings? Settings { get; private set; }

    /// <summary>What to put in the empty connect form.</summary>
    public SyncSettings Suggested =>
        Settings ?? SyncSettings.Load<SyncSettings>(paths.SyncDefaults) ?? new SyncSettings();

    public bool IsSyncing => running is not null;

    /// <summary>Stop was asked for and the sync has not ended yet (D-028).</summary>
    public bool IsStopping => stopping;

    public bool IsConnecting => connectCancelled is not null;

    /// <summary>Signs in if needed and joins the shared copy. Uploads no note.</summary>
    /// <param name="settings">The connect form.</param>
    /// <param name="createNew">The shared copy is new and empty: set it up.</param>
    /// <param name="showCode">Show the code and open the page. Must not block.</param>
    public async Task<SyncResult> ConnectAsync(
        SyncSettings settings, bool createNew, Action<SignInCode> showCode)
    {
        if (IsSyncing || IsConnecting)
        {
            return new SyncResult(SyncStatus.Problem, "Busy, try again.");
        }

        settings = settings.Trimmed() with { LastSync = null, LastResult = null };
        if (!settings.IsComplete)
        {
            return new SyncResult(SyncStatus.Problem, "Fill in every field except the branch.");
        }

        // PSC cannot cancel a sign-in that is waiting, so a cancel abandons it.
        var cancelled = connectCancelled =
            new TaskCompletionSource<SyncResult>(TaskCreationOptions.RunContinuationsAsynchronously);
        Changed?.Invoke();
        try
        {
            var attempt = JoinAsync(settings, createNew, showCode);
            var first = await Task.WhenAny(attempt, cancelled.Task);
            if (first != attempt)
            {
                _ = AbandonAsync(attempt);
                return await cancelled.Task;
            }

            var (joined, result) = await attempt;
            if (joined is not null)
            {
                client?.Dispose();
                client = joined;
                Settings = settings;
                SyncSettings.Store(paths.SyncSettings, settings);
            }

            return result;
        }
        finally
        {
            connectCancelled = null;
            Changed?.Invoke();
        }
    }

    public void CancelConnect() =>
        connectCancelled?.TrySetResult(new SyncResult(SyncStatus.Cancelled, "Sign-in cancelled."));

    /// <summary>Sync now. Saves first, holds writes while PSC works, then reloads.</summary>
    public async Task<SyncResult> SyncAsync()
    {
        if (Settings is null)
        {
            return new SyncResult(SyncStatus.Problem, "Not connected. Connect first.");
        }

        if (IsSyncing || IsConnecting)
        {
            return new SyncResult(SyncStatus.Problem, "Busy, try again.");
        }

        var done = running = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var stop = cancellation = new SyncCancellation();
        Changed?.Invoke();
        SyncResult result;
        var clock = Stopwatch.StartNew();
        try
        {
            result = await RunAsync(stop);
            if (result.Status == SyncStatus.Cancelled && !stopping)
            {
                result = result with { Message = SyncMessages.StoppedOnItsOwn(clock.Elapsed) };
            }
        }
        finally
        {
            cancellation = null;
            stopping = false;
            stop.Dispose();
            running = null;
            done.SetResult();
        }

        Remember(result);
        Changed?.Invoke();
        return result;
    }

    /// <summary>The user approved exactly these deletions.</summary>
    public async Task<SyncResult> ConfirmDeletionsAsync(DeletionBatch batch)
    {
        if (client is null || IsSyncing)
        {
            return new SyncResult(SyncStatus.Problem, "Busy, try again.");
        }

        try
        {
            client.ConfirmPendingDeletions(batch.Id);
        }
        catch (PscException error) when (error is not PscException.StaleDeletionBatch)
        {
            return Failure(error);
        }
        catch (PscException.StaleDeletionBatch)
        {
            // Sync again so the user sees, and approves, the current list.
        }

        return await SyncAsync();
    }

    /// <summary>Asks a running sync to stop safely and waits for it.</summary>
    /// <returns>False if it was still running when the wait ended.</returns>
    public async Task<bool> StopAsync()
    {
        CancelConnect();
        if (running is not { } current)
        {
            return true;
        }

        cancellation?.Cancel();
        stopping = true;
        Changed?.Invoke();
        return await Task.WhenAny(current.Task, Task.Delay(AppConfig.SyncStopTimeout)) == current.Task;
    }

    /// <summary>
    /// Sends what has not been synced, then disconnects. Stays connected unless
    /// everything went through: disconnecting makes PSC forget what was synced,
    /// so an unsent delete would come back.
    /// </summary>
    /// <param name="approve">Ask the user about deletions that need approval.</param>
    public async Task<SyncResult> SyncThenDisconnectAsync(Func<DeletionBatch, Task<bool>> approve)
    {
        var result = await SyncAsync();
        while (result is { Status: SyncStatus.NeedsConfirmation, Deletions: { } batch })
        {
            if (!await approve(batch))
            {
                result = new SyncResult(SyncStatus.Problem, "Nothing was removed. Sync did not finish.");
                break;
            }

            result = await ConfirmDeletionsAsync(batch);
        }

        return WhyStillConnected(result) is { } reason ? result with { Message = reason } : Disconnect();
    }

    /// <summary>True when the sync checked both sides completely; D-030 and D-027 release only then.</summary>
    internal static bool SawEverything(SyncReport report) =>
        !report.incompleteListing && !report.staleFullReconcile;

    /// <summary>True when a finished sync saw everything.</summary>
    internal static bool SawEverything(SyncResult result) =>
        result is { Status: SyncStatus.Done, Report: { } report } && SawEverything(report);

    /// <summary>Null when everything was sent, so disconnecting loses nothing.</summary>
    internal static string? WhyStillConnected(SyncResult result)
    {
        if (!SawEverything(result))
        {
            return $"Still connected. {result.Message}";
        }

        if (result.ConflictsUnknown)
        {
            return $"Still connected, because conflicts could not be checked. {result.Message}";
        }

        // The list of conflicts to review goes away with the connection.
        var report = result.Report!;
        return report.conflicts.Length > 0
            ? $"Still connected, so you can review the conflicts first. {result.Message}"
            : null;
    }

    /// <summary>Forgets the connection. Every note stays where it is.</summary>
    public SyncResult Disconnect()
    {
        if (Settings is null)
        {
            return new SyncResult(SyncStatus.Done, "Not connected.");
        }

        if (IsSyncing || IsConnecting)
        {
            return new SyncResult(SyncStatus.Problem, "Busy, try again.");
        }

        try
        {
            // A handle that never connected can still drop the stored sign-in.
            client ??= Create(Settings);
            client.Disconnect(keepLocalFiles: true);
        }
        catch (PscException error)
        {
            return Failure(error);
        }

        client.Dispose();
        client = null;
        Settings = null;
        File.Delete(paths.SyncSettings);
        File.Delete(paths.SeenCopies);
        // Decisions stay, because PSC keeps its conflict records.
        Changed?.Invoke();
        return new SyncResult(SyncStatus.Done, "Disconnected. Your notes are still on this device.");
    }

    /// <summary>
    /// Conflicts still to be decided, from local records only. Null when the
    /// records cannot be read.
    /// </summary>
    public IReadOnlyList<Conflict>? Conflicts() =>
        Records() is { } records ? ConflictDecisions.Waiting(paths, records) : null;

    /// <summary>
    /// Connected, or unable to tell, with no complete sync since connecting:
    /// PSC has no record yet of what both sides hold (D-030).
    /// </summary>
    private bool AwaitsFirstSync() =>
        Settings is null ? File.Exists(paths.SyncSettings) : Settings.LastSync is null;

    /// <summary>
    /// True when deleting or renaming this note must wait for one more sync, or
    /// when that cannot be checked.
    /// </summary>
    private bool Holds(string notePath)
    {
        if (Records() is not { } records)
        {
            // Unknown, so hold what is named like a conflict copy and no other note.
            return notePath.Contains(" (conflict ", StringComparison.OrdinalIgnoreCase);
        }

        var name = notePath.Replace('\\', '/');
        return ConflictDecisions.Recorded(records).Any(c =>
            string.Equals(c.CopyPath, name, StringComparison.OrdinalIgnoreCase)
            && ConflictCopies.IsHeld(paths, c));
    }

    private ConflictInfo[]? Records()
    {
        if (Settings is null)
        {
            return [];
        }

        try
        {
            using var reader = client is null ? Create(Settings) : null;
            return (client ?? reader!).ListConflicts();
        }
        catch (PscException)
        {
            return null;
        }
    }

    /// <summary>The conflict copies now in the library; null when unknown.</summary>
    private List<Conflict>? CopiesHere() =>
        Records() is { } records
            ? ConflictDecisions.Recorded(records)
                .Where(c => !c.Pending && File.Exists(Path.Combine(paths.Library, c.CopyPath)))
                .ToList()
            : null;

    private bool CopyWaiting() => CopiesHere()?.Any(c => ConflictCopies.IsHeld(paths, c)) == true;

    public void Dispose()
    {
        client?.Dispose();
        client = null;
    }

    private Psc Create(SyncSettings settings)
    {
        var clients = new Dictionary<string, string>();
        if (settings.SharedFolder is null)
        {
            clients["github"] = settings.ClientId;
        }

        return new Psc(
            new Config(
                appId: AppConfig.SyncAppId,
                appDisplayName: AppConfig.SyncAppName,
                appFolderName: AppConfig.SyncFolderName,
                appFormat: AppConfig.SyncFormat,
                appVersion: AppConfig.AppVersion,
                deviceLabel: settings.DeviceLabel,
                localFolder: paths.Library,
                dataDir: paths.PscData,
                providerClientIds: clients,
                settings: new ConfigOverrides(
                    maxFileSizeBytes: null,
                    githubMaxFileSizeBytes: null,
                    defaultSyncBudgetMs: budgetMilliseconds,
                    allowedExtensions: AppConfig.SyncExtensions,
                    ignoredNames: AppConfig.SyncIgnoredNames)),
            services,
            store.Files);
    }

    private static Route RouteOf(SyncSettings settings) =>
        settings.SharedFolder is not null
            ? new Route.Folder()
            : new Route.GitHub(
                settings.Owner,
                settings.Repository,
                settings.Branch.Length == 0 ? null : settings.Branch);

    private static ConnectResponse ResponseFor(SyncSettings settings, bool createNew) =>
        settings.SharedFolder is { } folder
            ? createNew ? new ConnectResponse.InitializeFolder(folder) : new ConnectResponse.Folder(folder)
            : createNew ? new ConnectResponse.InitializeGitHub() : new ConnectResponse.GitHub();

    private async Task<(Psc?, SyncResult)> JoinAsync(
        SyncSettings settings, bool createNew, Action<SignInCode> showCode)
    {
        Psc? joining = null;
        try
        {
            joining = Create(settings);
            var psc = joining;
            var step = await Task.Run(() => psc.BeginConnect(RouteOf(settings)));
            if (step is ConnectStep.DeviceCode code)
            {
                if (!Uri.TryCreate(code.verificationUrl, UriKind.Absolute, out var page)
                    || page.Scheme != Uri.UriSchemeHttps
                    || page.Host != "github.com")
                {
                    joining.Dispose();
                    return (null, new SyncResult(SyncStatus.Problem, "The sign-in page was not GitHub's."));
                }

                showCode(new SignInCode(page, code.userCode));
            }

            await Task.Run(() => psc.CompleteConnect(ResponseFor(settings, createNew)));
            return (joining, new SyncResult(SyncStatus.Done, "Connected. Press Sync now to send your notes."));
        }
        catch (PscException error)
        {
            joining?.Dispose();
            return (null, createNew ? Failure(error) : JoinFailure(error));
        }
    }

    /// <summary>
    /// Joining a shared copy that has no workspace yet (nobody set it up) shows up as a missing or
    /// unreadable marker. Say what to do instead of blaming this device's storage.
    /// </summary>
    internal static SyncResult JoinFailure(PscException error) => error is PscException.StorageException
        or PscException.CorruptMetadata
        ? new SyncResult(SyncStatus.Problem, SyncMessages.NothingToJoin)
        : Failure(error);

    private async Task AbandonAsync(Task<(Psc?, SyncResult)> attempt)
    {
        var (late, _) = await attempt;
        if (late is null)
        {
            return;
        }

        // Signed in after the cancel. Drop that sign-in, unless a newer one uses it.
        if (Settings is null && !IsConnecting)
        {
            try
            {
                late.Disconnect(keepLocalFiles: true);
            }
            catch (PscException)
            {
                // The next Disconnect or sign-in replaces it.
            }
        }

        late.Dispose();
    }

    private async Task<SyncResult> RunAsync(SyncCancellation stop)
    {
        var settings = Settings!;
        try
        {
            if (client is null && await ReconnectAsync(settings) is { } problem)
            {
                return problem;
            }

            // Everything typed so far goes into this sync.
            if (notes.Save() is SaveOutcome.Failed)
            {
                return new SyncResult(SyncStatus.Problem, "Save the open note first, then sync.");
            }

            var result = await SyncOnceAsync(stop);
            if (result.retry)
            {
                result = await SyncOnceAsync(stop);
            }

            if (result.value.Status != SyncStatus.Done || !CopyWaiting())
            {
                return result.value;
            }

            return await SecondPassAsync(result.value, stop);
        }
        catch (PscException error)
        {
            return Failure(error);
        }
    }

    /// <summary>
    /// One more sync, so that PSC indexes the new conflict copy before the user
    /// can remove it (D-027).
    /// </summary>
    private async Task<SyncResult> SecondPassAsync(SyncResult first, SyncCancellation stop)
    {
        BeforeSecondPass?.Invoke();
        var second = notes.Save() is SaveOutcome.Failed
            ? new SyncResult(SyncStatus.Problem, string.Empty)
            : (await SyncOnceAsync(stop)).value;
        if (second.Status is SyncStatus.NeedsConfirmation or SyncStatus.SignInAgain)
        {
            return second;
        }

        // What the first pass did is what the user is told.
        var result = second.Status == SyncStatus.Done
            ? first with { Report = second.Report, ConflictsUnknown = second.ConflictsUnknown }
            : first;
        return CopyWaiting() ? result with { Message = $"{result.Message} {ConflictCopies.Held}" } : result;
    }

    /// <summary>A new process repeats the handshake with the saved settings.</summary>
    private async Task<SyncResult?> ReconnectAsync(SyncSettings settings)
    {
        var joining = Create(settings);
        try
        {
            var step = await Task.Run(() => joining.BeginConnect(RouteOf(settings)));
            if (step is ConnectStep.DeviceCode)
            {
                joining.Dispose();
                return new SyncResult(SyncStatus.SignInAgain, SyncMessages.SignInAgain);
            }

            await Task.Run(() => joining.CompleteConnect(ResponseFor(settings, createNew: false)));
        }
        catch (PscException)
        {
            joining.Dispose();
            throw;
        }

        client = joining;
        return null;
    }

    private async Task<(SyncResult value, bool retry)> SyncOnceAsync(SyncCancellation stop)
    {
        SyncReport? report = null;
        PscException? error;
        var psc = client!;
        notes.HoldWrites();
        var seen = CopiesHere(); // What this sync's scan will include.
        try
        {
            report = await Task.Run(async () =>
            {
                var done = await psc.SyncNow(null, stop);
                AfterPscSync?.Invoke();
                return done;
            });
            error = report.error;
        }
        catch (PscException thrown)
        {
            error = thrown;
        }
        finally
        {
            notes.ReleaseWrites();
            // Saves what was typed during the sync; a changed file becomes a conflict copy.
            notes.Refresh();
        }

        if (error is null && report is { } seenReport && SawEverything(seenReport) && seen is not null)
        {
            ConflictCopies.Remember(paths, seen);
        }

        // PSC reports every conflict it ever recorded; show only the waiting ones.
        // If they cannot be read, its own list stays and nothing is assumed decided.
        var waiting = report is null ? null : Conflicts();
        var unknown = report is not null && waiting is null;
        if (report is not null && waiting is not null)
        {
            report = report with
            {
                conflicts = waiting.Select(c => new SyncConflict(c.Path, c.CopyPath)).ToArray(),
            };
        }

        if (error is null)
        {
            return (new SyncResult(SyncStatus.Done, SyncMessages.Summarize(report!))
            {
                Report = report,
                ConflictsUnknown = unknown,
            }, false);
        }

        // Busy passes, and a changed deletion list must be read again.
        var retry = error is PscException.GuardUnavailable
            or PscException.SyncInProgress
            or PscException.StaleDeletionBatch;
        return (Failure(error) with { Report = report, ConflictsUnknown = unknown }, retry);
    }

    internal static SyncResult Failure(PscException error) => error switch
    {
        PscException.ConfirmationRequired pending => new SyncResult(
            SyncStatus.NeedsConfirmation, SyncMessages.Describe(error))
        {
            Deletions = new DeletionBatch(pending.batchId, pending.pendingDeletions, pending.totalFiles),
        },
        PscException.AuthExpired => new SyncResult(SyncStatus.SignInAgain, SyncMessages.Describe(error)),
        PscException.Cancelled => new SyncResult(SyncStatus.Cancelled, SyncMessages.Describe(error)),
        _ => new SyncResult(SyncStatus.Problem, SyncMessages.Describe(error)),
    };

    private void Remember(SyncResult result)
    {
        if (Settings is null)
        {
            return;
        }

        Settings = Settings with
        {
            // Only a sync that saw everything counts; the first one releases D-030.
            LastSync = SawEverything(result)
                ? DateTimeOffset.Now
                : Settings.LastSync,
            LastResult = result.Message,
        };
        try
        {
            SyncSettings.Store(paths.SyncSettings, Settings);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            // Only the "last sync" line is lost.
        }
    }
}
