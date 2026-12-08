using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using Commonplace.Notes;
using PSC;

namespace Commonplace.Tests;

/// <summary>
/// The sync controller against PSC's folder route: two devices share a temporary
/// folder. No network is used, and no GitHub behaviour is proven here.
/// </summary>
[TestClass]
public sealed class SyncTests : IDisposable
{
    // The long form: PSC resolves paths, and a short "RUNNER~1" form would not match.
    private readonly string root = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "Temp", "commonplace-tests", Guid.NewGuid().ToString("N"));

    private readonly List<IDisposable> open = [];

    private string Shared => Path.Combine(root, "shared");

    public void Dispose()
    {
        open.ForEach(d => d.Dispose());
        if (Directory.Exists(root))
        {
            foreach (var file in new DirectoryInfo(root).EnumerateFiles("*", SearchOption.AllDirectories))
            {
                file.IsReadOnly = false;
            }

            Directory.Delete(root, recursive: true);
        }
    }

    private sealed class Device
    {
        public required AppPaths Paths { get; init; }

        public required NoteStore Store { get; init; }

        public required NotesViewModel Notes { get; init; }

        public required SyncController Sync { get; init; }

        public string Shown { get; set; } = string.Empty;

        public string FileOf(string name) => Path.Combine(Paths.Library, name);

        public void Write(string name, string text) => File.WriteAllBytes(FileOf(name), Encoding.UTF8.GetBytes(text));

        public string Read(string name) => Encoding.UTF8.GetString(File.ReadAllBytes(FileOf(name)));

        public string[] Names() =>
            Directory.GetFiles(Paths.Library).Select(p => Path.GetFileName(p)!).Order().ToArray();

        public void Type(string more) => Notes.Edit(Shown + more);

        public void OpenTitled(string title)
        {
            Notes.Load();
            Assert.IsTrue(Notes.OpenNote(Notes.Notes.Single(n => n.Title == title).Id));
        }

        /// <summary>
        /// PSC asks before removing more than a quarter of the files, which small
        /// test libraries do at once. This approves, as the user would.
        /// </summary>
        public async Task SyncApproving()
        {
            var result = await Sync.SyncAsync();
            if (result.Status == SyncStatus.NeedsConfirmation)
            {
                result = await Sync.ConfirmDeletionsAsync(result.Deletions!);
            }

            Assert.AreEqual(SyncStatus.Done, result.Status, result.Message);
        }

        public async Task<SyncResult> SyncOk()
        {
            var result = await Sync.SyncAsync();
            Assert.AreEqual(SyncStatus.Done, result.Status, result.Message);
            return result;
        }
    }

    private Device Start(string name, PlatformServices? services = null)
    {
        Directory.CreateDirectory(Shared);
        var paths = new AppPaths(Path.Combine(root, name));
        var store = new NoteStore(paths, Shared);
        var notes = new NotesViewModel(store);
        var sync = new SyncController(paths, store, notes, services);
        open.Add(store);
        open.Add(sync);
        var device = new Device { Paths = paths, Store = store, Notes = notes, Sync = sync };
        notes.DocumentReplaced += text => device.Shown = text;
        return device;
    }

    private SyncSettings Folder(string label) => new() { DeviceLabel = label, SharedFolder = Shared };

    private async Task Connect(Device device, string label, bool createNew)
    {
        var result = await device.Sync.ConnectAsync(Folder(label), createNew, _ => Assert.Fail("no sign-in"));
        Assert.AreEqual(SyncStatus.Done, result.Status, result.Message);
    }

    private async Task<(Device a, Device b)> Pair()
    {
        var a = Start("a");
        var b = Start("b");
        await Connect(a, "Windows PC", createNew: true);
        await Connect(b, "Pixel 7", createNew: false);
        return (a, b);
    }

    private IEnumerable<string> SharedFiles() =>
        Directory.EnumerateFiles(Shared, "*", SearchOption.AllDirectories);

    private static string Hash(string path) => Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(path)));

    [TestMethod]
    public void TheAppCoordinatesExactlyTheLibraryAndPscData()
    {
        var paths = new AppPaths(Path.Combine(root, "plain"));
        using var store = new NoteStore(paths);
        CollectionAssert.AreEqual(new[] { paths.Library, paths.PscData }, store.ManagedDirectories.ToArray());
    }

    [TestMethod]
    public void EveryWriteIsRefusedWhileTheLeaseIsHeldAndNothingChanges()
    {
        var a = Start("a");
        a.Notes.NewNote();
        var id = a.Notes.Selected!.Id;
        var current = a.Store.Read(id);
        var before = Hash(a.FileOf("Untitled.md"));

        var lease = a.Store.Files.Acquire([a.Paths.Library]);
        Assert.IsNotNull(lease);
        Assert.ThrowsExactly<LibraryBusyException>(() => a.Store.Create());
        Assert.ThrowsExactly<LibraryBusyException>(() => a.Store.Save(id, "other", current.hash));
        Assert.ThrowsExactly<LibraryBusyException>(() => a.Store.Rename(id, "Renamed"));
        Assert.ThrowsExactly<LibraryBusyException>(() => a.Store.Trash(id));
        Assert.ThrowsExactly<LibraryBusyException>(() => new NoteStore(a.Paths).Dispose());

        // The view model keeps typed text and saves it afterwards.
        a.Type("kept while busy");
        Assert.AreEqual(SaveOutcome.Deferred, a.Notes.Save());
        Assert.AreEqual("Will save after sync", a.Notes.StateText);
        Assert.IsFalse(a.Notes.NewNote(), "moving on would drop the text");
        Assert.IsTrue(a.Notes.HasUnsavedChanges);
        CollectionAssert.AreEqual(new[] { "Untitled.md" }, a.Names());
        Assert.AreEqual(before, Hash(a.FileOf("Untitled.md")));

        a.Store.Files.Release(lease);
        Assert.AreEqual(SaveOutcome.Saved, a.Notes.Save());
        StringAssert.EndsWith(a.Read("Untitled.md"), "kept while busy");
    }

    [TestMethod]
    public void HeldWritesKeepTypingAndBlockMoves()
    {
        var a = Start("a");
        a.Notes.NewNote();
        a.Notes.HoldWrites();
        a.Type("typed during sync");
        Assert.AreEqual(SaveState.Waiting, a.Notes.State);
        Assert.AreEqual(SaveOutcome.Deferred, a.Notes.Save());
        Assert.IsFalse(a.Notes.NewNote());
        Assert.IsFalse(a.Notes.Rename("Other"));
        Assert.IsFalse(a.Notes.Delete());
        a.Notes.ReleaseWrites();
        Assert.AreEqual(SaveOutcome.Saved, a.Notes.Save());
        StringAssert.EndsWith(a.Read("Untitled.md"), "typed during sync");
    }

    [TestMethod]
    public void TextTypedDuringASyncThatChangedTheFileBecomesACopy()
    {
        var a = Start("a");
        a.Notes.NewNote();
        a.Notes.HoldWrites();
        a.Type("typed here");
        a.Write("Untitled.md", "arrived from the other device\n");
        a.Notes.Refresh();
        Assert.AreEqual("arrived from the other device\n", a.Read("Untitled.md"));

        a.Notes.ReleaseWrites();
        a.Notes.Refresh();

        Assert.AreEqual("arrived from the other device\n", a.Read("Untitled.md"));
        Assert.HasCount(2, a.Names());
        StringAssert.EndsWith(a.Shown, "typed here");
    }

    [TestMethod]
    public async Task ConnectSendsNothingAndSyncCarriesExactBytes()
    {
        var a = Start("a");
        a.Write("Windows.md", "﻿---\r\nid: 11111111-1111-1111-1111-111111111111\r\nextra: yes\r\n---\r\ncrlf\r\n");
        a.Write("Unix.md", "lf\nlines\n");
        a.Write(".cp-tmp-leftover.md", "half written");
        a.Write("picture.png", "not a note");
        await Connect(a, "Windows PC", createNew: true);
        Assert.IsFalse(SharedFiles().Any(f => f.EndsWith("Unix.md", StringComparison.Ordinal)), "connect uploads nothing");

        await a.SyncOk();
        var b = Start("b");
        await Connect(b, "Pixel 7", createNew: false);
        await b.SyncOk();

        CollectionAssert.AreEqual(new[] { "Unix.md", "Windows.md" }, b.Names());
        foreach (var name in b.Names())
        {
            Assert.AreEqual(Hash(a.FileOf(name)), Hash(b.FileOf(name)), name);
        }

        var shared = SharedFiles().Select(f => Path.GetFileName(f)!).ToArray();
        Assert.IsFalse(shared.Any(n => n.StartsWith(".cp-tmp-", StringComparison.Ordinal) || n.EndsWith(".png", StringComparison.Ordinal)));

        var again = await a.SyncOk();
        Assert.AreEqual(0UL, again.Report!.uploaded + again.Report.downloaded + again.Report.deleted);
        again = await b.SyncOk();
        Assert.AreEqual(0UL, again.Report!.uploaded + again.Report.downloaded + again.Report.deleted);
    }

    [TestMethod]
    public async Task AnEditComesBackAndTheOpenNoteReloads()
    {
        var (a, b) = await Pair();
        a.Write("Trip.md", "pack\n");
        a.OpenTitled("Trip");
        await a.SyncOk();
        await b.SyncOk();

        b.OpenTitled("Trip");
        b.Type("passport\n");
        await b.SyncOk(); // Saves first.
        await a.SyncOk();

        StringAssert.EndsWith(a.Shown, "passport\r");
        Assert.AreEqual(Hash(b.FileOf("Trip.md")), Hash(a.FileOf("Trip.md")));
    }

    [TestMethod]
    public async Task DeleteTravelsAndARestoreIsNotRemovedAgain()
    {
        var (a, b) = await Pair();
        a.Write("Old.md", "keep me\n");
        a.Write("Stay.md", "stay\n");
        await a.SyncOk();
        await b.SyncOk();
        var bytes = File.ReadAllBytes(a.FileOf("Old.md"));

        a.OpenTitled("Old");
        Assert.IsTrue(a.Notes.Delete(), a.Notes.Notice?.Message);
        await a.SyncApproving();
        await b.SyncApproving();
        CollectionAssert.AreEqual(new[] { "Stay.md" }, b.Names());

        File.WriteAllBytes(a.FileOf("Old.md"), bytes); // Restored from the Recycle Bin.
        await a.SyncApproving();
        await b.SyncApproving();
        await a.SyncApproving();

        CollectionAssert.AreEqual(new[] { "Old.md", "Stay.md" }, a.Names());
        CollectionAssert.AreEqual(new[] { "Old.md", "Stay.md" }, b.Names());
        CollectionAssert.AreEqual(bytes, File.ReadAllBytes(b.FileOf("Old.md")));
    }

    [TestMethod]
    public async Task AnEditBeatsADelete()
    {
        var (a, b) = await Pair();
        a.Write("Plan.md", "first\n");
        await a.SyncOk();
        await b.SyncOk();

        File.Delete(a.FileOf("Plan.md"));
        b.Write("Plan.md", "first\nsecond\n");
        await a.SyncApproving();
        await b.SyncApproving();
        await a.SyncApproving();

        Assert.AreEqual("first\nsecond\n", a.Read("Plan.md"));
        Assert.AreEqual("first\nsecond\n", b.Read("Plan.md"));
    }

    [TestMethod]
    public async Task RenamesLoseNothing()
    {
        var (a, b) = await Pair();
        a.Write("One.md", "body\n");
        a.Write("Two.md", "other\n");
        await a.SyncOk();
        await b.SyncOk();

        // Rename on one side, edit on the other.
        File.Move(a.FileOf("One.md"), a.FileOf("One renamed.md"));
        b.Write("One.md", "body edited\n");
        // Two different new names for the same note.
        File.Move(a.FileOf("Two.md"), a.FileOf("Two on A.md"));
        File.Move(b.FileOf("Two.md"), b.FileOf("Two on B.md"));
        await a.SyncApproving();
        await b.SyncApproving();
        await a.SyncApproving();

        CollectionAssert.AreEqual(a.Names(), b.Names());
        var texts = a.Names().Select(a.Read).ToArray();
        CollectionAssert.Contains(texts, "body\n");
        CollectionAssert.Contains(texts, "body edited\n");
        CollectionAssert.Contains(a.Names(), "Two on A.md");
        CollectionAssert.Contains(a.Names(), "Two on B.md");
    }

    [TestMethod]
    [DataRow(ConflictChoice.KeepBoth)]
    [DataRow(ConflictChoice.KeepThisDevice)]
    [DataRow(ConflictChoice.KeepOther)]
    public async Task AConflictKeepsBothUntilTheUserDecides(ConflictChoice choice)
    {
        var (a, b) = await Pair();
        var head = "---\r\nid: 22222222-2222-2222-2222-222222222222\r\n---\r\n";
        a.Write("Idea.md", head + "start\r\n");
        await a.SyncOk();
        await b.SyncOk();

        a.Write("Idea.md", head + "from Windows\r\n");
        b.Write("Idea.md", head + "from the Pixel\r\n");
        await a.SyncOk();
        var result = await b.SyncOk();
        Assert.HasCount(1, result.Report!.conflicts);

        var conflict = b.Sync.Conflicts().Single();
        StringAssert.StartsWith(conflict.copyPath, "Idea (conflict Pixel 7 ");
        var resolver = new ConflictResolver(b.Paths, b.Store);
        var pair = resolver.Open(conflict)!;
        Assert.AreEqual(head + "from Windows\r\n", pair.Original.text);
        Assert.AreEqual(head + "from the Pixel\r\n", pair.Copy.text);

        Assert.AreEqual(Resolution.Done, resolver.Apply(pair, choice));

        Assert.IsEmpty(b.Sync.Conflicts());
        var expected = choice == ConflictChoice.KeepThisDevice ? "from the Pixel\r\n" : "from Windows\r\n";
        Assert.AreEqual(head + expected, b.Read("Idea.md"));
        Assert.HasCount(choice == ConflictChoice.KeepBoth ? 2 : 1, b.Names());
    }

    [TestMethod]
    public async Task AChoiceIsRefusedIfAFileChangedMeanwhile()
    {
        var (a, b) = await Pair();
        a.Write("Idea.md", "start\n");
        await a.SyncOk();
        await b.SyncOk();
        a.Write("Idea.md", "a\n");
        b.Write("Idea.md", "b\n");
        await a.SyncOk();
        await b.SyncOk();
        var resolver = new ConflictResolver(b.Paths, b.Store);
        var pair = resolver.Open(b.Sync.Conflicts().Single())!;
        b.Write("Idea.md", "changed after it was shown\n");

        Assert.AreEqual(Resolution.Changed, resolver.Apply(pair, ConflictChoice.KeepThisDevice));
        Assert.AreEqual("changed after it was shown\n", b.Read("Idea.md"));
        Assert.HasCount(2, b.Names());
    }

    [TestMethod]
    public async Task ManyDeletionsWaitForApproval()
    {
        var (a, b) = await Pair();
        for (var i = 0; i < 30; i++)
        {
            a.Write($"Note {i:00}.md", $"{i}\n");
        }

        await a.SyncOk();
        await b.SyncOk();
        foreach (var name in a.Names().Take(29))
        {
            File.Delete(a.FileOf(name));
        }

        var blocked = await a.Sync.SyncAsync();
        Assert.AreEqual(SyncStatus.NeedsConfirmation, blocked.Status, blocked.Message);
        Assert.AreEqual(29UL, blocked.Deletions!.Count);
        await b.SyncOk();
        Assert.HasCount(30, b.Names(), "nothing is removed without approval");

        var approved = await a.Sync.ConfirmDeletionsAsync(blocked.Deletions);
        Assert.AreEqual(SyncStatus.Done, approved.Status, approved.Message);

        // The receiving device asks too before removing so much.
        var incoming = await b.Sync.SyncAsync();
        Assert.AreEqual(SyncStatus.NeedsConfirmation, incoming.Status, incoming.Message);
        Assert.HasCount(30, b.Names());
        await b.SyncApproving();
        Assert.HasCount(1, b.Names());
    }

    [TestMethod]
    public async Task ANewProcessSyncsAndDisconnectKeepsEveryNote()
    {
        var (a, _) = await Pair();
        a.Write("Mine.md", "mine\n");
        await a.SyncOk();
        a.Sync.Dispose();

        using var restarted = new SyncController(a.Paths, a.Store, a.Notes, null);
        Assert.IsNotNull(restarted.Settings);
        Assert.IsNotNull(restarted.Settings.LastSync);
        var result = await restarted.SyncAsync();
        Assert.AreEqual(SyncStatus.Done, result.Status, result.Message);

        var disconnected = restarted.Disconnect();
        Assert.AreEqual(SyncStatus.Done, disconnected.Status, disconnected.Message);
        Assert.IsNull(restarted.Settings);
        Assert.IsFalse(File.Exists(a.Paths.SyncSettings));
        CollectionAssert.AreEqual(new[] { "Mine.md" }, a.Names());

        var reconnected = await restarted.ConnectAsync(Folder("Windows PC"), createNew: false, _ => { });
        Assert.AreEqual(SyncStatus.Done, reconnected.Status, reconnected.Message);
        result = await restarted.SyncAsync();
        Assert.AreEqual(SyncStatus.Done, result.Status, result.Message);
        CollectionAssert.AreEqual(new[] { "Mine.md" }, a.Names());
    }

    [TestMethod]
    public async Task AStoppedSyncThenASaveLosesNothing()
    {
        var (a, b) = await Pair();
        for (var i = 0; i < 200; i++)
        {
            a.Write($"Bulk {i:000}.md", new string('x', 20_000));
        }

        a.Notes.NewNote();
        a.Type("before");
        var running = a.Sync.SyncAsync();
        a.Type("before and during");
        Assert.IsTrue(await a.Sync.StopAsync());
        var result = await running;
        Assert.IsTrue(result.Status is SyncStatus.Done or SyncStatus.Cancelled, result.Message);

        Assert.AreNotEqual(SaveOutcome.Failed, a.Notes.Save());
        StringAssert.EndsWith(a.Read("Untitled.md"), "before and during");
        await a.SyncOk();
        await b.SyncOk();
        Assert.HasCount(201, b.Names());
        StringAssert.EndsWith(b.Read("Untitled.md"), "before and during");
    }

    [TestMethod]
    public async Task PrivateDataIsNeverShared()
    {
        var (a, _) = await Pair();
        a.Notes.NewNote();
        a.Type("version one");
        a.Notes.Save();
        a.Type(" version two");
        await a.SyncOk();

        var shared = SharedFiles().Select(f => Path.GetRelativePath(Shared, f)).ToArray();
        Assert.IsFalse(shared.Any(f => f.Contains("history", StringComparison.OrdinalIgnoreCase)
            || f.Contains("sync.json", StringComparison.OrdinalIgnoreCase)
            || f.Contains("recovered", StringComparison.OrdinalIgnoreCase)), string.Join(", ", shared));
    }

    /// <summary>A store that says "offline", so GitHub is never contacted.</summary>
    private sealed class OfflineServices : PlatformServices
    {
        public const string Sentinel = "sentinel-token-7f3a";

        public int Loads { get; private set; }

        public bool IsOffline() => true;

        public CredentialLookup LoadGithubCredential(string connection)
        {
            Loads++;
            return new CredentialLookup.Available(new GitHubCredential(Sentinel, Sentinel, null));
        }

        public bool SaveGithubCredential(string connection, GitHubCredential credential) => true;

        public bool DeleteGithubCredential(string connection) => true;
    }

    [TestMethod]
    public async Task OfflineGitHubSaysSoAndLeaksNothing()
    {
        var services = new OfflineServices();
        var a = Start("a", services);
        a.Write("Mine.md", "mine\n");
        var form = new SyncSettings { Owner = "example-owner", Repository = "example-repo", ClientId = "example-id" };
        Assert.AreEqual(0, services.Loads, "nothing happens before Connect");

        var result = await a.Sync.ConnectAsync(form, createNew: false, _ => Assert.Fail("no sign-in offline"));

        Assert.AreNotEqual(SyncStatus.Done, result.Status);
        Assert.AreEqual("You're offline. Your notes are safe; sync when you're back online.", result.Message);
        Assert.IsNull(a.Sync.Settings);
        Assert.AreEqual("mine\n", a.Read("Mine.md"));
        foreach (var file in Directory.EnumerateFiles(a.Paths.Root, "*", SearchOption.AllDirectories))
        {
            Assert.DoesNotContain(OfflineServices.Sentinel, Encoding.UTF8.GetString(File.ReadAllBytes(file)));
        }
    }

    [TestMethod]
    public void NoErrorMessageRepeatsWhatAnErrorCarries()
    {
        const string sentinel = "sentinel-path-9c1d";
        var variants = typeof(PscException).GetNestedTypes(BindingFlags.Public);
        Assert.IsGreaterThan(20, variants.Length);
        foreach (var variant in variants)
        {
            var constructor = variant.GetConstructors().Single();
            var arguments = constructor.GetParameters()
                .Select(p => p.ParameterType == typeof(string) ? sentinel
                    : p.ParameterType.IsValueType ? Activator.CreateInstance(p.ParameterType)
                    : (object?)null)
                .ToArray();
            var message = SyncMessages.Describe((PscException)constructor.Invoke(arguments));
            Assert.DoesNotContain(sentinel, message, variant.Name);
            Assert.AreNotEqual(string.Empty, message, variant.Name);
        }
    }
}
