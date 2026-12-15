import SwiftUI
import WebKit

// Mirror M1's window tokens without depending on the app or its note library.
private enum WindowSize {
  static let minimum = CGSize(width: 640, height: 400)
  static let initial = CGSize(width: 900, height: 600)
}

private enum Column: String, CaseIterable {
  case narrow = "Narrow", regular = "Regular", wide = "Wide"
}

@Observable @MainActor
private final class WritingActions {
  enum Action: String { case format, commands, source, undo, redo }
  weak var editor: WKWebView?
  private(set) var source = false
  var column = Column.regular {
    didSet {
      editor?.callAsyncJavaScript("""
        const width = document.getElementById("width");
        const choice = Array.from(width.options).find(option => option.label === label);
        if (choice) {
          width.value = choice.value;
          width.dispatchEvent(new Event("change"));
        }
        """, arguments: ["label": column.rawValue], in: nil, in: .page)
    }
  }

  func connect(_ view: WKWebView) {
    editor = view
    source = false
    column = .regular
  }

  func perform(_ action: Action) {
    guard let editor else { return }
    editor.window?.makeFirstResponder(editor)
    // Use only the existing page controls. No note data crosses the boundary.
    editor.callAsyncJavaScript("""
      if ((id === "undo" || id === "redo") && document.activeElement.id === "filter")
        return "filter";
      document.getElementById(id).click();
      return document.getElementById("editor").classList.contains("raw");
      """, arguments: ["id": action.rawValue], in: nil, in: .page) { [weak self, weak editor] result in
        guard let self, let editor, editor === self.editor, case let .success(value) = result else { return }
        if let raw = value as? Bool {
          self.source = raw
        } else if value as? String == "filter" {
          if action == .undo { editor.undoManager?.undo() } else { editor.undoManager?.redo() }
        }
      }
  }
}

/// A disposable host for the bundled W1 practice note. No bridge or vault.
@main
struct Practice: App {
  @State private var actions = WritingActions()

  var body: some Scene {
    Window("Commonplace W1", id: "practice") {
      PracticeWindow(actions: actions)
        .frame(minWidth: WindowSize.minimum.width, minHeight: WindowSize.minimum.height)
        .navigationTitle("At the water’s edge")
        .navigationSubtitle(actions.source ? "Markdown source · Resets on close" : "Practice note · Resets on close")
    }
    .defaultSize(width: WindowSize.initial.width, height: WindowSize.initial.height)
    .commands {
      CommandGroup(replacing: .undoRedo) {
        Button("Undo") { actions.perform(.undo) }.keyboardShortcut("z")
        Button("Redo") { actions.perform(.redo) }.keyboardShortcut("z", modifiers: [.command, .shift])
      }
      CommandMenu("Writing") {
        Button("Show Formatting") { actions.perform(.format) }.disabled(actions.source)
        Button("Find Command…") { actions.perform(.commands) }
          .keyboardShortcut("/").disabled(actions.source)
        Divider()
        WritingOptions(actions: actions)
      }
    }
  }
}

private struct WritingOptions: View {
  @Bindable var actions: WritingActions

  var body: some View {
    Picker("Column Width", selection: $actions.column) {
      ForEach(Column.allCases, id: \.self) { column in Text(column.rawValue).tag(column) }
    }
    Button(actions.source ? "Return to Writing" : "Edit Markdown Source") { actions.perform(.source) }
  }
}

private struct PracticeWindow: View {
  let actions: WritingActions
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
      PracticeEditor(stopped: $stopped, actions: actions)
        .toolbar {
          ToolbarItemGroup {
            Button { actions.perform(.format) } label: {
              Label("Formatting", systemImage: "textformat")
            }.help("Formatting").disabled(actions.source)
            Button { actions.perform(.commands) } label: {
              Label("Find Command", systemImage: "command")
            }.help("Find Command (⌘/)").disabled(actions.source)
            Menu {
              WritingOptions(actions: actions)
            } label: {
              Label("Writing Options", systemImage: "ellipsis.circle")
            }.help("Writing Options")
          }
        }
    }
  }
}

private struct PracticeEditor: NSViewRepresentable {
  @Binding var stopped: Bool
  let actions: WritingActions

  func makeCoordinator() -> Coordinator { Coordinator(stopped: $stopped, actions: actions) }

