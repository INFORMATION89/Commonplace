using System.Net.NetworkInformation;
using Commonplace.Notes;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;

namespace Commonplace.App;

/// <summary>The sync button, its dialogs and the conflict screen.</summary>
public sealed partial class MainWindow
{
    private SyncController? sync;
    private ConflictResolver? conflicts;
    private bool stoppingToClose;

    private void StartSync(AppPaths paths, NoteStore noteStore, NotesViewModel model)
    {
        var services = new PSC.CredentialManagerServices(
            AppConfig.CredentialService, () => !NetworkInterface.GetIsNetworkAvailable());
        sync = new SyncController(paths, noteStore, model, services);
        sync.Changed += ShowEditor;
        conflicts = new ConflictResolver(paths, noteStore);
    }

    private Button SyncFromNotice()
    {
        var button = new Button { Content = "Sync now" };
        AutomationProperties.SetName(button, "Sync now, from the message");
        button.Click += (sender, args) =>
        {
            if (sync is { IsSyncing: false })
            {
                notes?.DismissNotice();
                OnSyncNow(sender, args);
            }
        };
        return button;
    }

    private async void OnSyncNow(object sender, RoutedEventArgs args)
    {
        if (sync is null)
        {
            return;
        }

        if (sync.IsSyncing)
        {
            Tell(NoticeKind.Information, SyncMessages.Stopping);
            await sync.StopAsync();
            return;
        }

        if (!dialogOpen)
        {
            SaveNow();
            await FinishSyncAsync(await sync.SyncAsync());
        }
    }

    private async Task FinishSyncAsync(SyncResult result)
    {
        while (result is { Status: SyncStatus.NeedsConfirmation, Deletions: { } batch })
        {
            if (!await ApproveDeletionsAsync(batch))
            {
                Tell(NoticeKind.Warning, "Nothing was removed. Sync did not finish.");
                return;
            }

            result = await sync!.ConfirmDeletionsAsync(batch);
        }

        var waiting = sync!.Conflicts()?.Count;
        var message = waiting switch
        {
            null => $"{result.Message} Conflicts could not be checked.",
            > 0 => $"{result.Message} Open Sync settings to review conflicts.",
            _ => result.Message,
        };
        Tell(
            result.Status == SyncStatus.Done && waiting == 0 ? NoticeKind.Information : NoticeKind.Warning,
            message);
        if (result.Status == SyncStatus.SignInAgain && !dialogOpen)
        {
            await ShowConnectAsync();
        }
    }

    private async Task<bool> ApproveDeletionsAsync(DeletionBatch batch) =>
        !dialogOpen && await AskAsync(
            $"Remove {batch.Count} of {batch.Total} notes?",
            "This sync would remove them to match the other copy. Choose Cancel to remove nothing. "
            + "Earlier versions stay in the GitHub repository's history.",
            "Remove",
            ContentDialogButton.Close);

    private void Tell(NoticeKind kind, string message) => ShowNotice(new Notice(kind, "Sync", message));

    private async Task AskToDisconnectAsync()
    {
        var dialog = new ContentDialog
        {
            XamlRoot = Root.XamlRoot,
            Title = "Disconnect from GitHub?",
            Content = new TextBlock
            {
                TextWrapping = TextWrapping.Wrap,
                Text = "Sync first so your other devices get your latest changes.\n\n"
                + "If you disconnect without syncing, changes and deletions not synced yet "
                + "stay on this device, and are sent if it reconnects to the same repository.\n\n"
                + "Disconnect forgets the sign-in on this device. Your notes stay here.",
            },
            PrimaryButtonText = "Sync, then disconnect",
            SecondaryButtonText = "Disconnect without syncing",
            CloseButtonText = "Cancel",
            DefaultButton = ContentDialogButton.Primary,
        };
        var choice = await ShowAsync(dialog);
        if (choice == ContentDialogResult.None)
        {
            return;
        }

        var result = choice == ContentDialogResult.Primary
            ? await sync!.SyncThenDisconnectAsync(ApproveDeletionsAsync)
            : sync!.Disconnect();
        Tell(result.Status == SyncStatus.Done ? NoticeKind.Information : NoticeKind.Warning, result.Message);
    }

    private async void OnSyncSettings(object sender, RoutedEventArgs args)
    {
        if (sync is null || dialogOpen || sync.IsSyncing)
        {
            return;
        }

        SaveNow();
        if (sync.Settings is null)
        {
            await ShowConnectAsync();
        }
        else
        {
            await ShowStatusAsync();
        }
    }

