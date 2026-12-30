using System.Diagnostics;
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
    private readonly string root = Environment.GetEnvironmentVariable(KillRoot) ?? Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "Temp", "commonplace-tests", Guid.NewGuid().ToString("N"));

    // Set only in the child process that the process-kill test starts.
    private const string KillRoot = "COMMONPLACE_TEST_KILL_ROOT";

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
        var before = File.ReadAllBytes(a.FileOf("Untitled.md"));
        a.Notes.HoldWrites();
        a.Type("typed during sync");
        Assert.AreEqual(SaveState.Waiting, a.Notes.State);
        Assert.AreEqual(SaveOutcome.Deferred, a.Notes.Save());
        Assert.IsFalse(a.Notes.NewNote());
        Assert.IsFalse(a.Notes.Rename("Other"));
        Assert.IsFalse(a.Notes.Delete());
        a.Notes.ReleaseWrites();
        Assert.AreEqual(SaveOutcome.Saved, a.Notes.Save());
        CollectionAssert.AreEqual(
            before.Concat("typed during sync"u8.ToArray()).ToArray(), File.ReadAllBytes(a.FileOf("Untitled.md")));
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
    public async Task ASecondDeleteAfterARestoreTravels()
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
        File.WriteAllBytes(a.FileOf("Old.md"), bytes); // Restored unchanged.
        await a.SyncApproving();
        await b.SyncApproving();
        await a.SyncApproving();

        File.Delete(a.FileOf("Old.md"));
        await a.SyncApproving();
        await b.SyncApproving();

        CollectionAssert.AreEqual(new[] { "Stay.md" }, a.Names());
        CollectionAssert.AreEqual(new[] { "Stay.md" }, b.Names());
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
    public async Task ADeletedRestoredAndRenamedNoteStaysDeletedWhenDeletedAgain()
    {
        // The sequence behind the owner's "returning note" report: delete, restore
        // unchanged, rename on the other device, delete the new name.
        var (a, b) = await Pair();
        a.Write("First.md", "keep me\n");
        Fill(a); // Removing one note is then not "many deletions".
        await a.SyncOk();
        await b.SyncOk();

        File.Delete(b.FileOf("First.md"));
        await b.SyncApproving();
        await a.SyncApproving();
        b.Write("First.md", "keep me\n");
        await b.SyncApproving();
        await a.SyncApproving();

        File.Move(a.FileOf("First.md"), a.FileOf("Second.md"));
        await a.SyncApproving();
        await b.SyncApproving();
        CollectionAssert.Contains(b.Names(), "Second.md");
        CollectionAssert.DoesNotContain(b.Names(), "First.md");

        File.Delete(b.FileOf("Second.md"));
        await b.SyncApproving();
        await a.SyncApproving();
        await b.SyncApproving();

        CollectionAssert.DoesNotContain(a.Names(), "Second.md");
        CollectionAssert.DoesNotContain(b.Names(), "Second.md");
        CollectionAssert.DoesNotContain(a.Names(), "First.md");
        CollectionAssert.DoesNotContain(b.Names(), "First.md");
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
        Fill(a); // Removing one copy is then not "many deletions".
        await a.SyncOk();
        await b.SyncOk();

        a.Write("Idea.md", head + "from Windows\r\n");
        b.Write("Idea.md", head + "from the Pixel\r\n");
        await a.SyncOk();
        var result = await b.SyncOk();
        Assert.HasCount(1, result.Report!.conflicts);

        var conflict = b.Sync.Conflicts()!.Single();
        StringAssert.StartsWith(conflict.CopyPath, "Idea (conflict Pixel 7 ");
        var resolver = new ConflictResolver(b.Paths, b.Store);
        var pair = resolver.Open(conflict)!;
        Assert.AreEqual(head + "from Windows\r\n", pair.Original.text);
        Assert.AreEqual(head + "from the Pixel\r\n", pair.Copy.text);

        Assert.AreEqual(Resolution.Done, resolver.Apply(pair, choice));

        Assert.IsEmpty(b.Sync.Conflicts()!);
        var expected = choice == ConflictChoice.KeepThisDevice ? "from the Pixel\r\n" : "from Windows\r\n";
        Assert.AreEqual(head + expected, b.Read("Idea.md"));
        Assert.HasCount((choice == ConflictChoice.KeepBoth ? 2 : 1) + Filler, b.Names());

        await b.SyncOk();
        await a.SyncOk();
        Same(a, b);
        Assert.AreEqual(head + expected, a.Read("Idea.md"));
        Assert.HasCount((choice == ConflictChoice.KeepBoth ? 2 : 1) + Filler, a.Names());
    }

    private const int Filler = 8;

    private static void Fill(Device device)
    {
        for (var i = 0; i < Filler; i++)
        {
            device.Write($"Filler {i}.md", $"{i}\n");
        }
    }

    private static void Same(Device a, Device b)
    {
        CollectionAssert.AreEqual(a.Names(), b.Names());
        foreach (var name in a.Names())
        {
            Assert.AreEqual(Hash(a.FileOf(name)), Hash(b.FileOf(name)), name);
        }
    }

    /// <summary>
    /// A conflict whose extra sync could not run, so the copy is still held on
    /// <c>b</c>. "offline" takes the shared folder away; "stopped" presses Stop.
    /// </summary>
    private async Task<(Device a, Device b, Conflict conflict)> HeldConflict(string how)
    {
        var (a, b) = await Pair();
        a.Write("Idea.md", "start\n");
        Fill(a);
        await a.SyncOk();
        await b.SyncOk();
        a.Write("Idea.md", "from Windows\n");
        b.Write("Idea.md", "from the Pixel\n");
        await a.SyncOk();
        b.Sync.BeforeSecondPass = () =>
        {
            if (how == "offline")
            {
                Directory.Move(Shared, Shared + "-away");
            }
            else
            {
                _ = b.Sync.StopAsync();
            }
        };

        var result = await b.SyncOk();

        StringAssert.EndsWith(result.Message, ConflictCopies.Held);
        b.Sync.BeforeSecondPass = null;
        if (how == "offline")
        {
            Directory.Move(Shared + "-away", Shared);
        }

        return (a, b, b.Sync.Conflicts()!.Single());
    }

    [TestMethod]
    [DataRow("offline")]
    [DataRow("stopped")]
    public async Task ChoicesDeleteAndRenameAreHeldUntilTheCopyHasBeenSyncedAgain(string how)
    {
        var (a, b, conflict) = await HeldConflict(how);
        var resolver = new ConflictResolver(b.Paths, b.Store);
        var pair = resolver.Open(conflict)!;
        var before = b.Names();

        Assert.IsTrue(resolver.IsHeld(conflict));
        foreach (var choice in Enum.GetValues<ConflictChoice>())
        {
            Assert.AreEqual(Resolution.Held, resolver.Apply(pair, choice));
        }

        b.OpenTitled(Path.GetFileNameWithoutExtension(conflict.CopyPath));
        Assert.IsFalse(b.Notes.Delete());
        Assert.AreEqual(ConflictCopies.Held, b.Notes.Notice!.Message);
        Assert.IsFalse(b.Notes.Rename("Another name"));
        CollectionAssert.AreEqual(before, b.Names());
        Assert.AreEqual("from Windows\n", b.Read("Idea.md"));

        // Only that copy is held.
        b.OpenTitled("Filler 0");
        Assert.IsTrue(b.Notes.Rename("Filler renamed"));

        await b.SyncOk();
        Assert.IsFalse(resolver.IsHeld(conflict));
        b.OpenTitled(Path.GetFileNameWithoutExtension(conflict.CopyPath));
        Assert.IsTrue(b.Notes.Delete());
        await b.SyncOk();
        await a.SyncOk();
        Same(a, b);
        Assert.IsFalse(File.Exists(a.FileOf(conflict.CopyPath)));
    }

    /// <summary>The live failure: deciding straight after the sync that made the copy.</summary>
    [TestMethod]
    [DataRow(ConflictChoice.KeepThisDevice)]
    [DataRow(ConflictChoice.KeepOther)]
    public async Task DecidingRightAfterTheSyncReachesTheOtherDevice(ConflictChoice choice)
    {
        var (a, b) = await Pair();
        a.Write("Idea.md", "start\n");
        Fill(a);
        await a.SyncOk();
        await b.SyncOk();
        a.Write("Idea.md", "from Windows\n");
        b.Write("Idea.md", "from the Pixel\n");
        await a.SyncOk();
        await b.SyncOk();
        var resolver = new ConflictResolver(b.Paths, b.Store);
        var conflict = b.Sync.Conflicts()!.Single();

        Assert.AreEqual(Resolution.Done, resolver.Apply(resolver.Open(conflict)!, choice));
        await b.SyncOk();
        await a.SyncOk();
        await b.SyncOk();

        Same(a, b);
        Assert.IsFalse(File.Exists(a.FileOf(conflict.CopyPath)));
    }

    [TestMethod]
    public async Task AnUnreadableListOfSeenCopiesHoldsThemUntilTheNextSync()
    {
        var (_, b, conflict) = await Conflicted();
        var resolver = new ConflictResolver(b.Paths, b.Store);
        Assert.IsFalse(resolver.IsHeld(conflict));

        File.WriteAllText(b.Paths.SeenCopies, "not json");
        Assert.IsTrue(resolver.IsHeld(conflict));
        b.OpenTitled(Path.GetFileNameWithoutExtension(conflict.CopyPath));
        Assert.IsFalse(b.Notes.Delete());

        await b.SyncOk();
        Assert.IsFalse(resolver.IsHeld(conflict));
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
        var pair = resolver.Open(b.Sync.Conflicts()!.Single())!;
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

    /// <summary>
    /// PSC cannot be stopped while it publishes its batch (D-028). The folder
    /// route has no batch, so a hook stands in for that step.
    /// </summary>
    [TestMethod]
    public async Task TypingDuringALastStepThatCannotStopIsKept()
    {
        var (a, b) = await Pair();
        a.Notes.NewNote();
        a.Type("before");
        using var uploading = new ManualResetEventSlim();
        using var finish = new ManualResetEventSlim();
        a.Sync.AfterPscSync = () =>
        {
            uploading.Set();
            finish.Wait(TimeSpan.FromSeconds(60));
        };
        var running = a.Sync.SyncAsync();
        Assert.IsTrue(uploading.Wait(TimeSpan.FromSeconds(60)));
        a.Type("before and during");

        var stopped = a.Sync.StopAsync();
        Assert.IsTrue(a.Sync.IsStopping);
        Assert.IsFalse(await stopped, "the step goes on past Stop");

        // What closing the window does now: the note waits, a copy is kept.
        Assert.AreEqual(SaveOutcome.Deferred, a.Notes.Save());
        Assert.IsTrue(a.Notes.KeepRecoveryCopy());
        StringAssert.EndsWith(
            File.ReadAllText(Directory.GetFiles(a.Paths.Recovered).Single()), "before and during");
        Assert.IsFalse(a.Read("Untitled.md").Contains("and during"));

        finish.Set();
        var result = await running;
        Assert.AreEqual(SyncStatus.Done, result.Status, result.Message);
        StringAssert.StartsWith(result.Message, "Sent 1,");
        Assert.IsFalse(a.Sync.IsStopping);

        a.Sync.AfterPscSync = null;
        Assert.AreNotEqual(SaveOutcome.Failed, a.Notes.Save());
        StringAssert.EndsWith(a.Read("Untitled.md"), "before and during");
        await a.SyncOk();
        await b.SyncOk();
        StringAssert.EndsWith(b.Read("Untitled.md"), "before and during");
    }

    [TestMethod]
    public async Task ASyncOverItsTimeLimitEndsAndSavingWorksAgain()
    {
        var (a, b) = await Pair();
        for (var i = 0; i < 200; i++)
        {
            a.Write($"Bulk {i:000}.md", new string('x', 20_000));
        }

        a.Notes.NewNote();
        a.Type("before");
        using (var limited = new SyncController(a.Paths, a.Store, a.Notes, null, budgetMilliseconds: 1))
        {
            var result = await limited.SyncAsync();
            Assert.AreEqual(SyncStatus.Cancelled, result.Status, result.Message);
            Assert.AreEqual(SyncMessages.StoppedOnItsOwn(TimeSpan.FromMilliseconds(1)), result.Message);
        }

        a.Type("after the limit");
        Assert.AreNotEqual(SaveOutcome.Failed, a.Notes.Save());
        StringAssert.EndsWith(a.Read("Untitled.md"), "after the limit");
        await a.SyncOk();
        await b.SyncOk();
        Assert.HasCount(201, b.Names());
    }

    [TestMethod]
    public async Task ClosingTheNoticeDuringASyncDoesNotStopIt()
    {
        var (a, b) = await Pair();
        for (var i = 0; i < 200; i++)
        {
            a.Write($"Bulk {i:000}.md", new string('x', 20_000));
        }

        var syncing = a.Sync.SyncAsync();
        Assert.IsTrue(a.Sync.IsSyncing);
        a.Notes.DismissNotice(); // All that the notice's close button does.

        var result = await syncing;
        Assert.AreEqual(SyncStatus.Done, result.Status, result.Message);
        await b.SyncOk();
        Assert.HasCount(200, b.Names());
    }

    [TestMethod]
    public async Task CleaningUpOldStopTokensDoesNotStopALaterSync()
    {
        var (a, b) = await Pair();
        await a.SyncOk();
        for (var i = 0; i < 200; i++)
        {
            a.Write($"Bulk {i:000}.md", new string('x', 20_000));
        }

        LeaveStoppedTokensBehind();
        var syncing = a.Sync.SyncAsync();
        var collections = 0;
        while (!syncing.IsCompleted)
        {
            GC.Collect();
            GC.WaitForPendingFinalizers();
            collections++;
            await Task.Delay(5);
        }

        var result = await syncing;
        Assert.AreEqual(SyncStatus.Done, result.Status, result.Message);
        Assert.IsGreaterThan(0, collections);
        await b.SyncOk();
        Assert.HasCount(200, b.Names());
    }

    // Never disposed, so only their finalizers can release them.
    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.NoInlining)]
    private static void LeaveStoppedTokensBehind()
    {
        for (var i = 0; i < 100; i++)
        {
            new SyncCancellation().Cancel();
        }
    }

    [TestMethod]
    public async Task TheSameNewNameOnBothDevicesKeepsBoth()
    {
        var (a, b) = await Pair();
        a.Write("New.md", "from Windows\n");
        b.Write("New.md", "from the Pixel\n");
        await a.SyncOk();
        await b.SyncOk();
        await a.SyncOk();

        CollectionAssert.AreEqual(a.Names(), b.Names());
        CollectionAssert.AreEquivalent(
            new[] { "from Windows\n", "from the Pixel\n" }, a.Names().Select(a.Read).ToArray());
        Assert.HasCount(1, b.Sync.Conflicts()!);
    }

    [TestMethod]
    public async Task ACaseOnlyRenameAgainstAnEditLosesNothing()
    {
        var (a, b) = await Pair();
        a.Write("Name.md", "body\n");
        await a.SyncOk();
        await b.SyncOk();

        File.Move(a.FileOf("Name.md"), a.FileOf("name.md"));
        b.Write("Name.md", "body edited\n");
        await b.SyncOk();
        for (var i = 0; i < 2; i++)
        {
            await a.Sync.SyncAsync();
            await b.Sync.SyncAsync();
        }

        // The device that renamed may stay unsynced, but no version disappears.
        CollectionAssert.Contains(b.Names().Select(b.Read).ToArray(), "body edited\n");
        Assert.IsNotEmpty(a.Names());
        Assert.IsTrue(a.Names().Select(a.Read).All(t => t is "body\n" or "body edited\n"));
        Assert.IsTrue(SharedFiles().Any(f => File.ReadAllText(f) == "body edited\n"));
    }

    /// <summary>D-030: reconnect, then delete or rename before the first sync.</summary>
    [TestMethod]
    public async Task AfterReconnectingRemovalsWaitForASyncAndThenTravel()
    {
        var (a, b) = await Pair();
        a.Write("Trip.md", "pack\n");
        await a.SyncOk();
        await b.SyncOk();
        Assert.AreEqual(SyncStatus.Done, a.Sync.Disconnect().Status);
        await Connect(a, "Windows PC", createNew: false);
        a.OpenTitled("Trip");
        var before = Hash(a.FileOf("Trip.md"));

        Assert.IsFalse(a.Notes.Delete());
        Assert.AreEqual(SyncMessages.SyncBeforeDeletion, a.Notes.Notice!.Message);
        Assert.IsTrue(a.Notes.Notice.OffersSync);
        Assert.IsFalse(a.Notes.Rename("Journey"));
        Assert.AreEqual(SyncMessages.SyncBeforeChange, a.Notes.Notice!.Message);
        CollectionAssert.AreEqual(new[] { "Trip.md" }, a.Names());
        Assert.AreEqual(before, Hash(a.FileOf("Trip.md")));

        await a.SyncOk();
        Assert.IsTrue(a.Notes.Delete(), a.Notes.Notice?.Message);
        await a.SyncApproving();
        await b.SyncApproving();
        await a.SyncOk();
        Assert.HasCount(0, a.Names());
        Assert.HasCount(0, b.Names());
    }

    [TestMethod]
    public async Task AFirstSyncThatFailsOrStopsKeepsRemovalsWaiting()
    {
        var a = Start("a");
        for (var i = 0; i < 200; i++)
        {
            a.Write($"Bulk {i:000}.md", new string('x', 20_000));
        }

        await Connect(a, "Windows PC", createNew: true);
        a.OpenTitled("Bulk 000");
        Assert.IsFalse(a.Notes.Delete(), "nothing has been synced yet");

        Directory.Move(Shared, Shared + " away");
        Assert.AreNotEqual(SyncStatus.Done, (await a.Sync.SyncAsync()).Status);
        Assert.IsFalse(a.Notes.Delete(), "a failed sync");
        Directory.Move(Shared + " away", Shared);

        using var limited = new SyncController(a.Paths, a.Store, a.Notes, null, budgetMilliseconds: 1);
        Assert.AreEqual(SyncStatus.Cancelled, (await limited.SyncAsync()).Status);
        Assert.IsFalse(a.Notes.Delete(), "a stopped sync");
        Assert.HasCount(200, a.Names());

        using var unlimited = new SyncController(a.Paths, a.Store, a.Notes, null);
        Assert.AreEqual(SyncStatus.Done, (await unlimited.SyncAsync()).Status);
        Assert.IsTrue(a.Notes.Delete(), a.Notes.Notice?.Message);
    }

    [TestMethod]
    public async Task AnUnreadableConnectionKeepsRemovalsWaiting()
    {
        var (a, _) = await Pair();
        a.Write("Trip.md", "pack\n");
        await a.SyncOk();
        a.OpenTitled("Trip");
        File.WriteAllText(a.Paths.SyncSettings, "not settings");

        using var restarted = new SyncController(a.Paths, a.Store, a.Notes, null);
        Assert.IsFalse(a.Notes.Delete());
        Assert.IsFalse(a.Notes.Rename("Journey"));
        CollectionAssert.AreEqual(new[] { "Trip.md" }, a.Names());
    }

    [TestMethod]
    public void TheStoppedOnItsOwnMessageCountsWholeSeconds()
    {
        Assert.AreEqual(
            "The sync stopped on its own after 1 second. Your notes are safe. Try again.",
            SyncMessages.StoppedOnItsOwn(TimeSpan.Zero));
        Assert.AreEqual(
            "The sync stopped on its own after 121 seconds. Your notes are safe. Try again.",
            SyncMessages.StoppedOnItsOwn(TimeSpan.FromMilliseconds(120_004)));
    }

    [TestMethod]
    public async Task SyncThenDisconnectPublishesADeleteSoItStaysDeleted()
    {
        var (a, b) = await Pair();
        a.Write("Gone.md", "going\n");
        a.Write("Stay.md", "stay\n");
        await a.SyncOk();
        await b.SyncOk();
        a.OpenTitled("Gone");
        Assert.IsTrue(a.Notes.Delete(), a.Notes.Notice?.Message);

        // Declining the deletion keeps the connection.
        var declined = await a.Sync.SyncThenDisconnectAsync(_ => Task.FromResult(false));
        Assert.AreNotEqual(SyncStatus.Done, declined.Status, declined.Message);
        StringAssert.StartsWith(declined.Message, "Still connected.");
        Assert.IsNotNull(a.Sync.Settings);

        var left = await a.Sync.SyncThenDisconnectAsync(_ => Task.FromResult(true));
        Assert.AreEqual(SyncStatus.Done, left.Status, left.Message);
        Assert.IsNull(a.Sync.Settings);
        await b.SyncApproving();
        CollectionAssert.AreEqual(new[] { "Stay.md" }, b.Names());

        await Connect(a, "Windows PC", createNew: false);
        await a.SyncOk();
        await b.SyncOk();
        CollectionAssert.AreEqual(new[] { "Stay.md" }, a.Names());
        CollectionAssert.AreEqual(new[] { "Stay.md" }, b.Names());
    }

    [TestMethod]
    public async Task SyncThenDisconnectStaysConnectedWhenTheSyncFails()
    {
        var (a, _) = await Pair();
        a.Write("Mine.md", "mine\n");
        await a.SyncOk();
        Directory.Move(Shared, Shared + "-away");

        var result = await a.Sync.SyncThenDisconnectAsync(_ => Task.FromResult(true));

        Assert.AreNotEqual(SyncStatus.Done, result.Status, result.Message);
        StringAssert.StartsWith(result.Message, "Still connected.");
        Assert.IsNotNull(a.Sync.Settings);
        Assert.IsTrue(File.Exists(a.Paths.SyncSettings));
        CollectionAssert.AreEqual(new[] { "Mine.md" }, a.Names());
    }

    [TestMethod]
    public async Task SyncThenDisconnectStaysConnectedUntilAConflictIsDecided()
    {
        var (a, b) = await Pair();
        a.Write("Both.md", "start\n");
        await a.SyncOk();
        await b.SyncOk();
        a.Write("Both.md", "from Windows\n");
        b.Write("Both.md", "from the Pixel\n");
        await b.SyncOk();

        var result = await a.Sync.SyncThenDisconnectAsync(_ => Task.FromResult(true));

        StringAssert.StartsWith(result.Message, "Still connected, so you can review the conflicts first.");
        Assert.IsNotNull(a.Sync.Settings);

        // A missing file is not a decision: the conflict still counts.
        File.Delete(a.FileOf(a.Sync.Conflicts()!.Single().CopyPath));
        var again = await a.Sync.SyncThenDisconnectAsync(_ => Task.FromResult(true));
        StringAssert.StartsWith(again.Message, "Still connected, so you can review the conflicts first.");

        var resolver = new ConflictResolver(a.Paths, a.Store);
        Assert.AreEqual(Resolution.Done, resolver.Dismiss(a.Sync.Conflicts()!.Single()));
        var left = await a.Sync.SyncThenDisconnectAsync(_ => Task.FromResult(true));
        Assert.AreEqual(SyncStatus.Done, left.Status, left.Message);
        Assert.IsNull(a.Sync.Settings);
    }

    /// <summary>A device with one undecided conflict between Idea.md and its copy.</summary>
    private async Task<(Device a, Device b, Conflict conflict)> Conflicted()
    {
        var (a, b) = await Pair();
        a.Write("Idea.md", "start\n");
        a.Write("Other.md", "other\n");
        await a.SyncOk();
        await b.SyncOk();
        a.Write("Idea.md", "from Windows\n");
        b.Write("Idea.md", "from the Pixel\n");
        await a.SyncOk();
        await b.SyncOk();
        return (a, b, b.Sync.Conflicts()!.Single());
    }

    private static void StillListed(Device device, Conflict conflict)
    {
        Assert.AreEqual(conflict.CopyPath, device.Sync.Conflicts()!.Single().CopyPath);
        Assert.IsNull(new ConflictResolver(device.Paths, device.Store).Open(conflict));
    }

    [TestMethod]
    [DataRow("delete the original")]
    [DataRow("rename the original")]
    [DataRow("delete the copy")]
    [DataRow("rename the copy")]
    public async Task AConflictStaysListedWhenAFileIsGoneHere(string what)
    {
        var (_, b, conflict) = await Conflicted();
        var name = what.EndsWith("copy") ? conflict.CopyPath : conflict.Path;
        if (what.StartsWith("delete"))
        {
            File.Delete(b.FileOf(name));
        }
        else
        {
            File.Move(b.FileOf(name), b.FileOf("Moved.md"));
        }

        StillListed(b, conflict);
        await b.SyncApproving();
        StillListed(b, conflict);
    }

    [TestMethod]
    public async Task AConflictStaysListedWhenTheOtherDeviceDeletesTheOriginal()
    {
        var (a, b, conflict) = await Conflicted();
        await a.SyncOk();
        File.Delete(a.FileOf("Idea.md"));
        await a.SyncApproving();
        await b.SyncApproving();

        Assert.IsFalse(File.Exists(b.FileOf("Idea.md")));
        StillListed(b, conflict);
    }

    [TestMethod]
    public async Task DismissChangesNoFileAndANewFileAtTheCopyPathListsItAgain()
    {
        var (_, b, conflict) = await Conflicted();
        var resolver = new ConflictResolver(b.Paths, b.Store);
        // Both files are there, so there is a choice to make and no dismissing.
        Assert.AreEqual(Resolution.Changed, resolver.Dismiss(conflict));
        File.Delete(b.FileOf("Idea.md"));
        var before = b.Names().ToDictionary(n => n, n => Hash(b.FileOf(n)));

        Assert.AreEqual(Resolution.Done, resolver.Dismiss(conflict));

        Assert.IsEmpty(b.Sync.Conflicts()!);
        CollectionAssert.AreEquivalent(before, b.Names().ToDictionary(n => n, n => Hash(b.FileOf(n))));
        var stored = File.ReadAllText(b.Paths.ConflictDecisions);
        Assert.IsFalse(stored.Contains("from the Pixel"), "decisions hold no note text");

        b.Write(conflict.CopyPath, "something else\n");
        Assert.HasCount(1, b.Sync.Conflicts()!);
    }

    [TestMethod]
    public async Task AChoiceHoldsOnlyWhileTheCopyPathStaysAsItWas()
    {
        var (_, b, conflict) = await Conflicted();
        var resolver = new ConflictResolver(b.Paths, b.Store);
        Assert.AreEqual(Resolution.Done, resolver.Apply(resolver.Open(conflict)!, ConflictChoice.KeepOther));
        Assert.IsEmpty(b.Sync.Conflicts()!);

        b.Write(conflict.CopyPath, "back again\n");

        Assert.HasCount(1, b.Sync.Conflicts()!);
    }

    [TestMethod]
    public async Task ANewConflictAtTheSamePathsShowsAgainEvenWithTheSameCopy()
    {
        var (_, b, conflict) = await Conflicted();
        var records = new[] { new ConflictInfo(conflict.Path, conflict.CopyPath, false) };
        var resolver = new ConflictResolver(b.Paths, b.Store);
        Assert.AreEqual(Resolution.Done, resolver.Apply(resolver.Open(conflict)!, ConflictChoice.KeepBoth));
        Assert.IsEmpty(ConflictDecisions.Waiting(b.Paths, records));

        // PSC adds a record for every conflict and removes none.
        Assert.HasCount(1, ConflictDecisions.Waiting(b.Paths, [.. records, .. records]));
        // A copy it has not written yet always waits.
        Assert.HasCount(1, ConflictDecisions.Waiting(
            b.Paths, [new ConflictInfo(conflict.Path, conflict.CopyPath, true)]));
        var unwritten = conflict with { Pending = true };
        Assert.IsNull(resolver.Open(unwritten));
        Assert.AreEqual(Resolution.Changed, resolver.Dismiss(unwritten));
    }

    [TestMethod]
    public async Task UnreadableDecisionsCountEveryConflict()
    {
        var (_, b, conflict) = await Conflicted();
        var resolver = new ConflictResolver(b.Paths, b.Store);
        Assert.AreEqual(Resolution.Done, resolver.Apply(resolver.Open(conflict)!, ConflictChoice.KeepBoth));
        File.WriteAllText(b.Paths.ConflictDecisions, "not json");

        Assert.HasCount(1, b.Sync.Conflicts()!);
        var result = await b.Sync.SyncThenDisconnectAsync(_ => Task.FromResult(true));
        StringAssert.StartsWith(result.Message, "Still connected, so you can review the conflicts first.");
        Assert.IsNotNull(b.Sync.Settings);
    }

    [TestMethod]
    public async Task UnreadableRecordsAreNeverTreatedAsNoConflicts()
    {
        var (_, b, _) = await Conflicted();
        b.Sync.Dispose();
        var states = Directory.GetFiles(b.Paths.PscData, "*.sqlite*", SearchOption.AllDirectories);
        Assert.IsNotEmpty(states);
        foreach (var state in states)
        {
            File.WriteAllText(state, "not a database, long enough to be read as a header ".PadRight(8192, 'x'));
        }

        var restarted = new SyncController(b.Paths, b.Store, b.Notes, null);
        open.Add(restarted);

        Assert.IsNull(restarted.Conflicts());
        var result = await restarted.SyncThenDisconnectAsync(_ => Task.FromResult(true));
        StringAssert.StartsWith(result.Message, "Still connected");
        Assert.IsNotNull(restarted.Settings);
    }

    [TestMethod]
    public async Task ASyncWithUnknownConflictsStaysConnected()
    {
        var (a, _) = await Pair();
        var done = await a.SyncOk() with { ConflictsUnknown = true };

        StringAssert.StartsWith(
            SyncController.WhyStillConnected(done), "Still connected, because conflicts could not be checked.");
        Assert.IsNull(SyncController.WhyStillConnected(done with { ConflictsUnknown = false }));
    }

    [TestMethod]
    public async Task SyncThenDisconnectStaysConnectedWhenTheSyncIsStopped()
    {
        var (a, _) = await Pair();
        for (var i = 0; i < 200; i++)
        {
            a.Write($"Bulk {i:000}.md", new string('x', 20_000));
        }

        using var limited = new SyncController(a.Paths, a.Store, a.Notes, null, budgetMilliseconds: 1);
        var result = await limited.SyncThenDisconnectAsync(_ => Task.FromResult(true));

        Assert.AreEqual(SyncStatus.Cancelled, result.Status, result.Message);
        StringAssert.StartsWith(result.Message, "Still connected. The sync stopped on its own after ");
        Assert.IsNotNull(limited.Settings);
        Assert.IsTrue(File.Exists(a.Paths.SyncSettings));
    }

    /// <summary>Simulated: the folder route cannot produce an incomplete listing.</summary>
    [TestMethod]
    public async Task AnIncompleteSyncIsNotTreatedAsSent()
    {
        var (a, _) = await Pair();
        var done = await a.Sync.SyncAsync();
        Assert.IsNull(SyncController.WhyStillConnected(done));
        Assert.IsTrue(SyncController.SawEverything(done), "a complete sync releases the D-030 and D-027 holds");

        foreach (var report in new[]
        {
            done.Report! with { incompleteListing = true },
            done.Report! with { staleFullReconcile = true },
        })
        {
            var incomplete = new SyncResult(SyncStatus.Done, SyncMessages.Summarize(report)) { Report = report };
            var reason = SyncController.WhyStillConnected(incomplete);
            StringAssert.StartsWith(reason, "Still connected.");
            StringAssert.Contains(reason, "Not everything could be checked.");
            // D-030 (no delete or rename) and D-027 (a copy is held) release only on a sync that saw everything.
            Assert.IsFalse(SyncController.SawEverything(incomplete), "a sync that did not see everything keeps the holds");
        }

        Assert.IsFalse(SyncController.SawEverything(new SyncResult(SyncStatus.Cancelled, "")), "a stopped sync keeps the holds");
    }

    /// <summary>
    /// Contract section 4, case 7: PSC keeps what it had synced across a
    /// disconnect, so an unsynced delete travels after reconnecting. A note put
    /// back before that stays.
    /// </summary>
    [TestMethod]
    [DataRow(false)]
    [DataRow(true)]
    public async Task ADeleteNotSyncedBeforeDisconnectingStaysDeleted(bool restored)
    {
        var (a, b) = await Pair();
        a.Write("Gone.md", "maybe\n");
        a.Write("Stay.md", "stay\n");
        await a.SyncOk();
        await b.SyncOk();

        a.OpenTitled("Gone");
        Assert.IsTrue(a.Notes.Delete(), a.Notes.Notice?.Message);
        Assert.AreEqual(SyncStatus.Done, a.Sync.Disconnect().Status);
        if (restored)
        {
            a.Write("Gone.md", "maybe\n");
        }

        await b.SyncOk();
        Assert.HasCount(2, b.Names(), "a disconnected delete goes nowhere");

        await Connect(a, "Windows PC", createNew: false);
        if (restored)
        {
            await a.SyncOk();
        }
        else
        {
            // Half of this small library, so it asks before the delete travels.
            var asked = await a.Sync.SyncAsync();
            Assert.AreEqual(SyncStatus.NeedsConfirmation, asked.Status, asked.Message);
            var approved = await a.Sync.ConfirmDeletionsAsync(asked.Deletions!);
            Assert.AreEqual(SyncStatus.Done, approved.Status, approved.Message);
        }

        var incoming = await b.Sync.SyncAsync();
        if (incoming.Status == SyncStatus.NeedsConfirmation)
        {
            incoming = await b.Sync.ConfirmDeletionsAsync(incoming.Deletions!);
        }
        Assert.AreEqual(SyncStatus.Done, incoming.Status, incoming.Message);

        var expected = restored ? new[] { "Gone.md", "Stay.md" } : new[] { "Stay.md" };
        CollectionAssert.AreEqual(expected, a.Names());
        CollectionAssert.AreEqual(expected, b.Names());
    }

    /// <summary>
    /// PSC's copy carries the same id line. After a restart the copy sorts first,
    /// so the core gives it the real id; choices must still act on the right file.
    /// </summary>
    [TestMethod]
    [DataRow(ConflictChoice.KeepThisDevice)]
    [DataRow(ConflictChoice.KeepBoth)]
    public async Task ADuplicateIdAfterARestartStillActsOnTheRightFile(ConflictChoice choice)
    {
        const string id = "id: 33333333-3333-3333-3333-333333333333";
        var head = $"---\n{id}\n---\n";
        var (a, b) = await Pair();
        a.Write("Idea.md", head + "start\n");
        await a.SyncOk();
        await b.SyncOk();
        a.Write("Idea.md", head + "from Windows\n");
        b.Write("Idea.md", head + "from the Pixel\n");
        await a.SyncOk();
        await b.SyncOk();
        b.Sync.Dispose();
        b.Store.Dispose();

        var restarted = Start("b");
        var pair = new ConflictResolver(restarted.Paths, restarted.Store)
            .Open(restarted.Sync.Conflicts()!.Single())!;
        Assert.AreEqual(head + "from Windows\n", pair.Original.text);
        Assert.AreEqual(head + "from the Pixel\n", pair.Copy.text);
        Assert.AreEqual(Resolution.Done, new ConflictResolver(restarted.Paths, restarted.Store).Apply(pair, choice));

        if (choice == ConflictChoice.KeepThisDevice)
        {
            CollectionAssert.AreEqual(new[] { "Idea.md" }, restarted.Names());
            Assert.AreEqual(head + "from the Pixel\n", restarted.Read("Idea.md"));
            return;
        }

        // Known limitation: editing the copy keeps the shared id line.
        var copy = pair.Info.CopyPath;
        restarted.OpenTitled(Path.GetFileNameWithoutExtension(copy));
        restarted.Type("more\n");
        Assert.AreEqual(SaveOutcome.Saved, restarted.Notes.Save());
        StringAssert.Contains(restarted.Read(copy), id);
        Assert.AreEqual(head + "from Windows\n", restarted.Read("Idea.md"));
    }

    [TestMethod]
    public async Task AKilledSyncIsFinishedByTheNextOne()
    {
        if (Environment.GetEnvironmentVariable(KillRoot) is not null)
        {
            await SyncUntilKilled();
            return;
        }

        const int count = 200;
        var (a, b) = await Pair();
        for (var i = 0; i < count; i++)
        {
            a.Write($"Bulk {i:000}.md", $"{i}\n" + new string('x', 20_000));
        }

        var before = a.Names().Select(n => Hash(a.FileOf(n))).ToArray();
        a.Sync.Dispose();
        a.Store.Dispose();

        var start = new ProcessStartInfo(
            Environment.GetEnvironmentVariable("DOTNET_HOST_PATH") ?? "dotnet",
            ["test", typeof(SyncTests).Assembly.Location, "--filter", $"Name={nameof(AKilledSyncIsFinishedByTheNextOne)}"])
        {
            RedirectStandardOutput = true,
            RedirectStandardError = true,
        };
        start.Environment[KillRoot] = root;
        using (var child = Process.Start(start)!)
        {
            var output = child.StandardOutput.ReadToEndAsync();
            var errors = child.StandardError.ReadToEndAsync();
            using var limit = new CancellationTokenSource(TimeSpan.FromMinutes(2));
            await child.WaitForExitAsync(limit.Token);
            await Task.WhenAll(output, errors);
            Assert.AreNotEqual(0, child.ExitCode, "the child was supposed to die mid-sync");
        }

        var sent = SharedBulkNotes();
        Assert.IsTrue(sent is > 0 and < count, $"killed mid-sync, {sent} of {count} sent");

        var again = Start("a");
        await again.SyncOk();
        await b.SyncOk();
        CollectionAssert.AreEqual(before, again.Names().Select(n => Hash(again.FileOf(n))).ToArray());
        CollectionAssert.AreEqual(before, b.Names().Select(n => Hash(b.FileOf(n))).ToArray());
    }

    private int SharedBulkNotes() =>
        SharedFiles().Count(f => Path.GetFileName(f).StartsWith("Bulk ", StringComparison.Ordinal));

    private async Task SyncUntilKilled()
    {
        var a = Start("a");
        new Thread(() =>
        {
            while (true)
            {
                try
                {
                    if (SharedBulkNotes() >= 5)
                    {
                        Process.GetCurrentProcess().Kill();
                    }
                }
                catch (IOException)
                {
                    // A file moved while it was being listed. Look again.
                }
            }
        })
        { IsBackground = true }.Start();
        await a.Sync.SyncAsync();
        await Task.Delay(TimeSpan.FromSeconds(30));
    }

    /// <summary>Holds "am I offline?" open, so a connect can be cancelled while it waits.</summary>
    private sealed class StalledServices : PlatformServices
    {
        public ManualResetEventSlim Entered { get; } = new();

        public ManualResetEventSlim Go { get; } = new();

        public bool IsOffline()
        {
            Entered.Set();
            Go.Wait(TimeSpan.FromSeconds(30));
            return true;
        }

        public CredentialLookup LoadGithubCredential(string connection) => new CredentialLookup.Missing();

        public bool SaveGithubCredential(string connection, GitHubCredential credential) => true;

        public bool DeleteGithubCredential(string connection) => true;
    }

    [TestMethod]
    public async Task ACancelledConnectLeavesNothingConnected()
    {
        var services = new StalledServices();
        var a = Start("a", services);
        var form = new SyncSettings { Owner = "example-owner", Repository = "example-repo", ClientId = "example-id" };
        var attempt = a.Sync.ConnectAsync(form, createNew: false, _ => Assert.Fail("cancelled"));
        Assert.IsTrue(services.Entered.Wait(TimeSpan.FromSeconds(30)));

        a.Sync.CancelConnect();
        var result = await attempt;
        services.Go.Set();

        Assert.AreEqual(SyncStatus.Cancelled, result.Status, result.Message);
        Assert.IsNull(a.Sync.Settings);
        Assert.IsFalse(File.Exists(a.Paths.SyncSettings));
        Assert.IsFalse(a.Sync.IsConnecting);
    }

    /// <summary>Simulated: no real sign-in expires here.</summary>
    [TestMethod]
    public void AnExpiredSignInAsksToSignInAgain()
    {
        var result = SyncController.Failure(new PscException.AuthExpired());
        Assert.AreEqual(SyncStatus.SignInAgain, result.Status);
        Assert.AreEqual("Sign in again", result.Message.TrimEnd('.'));
    }

    [TestMethod]
    public async Task JoiningAnEmptySharedCopyAsksForTheFirstDeviceToBeSetUpFirst()
    {
        var b = Start("b");
        var result = await b.Sync.ConnectAsync(Folder("Pixel 7"), createNew: false, _ => Assert.Fail("no sign-in"));
        Assert.AreEqual(SyncStatus.Problem, result.Status, result.Message);
        Assert.AreEqual(SyncMessages.NothingToJoin, result.Message);
        Assert.IsNull(b.Sync.Settings);
        Assert.IsFalse(SharedFiles().Any());

        // Once the first device has set it up, the same join works.
        var a = Start("a");
        await Connect(a, "Windows PC", createNew: true);
        await Connect(b, "Pixel 7", createNew: false);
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
