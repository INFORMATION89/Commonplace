using System.ComponentModel;
using Commonplace.Core;
using Commonplace.Notes;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;

namespace Commonplace.App;

/// <summary>Connects the controls to <see cref="NotesViewModel"/>.</summary>
public sealed partial class MainWindow : Window
{
    private readonly DispatcherQueueTimer autosave;
    private readonly NoteStore? store;
    private readonly NotesViewModel? notes;
    private bool dialogOpen;

    public MainWindow(AppPaths paths)
    {
        InitializeComponent();
        autosave = DispatcherQueue.CreateTimer();
        autosave.Interval = AppConfig.AutosaveDelay;
        autosave.IsRepeating = false;
        autosave.Tick += (_, _) => SaveNow();

        try
        {
            store = new NoteStore(paths);
        }
        catch (Exception error) when (error is UniffiException or IOException or UnauthorizedAccessException)
        {
            ShowEditor();
            ShowNotice(new Notice(
                NoticeKind.Error,
                "Your notes folder could not be opened",
                $"Check that {paths.Library} exists and can be written to, then restart."));
            return;
        }

        notes = new NotesViewModel(store);
        notes.DocumentReplaced += ShowDocument;
        notes.PropertyChanged += OnViewModelChanged;
        NoteList.ItemsSource = notes.Notes;
        Activated += OnActivated;
        AppWindow.Closing += OnClosing;
        StartSync(paths, store, notes);
        Closed += (_, _) =>
        {
            sync?.Dispose();
            store.Dispose();
        };
        ShowEditor();
        notes.Load();
    }

    public void BringToFront()
    {
        if (AppWindow.Presenter is OverlappedPresenter { State: OverlappedPresenterState.Minimized } window)
        {
            window.Restore();
        }

        Activate();
    }

    /// <summary>Takes the latest text from the editor and saves it.</summary>
    private SaveOutcome SaveNow()
    {
        autosave.Stop();
        if (notes is null)
        {
            return SaveOutcome.Clean;
        }

        notes.Edit(Editor.Text);
        return notes.Save();
    }

    private void ShowDocument(string text)
    {
        // Keeps the caret in place when the app only added a line above it.
        var old = Editor.Text;
        var caret = Math.Min(Editor.SelectionStart, old.Length);
        var onlyAddedAbove = old.Length > 0 && text.EndsWith(old, StringComparison.Ordinal);
        Editor.Text = text;
        Editor.SelectionStart = onlyAddedAbove || text.EndsWith(old[caret..], StringComparison.Ordinal)
            ? Math.Max(0, text.Length - (old.Length - caret))
            : text.Length;
        if (Editor.Text != text)
        {
            notes!.MakeReadOnly();
        }
    }

    private void OnViewModelChanged(object? sender, PropertyChangedEventArgs args)
    {
        switch (args.PropertyName)
        {
            case nameof(NotesViewModel.Selected):
                NoteList.SelectedItem = notes!.Selected;
                break;
            case nameof(NotesViewModel.Notice):
                ShowNotice(notes!.Notice);
                break;
            default:
                ShowEditor();
                break;
        }
    }

    private void ShowEditor()
    {
        var hasNote = notes?.HasOpenNote == true;
        EditorPane.Visibility = hasNote ? Visibility.Visible : Visibility.Collapsed;
        EmptyText.Visibility = hasNote ? Visibility.Collapsed : Visibility.Visible;
        var syncing = sync?.IsSyncing == true;
        NewButton.IsEnabled = notes is not null && !syncing;
        RenameButton.IsEnabled = hasNote && !syncing;
        DeleteButton.IsEnabled = hasNote && !syncing;
        SyncButton.IsEnabled = notes is not null && !syncing;
        var stopping = sync?.IsStopping == true;
        SyncNowButton.IsEnabled = sync?.Settings is not null && !stopping;
        SyncNowButton.Label = stopping ? "Stopping…" : syncing ? "Stop sync" : "Sync now";
        AutomationProperties.SetName(SyncNowButton, SyncNowButton.Label);
        Editor.IsReadOnly = notes?.IsReadOnly == true;
        TitleText.Text = notes?.OpenTitle ?? string.Empty;
        StateText.Text = notes?.StateText ?? string.Empty;
    }

    private void ShowNotice(Notice? notice)
    {
        if (notice is null)
        {
            NoticeBar.IsOpen = false;
            return;
        }

        NoticeBar.Severity = notice.Kind switch
        {
            NoticeKind.Error => InfoBarSeverity.Error,
            NoticeKind.Warning => InfoBarSeverity.Warning,
            _ => InfoBarSeverity.Informational,
        };
        NoticeBar.Title = notice.Title;
        NoticeBar.Message = notice.Message;
        NoticeBar.ActionButton = notice.OffersSync ? SyncFromNotice() : null;
        NoticeBar.IsOpen = true;
    }