    private async Task ShowStatusAsync()
    {
        var settings = sync!.Settings!;
        var waiting = sync.Conflicts();
        var lastSync = settings.LastSync is { } at ? at.ToLocalTime().ToString("g") : "never";
        var text = new TextBlock
        {
            TextWrapping = TextWrapping.Wrap,
            IsTextSelectionEnabled = true,
            Text = string.Join(
                "\n",
                "Connected",
                $"Repository: {settings.Owner}/{settings.Repository}"
                + (settings.Branch.Length > 0 ? $" (branch {settings.Branch})" : string.Empty),
                $"This device: {settings.DeviceLabel}",
                $"Last successful sync: {lastSync}",
                $"Last result: {settings.LastResult ?? "none yet"}",
                $"Conflicts to review: {waiting?.Count.ToString() ?? "could not be checked"}"),
        };
        var dialog = new ContentDialog
        {
            XamlRoot = Root.XamlRoot,
            Title = "Sync",
            Content = text,
            PrimaryButtonText = waiting?.Count > 0 ? "Review conflicts" : string.Empty,
            SecondaryButtonText = "Disconnect…",
            CloseButtonText = "Close",
            DefaultButton = ContentDialogButton.Close,
        };

        var choice = await ShowAsync(dialog);
        if (choice == ContentDialogResult.Primary)
        {
            await ReviewConflictsAsync();
        }
        else if (choice == ContentDialogResult.Secondary)
        {
            await AskToDisconnectAsync();
        }
    }

    private async Task ShowConnectAsync()
    {
        var form = sync!.Suggested;
        var owner = Field("Repository owner", form.Owner);
        var repository = Field("Repository name", form.Repository);
        var branch = Field("Branch (empty for the default)", form.Branch);
        var client = Field("GitHub App client ID", form.ClientId);
        var label = Field("Name of this device", form.DeviceLabel);
        var createNew = new CheckBox { Content = "This repository is new and empty" };
        AutomationProperties.SetName(createNew, "This repository is new and empty");
        var status = new TextBlock { TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true };
        AutomationProperties.SetName(status, "Sign-in status");
        AutomationProperties.SetLiveSetting(status, Microsoft.UI.Xaml.Automation.Peers.AutomationLiveSetting.Polite);
        var openPage = new HyperlinkButton { Content = "Open GitHub", Visibility = Visibility.Collapsed };
        var panel = new StackPanel { Spacing = (double)Application.Current.Resources["ElementSpacing"] };
        foreach (var child in new UIElement[] { owner, repository, branch, client, label, createNew, status, openPage })
        {
            panel.Children.Add(child);
        }

        var dialog = new ContentDialog
        {
            XamlRoot = Root.XamlRoot,
            Title = "Connect to GitHub",
            Content = new ScrollViewer { Content = panel },
            PrimaryButtonText = "Connect",
            CloseButtonText = "Cancel",
            DefaultButton = ContentDialogButton.Primary,
        };
        dialog.PrimaryButtonClick += async (sender, args) =>
        {
            args.Cancel = true; // Stay open to show the code and the result.
            dialog.IsPrimaryButtonEnabled = false;
            status.Text = "Contacting GitHub…";
            var settings = new SyncSettings
            {
                Owner = owner.Text,
                Repository = repository.Text,
                Branch = branch.Text,
                ClientId = client.Text,
                DeviceLabel = label.Text,
            };
            var result = await sync.ConnectAsync(settings, createNew.IsChecked == true, code =>
            {
                status.Text = $"Enter this code on GitHub: {code.Code}\nThis window finishes by itself.";
                openPage.NavigateUri = code.Page;
                openPage.Visibility = Visibility.Visible;
                _ = Windows.System.Launcher.LaunchUriAsync(code.Page);
            });
            openPage.Visibility = Visibility.Collapsed;
            status.Text = result.Message;
            if (result.Status == SyncStatus.Done)
            {
                dialog.Hide();
                Tell(NoticeKind.Information, result.Message);
            }
            else
            {
                dialog.IsPrimaryButtonEnabled = true;
            }
        };

        await ShowAsync(dialog);
        sync.CancelConnect(); // Does nothing unless a sign-in is still waiting.
    }

