import SwiftUI
import WebKit

/// A disposable host for the bundled W1 practice note. No bridge or vault.
@main
struct Practice: App {
  var body: some Scene {
    Window("Commonplace W1", id: "practice") {
      PracticeWindow()
    }
  }
}

private struct PracticeWindow: View {
  @State private var stopped = false

  var body: some View {
    if stopped {
      ContentUnavailableView {
        Label("Practice note closed", systemImage: "exclamationmark.triangle")
      } description: {
        Text("The writing preview stopped. Its temporary edits cannot be recovered.")
      } actions: {
        Button("Restart Sample") { stopped = false }
      }
    } else {
      PracticeEditor(stopped: $stopped)
    }
  }
}

private struct PracticeEditor: NSViewRepresentable {
  @Binding var stopped: Bool

  func makeCoordinator() -> Coordinator { Coordinator(stopped: $stopped) }

  func makeNSView(context: Context) -> WKWebView {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
    let editor = WKWebView(frame: .zero, configuration: configuration)
    editor.navigationDelegate = context.coordinator
    editor.allowsLinkPreview = false
    if let file = context.coordinator.sample {
      editor.loadFileURL(file, allowingReadAccessTo: file)
    } else {
      Task { @MainActor in stopped = true }
    }
    return editor
  }

  func updateNSView(_ editor: WKWebView, context: Context) {}

  @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
    let sample = Bundle.main.url(forResource: "index", withExtension: "html")
    private let stopped: Binding<Bool>

    init(stopped: Binding<Bool>) { self.stopped = stopped }

    func webView(
      _ webView: WKWebView, decidePolicyFor action: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
      guard let sample, action.targetFrame?.isMainFrame == true, action.request.url == sample,
        action.navigationType == .other
      else { return .cancel }
      return .allow
    }

    #if W1_SMOKE
      func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
          do {
            guard webView.url == sample, !webView.configuration.websiteDataStore.isPersistent
            else { exit(1) }
            let visual =
              "document.querySelector('.cm-content[contenteditable=true] .strong')?.innerText === 'thin line of white'"
            let toggle =
              "document.querySelector('#options').click(); document.querySelector('#source').click(); true"
            let raw =
              "document.querySelector('#editor.raw .cm-content')?.innerText.includes('**thin line of white**')"
            for expression in [visual, toggle, raw, toggle, visual] {
              guard try await webView.evaluateJavaScript(expression) as? Bool == true else {
                exit(1)
              }
            }
            _ = try await webView.evaluateJavaScript("location.href='data:text/html,blocked'; true")
            try await Task.sleep(for: .milliseconds(500))
            guard webView.url == sample,
              try await webView.evaluateJavaScript(visual) as? Bool == true
            else { exit(1) }
            print("W1 WebKit passed")
            NSApp.terminate(nil)
          } catch { exit(1) }
        }
      }
    #endif

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
      stopped.wrappedValue = true
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
      stopped.wrappedValue = true
    }

    func webView(
      _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
      withError error: Error
    ) {
      if (error as? URLError)?.code != .cancelled { stopped.wrappedValue = true }
    }
  }
}
