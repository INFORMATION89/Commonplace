using Commonplace.Notes;

namespace Commonplace.Tests;

/// <summary>The app's workflows against a real core and a temporary library.</summary>
[TestClass]
public sealed class NotesViewModelTests : IDisposable
{
    private readonly AppPaths paths =
        new(Path.Combine(Path.GetTempPath(), "commonplace-tests", Guid.NewGuid().ToString("N")));

    private readonly List<NoteStore> stores = [];
    private string shown = string.Empty;

    public void Dispose()
    {
        stores.ForEach(s => s.Dispose());
        if (Directory.Exists(paths.Root))
        {
            foreach (var file in new DirectoryInfo(paths.Root).EnumerateFiles("*", SearchOption.AllDirectories))
            {
                file.IsReadOnly = false;
            }

            Directory.Delete(paths.Root, recursive: true);
        }
    }

    private NotesViewModel Start()
    {
        var store = new NoteStore(paths);
        stores.Add(store);
        var model = new NotesViewModel(store);
        model.DocumentReplaced += text => shown = text;
        model.Load();
        return model;
    }

    private string FileOf(string name) => Path.Combine(paths.Library, name);

    private void Type(NotesViewModel model, string more) => model.Edit(shown + more);

    [TestMethod]
    public void CreateTypeSaveAndRestartKeepsTheNote()
    {
        var model = Start();
        Assert.IsTrue(model.NewNote());
        Type(model, "hello\rworld");
        Assert.AreEqual(SaveState.Saving, model.State);
        Assert.AreEqual(SaveOutcome.Saved, model.Save());
        Assert.AreEqual("Saved", model.StateText);
        var written = File.ReadAllText(FileOf("Untitled.md"));
        StringAssert.EndsWith(written, "---\nhello\nworld");

        var restarted = Start();
        Assert.HasCount(1, restarted.Notes);
        Assert.IsTrue(restarted.OpenNote(restarted.Notes[0].Id));
        Assert.AreEqual(LineEndings.ForEditor(written), shown);
        Assert.IsFalse(restarted.HasUnsavedChanges);
    }

    [TestMethod]
    public void UnsavedTextCanBeKeptOutsideTheLibrary()
    {
        var model = Start();
        Assert.IsTrue(model.NewNote());
        Type(model, "not saved yet");

        Assert.IsTrue(model.KeepRecoveryCopy());

        var copy = Directory.GetFiles(paths.Recovered).Single();
        StringAssert.EndsWith(File.ReadAllText(copy), "---\nnot saved yet");
        Assert.HasCount(1, Directory.GetFiles(paths.Library));
    }

    [TestMethod]
    public void AFailedRecoveryCopyIsReported()
    {
        var model = Start();
        Assert.IsTrue(model.NewNote());
        Type(model, "not saved yet");
        Directory.CreateDirectory(paths.State);
        File.WriteAllText(paths.Recovered, "a file where the folder should be");

        Assert.IsFalse(model.KeepRecoveryCopy());

        Assert.AreEqual(NoticeKind.Error, model.Notice!.Kind);
        Assert.AreEqual("Your text could not be kept", model.Notice.Title);
        Assert.IsTrue(model.HasUnsavedChanges);
    }

    [TestMethod]
    public void OpeningAFileWritesNothingAndTheFirstEditAddsTheId()
    {
        Directory.CreateDirectory(paths.Library);
        File.WriteAllText(FileOf("Mine.md"), "one\r\ntwo\r\n");
        var model = Start();
        Assert.IsTrue(model.OpenNote(model.Notes[0].Id));
        Assert.AreEqual(SaveOutcome.Clean, model.Save());
        Assert.AreEqual("one\r\ntwo\r\n", File.ReadAllText(FileOf("Mine.md")));

        Type(model, "three\r");
        Assert.AreEqual(SaveOutcome.Saved, model.Save());
        var written = File.ReadAllText(FileOf("Mine.md"));
        StringAssert.StartsWith(written, "---\r\nid: ");
        StringAssert.EndsWith(written, "\r\n---\r\none\r\ntwo\r\nthree\r\n");
        Assert.AreEqual(LineEndings.ForEditor(written), shown);
        Assert.IsFalse(model.HasUnsavedChanges);
    }

    [TestMethod]
    public void SwitchingNotesSavesTheFirstOne()
    {
        var model = Start();
        model.NewNote();
        var first = model.Selected!.Id;
        Type(model, "first text");
        model.NewNote();

        StringAssert.EndsWith(File.ReadAllText(FileOf("Untitled.md")), "first text");
        Assert.HasCount(2, model.Notes);
        Assert.AreNotEqual(first, model.Selected!.Id);
        model.OpenNote(first);
        StringAssert.EndsWith(shown, "first text");
    }

