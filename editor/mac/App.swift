import AppKit

/// Isolated evaluation of the writing experience. It opens invented notes
/// only: no vault, no file picker, no saving and no network.
@main @MainActor
final class Practice: NSObject, NSApplicationDelegate {
  private let window = WindowController(model: EditorModel())
  static func main() {
    let app = NSApplication.shared, delegate = Practice()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    window.showWindow(nil)
    NSApp.activate()
    #if W1_SMOKE
      Checks.run(window)
    #endif
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