    private async Task ReviewConflictsAsync()
    {
        foreach (var conflict in sync!.Conflicts() ?? [])
        {
            var again = true;
            while (again)
            {
                again = false;
                if (conflicts!.Open(conflict) is not { } pair)
                {
                    await ReviewIncompleteAsync(conflict);
                    break;
                }

                var held = conflicts.IsHeld(conflict);
                var choices = new RadioButtons { Header = "What to keep" };
                AutomationProperties.SetName(choices, "What to keep");
                choices.Items.Add("Keep both as separate notes");
                choices.Items.Add("Keep this device's version");
                choices.Items.Add("Keep the other version");
                choices.SelectedIndex = 0;
                var panel = new StackPanel { Spacing = (double)Application.Current.Resources["ElementSpacing"] };
                panel.Children.Add(Version("This device's version", pair.Copy.text));
                panel.Children.Add(Version("The other version", pair.Original.text));
                panel.Children.Add(held
                    ? Line("This copy is still being synced. Sync once more, then try again.")
                    : choices);
                var dialog = new ContentDialog
                {
                    XamlRoot = Root.XamlRoot,
                    Title = $"Two versions of “{pair.Original.meta.title}”",
                    Content = new ScrollViewer { Content = panel },
                    PrimaryButtonText = held ? "Sync now" : "Apply",
                    CloseButtonText = "Decide later",
                    DefaultButton = ContentDialogButton.Close,
                };
                if (await ShowAsync(dialog) != ContentDialogResult.Primary)
                {
                    break;
                }

                if (held)
                {
                    await FinishSyncAsync(await sync.SyncAsync());
                    return;
                }

                var outcome = conflicts.Apply(pair, (ConflictChoice)choices.SelectedIndex);
                notes!.Refresh();
                if (outcome == Resolution.Changed)
                {
                    Tell(NoticeKind.Warning, "A version changed while you were looking. Here are the current ones.");
                    again = true;
                }
                else if (outcome == Resolution.Held)
                {
                    again = true;
                }
                else if (outcome == Resolution.Failed)
                {
                    Tell(NoticeKind.Error, "The choice could not be applied. Nothing was lost.");
                }
            }
        }
    }

    /// <summary>A conflict with nothing to choose: show what is left.</summary>
    private async Task ReviewIncompleteAsync(Conflict conflict)
    {
        var (original, copy) = conflicts!.Remaining(conflict);
        var panel = new StackPanel { Spacing = (double)Application.Current.Resources["ElementSpacing"] };
        panel.Children.Add(Line(conflict.Pending
            ? "This device's version has not been written yet. Sync again."
            : "One of the two versions is missing or cannot be read."));
        panel.Children.Add(copy is null
            ? Line($"Not available: {conflict.CopyPath}")
            : Version($"Still here: {conflict.CopyPath}", copy.text));
        panel.Children.Add(original is null
            ? Line($"Not available: {conflict.Path}")
            : Version($"Still here: {conflict.Path}", original.text));
        var dialog = new ContentDialog
        {
            XamlRoot = Root.XamlRoot,
            Title = "Conflict needs review",
            Content = new ScrollViewer { Content = panel },
            PrimaryButtonText = conflict.Pending ? string.Empty : "Dismiss",
            CloseButtonText = "Decide later",
            DefaultButton = ContentDialogButton.Close,
        };
        if (await ShowAsync(dialog) != ContentDialogResult.Primary
            || !await AskAsync(
                "Dismiss conflict",
                "Hide this conflict? No files will be changed or deleted.",
                "Dismiss",
                ContentDialogButton.Close))
        {
            return;
        }

        if (conflicts.Dismiss(conflict) != Resolution.Done)
        {
            Tell(NoticeKind.Warning, "The conflict could not be dismissed. Review it again.");
        }
    }

    private static TextBlock Line(string text) => new() { Text = text, TextWrapping = TextWrapping.Wrap };

    private async Task<ContentDialogResult> ShowAsync(ContentDialog dialog)
    {
        dialogOpen = true;
        try
        {
            return await dialog.ShowAsync();
        }
        finally
        {
            dialogOpen = false;
        }
    }

    private static TextBox Field(string header, string value)
    {
        var box = new TextBox { Header = header, Text = value };
        AutomationProperties.SetName(box, header);
        return box;
    }

    private static TextBox Version(string header, string text)
    {
        var box = new TextBox
        {
            Header = header,
            AcceptsReturn = true,
            IsReadOnly = true,
            TextWrapping = TextWrapping.Wrap,
            MaxHeight = (double)Application.Current.Resources["ConflictTextHeight"],
        };
        box.Text = LineEndings.ForEditor(text);
        AutomationProperties.SetName(box, header);
        return box;
    }
}