  func makeNSView(context: Context) -> WKWebView {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
    configuration.userContentController.addUserScript(WKUserScript(
      source: "document.querySelector('header').hidden = true",
      injectionTime: .atDocumentEnd, forMainFrameOnly: true))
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
    private let actions: WritingActions
    #if W1_SMOKE
      private var rejectedNavigation = false
    #endif

    init(stopped: Binding<Bool>, actions: WritingActions) {
      self.stopped = stopped
      self.actions = actions
    }

    func webView(
      _ webView: WKWebView, decidePolicyFor action: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
      guard let sample, action.targetFrame?.isMainFrame == true, action.request.url == sample,
        action.navigationType == .other
      else {
        #if W1_SMOKE
          if action.request.url?.scheme == "data" { rejectedNavigation = true }
        #endif
        return .cancel
      }
      return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      actions.connect(webView)
      webView.window?.makeFirstResponder(webView)
      #if W1_SMOKE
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
            let deadline = ContinuousClock.now + .seconds(3)
            while !rejectedNavigation && ContinuousClock.now < deadline {
              try await Task.sleep(for: .milliseconds(20))
            }
            guard rejectedNavigation, webView.url == sample,
              try await webView.evaluateJavaScript(visual) as? Bool == true
            else { exit(1) }
            guard let window = webView.window else { exit(5) }
            @MainActor func check(_ expression: String, _ label: String) async throws {
              let deadline = ContinuousClock.now + .seconds(3)
              while ContinuousClock.now < deadline {
                if try await webView.evaluateJavaScript("Boolean(" + expression + ")") as? Bool == true { return }
                try await Task.sleep(for: .milliseconds(20))
              }
              print("W1 check failed", label)
              exit(1)
            }
            try await check("document.querySelector('header').offsetHeight === 0", "native header")
            actions.perform(.commands)
            try await check("document.activeElement.id === 'filter'", "command search")
            actions.perform(.source)
            try await check(raw, "source action")
            actions.perform(.source)
            try await check(visual, "writing action")
            @MainActor func key(_ text: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) {
              let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: text, charactersIgnoringModifiers: text,
                isARepeat: false, keyCode: code)!
              window.sendEvent(event)
            }
            // This window may be inactive in CI. Send events directly to its
            // responder chain, without activating another app or using the clipboard.
            // Use the leading quarter of a glyph in the quote as an independent hit
            // target. This also exercises layout below a large title and wrap.
            let point = try await webView.evaluateJavaScript("""
              (() => {
                const line = document.querySelector(".cm-line.quote");
                line.scrollIntoView({block: "center"});
                const node = document.createTreeWalker(line, NodeFilter.SHOW_TEXT).nextNode();
                const range = document.createRange();
                range.setStart(node, 4);
                range.setEnd(node, 5);
                const r = range.getBoundingClientRect();
                return [r.x + r.width / 4, r.y + r.height / 2];
              })()
              """)
            guard let point = point as? [CGFloat] else { exit(1) }
            let y = webView.isFlipped ? point[1] : webView.bounds.height - point[1]
            let location = webView.convert(NSPoint(x: point[0], y: y), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
              let event = NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
              if type == .leftMouseDown { webView.mouseDown(with: event) }
              else { webView.mouseUp(with: event) }
            }
            key("x", 7)
            try await check("document.querySelector('.quote')?.innerText.startsWith('The xtide')", "quote hit")
            key("a", 0, .command)
            key("a", 0)
            key("b", 11)
            key(" ", 49)
            key("c", 8)
            let firstLine = "document.querySelector('.cm-line').textContent"
            try await check(firstLine + " === 'ab c'", "replace selection")
            key("\u{7f}", 51, .option)
            try await check(firstLine + " === 'ab '", "Option-Delete")
            key("\u{7f}", 51, .command)
            try await check(firstLine + " === ''", "Command-Delete")

            actions.perform(.undo)
            try await check(firstLine + " === 'ab '", "undo")
            actions.perform(.redo)
            try await check(firstLine + " === ''", "redo")
            print("W1 WebKit, quote click, native actions, Option-Delete, Command-Delete and history passed")
            NSApp.terminate(nil)
          } catch { exit(1) }
        }
      #endif
    }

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