    private void OnNoticeClosed(InfoBar sender, InfoBarClosedEventArgs args)
    {
        if (args.Reason == InfoBarCloseReason.CloseButton)
        {
            notes?.DismissNotice();
        }
    }

    private void OnTextChanged(object sender, TextChangedEventArgs args)
    {
        if (notes is null)
        {
            return;
        }

        notes.Edit(Editor.Text);
        if (notes.HasUnsavedChanges)
        {
            // Restarting makes the save wait for a pause in typing.
            autosave.Stop();
            autosave.Start();
        }
    }

    private void OnSelectionChanged(object sender, SelectionChangedEventArgs args)
    {
        if (NoteList.SelectedItem is NoteItem item && item.Id != notes!.Selected?.Id)
        {
            SaveNow();
            notes.OpenNote(item.Id);
        }
    }

    private void NewNote()
    {
        SaveNow();
        if (notes?.NewNote() == true)
        {
            Editor.Focus(FocusState.Programmatic);
        }
    }

    private async Task RenameAsync()
    {
        if (notes?.Selected is not { } target || dialogOpen)
        {
            return;
        }

        SaveNow();
        var oldTitle = target.Title;
        var name = new TextBox { Text = oldTitle, SelectionStart = 0, SelectionLength = oldTitle.Length };
        AutomationProperties.SetName(name, "New name");
        var confirmed = await AskAsync("Rename note", name, "Rename", ContentDialogButton.Primary);
        if (confirmed && notes.Selected?.Id == target.Id && name.Text != oldTitle)
        {
            notes.Rename(name.Text);
        }
    }

    private async Task DeleteAsync()
    {
        if (notes?.Selected is not { } target || dialogOpen)
        {
            return;
        }

        SaveNow();
        var history = sync?.Settings is null
            ? string.Empty
            : " Earlier versions stay in the GitHub repository's history.";
        var confirmed = await AskAsync(
            "Delete note?",
            $"“{target.Title}” will be moved to the Recycle Bin.{history}",
            "Delete",
            ContentDialogButton.Close);
        if (confirmed && notes.Selected?.Id == target.Id)
        {
            autosave.Stop();
            notes.Delete();
        }
    }

    private async Task<bool> AskAsync(string title, object content, string action, ContentDialogButton preferred)
    {
        dialogOpen = true;
        try
        {
            var dialog = new ContentDialog
            {
                XamlRoot = Root.XamlRoot,
                Title = title,
                Content = content,
                PrimaryButtonText = action,
                CloseButtonText = "Cancel",
                DefaultButton = preferred,
            };
            return await dialog.ShowAsync() == ContentDialogResult.Primary;
        }
        finally
        {
            dialogOpen = false;
        }
    }

    private void OnActivated(object sender, WindowActivatedEventArgs args)
    {
        SaveNow();
        if (args.WindowActivationState != WindowActivationState.Deactivated)
        {
            notes!.Refresh();
        }
    }

    private async void OnClosing(AppWindow sender, AppWindowClosingEventArgs args)
    {
        if (sync is { IsSyncing: true } && !stoppingToClose)
        {
            // Stop safely first, then come back here to save and close.
            args.Cancel = true;
            stoppingToClose = true;
            await sync.StopAsync();
            Close();
            return;
        }

        var outcome = SaveNow();
        if (outcome == SaveOutcome.Conflict)
        {
            args.Cancel = true; // Stay open so the message can be read.
        }
        else if (outcome is SaveOutcome.Failed or SaveOutcome.Deferred)
        {
            args.Cancel = true;
            if (!dialogOpen && await AskAsync(
                "Close without saving?",
                "Your latest changes could not be saved to the note. If you close, "
                + "Commonplace will try to keep a copy in its recovery folder.",
                "Close anyway",
                ContentDialogButton.Close))
            {
                if (notes!.KeepRecoveryCopy())
                {
                    Close();
                }
            }
        }
    }

    private void OnNew(object sender, RoutedEventArgs args) => NewNote();

    private async void OnRename(object sender, RoutedEventArgs args) => await RenameAsync();

    private async void OnDelete(object sender, RoutedEventArgs args) => await DeleteAsync();

    private void OnNewShortcut(KeyboardAccelerator sender, KeyboardAcceleratorInvokedEventArgs args)
    {
        args.Handled = true;
        if (!dialogOpen)
        {
            NewNote();
        }
    }

    private void OnSaveShortcut(KeyboardAccelerator sender, KeyboardAcceleratorInvokedEventArgs args)
    {
        args.Handled = true;
        SaveNow();
    }

    private async void OnRenameShortcut(KeyboardAccelerator sender, KeyboardAcceleratorInvokedEventArgs args)
    {
        args.Handled = true;
        await RenameAsync();
    }

    // Delete only acts from the list, never while typing in the editor.
    private async void OnListKeyDown(object sender, KeyRoutedEventArgs args)
    {
        if (args.Key == Windows.System.VirtualKey.Delete)
        {
            args.Handled = true;
            await DeleteAsync();
        }
    }
}
