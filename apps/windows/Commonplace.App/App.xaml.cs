using Commonplace.Notes;
using Microsoft.UI.Xaml;

namespace Commonplace.App;

public partial class App : Application
{
    private readonly AppPaths paths;
    private MainWindow? window;

    public App(AppPaths paths)
    {
        this.paths = paths;
        InitializeComponent();
        UnhandledException += (_, args) => CrashLog.Write(paths, args.Exception);
    }

    /// <summary>Called when a second copy of the app is started.</summary>
    public void BringToFront() => window?.DispatcherQueue.TryEnqueue(() => window.BringToFront());

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        window = new MainWindow(paths);
        window.Activate();
    }
}
