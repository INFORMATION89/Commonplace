using Commonplace.Notes;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.Windows.AppLifecycle;

namespace Commonplace.App;

public static class Program
{
    [STAThread]
    public static void Main()
    {
        WinRT.ComWrappersSupport.InitializeComWrappers();
        var paths = AppPaths.FromEnvironment();

        // One running copy per notes folder, so only one process writes to it.
        var instance = AppInstance.FindOrRegisterForKey(paths.InstanceKey);
        if (!instance.IsCurrent)
        {
            var arguments = AppInstance.GetCurrent().GetActivatedEventArgs();
            // Waited on from a worker thread: blocking this STA thread directly can deadlock.
            Task.Run(() => instance.RedirectActivationToAsync(arguments).AsTask()).Wait();
            return;
        }

        Application.Start(_ =>
        {
            SynchronizationContext.SetSynchronizationContext(
                new DispatcherQueueSynchronizationContext(DispatcherQueue.GetForCurrentThread()));
            var app = new App(paths);
            instance.Activated += (_, _) => app.BringToFront();
        });
    }
}