    [TestMethod]
    public void RenameKeepsTheTextAndReportsABadName()
    {
        var model = Start();
        model.NewNote();
        Type(model, "body");
        Assert.IsTrue(model.Rename("Plans: 2027"));
        Assert.AreEqual("Plans- 2027", model.OpenTitle);
        Assert.AreEqual("Plans- 2027", model.Selected!.Title);
        StringAssert.EndsWith(File.ReadAllText(FileOf("Plans- 2027.md")), "body");

        Assert.IsFalse(model.Rename("..."));
        Assert.AreEqual(NoticeKind.Error, model.Notice!.Kind);
        Assert.IsTrue(File.Exists(FileOf("Plans- 2027.md")));
    }

    [TestMethod]
    public void AnOutsideChangeWhileTypingMakesACopy()
    {
        var model = Start();
        model.NewNote();
        Type(model, "mine");
        File.WriteAllText(FileOf("Untitled.md"), "theirs");

        Assert.AreEqual(SaveOutcome.Conflict, model.Save());

        Assert.AreEqual("theirs", File.ReadAllText(FileOf("Untitled.md")));
        Assert.AreEqual(SaveState.Conflict, model.State);
        StringAssert.StartsWith(model.OpenTitle, "Untitled (conflict ");
        StringAssert.EndsWith(shown, "mine");
        StringAssert.Contains(model.Notice!.Message, model.OpenTitle + ".md");
        Assert.HasCount(2, model.Notes);
        Assert.AreEqual(model.OpenTitle, model.Selected!.Title);
    }

    [TestMethod]
    public void RefreshShowsAnOutsideChangeAndAnOutsideDelete()
    {
        var model = Start();
        model.NewNote();
        var edited = File.ReadAllText(FileOf("Untitled.md")) + "from elsewhere";
        File.WriteAllText(FileOf("Untitled.md"), edited);

        model.Refresh();
        Assert.AreEqual(LineEndings.ForEditor(edited), shown);

        File.Delete(FileOf("Untitled.md"));
        model.Refresh();
        Assert.IsFalse(model.HasOpenNote);
        Assert.IsEmpty(model.Notes);
        Assert.AreEqual(NoticeKind.Warning, model.Notice!.Kind);
    }

    [TestMethod]
    public void AFailedSaveKeepsTheTextAndCanBeRetried()
    {
        var model = Start();
        model.NewNote();
        var file = new FileInfo(FileOf("Untitled.md")) { IsReadOnly = true };
        Type(model, "precious");

        Assert.AreEqual(SaveOutcome.Failed, model.Save());
        Assert.AreEqual(SaveState.Failed, model.State);
        Assert.AreEqual(NoticeKind.Error, model.Notice!.Kind);
        Assert.IsTrue(model.HasUnsavedChanges);
        Assert.IsFalse(model.NewNote(), "moving on would drop the text");

        file.IsReadOnly = false;
        Assert.AreEqual(SaveOutcome.Saved, model.Save());
        Assert.IsNull(model.Notice);
        StringAssert.EndsWith(File.ReadAllText(file.FullName), "precious");
    }

    [TestMethod]
    public void DeleteRemovesTheNoteFromTheLibrary()
    {
        var model = Start();
        model.NewNote();
        // A unique name keeps test items apart in the Recycle Bin.
        Assert.IsTrue(model.Rename($"Test {Guid.NewGuid():N}"));
        Assert.IsTrue(model.Delete(), model.Notice?.Message);
        Assert.IsFalse(model.HasOpenNote);
        Assert.IsEmpty(model.Notes);
        Assert.IsEmpty(Directory.GetFiles(paths.Library));
    }

    [TestMethod]
    public void AReadOnlyViewNeverSaves()
    {
        var model = Start();
        model.NewNote();
        var before = File.ReadAllText(FileOf("Untitled.md"));
        model.MakeReadOnly();
        model.Edit("different");
        Assert.AreEqual(SaveOutcome.Clean, model.Save());
        Assert.AreEqual(before, File.ReadAllText(FileOf("Untitled.md")));
    }

    [TestMethod]
    public void NothingPrivateIsWrittenIntoTheLibrary()
    {
        var model = Start();
        model.NewNote();
        Type(model, "one");
        model.Save();
        CrashLog.Write(paths, new InvalidOperationException("secret note words"));

        CollectionAssert.AreEqual(
            new[] { "Untitled.md" },
            Directory.GetFileSystemEntries(paths.Library).Select(Path.GetFileName).ToArray());
        var log = Directory.GetFiles(Path.Combine(paths.State, AppConfig.LogFolderName)).Single();
        Assert.DoesNotContain("secret", File.ReadAllText(log));
    }
}
