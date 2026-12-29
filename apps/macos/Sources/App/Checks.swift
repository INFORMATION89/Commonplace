#if SELF_TEST
  import SwiftUI
  import WebKit

  // Drives the real window: native events, native panels and WebKit layout.
  // Included only in test builds. Nothing reads or writes the pasteboard.
  nonisolated(unsafe) private var heldButtons = 0
  extension NSEvent {
    // WebKit asks for the physical button state during a drag.
    @objc fileprivate class var testButtons: Int { heldButtons }
  }
  // Without the app in front (a locked screen, or another app in use) no window
  // can be key. These stand in when W1_UNATTENDED is set. Such a run is not a
  // foreground check.
  extension NSWindow {
    @objc fileprivate var testKey: Bool { self === Checks.front }
  }
  extension NSApplication {
    @objc fileprivate var testActive: Bool { true }
    @objc fileprivate var testKeyWindow: NSWindow? { Checks.front }
  }

  @MainActor enum Checks {
    fileprivate static var front: NSWindow? { unattended || pretending ? (lastKey ?? window?.window) : nil }
    /// Full screen's toolbar band, as the checks sample it: how long to wait for the change (tenths of a second), where down
    /// the band to sample (`bandEdge` with the note list's controls across the left), the distance either side of the
    /// inspector's edge, and how many levels of 255 two neighbours or the paper may differ by.
    private static let fullScreenWait = 100
    private static let bandEdge: CGFloat = 3, bandSample: CGFloat = 24, bandStep: CGFloat = 4, bandTolerance: CGFloat = 4

    private static var pretending = false
    private static weak var lastKey: NSWindow?
    private static let unattended = ProcessInfo.processInfo.environment["W1_UNATTENDED"] != nil
    private static var window: WindowController!
    private static var model: EditorModel { window.model }
    private static var web: WritingView { window.editor.web }
    private static var shots: URL? { ProcessInfo.processInfo.environment["W1_SHOTS"].map { URL(fileURLWithPath: $0) } }

    /// Makes the app and this window answer as the key ones without being them, and keeps a covered page drawing.
    private static func actKey() {
      for (owner, real, stand): (AnyClass, Selector, Selector) in [(NSWindow.self, #selector(getter: NSWindow.isKeyWindow), #selector(getter: NSWindow.testKey)),
        (NSApplication.self, #selector(getter: NSApplication.isActive), #selector(getter: NSApplication.testActive)),
        (NSApplication.self, #selector(getter: NSApplication.keyWindow), #selector(getter: NSApplication.testKeyWindow))] {
        method_exchangeImplementations(class_getInstanceMethod(owner, real)!, class_getInstanceMethod(owner, stand)!)
      }
      let visible = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
      if web.responds(to: visible) {
        typealias Setter = @convention(c) (NSObject, Selector, Bool) -> Void
        unsafeBitCast(web.method(for: visible), to: Setter.self)(web, visible, false)
      }
    }
    /// For `Measure`: the same, leaving the window where it is.
    static func pretendInFront(_ controller: WindowController) {
      window = controller
      pretending = true
      actKey()
      NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
      NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window.window)
    }
    static func run(_ controller: WindowController) {
      window = controller
      let name = #selector(getter: NSEvent.pressedMouseButtons)
      method_exchangeImplementations(class_getClassMethod(NSEvent.self, name)!, class_getClassMethod(NSEvent.self, #selector(getter: NSEvent.testButtons))!)
      if unattended {
        actKey()
        // Stage Manager shelves a window of an app that is not in front, which left
        // blank pictures. Present in every Space and on top, without activating.
        window.window?.collectionBehavior = [.canJoinAllSpaces, .stationary, .auxiliary, .ignoresCycle]
        window.window?.orderFrontRegardless()
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window.window)
        print("Unattended: the window only acts as if it were in front.")
      }
      Task {
        await until("the editor is ready", within: 30) { model.ready && !model.states.isEmpty && model.colors != nil }
        if !failures.isEmpty { fail("the editor did not start (ready \(model.ready), states \(model.states.count), colors \(model.colors != nil))") }
        setbuf(stdout, nil)
        // Read before any check changes the appearance: that lays the page out again and would hide a stale height.
        await pause(600)
        startupCovered = await js(coveredTopScript) as? Double
        startupBar = Double(window.editor.view.safeAreaInsets.top)
        for (title, check) in all {
          if let only = ProcessInfo.processInfo.environment["W1_ONLY"], !only.split(separator: "|").contains(where: { title.contains($0) }) { continue }
          failures = []
          NSApp.appearance = NSAppearance(named: ProcessInfo.processInfo.environment["W1_SCHEME"] == "dark" ? .darkAqua : .aqua)
          if !unattended, !NSApp.isActive || window.window?.isKeyWindow != true {
            NSApp.activate(ignoringOtherApps: true)
            window.window?.makeKeyAndOrderFront(nil)
            await pause(300)
          }
if !NSApp.isActive || window.window?.isKeyWindow != true { fail("These checks need an unlocked screen with the app in front") }
          if window.library != nil, !Self.runWithLibrary(title) {
            print("- \(title)\n    NOT RUN: this check loads its own text into the page, which a window with a library does not allow")
            continue
          }
          await check()
          print(failures.isEmpty ? "✓ \(title)" : "✗ \(title)\n    " + failures.joined(separator: "\n    "))
          failed = failed || !failures.isEmpty
        }
        exit(failed ? 1 : 0)
      }
    }
    private static var failures: [String] = [], failed = false
    private static var startupCovered: Double?, startupBar = 0.0
    private static let coveredTopScript = "parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--covered-top'))"
    /// With a library the app owns the open note, so a check that hands the page its own notes cannot run. These do:
    /// typing and editing (on a new note the library opens), the toolbar and menus, messages and full screen.
    private static func runWithLibrary(_ title: String) -> Bool {
      let first = [
        "typing, Return and undo", "web links show", "shortcuts run once", "Command-Delete", "dragging forward", "slash commands", "accents and composed",
        "native context menu", "toolbar", "custom shortcuts", "focus hides", "the page cannot leave", "a message sits", "full screen", "the window title", "the command palette", "the list's rows", "list presentation walkthrough", "the list takes several rows", "the three columns", "a message is one line", "focus mode:", "the note list is drawn", "a book's list tint", "the palette in pictures", "sync screens",
      ]
      return first.contains { title.hasPrefix($0) }
    }
    /// Every item of a menu and its submenus.
    private static func menuItems(_ menu: NSMenu?) -> [NSMenuItem] {
      (menu?.items ?? []).flatMap { [$0] + menuItems($0.submenu) }
    }
    /// The note list's table, wherever the window keeps it.
    private static func noteTable(in view: NSView?) -> NoteTableView? {
      guard let view else { return nil }
      return (view as? NoteTableView) ?? view.subviews.lazy.compactMap { noteTable(in: $0) }.first
    }

    private static func fail(_ message: String) -> Never {
      print("✗ \(message)")
      exit(1)
    }
    static func views<T: NSView>(_ type: T.Type, in view: NSView?) -> [T] {
      guard let view else { return [] }
      return ((view as? T).map { [$0] } ?? []) + view.subviews.flatMap { views(type, in: $0) }
    }
    /// Controls SwiftUI draws itself are reachable only as accessibility elements.
    private static func elements(_ root: Any?, _ label: String, depth: Int = 0) -> [NSObject] {
      guard depth < 60, let object = root as? NSObject else { return [] }
      func value(_ name: String) -> Any? { object.responds(to: NSSelectorFromString(name)) ? object.value(forKey: name) : nil }
      let own = value("accessibilityLabel") as? String == label || value("accessibilityTitle") as? String == label
      return (own ? [object] : []) + (value("accessibilityChildren") as? [Any] ?? []).flatMap { elements($0, label, depth: depth + 1) }
    }
    private static func press(_ element: NSObject?) { _ = element?.perform(NSSelectorFromString("accessibilityPerformPress")) }
    private static var whole: NSView? { window.window?.contentView?.superview }
    private static func appearancePane(scrolled: Bool = true) async {
      window.window!.setContentSize(Metric.window)
      window.closeInspector()
      await model.call("note", ["id": "shore"])
      await pause(400)
      model.run("appearance")
      await until("the Appearance pane opens") { window.inspectorVisible && model.pane == .appearance }
      await pause(700)
      // The pane keeps its place between checks, so say which end is wanted.
      for form in views(NSScrollView.self, in: whole) where form.frame.width < Metric.inspector.maximum + 1 {
        form.documentView?.scroll(NSPoint(x: 0, y: scrolled ? form.documentView!.frame.height : 0))
      }
      await pause(400)
    }
    private static func event(_ type: NSEvent.EventType, _ point: NSPoint, _ target: NSWindow) {
      target.sendEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: target.windowNumber, context: nil, eventNumber: 3, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!)
    }
    private static func press(at point: NSPoint, in target: NSWindow? = nil) async {
      let target = target ?? window.window!
      event(.leftMouseDown, point, target)
      event(.leftMouseUp, point, target)
      await pause(300)
    }
    private static func drag(window from: NSPoint, to: NSPoint) async {
      let target = window.window!
      event(.leftMouseDown, from, target)
      for step in 1...8 {
        event(.leftMouseDragged, NSPoint(x: from.x + (to.x - from.x) * CGFloat(step) / 8, y: from.y), target)
        await pause(30)
      }
      event(.leftMouseUp, to, target)
      await pause(400)
    }
    private static func expect(_ condition: Bool, _ message: String) { if !condition { failures.append(message) } }
    private static func until(_ message: String, within seconds: Int = 4, _ condition: () async -> Bool) async {
      let deadline = ContinuousClock.now + .seconds(seconds)
      while ContinuousClock.now < deadline {
        if await condition() { return }
        await pause(20)
      }
      failures.append("timed out: " + message)
    }
    private static func pause(_ milliseconds: Int) async { try? await Task.sleep(for: .milliseconds(milliseconds)) }
    private static func js(_ code: String) async -> Any? {
      do { return try await web.evaluateJavaScript(code) } catch { fail("script: \(code.prefix(80)) \(error.localizedDescription)") }
    }
    private static var text: String {
      get async { await js("[...document.querySelectorAll('.cm-line')].map(l => l.textContent).join('\\n')") as? String ?? "" }
    }
    private static func source() async -> String {
      await model.call("run", ["id": "source"])
      let value = await text
      await model.call("run", ["id": "source"])
      await pause(60)
      return value
    }
    private static func load(_ value: String) async {
      // A window with a library owns its notes: the page cannot be given text by the check, so a new note is opened
      // and its (empty) text is what the checks then replace. Without a library the page is driven directly.
      if let notes = window.library?.notes {
        await notes.newNote()
        await until("a new note is open") { notes.openID != nil }
      } else {
        await model.call("note", ["id": "blank"])
      }
      window.editor.focus()
      await model.call("run", ["id": "source"])
      _ = await js("document.querySelector('.cm-content').focus(); document.execCommand('selectAll'); 1")
      // The editor hears of a new selection only after the script that made it.
      await until("the whole note is selected") { await js("(() => { const s = getSelection(), n = document.querySelector('.cm-content'); return s.containsNode(n.firstChild, true) && s.containsNode(n.lastChild, true); })()") as? Bool == true }
      await pause(50)
      _ = await js("document.execCommand('delete'); 1")
      await model.call("run", ["id": "pasteMarkdown", "args": ["text": value]])
      await model.call("run", ["id": "source"])
      await pause(80)
    }
    private static func key(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) async {
      for type in [NSEvent.EventType.keyDown, .keyUp] {
        NSApp.sendEvent(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: (NSApp.keyWindow ?? window.window!).windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!)
      }
      await pause(60)
    }
    private static func type(_ text: String) async { for character in text { await key(String(character), 0) } }
    private static func mouse(_ type: NSEvent.EventType, _ point: CGPoint) {
      heldButtons = type == .leftMouseUp ? 0 : 1
      let event = NSEvent.mouseEvent(with: type, location: web.convert(point, to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.window!.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
      guard unattended else { return NSApp.sendEvent(event) }
      switch type {
      case .leftMouseDown: web.mouseDown(with: event)
      case .leftMouseDragged: web.mouseDragged(with: event)
      default: web.mouseUp(with: event)
      }
    }
    private static func click(_ point: CGPoint) async {
      mouse(.leftMouseDown, point)
      mouse(.leftMouseUp, point)
      await pause(400)
    }
    private static func item(_ id: String, _ menu: NSMenu? = nil) -> CommandItem? {
      guard let menu = menu ?? NSApp.mainMenu else { return nil }
      for entry in menu.items {
        if let found = entry as? CommandItem, found.id == id { return found }
        if let submenu = entry.submenu, let found = item(id, submenu) { return found }
      }
      return nil
    }
    private static func same(_ value: String, _ expected: String) async {
      expect(value == expected, "expected \(String(reflecting: expected)), found \(String(reflecting: value))")
    }
    /// The first row of text below the toolbar, which is the row the page keeps in place (editor.mjs, `anchor`):
    /// its paragraph's first words, the character it starts at, and how far below the toolbar it is.
    private static func readingRow() async -> (line: String, at: Int, top: Double) {
      let found = await js("""
        (() => { const bar = \(coveredTopScript) || 0, r = document.createRange();
          for (const line of document.querySelectorAll('.cm-line')) {
            const walk = document.createTreeWalker(line, 4); let at = 0;
            for (let node = walk.nextNode(); node; node = walk.nextNode()) {
              for (let i = 0; i < node.length; i++, at++) { r.setStart(node, i); r.setEnd(node, i + 1);
                const box = r.getBoundingClientRect(); if (box.width && box.bottom > bar) return [line.textContent.slice(0, 40), at, box.top - bar]; } } }
          return null; })()
        """) as? [Any] ?? []
      return (found.first as? String ?? "", (found.dropFirst().first as? NSNumber)?.intValue ?? 0, (found.last as? NSNumber)?.doubleValue ?? 0)
    }
    /// How far below the toolbar that character is now.
    private static func top(of row: (line: String, at: Int, top: Double)) async -> Double {
      let quoted = String(decoding: (try? JSONEncoder().encode(row.line)) ?? Data("\"\"".utf8), as: UTF8.self)
      return (await js("""
        (() => { const line = [...document.querySelectorAll('.cm-line')].find(l => l.textContent.slice(0, 40) === \(quoted)); if (!line) return null;
          const walk = document.createTreeWalker(line, 4); let at = \(row.at), node = walk.nextNode();
          while (node && at >= node.length) { at -= node.length; node = walk.nextNode(); }
          if (!node) return null; const r = document.createRange(); r.setStart(node, at); r.setEnd(node, at + 1);
          return r.getBoundingClientRect().top - (\(coveredTopScript) || 0); })()
        """) as? NSNumber)?.doubleValue ?? -10_000
    }
    private static func drag(_ from: CGPoint, _ to: CGPoint) async {
      mouse(.leftMouseDown, from)
      for step in 1...12 {
        let part = CGFloat(step) / 12
        mouse(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part))
        await pause(16)
      }
      expect(!window.editor.tools.isShown, "selection tools appeared before the drag ended")
      mouse(.leftMouseUp, to)
      await pause(250)
    }
    /// The edge of some visible text, in the web view's coordinates.
    private static func edge(_ text: String, end: Bool = false) async -> CGPoint {
      let value = await js("""
        (() => { const t = \(String(reflecting: text)), w = document.createTreeWalker(document.querySelector('.cm-content'), 4);
          for (let n; n = w.nextNode();) { const i = n.data.indexOf(t); if (i < 0) continue;
            const r = document.createRange(), k = \(end ? "i + t.length - 1" : "i"); r.setStart(n, k); r.setEnd(n, k + 1);
            const b = r.getBoundingClientRect(); return [\(end ? "b.right - 1" : "b.left + 1"), b.top + b.height / 2]; }
          return null; })()
        """) as? [Double]
      guard let value else { fail("text not found: " + text) }
      let rect = window.editor.local(ClientRect(left: value[0], top: value[1], right: value[0], bottom: value[1]))
      return rect.origin
    }
    /// How far, out of 255, the page's top edge is from the same page below the toolbar, in the empty left margin.
    /// Each patch is averaged, so the paper grain does not decide the answer.
    private static func topEdgeOff(below bar: CGFloat) async -> [CGFloat]? {
      let patch = CGRect(x: 8, y: 0, width: 32, height: 8), lower = bar + 20
      let configuration = WKSnapshotConfiguration()
      configuration.rect = CGRect(x: 0, y: 0, width: patch.maxX + patch.minX, height: lower + patch.height)
      guard let image = try? await web.takeSnapshot(configuration: configuration), let tiff = image.tiffRepresentation,
        let rep = NSBitmapImageRep(data: tiff) else { return nil }
      let scale = CGFloat(rep.pixelsHigh) / configuration.rect.height
      func mean(_ top: CGFloat) -> [CGFloat]? {
        var sum: [CGFloat] = [0, 0, 0], count: CGFloat = 0
        for y in Int(top * scale)..<Int((top + patch.height) * scale) {
          for x in Int(patch.minX * scale)..<Int(patch.maxX * scale) {
            guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            sum = [sum[0] + c.redComponent * 255, sum[1] + c.greenComponent * 255, sum[2] + c.blueComponent * 255]
            count += 1
          }
        }
        return count > 0 ? sum.map { $0 / count } : nil
      }
      guard let top = mean(patch.minY), let under = mean(lower) else { return nil }
      return zip(top, under).map { abs($0 - $1) }
    }
    private static func selection() async -> String { await js("getSelection().toString()") as? String ?? "" }
    /// Pictures of this app's own windows only, never the rest of the screen.
    /// Enters full screen and waits for the system to say it is done. False when it never does (a machine whose full-screen
    /// transition does not finish): the checks that need it then report NOT RUN, which is not a pass and not a product failure.
    private static func enterFullScreen(_ w: NSWindow) async -> Bool {
      w.collectionBehavior.insert(.fullScreenPrimary)
      w.toggleFullScreen(nil)
      for _ in 0..<fullScreenWait where !window.isInFullScreen { await pause(100) }
      return window.isInFullScreen
    }
    private static func leaveFullScreen(_ w: NSWindow) async -> Bool {
      NSApp.activate(ignoringOtherApps: true)
      w.toggleFullScreen(nil)
      for _ in 0..<fullScreenWait where window.isInFullScreen { await pause(100) }
      await pause(500)
      return !window.isInFullScreen
    }
    static func capture(_ target: NSWindow) -> (image: CGImage, frame: CGRect)? {
      typealias Capture = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
      // In full screen the picture is the screen itself, as a person sees it.
      if target.styleMask.contains(.fullScreen), let screen = target.screen {
        typealias Screen = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
          let image = unsafeBitCast(symbol, to: Screen.self)(CGRect(x: screen.frame.minX, y: NSScreen.screens[0].frame.height - screen.frame.maxY, width: screen.frame.width, height: screen.frame.height), 1, 0, 0)?.takeRetainedValue() else { return nil }
        return (image, screen.frame)
      }
      guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray") else { return nil }
      let own = [target] + NSApp.windows.filter { $0.isVisible && $0.level.rawValue >= target.level.rawValue && $0 !== window.window && $0 !== target && !target.sheets.contains($0) }
      // Back to front: panels and popovers last.
      var numbers = own.sorted { $0.orderedIndex > $1.orderedIndex }.map { UnsafeRawPointer(bitPattern: UInt($0.windowNumber)) }
      let frame = own.reduce(target.frame) { $0.union($1.frame) }, top = NSScreen.screens[0].frame.height
      guard let list = CFArrayCreate(nil, &numbers, numbers.count, nil),
        let image = unsafeBitCast(symbol, to: Capture.self)(CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height), list, 1)?.takeRetainedValue()
      else { return nil }
      return (image, frame)
    }
    private static func screen_description(_ w: NSWindow) -> String { w.screen.map { "\($0.frame), safe top \($0.safeAreaInsets.top)" } ?? "no screen" }
    private static func shoot(_ name: String, _ target: NSWindow? = nil) async {
      guard let shots, let target = target ?? window.window else { return }
      await pause(900)
      guard let (image, _) = capture(target) else { return }
      try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: shots.appending(path: name + ".png"))
    }

    /// Photographs one Settings pane, in a window opened on it.
    private static func settingsShot(_ pane: SettingsPane, _ name: String) async {
      let settings = SettingsWindow.make(model, usesLibrary: window.library != nil, pane: pane, sync: window.sync) {}
      settings.showWindow(nil)
      await pause(400)
      guard let opened = settings.window, opened.isVisible else { fail("Settings did not open on \(pane)") }
      await shoot(name, opened)
      opened.close()
    }

    /// Connects through a shared folder beside the practice data, never to GitHub, and photographs each sync screen.
    private static func syncScreens() async {
      guard shots != nil, let data = ProcessInfo.processInfo.environment[AppConfig.dataDirectoryVariable] else { return }
      guard let screens = window.sync else { fail("This window has no sync") }
      await settingsShot(.sync, "sync-1-not-connected")
      var wanted = SyncSettings()
      wanted.owner = "example"
      wanted.repository = "practice-notes"
      wanted.deviceLabel = "Practice Mac"
      let folder = URL(filePath: data).appending(path: "practice-shared")
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      wanted.sharedFolder = folder.path(percentEncoded: false)
      await screens.model.connect(wanted, createNew: true)
      if screens.model.settings == nil { fail("Not connected: \(screens.model.message ?? "no message")") }
      _ = screens.model.finished(await screens.model.sync.sync())
      await settingsShot(.sync, "sync-2-connected")

      let path = "Shopping list.md"
      let copy = "Shopping list (conflict).md"
      let library = URL(filePath: data).appending(path: AppConfig.libraryFolderName)
      try? "# Shopping list\n\n- Apples\n- Bread\n- Coffee\n".write(to: library.appending(path: path), atomically: true, encoding: .utf8)
      try? "# Shopping list\n\n- Apples\n- Rice\n".write(to: library.appending(path: copy), atomically: true, encoding: .utf8)
      await window.library?.notes.refresh()
      screens.model.showPractice([Conflict(path: path, copyPath: copy, pending: false, records: 0)])
      screens.reviewConflicts()
      await pause(500)
      guard let sheet = NSApp.windows.first(where: { $0.title == "Conflicts" && $0.isVisible }) else { fail("No conflicts sheet") }
      await shoot("sync-3-conflicts", sheet)
      sheet.sheetParent?.endSheet(sheet)

      for (name, alert) in [
        ("sync-4-deletions", SyncScreens.deletionQuestion(DeletionBatch(id: "practice", count: 12, total: 20))),
        ("sync-5-disconnect", SyncScreens.disconnectQuestion()),
      ] {
        await pause(400)
        alert.beginSheetModal(for: window.window!) { _ in }
        await shoot(name, alert.window)
        window.window?.endSheet(alert.window)
      }
    }

    private static let all: [(String, @MainActor () async -> Void)] = [
      ("sync screens in pictures", syncScreens),
      ("calls to a page that is not ready give up within the old bound (quit and saving never wait longer)", {
        let idle = EditorModel()  // a page that never loads
        let transport = WebTransport(model: idle, reload: {})
        let start = ContinuousClock.now
        let taken = await transport.take(session: "none")
        let took = ContinuousClock.now - start
        expect(taken == nil, "a page that never loaded answered")
        expect(took < AppConfig.pageAnswer + .seconds(2), "taking the text from a page that is not ready waited \(took)")
        let closing = ContinuousClock.now
        _ = await transport.close(session: "none", leaving: nil)
        expect(ContinuousClock.now - closing < AppConfig.pageAnswer + .seconds(2), "closing a note on a page that is not ready waited too long")
      }),
      ("web links show a site icon or a globe and stay plain Markdown", {
        let markdown = "A [word](https://github.com/path) [other](https://elsewhere.invalid/) Z"
        // Requests are kept here: nothing opens in a browser or reaches the clipboard.
        var copied: [String] = [], opened: [String] = []
        let handle = model.received
        model.received = { request in
          switch request {
          case .copy(let text): copied.append(text)
          case .open(let url): opened.append(url.absoluteString)
          default: handle(request)
          }
        }
        defer { model.received = handle }
        // A library note gets its id block with its first save (D-006): only the text under it is compared.
        func body() async -> String { let all = await source(); return all.hasPrefix("---\nid: ") ? all.components(separatedBy: "\n---\n").dropFirst().joined(separator: "\n---\n") : all }
        await load(markdown)
        let icons = "[...document.querySelectorAll('.link-icon-start')].map(e => { const s = getComputedStyle(e, '::before'); return [e.textContent, String(parseFloat(s.width) > 5), String((s.maskImage || s.webkitMaskImage || '').includes('blob:'))].join('|'); }).join(' ')"
        // github.com has a bundled symbol; an unknown site is a globe.
        let wanted = "word|true|true other|true|false"
        await until("each web link has one icon: \(wanted)") { await js(icons) as? String == wanted }
        await same(await text, "A word other Z")
        await shoot("web-links-" + (window.library == nil ? "practice" : "library") + "-" + (ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"))
        // A plain click on the icon or the label puts the caret there and opens the link once (EDITOR_HOST.md).
        let word = await edge("word")
        await click(CGPoint(x: word.x - 8, y: word.y))
        await until("a plain click opens the address once (opened \(opened))") { opened == ["https://github.com/path"] }
        opened = []
        await type("X")
        let typed = await body()
        expect(["A X[word]", "A [Xword]"].contains { typed.hasPrefix($0) }, "typing after a click on the icon gave \(typed)")
        await model.call("run", ["id": "undo"])
        await same(await body(), markdown)
        let at = await edge("ord")
        for (kind, pressure) in [(NSEvent.EventType.leftMouseDown, Float(1)), (.leftMouseUp, 0)] {
          let event = NSEvent.mouseEvent(with: kind, location: web.convert(at, to: nil), modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.window!.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: pressure)!
          if kind == .leftMouseDown { web.mouseDown(with: event) } else { web.mouseUp(with: event) }
        }
        await until("Command-click opens the address (opened \(opened))") { opened == ["https://github.com/path"] }
        // Arrow keys: typing before a link stays before it, and its whole label can be selected and copied.
        let right = { (extra: NSEvent.ModifierFlags) async in await key("\u{f703}", 124, extra.union([.function, .numericPad])) }
        let home = { () async in await key("\u{f702}", 123, [.command, .function, .numericPad]) }
        await home(); await right([]); await right([])
        await type("X")
        await same(await body(), markdown.replacingOccurrences(of: "A [", with: "A X["))
        await model.call("run", ["id": "undo"])
        await home(); await right([]); await right([])
        for _ in 0..<4 { await right(.shift) }
        await model.call("run", ["id": "copyMarkdown"])
        await home(); await key("\u{f703}", 124, [.command, .shift, .function, .numericPad])
        await model.call("run", ["id": "copyMarkdown"])
        await click(await edge("ord"))
        await model.call("linkAction", ["action": "copy"])
        await until("the label, the line and the address were copied") { copied.count == 3 }
        expect(copied == ["word", markdown, "https://github.com/path"], "copied \(copied)")
        await same(await body(), markdown)
        if let library = window.library, let path = library.notes.openPath, let folder = library.folder {
          _ = await library.notes.save()
          let saved = (try? String(contentsOf: folder.appending(path: path), encoding: .utf8)) ?? ""
          expect(saved.hasSuffix(markdown) || saved.hasSuffix(markdown + "\n"), "the file holds \(saved)")
        }
      }),
      ("typing, Return and undo", {
        await load("")
        await type("One")
        await key("\r", 36)
        await type("Two")
        await same(await source(), "One\nTwo")
        await model.call("run", ["id": "undo"])
        expect(!(await source()).contains("Two"), "undo kept the last words")
        await model.call("run", ["id": "redo"])
        await same(await source(), "One\nTwo")
      }),
      ("shortcuts run once and formatting continues", {
        await load("")
        await key("b", 11, .command)
        await type("ab")
        await key("b", 11, .command)
        await type(" c")
        await same(await source(), "**ab** c")
        await load("plain words")
        await drag(await edge("plain"), await edge("plain", end: true))
        for _ in 0..<3 { await key("b", 11, .command); await key("b", 11, .command) }
        await same(await source(), "plain words")
        await key("b", 11, .command)
        await same(await source(), "**plain** words")
      }),
      ("Command-Delete, word and line movement", {
        await load("first line\n\nsecond words here")
        await click(await edge("here", end: true))
        await key("\u{f703}", 124, [.command, .function, .numericPad])
        await key("\u{7f}", 51, .option)
        await same(await source(), "first line\n\nsecond words ")
        await key("\u{7f}", 51, .command)
        await same(await source(), "first line\n\n")
        await type("new")
        await same(await source(), "first line\n\nnew")
      }),
      ("dragging forward, back and across styles", {
        await load("## Heading words\n\nBody text with **bold words** inside.\n\n- first item\n- second item")
        let from = await edge("Body"), to = await edge("inside.", end: true)
        for pair in [(from, to), (to, from)] {
          await drag(pair.0, pair.1)
          await same(await selection(), "Body text with bold words inside.")
        }
        await drag(await edge("words"), await edge("first item", end: true))
        let across = await selection()
        expect(across.hasPrefix("words") && across.hasSuffix("first item") && !across.contains("**"), "drag across blocks: " + across)
        expect(window.editor.tools.isVisible, "selection tools did not appear")
        let place = window.editor.tools.frame
        await pause(300)
        expect(window.editor.tools.frame == place, "selection tools moved")
        await click(to)
        await until("the selection tools close") { !window.editor.tools.isVisible && !window.editor.tools.isShown }
      }),
      ("slash commands", {
        await load("")
        await type("/head")
        await until("the command list opens") { window.editor.slashPanel.isVisible }
        expect(window.window!.isKeyWindow, "the command list took the keyboard")
        await key("\u{f701}", 125, [.function, .numericPad])
        await key("\r", 36)
        await until("the command list closes") { !window.editor.slashPanel.isVisible }
        await type("Title")
        await same(await source(), "## Title")
        // A real click on a row chooses it, and the note keeps the keyboard.
        await load("")
        await type("/head")
        await until("the command list opens again") { window.editor.slashPanel.isVisible }
        await pause(400)
        guard let list = window.editor.slashPanel.contentView, let panel = list.window,
          let rows = views(NSScrollView.self, in: list).first else { fail("no slash list") }
        let area = rows.convert(rows.bounds, to: nil)
        await press(at: NSPoint(x: area.midX, y: area.maxY - Metric.slash.row * 1.5), in: panel)
        await until("a click on a row closes the list") { !window.editor.slashPanel.isVisible }
        expect(window.window!.isKeyWindow && window.editor.hasFocus, "clicking a row took the keyboard from the note")
        await type("Clicked")
        await same(await source(), "## Clicked")
      }),
      ("accents and composed text", {
        await load("")
        web.interpretKeyEvents([])
        guard let input = web as? any NSTextInputClient else { fail("no text input") }
        input.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        await pause(60)
        input.insertText("é", replacementRange: NSRange(location: NSNotFound, length: 0))
        await pause(60)
        for step in ["に", "にほ", "にほん"] {
          input.setMarkedText(step, selectedRange: NSRange(location: step.count, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
          await pause(40)
        }
        input.insertText("日本", replacementRange: NSRange(location: NSNotFound, length: 0))
        await pause(100)
        await type(" 👩‍👩‍👧")
        await same(await source(), "é日本 👩‍👩‍👧")
        await key("\u{7f}", 51)
        await same(await source(), "é日本 ")
      }),
      ("native context menu", {
        await load("See [the pier](https://example.com) today")
        let point = await edge("the pier")
        _ = await js("document.elementFromPoint(\(point.x), \(point.y - window.editor.local(ClientRect(left: 0, top: 0, right: 0, bottom: 0)).minY)).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, clientX: \(point.x), clientY: \(point.y - window.editor.local(ClientRect(left: 0, top: 0, right: 0, bottom: 0)).minY) })); 1")
        await pause(60)
        let menu = NSMenu()
        for name in ["Reload", "Copy"] {
          let item = NSMenuItem(title: name, action: nil, keyEquivalent: "")
          item.identifier = .init("WKMenuItemIdentifier" + name)
          menu.addItem(item)
        }
        let event = NSEvent.mouseEvent(with: .rightMouseDown, location: web.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.window!.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        web.willOpenMenu(menu, with: event)
        let titles = menu.items.map(\.title)
        expect(!titles.contains("Reload") && titles.last == "Copy", "the system's items changed")
        for title in ["Edit Link…", "Format", "Paragraph", "Insert"] { expect(titles.contains(title), "missing " + title) }
        let bold = menu.items.first { $0.title == "Format" }!.submenu!.items.compactMap { $0 as? CommandItem }.first { $0.id == "bold" }!
        expect(bold.keyEquivalent == "b" && bold.keyEquivalentModifierMask == .command, "Bold does not show its shortcut")
      }),
      ("toolbar", {
        let toolbar = window.window!.toolbar!, ids = toolbar.items.map(\.itemIdentifier.rawValue)
        expect(ids.last == "inspectorButton", "the inspector button is not last")
        expect(["format", "task", "insert", "options"].allSatisfy(ids.contains), "a default button is missing")
        expect(window.toolbarImmovableItemIdentifiers(toolbar).contains { $0.rawValue == "inspectorButton" }, "the inspector button can be removed")
        toolbar.insertItem(withItemIdentifier: .init("quote"), at: 1)
        await pause(50)
        expect(toolbar.items.contains { $0.itemIdentifier.rawValue == "quote" && $0.label == "Block Quote" }, "cannot add a button")
        toolbar.removeItem(at: toolbar.items.firstIndex { $0.itemIdentifier.rawValue == "quote" }!)
        await load("a thing to do")
        let item = toolbar.items.first { $0.itemIdentifier.rawValue == "task" }!
        @MainActor func frames() -> [NSRect] { window.window!.toolbar!.items.compactMap(\.view).map { $0.convert($0.bounds, to: nil) } }
        // The toolbar settles after the item added and removed above; its frames are taken once it has.
        await pause(400)
        let button = item.view as! NSButton, before = frames()
        button.performClick(nil)
        await until("the button shows on") { button.state == .on }
        await same(await source(), "- [ ] a thing to do")
        expect(frames() == before, "toggling moved the toolbar: \(before) then \(frames())")
        expect(window.window!.toolbar!.items.map(\.itemIdentifier.rawValue) == ids, "the toolbar items changed")
        button.performClick(nil)
        await until("the button shows off") { button.state == .off }
      }),
      ("search is a mode of the inspector, and leaving it returns to where it was", {
        await model.call("note", ["id": "shore"])
        window.closeInspector()
        model.run("find")
        await until("search opens") { window.inspectorVisible && model.pane == .find }
        window.closeSearch()
        await until("a panel that search opened closes with it") { !window.inspectorVisible }
        // Let the panel finish sliding shut before asking for it again.
        await pause(500)
        model.run("outline")
        await until("the outline opens") { window.inspectorVisible && model.pane == .outline }
        model.run("find")
        await until("search takes over") { model.pane == .find }
        await model.call("search", ["text": "pier"])
        await until("matches are listed") { model.search.count > 0 }
        model.run("outline")
        await until("the outline replaces search") { model.pane == .outline && model.search.count == 0 }
        model.run("find")
        await until("reopened search still lists the matches for its words") { model.pane == .find && model.search.count > 0 }
        window.closeSearch()
        await until("back to the outline") { window.inspectorVisible && model.pane == .outline }
        window.closeInspector()
        await until("closed") { !window.inspectorVisible }
        await pause(500)
        model.run("inspector")
        await until("the inspector button reopens the last pane, not search") { window.inspectorVisible && model.pane == .outline }
        window.closeInspector()
        await pause(400)
      }),
      ("inspector gives the text its own space", {
        await model.call("note", ["id": "shore"])
        await until("the outline lists both headings") { model.outline.map(\.text) == ["A walk along the shore", "Field notes"] }
        await model.call("note", ["id": "long"])
        _ = await js("scrollTo(0, 3000); 1")
        await pause(200)
        let width = web.bounds.width
        let row = await readingRow()
        expect(!row.line.isEmpty, "no line of text was read below the toolbar")
                model.run("outline")
        await pause(600)
        expect(web.bounds.width <= width - Metric.inspector.minimum, "the inspector covers the text")
        let open = await top(of: row)
        expect(abs(open - row.top) <= 2, "opening the inspector moved the text: \(row.top) then \(open)")
        model.run("outline")
        await pause(600)
        let closed = await top(of: row)
        expect(web.bounds.width == width && abs(closed - row.top) <= 2, "closing the inspector moved the text: \(row.top) then \(closed)")
        expect(window.editor.hasFocus, "the keyboard did not return to the text")
        let frame = window.window!.frame
        window.window!.setFrame(NSRect(x: frame.minX, y: frame.minY, width: 620, height: frame.height), display: true)
        await pause(400)
        let narrow = await top(of: row)
        expect(abs(narrow - row.top) <= 2, "resizing moved the text: \(row.top) then \(narrow)")
        model.run("outline")
        await pause(400)
        expect(window.inspector.isCollapsed && window.popover?.isShown == true, "a narrow window did not use a popover")
        window.closeInspector()
        window.window!.setFrame(frame, display: true)
        await pause(300)
      }),
      ("search and replace", {
        await load("Café and cafe and CAFE.\n\nA caffe nearby.")
        model.run("find")
        await pause(500)
        expect(!window.editor.hasFocus, "the search field did not take the keyboard")
        await type("cafe")
        await until("results appear") { model.search.count == 4 }
        expect(model.search.exact == 3, "exact matches are not separate from similar ones")
        _ = await model.call("replace", ["text": "pier"])
        await same(await source(), "pier and pier and pier.\n\nA caffe nearby.")
        window.closeInspector()
        await pause(300)
        await model.call("run", ["id": "undo"])
        await same(await source(), "Café and cafe and CAFE.\n\nA caffe nearby.")
      }),
      ("custom shortcuts reach the menus", {
        let used = await model.call("assignKey", ["id": "outline", "key": "Mod-b", "replace": false]) as? [String: Any]
        expect(used?["problem"] as? String == "conflict", "a conflict was not reported")
        _ = await model.call("assignKey", ["id": "outline", "key": "Mod-Alt-j", "replace": false])
        await until("the menu changes") { item("outline")?.keyEquivalent == "j" }
        await load("words")
        await key("j", 38, [.command, .option])
        await until("the new shortcut works") { window.inspectorVisible && model.pane == .outline }
        window.closeInspector()
        await model.call("resetKeys")
        await until("the default returns") { item("outline")?.keyEquivalent != "j" }
      }),
      ("focus hides and restores the window's controls", {
        await load("Some words")
        model.run("focus.chrome")
        await until("the toolbar keeps only Leave Focus Mode") { window.toolbarShowsOnlyLeave }
        await key("\u{1b}", 53)
        await until("Escape restores it") { window.toolbarIsShown }
      }),
      ("the page cannot leave the app", {
        _ = await js("location.href = 'https://example.com'; 1")
        await pause(300)
        expect(web.url?.isFileURL == true && window.window!.attachedSheet == nil, "the page left the app")
        expect(await js("performance.getEntriesByType('resource').filter(r => !/^(file|data|blob):/.test(r.name)).length") as? Int == 0, "the page used the network")
      }),
      ("the toolbar keeps its buttons beside a long note name", {
        await model.call("note", ["id": "shore"])
        await model.call("title", ["text": String(repeating: "A very long note name ", count: 6)])
        _ = await js("scrollTo(0, 600); 1")
        for width in [Metric.window.width, 520, 480] as [CGFloat] {
          window.window!.setContentSize(NSSize(width: width, height: 640))
          await pause(500)
          let toolbar = window.window!.toolbar!, shown = Set(toolbar.visibleItems?.map(\.itemIdentifier.rawValue) ?? [])
          // Whatever is not shown sits behind the » button. Only the name may be missing, and only because it left on purpose.
          for item in toolbar.items where !(item is NSTrackingSeparatorToolbarItem) && !shown.contains(item.itemIdentifier.rawValue) && item.itemIdentifier.rawValue != "saveState" && !item.itemIdentifier.rawValue.hasPrefix("NSToolbar") {
            expect(false, "\(item.itemIdentifier.rawValue) fell into the overflow at \(Int(width)) pt")
          }
        }
        window.window!.setContentSize(Metric.window)
        await model.call("title", ["text": "At the water’s edge"])
      }),
      ("floating panels keep their glass whole and let clicks through the clear margin", {
        await model.call("note", ["id": "shore"])
        await pause(200)
        await drag(await edge("The morning ferry"), await edge("marked its path.", end: true))
        await until("the selection tools open") { window.editor.tools.isVisible }
        let panel = window.editor.tools, glass = panel.frame.insetBy(dx: Metric.panelMargin, dy: Metric.panelMargin)
        // Only rects with width: the editor's empty cursor buffers around hidden marks stand about 2 pt above the letters.
        let box = await js("(() => { const r = [...getSelection().getRangeAt(0).getClientRects()].filter(r => r.width > 0); return [Math.min(...r.map(r => r.left)), Math.min(...r.map(r => r.top)), Math.max(...r.map(r => r.right)), Math.max(...r.map(r => r.bottom))]; })()") as? [Double] ?? [0, 0, 0, 0]
        let local = window.editor.local(ClientRect(left: box[0], top: box[1], right: box[2], bottom: box[3]))
        let text = window.window!.convertToScreen(web.convert(local, to: nil))
        let gap = min(abs(glass.minY - text.maxY), abs(text.minY - glass.maxY))
        expect(abs(gap - Metric.gap) <= 2, "the glass is \(gap) pt from the text, not \(Metric.gap)")
        expect(panel.frame.height - glass.height == 2 * Metric.panelMargin, "the window is not the glass plus its margin")
        // A real click in the clear margin, delivered through the window server's own routing.
        do {
          let point = CGPoint(x: panel.frame.minX + Metric.panelMargin / 2, y: NSScreen.screens[0].frame.height - panel.frame.midY)
          // Only post where this app's own windows are on top, so the click cannot land in another app.
          let stack = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).filter {
            guard let bounds = $0[kCGWindowBounds as String] as? [String: CGFloat], ($0[kCGWindowLayer as String] as? Int) == 0 || ($0[kCGWindowOwnerPID as String] as? Int32) == getpid() else { return false }
            return CGRect(x: bounds["X"] ?? 0, y: bounds["Y"] ?? 0, width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0).contains(point)
          }
          guard stack.first.flatMap({ $0[kCGWindowOwnerPID as String] as? Int32 }) == getpid() else { expect(false, "another window is on top at the test point; no click was sent"); return }
          // The first click on an app that is not active may only activate it, so the click is sent twice.
          for _ in 0..<2 {
            for type in [CGEventType.leftMouseDown, .leftMouseUp] {
              CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cgSessionEventTap)
            }
            await pause(500)
          }
          expect(await selection().isEmpty, "a click in the clear margin did not reach the note")
        }
      }),
      ("toolbar: the system's own material, nothing of ours behind it, and clicks in the bar go to the title bar", {
        let w = window.window!, page = window.editor.view
        window.closeInspector()
        w.setContentSize(Metric.window)
        await pause(500)
        guard let frame = whole else { expect(false, "the window has no frame view"); return }
        expect(!w.titlebarAppearsTransparent && w.titlebarSeparatorStyle == .automatic, "the title bar is not the system's default")
        expect(w.toolbarStyle == .unified && w.toolbar?.isVisible == true, "the toolbar lost its place")
        // The page carries the writing area, the empty-note line and the message capsule; no surface of ours covers the bar.
        let bar = page.safeAreaInsets.top
        let inBar = page.subviews.filter { !$0.isHidden && $0 !== window.editor.web
          && (page.isFlipped ? $0.frame.minY < bar : $0.frame.maxY > page.bounds.maxY - bar) }
        expect(bar > 0 && inBar.isEmpty, "something of ours lies behind the toolbar: \(inBar.map { Swift.type(of: $0) })")
        // The middle of the bar above the note: the title bar answers, so dragging and double-click still work.
        let middle = page.convert(NSPoint(x: page.bounds.midX, y: page.isFlipped ? bar / 2 : page.bounds.maxY - bar / 2), to: nil)
        let hit = frame.hitTest(frame.convert(middle, from: nil))
        expect(hit != nil && !hit!.isDescendant(of: page), "a click in the bar reaches \(String(describing: hit.map { Swift.type(of: $0) })), not the title bar")
      }),
      ("the top edge: the page runs to the top, with no separate band", {
        await model.call("note", ["id": "shore"])
        _ = await js("scrollTo(0, 0); 1")
        if #available(macOS 26, *) {
          expect(startupCovered == startupBar, "at startup the page was told \(String(describing: startupCovered)) for a toolbar \(startupBar) tall")
          for appearance: NSAppearance.Name in [.aqua, .darkAqua, .aqua] {
            NSApp.appearance = NSAppearance(named: appearance)
            await pause(600)
            let told = await js(coveredTopScript) as? Double
            expect(told == Double(window.editor.view.safeAreaInsets.top), "\(appearance.rawValue): the page was told \(String(describing: told))")
          }
        }
        NSApp.appearance = NSAppearance(named: ProcessInfo.processInfo.environment["W1_BAND"] == "dark" ? .darkAqua : .aqua)
        await pause(600)
        if #available(macOS 26, *) {
          let view = window.editor.view, bar = view.safeAreaInsets.top
          expect(abs(web.frame.height - view.bounds.height) < 0.5 && web.obscuredContentInsets.top == 0,
            "the page stops short of the top: web \(web.frame) in \(view.bounds), inset \(web.obscuredContentInsets.top)")
          let covered = await js(coveredTopScript) as? Double
          expect(bar > 0 && covered == Double(bar), "the page was told \(String(describing: covered)) for a toolbar \(bar) tall")
          let off = await topEdgeOff(below: bar)
          expect(off != nil && off!.allSatisfy { $0 < 2 }, "the page's top edge is not the colour of the page below it: \(String(describing: off))")
        }
      }),
      ("at the minimum width the selection bar and slash list stay inside the window", {
        let w = window.window!, size = w.contentView!.frame.size
        defer { w.setContentSize(size) }
        for inspector in [false, true] {
          if inspector { model.run("appearance") } else { window.closeInspector() }
          w.setContentSize(Metric.minimumWindow)
          await pause(500)
          await load("A short line that ends near the right edge of a narrow window, with more words after it.")
          await drag(await edge("narrow window"), await edge("right edge", end: true))
          await until("the selection tools open") { window.editor.tools.isVisible }
          let box = w.frame.insetBy(dx: -1, dy: -1), bar = window.editor.tools.frame.insetBy(dx: Metric.panelMargin, dy: Metric.panelMargin)
          expect(box.contains(bar), "the selection bar \(bar) leaves the window \(w.frame), inspector \(inspector)")
        }
        window.closeInspector()
      }),
      ("a style change keeps the reading place", {
        await load((0..<60).map { "Paragraph \($0) " + String(repeating: "lorem ipsum dolor sit amet ", count: 12) }.joined(separator: "\n\n"))
        _ = await js("scrollTo(0, 2000); 1")
        await pause(300)
        let before = await readingRow()
        expect(!before.line.isEmpty, "no line of text was read below the toolbar")
        for value in ["tight", "loose", "regular"] {
          await model.call("style", ["scope": "document", "property": "lineSpacing", "value": value])
          await pause(300)
          let now = await top(of: before)
          expect(abs(now - before.top) <= 2, "\(value) moved the reading place: \(before) then \(now)")
        }
        // A slider sends many small changes. Their roundings must not add up.
        for value in Array(repeating: ["tight", "regular", "loose"], count: 12).flatMap({ $0 }) {
          await model.call("style", ["scope": "document", "property": "lineSpacing", "value": value])
        }
        await pause(300)
        let dragged = await top(of: before)
        expect(abs(dragged - before.top) <= 2, "a slider drag moved the reading place: \(before) then \(dragged)")
        // The column travels through the stops instead of jumping, and the reading place is kept.
        if await js("matchMedia('(prefers-reduced-motion: reduce)').matches") as? Bool == true {
          print("  NOT RUN: Reduce Motion is on, so the column does not glide")
          return
        }
        await model.call("style", ["scope": "document", "property": "column", "value": "regular"])
        await pause(400)
        _ = await js("""
          (() => { window.__glide = []; const t0 = performance.now();
            (function sample() { window.__glide.push(parseFloat(getComputedStyle(document.querySelector('.cm-line')).paddingLeft));
              if (performance.now() - t0 < 400) requestAnimationFrame(sample); })();
            return 1; })()
          """)
        await model.call("style", ["scope": "document", "property": "column", "value": "narrow"])
        await pause(600)
        let glide = await js("""
          (() => { const widths = window.__glide;
            return [new Set(widths.map(w => Math.round(w))).size, widths[0], widths[widths.length - 1]]; })()
          """) as? [Any] ?? []
        func number(_ index: Int) -> Double { (glide.indices.contains(index) ? glide[index] as? NSNumber : nil)?.doubleValue ?? -1 }
        expect(number(0) >= 3, "the column jumped instead of gliding: \(glide)")
        expect(number(1) < number(2), "the column did not widen its margins: \(glide)")
        let settled = await top(of: before)
        expect(abs(settled - before.top) <= 2, "the column moved the reading place: \(before) then \(settled)")
        await model.call("style", ["scope": "document", "property": "column", "value": NSNull()])
        // Let the last glide finish so nothing of it runs during the next check.
        await pause(400)
      }),
      ("the info pane names what is saved", {
        guard window.library == nil else { print("  NOT RUN: needs a window without a library"); return }
        window.show(.info)
        await until("the Info pane opens") { window.inspectorVisible && model.pane == .info }
        await pause(400)
        await shoot("info-practice")
      }),
      ("pictures", {
        guard shots != nil else { return }
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        NSApp.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        func shot(_ name: String) async { await shoot(scheme + "-" + name) }
        await model.call("note", ["id": "shore"])
        await pause(200)
        await shot("1-window")
        await drag(await edge("The morning ferry"), await edge("marked its path.", end: true))
        await shot("2-selection")
        window.showFormat()
        await shot("3-styles")
        window.showFormat()
        for pane in ["outline", "info", "appearance"] { model.run(pane); await pause(400); await shot("4-" + pane) }
        model.fontMenu = true
        await shot("4b-fonts")
        model.fontMenu = false
        model.run("find")
        await pause(400)
        await model.call("search", ["text": "shore"])
        await shot("5-search")
        window.closeInspector()
        await pause(400)
        window.showQuickAppearance()
        await shot("6-quick")
        window.showQuickAppearance()
        await load("")
        await type("/h")
        await shot("7-slash")
        await key("\u{1b}", 53)
        model.run("commands")
        await pause(200)
        await shot("8-commands")
        window.commandSearch.resignKey()
        await model.call("note", ["id": "everything"])
        await pause(300)
        for (index, heading) in model.outline.enumerated() where heading.level == 2 && index > 4 {
          await model.call("goTo", ["index": index])
          await shot("13-section\(index)")
        }
        await load("See the pier")
        await drag(await edge("the pier"), await edge("the pier", end: true))
        model.run("link")
        await pause(300)
        await shot("14-link")
        window.editor.linkPopover?.close()
        await model.call("note", ["id": "everything"])
        _ = await js("scrollTo(0, 420); 1")
        await shot("9-scrolled")
        model.run("focus.chrome")
        await pause(300)
        await shot("10-focus")
        model.run("focus.chrome")
        window.showSettings(.general)
        await pause(300)
        guard let opened = NSApp.windows.first(where: { $0.title == SettingsPane.general.name && $0.isVisible }) else { fail("Settings did not open") }
        opened.close()
        for (index, pane) in SettingsPane.allCases.filter({ SettingsWindow.listed($0, usesLibrary: window.library != nil) }).enumerated() {
          await settingsShot(pane, scheme + "-11-settings\(index)")
        }
        await model.call("note", ["id": "shore"])
        await model.call("style", ["scope": "document", "property": "palette", "value": model.catalogue.palettes[3].id])
        await model.call("style", ["scope": "document", "property": "treatment", "value": "tinted"])
        _ = await js("scrollTo(0, 0); 1")
        await pause(300)
        await drag(await edge("The morning ferry"), await edge("marked its path.", end: true))
        await shot("15-tinted-selection")
        _ = await js("getSelection().removeAllRanges(); scrollTo(0, 300); 1")
        await shot("16-tinted-scrolled")
        window.window!.setContentSize(NSSize(width: 520, height: 640))
        await pause(300)
        model.run("appearance")
        await shot("12-compact")
      }),
      ("the window title and the save state, drawn: nested and root notes, the state in a slot that does not move, and the slash list", {
        guard let notes = window.library?.notes, shots != nil else { print("  NOT RUN: needs a library with the nested notes and W1_SHOTS"); return }
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        NSApp.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        func shot(_ name: String) async { await shoot(scheme + "-" + name) }
        await notes.refresh()
        @MainActor func open(_ title: String) async {
          guard let hit = notes.notes.first(where: { $0.meta.title == title }) else { fail("the seeded note \(title) is not in the library") }
          await notes.openNote(hit.meta.id)
          await until("\(title) is open") { notes.openID == hit.meta.id }
          await pause(500)
        }
        @MainActor func title() -> String { window.window?.title ?? "" }
        await open("Concrete")
        // The name is the window's title (for the Window menu and VoiceOver) and is not drawn; no folders, no scroll rule.
        expect(title() == "Concrete", "the window title is \(title())")
        expect(window.window!.titleVisibility == .hidden, "the window's own title is drawn")
        await shot("title-1-nested")
        _ = await js("scrollTo(0, 900); 1")
        await pause(500)
        await shot("title-2-nested-scrolled")
        _ = await js("scrollTo(0, 0); 1")
        await pause(300)
        // The natural-width words may differ in width, but their leading position stays put.
        await until("the state reads Saved") { notes.stateText == "Saved" }
        let saved = window.stateSlot
        expect(window.stateWord == "Saved", "the toolbar shows \(window.stateWord), not Saved")
        window.editor.focus()
        _ = await js("document.querySelector('.cm-content').focus(); 1")
        await type("x")
        await until("the state reads Edited") { notes.stateText == "Edited" }
        // Measured and pictured the moment "Edited" is seen, before autosave turns it back to "Saved".
        let edited = window.stateSlot
        if let (image, _) = capture(window.window!), let shots {
          try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: shots.appending(path: "\(scheme)-title-3-state-edited.png"))
        }
        expect(window.stateWord == "Edited", "the toolbar shows \(window.stateWord), not Edited")
        expect(saved.width > 0 && edited.width > 0 && abs(saved.minX - edited.minX) <= 1, "Saved and Edited do not share a leading position (\(saved) and \(edited))")
        await until("the state reads Saved again") { notes.stateText == "Saved" }
        await open("Rooted")
        expect(title() == "Rooted", "the window title is \(title())")
        await shot("title-4-root")
        _ = await js("scrollTo(0, 0); 1")
        // The slash list with the pointer's highlight: the same message the list sends when the pointer moves over a row.
        window.closeInspector()
        await notes.newNote()
        await until("a new note is open") { notes.openID != nil }
        NSApp.activate(ignoringOtherApps: true)
        window.window!.makeKeyAndOrderFront(nil)
        await pause(300)
        window.editor.focus()
        // A new note starts in its title; Return moves to the text.
        await key("\r", 36)
        await pause(300)
        await type("/h")
        await pause(400)
        await shot("C15-slash-before-hover")
        await model.call("slashHover", ["index": 2])
        await pause(300)
        await shot("C15-slash-hover")
        await key("\u{1b}", 53)
      }),
      ("pictures for the M2 feedback: panels, reset arrow, card, toast, bar fade, slash hover", {
        guard shots != nil else { return }
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        NSApp.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        func shot(_ name: String) async { await shoot(scheme + "-" + name) }
        window.window!.setContentSize(Metric.window)
        await model.call("note", ["id": "shore"])
        await pause(300)
        // B1, B7: the font list over the whole Font row, its list drawn on the panel's own surface.
        window.closeInspector()
        model.run("appearance")
        await until("the Appearance pane opens") { window.inspectorVisible && model.pane == .appearance }
        await pause(500)
        model.fontMenu = true
        await shot("B1-B7-font-list")
        model.fontMenu = false
        await pause(300)
        // B6: the reset arrow has its slot whether it shows or not, so nothing beside it moves.
        await shot("B6-reset-arrow-hidden")
        await model.call("style", ["scope": "document", "property": "lineSpacing", "value": "loose"])
        await pause(500)
        await shot("B6-reset-arrow-shown")
        await model.call("style", ["scope": "document", "property": "lineSpacing", "value": NSNull()])
        // B5: the Shortcuts page.
        await settingsShot(.shortcuts, scheme + "-B5-shortcuts-settings")
        // B12: the selection bar fading out when the page scrolls; B4: the same glass as the toolbar.
        await model.call("note", ["id": "shore"])
        await pause(300)
        await drag(await edge("The morning ferry"), await edge("marked its path.", end: true))
        await pause(600)
        await shot("B4-selection-bar")
        await model.call("note", ["id": "everything"])
        await pause(300)
        _ = await js("document.querySelector('.cm-content').focus(); document.execCommand('selectAll'); scrollTo(0, 0); 1")
        await pause(800)
        _ = await js("scrollTo(0, 400); 1")
        try? await Task.sleep(for: .milliseconds(120))
        if let (image, _) = capture(window.window!), let shots {
          try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: shots.appending(path: scheme + "-B12-bar-fading.png"))
        }
        await pause(600)
        _ = await js("scrollTo(0, 0); 1")
        // B2: the palette list (a tall window, so its row is on screen).
        model.run("appearance")
        await pause(500)
        window.window!.setContentSize(NSSize(width: Metric.window.width, height: 1500))
        await pause(600)
        press(elements(whole, "Palette").first)
        await pause(600)
        await shot("B2-palette-list")
        await key("\u{1b}", 53)
        await pause(300)
        window.closePopover()
        await pause(300)
      }),
      ("sliders, image size, slash list and the changed panels", {
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light", w = window.window!
        NSApp.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        @MainActor func shot(_ name: String) async { if shots != nil { await shoot(scheme + "-" + name) } }
        w.setContentSize(Metric.window)
        window.closeInspector()
        await model.call("note", ["id": "shore"])
        await model.call("style", ["scope": "document", "property": "lineSpacing", "value": "loose"])
        await model.call("style", ["scope": "document", "property": "column", "value": "narrow"])
        await until("the panel's numbers follow") {
          model.appearance.settings["lineSpacing"]?.value.string == "loose" && model.appearance.settings["column"]?.value.string == "narrow"
        }
        model.run("appearance")
        await until("the Appearance pane opens") { window.inspectorVisible && model.pane == .appearance }
        await pause(700)
        await shot("30-appearance")
        @MainActor func scrollers(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollers) }
        let forms = scrollers(w.contentView!.superview!).filter { $0.frame.width < Metric.inspector.maximum + 1 && ($0.documentView?.frame.height ?? 0) > $0.frame.height }
        expect(!forms.isEmpty, "the Appearance pane does not scroll")
        for form in forms { form.documentView?.scroll(NSPoint(x: 0, y: form.documentView!.isFlipped ? form.documentView!.frame.height : 0)) }
        await pause(400)
        await shot("30b-appearance-sliders")
        window.closeInspector()
        model.run("find")
        await until("search opens") { model.pane == .find && window.inspectorVisible }
        await pause(700)
        await shot("31-search")
        window.closeInspector()
        await model.call("style", ["scope": "document", "property": "lineSpacing", "value": NSNull()])
        await model.call("style", ["scope": "document", "property": "column", "value": NSNull()])
        await load("Before\n\n")
        await type("/")
        await pause(600)
        expect(window.editor.slashPanel.isVisible, "the slash list did not open")
        await shot("32-slash")
        await key("\u{1B}", 53)
        await load("Words above.\n\n![Tide chart](assets/tide-chart.svg)\n\nWords below.")
        await pause(400)
        let found = await js("""
          (() => { const p = document.querySelector('.cm-content .picture'); if (!p) return 0; p.scrollIntoView({ block: 'center' }); p.querySelector('.grip:not(.left)').focus(); return 1; })()
          """)
        expect(found as? Int == 1, "no picture in the note")
        await pause(400)
        await key(String(UnicodeScalar(NSLeftArrowFunctionKey)!), 123)
        let badge = await js("document.querySelector('.sizebadge')?.textContent ?? ''") as? String ?? ""
        expect(badge.hasSuffix("%") && badge != "100%", "the image size did not follow the arrow: \(badge)")
        await shot("33-image-size")
      }),
      ("the three-stop sliders: real mouse clicks on Quick Appearance, names follow, reset returns", {
        window.closeInspector()
        await pause(400)
        window.showQuickAppearance()
        await pause(700)
        @MainActor func popover() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0 !== window.window && !($0 is FloatingPanel) } }
        @MainActor func frame(_ label: String) -> NSRect? {
          guard let popover = popover(), let element = elements(popover, label).first,
            let rect = (element as AnyObject).value(forKey: "accessibilityFrame") as? NSRect else { return nil }
          return popover.convertFromScreen(rect)
        }
        guard let target = popover() else { fail("no Quick Appearance popover") }
        for (name, label, stops) in [("column", "Column Width", ["narrow", "wide", "regular"]), ("lineSpacing", "Line Spacing", ["tight", "loose", "regular"])] {
          await model.call("style", ["scope": "document", "property": name, "value": NSNull()])
          await pause(200)
          guard let box = frame(label) else { expect(false, "\(label): no slider found"); continue }
          // Left end, right end, middle: the three stops.
          for (fraction, stop) in zip([0.02, 0.98, 0.5], stops) {
            await press(at: NSPoint(x: box.minX + box.width * fraction, y: box.midY), in: target)
            await until("\(label): a click at \(Int(fraction * 100))% chooses \(stop)") { model.appearance.settings[name]?.value.string == stop }
          }
          // The middle stop is the inherited look, so it is not stored.
          expect(model.appearance.settings[name]?.from != "document", "\(label): the regular stop was stored")
        }
        await shoot("quick-appearance", target)
        window.closePopover()
      }),
      ("the Font row matches the pop-up rows beside it", {
        NSApp.appearance = NSAppearance(named: ProcessInfo.processInfo.environment["W1_SCHEME"] == "dark" ? .darkAqua : .aqua)
        await appearancePane(scrolled: false)
        await pause(600)
        let w = window.window!
        @MainActor func frame(_ role: String, _ value: String?, label: String? = nil) -> NSRect? {
          var found: NSRect?
          func walk(_ root: Any?, _ depth: Int = 0) {
            guard depth < 40, found == nil, let o = root as? NSObject else { return }
            func v(_ n: String) -> Any? { o.responds(to: NSSelectorFromString(n)) ? o.value(forKey: n) : nil }
            if v("accessibilityRole") as? String == role, value == nil || v("accessibilityValue") as? String == value, label == nil || v("accessibilityLabel") as? String == label, let f = v("accessibilityFrame") as? NSRect, f.minX > w.frame.midX { found = f }
            for c in v("accessibilityChildren") as? [Any] ?? [] { walk(c, depth + 1) }
          }
          walk(w.contentView!.superview)
          return found
        }
        let longest = model.catalogue.families.max { $0.label.count < $1.label.count }!
        // The style's own font first, with no reset arrow, then the longest name.
        for current in [nil, longest.label] {
          if current != nil { await model.call("style", ["scope": "document", "role": "body", "property": "family", "value": longest.id]); await pause(700) }
          guard let style = frame("AXPopUpButton", "This Note"), let fontButton = frame("AXButton", current, label: "Font"),
            let column = frame("AXSlider", nil, label: "Column Width") else { expect(false, "rows not found"); return }
          // The Font button's frame leaves out its trailing inset, so the row runs to the column's edge, where a slider ends.
          let font = NSRect(x: fontButton.minX, y: (frame("AXStaticText", "Font")?.midY ?? fontButton.midY) - Metric.popUpHeight / 2, width: column.maxX - fontButton.minX, height: Metric.popUpHeight)
          guard let (image, area) = capture(w) else { return }
          let rep = NSBitmapImageRep(cgImage: image), scale = CGFloat(rep.pixelsWide) / area.width, top = NSScreen.screens[0].frame.height
          // What each row draws, in points on screen: the top edge of its label's capital, of its value's capital, the value's
          // right edge, and the right edge of its chevron badge. Rows differ by at most a point.
          guard let styleLabel = frame("AXStaticText", "Change"), let fontLabel = frame("AXStaticText", "Font") else { expect(false, "labels not found"); return }
          func ink(_ region: NSRect) -> (top: CGFloat, right: CGFloat)? {
            let x0 = Int((region.minX - area.minX) * scale), x1 = Int((region.maxX - area.minX) * scale), y0 = Int((area.maxY - region.maxY) * scale), y1 = Int((area.maxY - region.minY) * scale)
            guard let bg = rep.colorAt(x: x0, y: y0)?.usingColorSpace(.sRGB) else { return nil }
            var top = Int.max, right = Int.min
            for x in x0...x1 { for y in y0...y1 {
              guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), abs(c.redComponent - bg.redComponent) + abs(c.greenComponent - bg.greenComponent) + abs(c.blueComponent - bg.blueComponent) > 0.45 else { continue }
              top = min(top, y); right = max(right, x)
            } }
            return top == Int.max ? nil : (CGFloat(top) / scale, CGFloat(right) / scale)
          }
          var rows: [(label: CGFloat, value: CGFloat, text: CGFloat, badge: CGFloat)] = []
          for (label, f) in [(styleLabel, style), (fontLabel, font)] {
            let badgeLeft = f.maxX - Metric.popUpInset - Metric.popUpBadge - Metric.popUpGap / 2
            let band = NSRect(x: 0, y: f.minY - 2, width: 0, height: f.height + 4)
            guard let l = ink(NSRect(x: label.minX, y: label.minY, width: label.width + 2, height: label.height)),
              let v = ink(NSRect(x: f.minX - 8, y: band.minY, width: badgeLeft - f.minX + 8, height: band.height)),
              let b = ink(NSRect(x: badgeLeft, y: band.minY, width: f.maxX - badgeLeft + 6, height: band.height)) else { expect(false, "a row drew nothing to measure: \(current ?? "own font") \(label) \(f)"); return }
            rows.append((l.top, v.top, v.right, b.right))
          }
          // A long name stops short of the chevron badge instead of running under it.
          if current != nil, let last = rows.last { expect(last.text < last.badge - Metric.popUpBadge, "the long name ends at \(last.text), the badge spans to \(last.badge)") }
          print("  rows (label top, value top, value right, badge right): \(rows)")
          for i in 1..<rows.count {
            expect(abs((rows[i].value - rows[i].label) - (rows[0].value - rows[0].label)) <= 1, "the value sits \(rows[i].value - rows[i].label) pt from its label's top, the Change row \(rows[0].value - rows[0].label)")
            // A changed font shows its reset arrow, which the rows beside it do not: only the style's own font's row compares edge to edge.
            if current == nil {
              // The Change pop-up sits in the panel's head, not in the rows' column: each is measured from its own edge.
              let gaps = (rows[i].badge - rows[i].text, rows[0].badge - rows[0].text)
              expect(abs(gaps.0 - gaps.1) <= 1, "the value ends \(gaps.0) pt before the chevron's end, the Change row's \(gaps.1)")
              let insets = (font.maxX - area.minX - rows[i].badge, style.maxX - area.minX - rows[0].badge)
              expect(abs(insets.0 - insets.1) <= 1, "the chevron ends \(insets.0) pt inside its button, the Change pop-up's \(insets.1)")
            }
          }
          if shots != nil {
            let region = CGRect(x: (style.minX - 150 - area.minX) * scale, y: (area.maxY - style.maxY - 10) * scale, width: 300 * scale, height: (style.maxY - font.minY + 20) * scale)
            if let crop = image.cropping(to: region) { try? NSBitmapImageRep(cgImage: crop).representation(using: .png, properties: [:])?.write(to: shots!.appending(path: "font-row-\(ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light").png")) }
          }
        }
        await model.call("style", ["scope": "document", "role": "body", "property": "family", "value": NSNull()])
        window.closeInspector()
      }),
      ("the Appearance panel, drawn", {
        await appearancePane(scrolled: false)
        await shoot("panel-top")
        await appearancePane()
        await shoot("panel-bottom")
        window.closeInspector()
      }),
      ("the real font list: filter, arrows, Return, Escape", {
        await appearancePane(scrolled: false)
        @MainActor func family() -> String { model.appearance.roles["body"]?["family"]?.value.string ?? "" }
        @MainActor func search() -> NSSearchField? { NSApp.windows.filter { $0.isVisible && $0 !== window.window }.flatMap { views(NSSearchField.self, in: $0.contentView) }.first }
        @MainActor func rows() -> Int { NSApp.windows.filter { $0.isVisible && $0 !== window.window }.flatMap { views(NSTableView.self, in: $0.contentView) }.first?.numberOfRows ?? -1 }
        @MainActor func command(_ selector: Selector) async { (search()?.currentEditor() as? NSTextView)?.doCommand(by: selector); await pause(250) }
        @MainActor func enter(_ text: String) async {
          guard let field = search() else { fail("no font search field") }
          if field.currentEditor() == nil { field.window?.makeFirstResponder(field) }
          (field.currentEditor() as? NSTextView)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
          await pause(300)
        }
        let original = family()
        model.fontMenu = true
        await until("the font list opens") { search() != nil && rows() > 8 }
        let all = rows()
        await enter("Plex")
        expect(rows() > 0 && rows() < all, "filtering left \(rows()) of \(all) rows")
        expect(search()?.placeholderString == "", "the placeholder stayed while filtering")
        expect(search()?.currentEditor() != nil, "the search field lost focus while filtering")
        await command(#selector(NSResponder.moveDown(_:)))
        await until("an arrow previews a filtered font") { family().hasPrefix("plex") }
        let chosen = family()
        await command(#selector(NSResponder.insertNewline(_:)))
        await until("Return chooses and closes") { !model.fontMenu && family() == chosen }
        model.fontMenu = true
        await until("it opens again") { search() != nil }
        await pause(300)
        await enter("zzzz")
        expect(rows() < all, "no match still lists \(rows()) of \(all) rows")
        expect(search()?.currentEditor() != nil, "the search field lost focus with no match")
        // The structural rows (inherited value, section, More Fonts) may stay, but no font does.
        @MainActor func shown(_ family: String) -> Bool { search().map { !elements($0.window, family).isEmpty } ?? true }
        expect(!shown("System") && !shown("IBM Plex Sans"), "no match still shows a font")
        await command(#selector(NSResponder.cancelOperation(_:)))
        expect(model.fontMenu && search()?.stringValue == "" && rows() > 8, "the first Escape did not just clear the search")
        expect(search()?.placeholderString == "Find a font", "the placeholder did not return after clearing")
        expect(search()?.currentEditor() != nil, "the search field lost focus after clearing")
        await command(#selector(NSResponder.moveDown(_:)))
        await command(#selector(NSResponder.cancelOperation(_:)))
        await until("the second Escape closes and keeps the chosen font") { !model.fontMenu && family() == chosen }
        await model.call("style", ["scope": "document", "role": "body", "property": "family", "value": original == "system" ? NSNull() : original])
        window.closeInspector()
      }),
      ("Quick Appearance's palette button opens the picker and a choice applies", {
        window.closeInspector()
        await pause(400)
        window.showQuickAppearance()
        await pause(700)
        @MainActor func popovers() -> [NSWindow] { NSApp.windows.filter { $0.isVisible && $0 !== window.window } }
        let button = popovers().flatMap { elements($0, "Palette") }.first
        expect(button != nil, "no Palette button")
        press(button)
        await until("the picker opens") { popovers().flatMap { views(NSSearchField.self, in: $0.contentView) }.count == 1 }
        let target = model.catalogue.palettes.last!
        guard let field = popovers().flatMap({ views(NSSearchField.self, in: $0.contentView) }).first else { return }
        field.window?.makeFirstResponder(field)
        await pause(100)
        (field.currentEditor() as? NSTextView)?.insertText(target.name, replacementRange: NSRange(location: NSNotFound, length: 0))
        await pause(600)
        // Its name is unique, so it is the list's last row.
        guard let table = popovers().flatMap({ views(NSTableView.self, in: $0.contentView) }).first, let home = table.window else { fail("no palette list") }
        table.scrollRowToVisible(table.numberOfRows - 1)
        await pause(300)
        let last = table.convert(table.rect(ofRow: table.numberOfRows - 1), to: nil)
        await press(at: NSPoint(x: last.minX + last.width * 0.3, y: last.midY), in: home)
        await until("the choice applies") { model.appearance.palette == target.id }
        for popover in popovers() { popover.close() }
        window.closePopover()
        await model.call("style", ["scope": "document", "property": "palette", "value": NSNull()])
      }),
      ("real files attach in order, and what is refused says nothing into the note", {
        let folder = FileManager.default.temporaryDirectory.appending(path: "w1-attach-\(ProcessInfo.processInfo.processIdentifier)")
        try? FileManager.default.createDirectory(at: folder.appending(path: "folder.pages"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!
        let svg = Data("<svg xmlns='http://www.w3.org/2000/svg' width='40' height='20'><rect width='40' height='20' fill='teal'/></svg>".utf8)
        let files: [(String, Data)] = [("drawing.svg", svg), ("back\\slash.pdf", Data("%PDF".utf8)), ("dot.png", png), ("huge.zip", Data(count: 10 * 1024 * 1024 + 1)), ("run.sh", Data("#!".utf8))]
        for (name, data) in files { try? data.write(to: folder.appending(path: name)) }
        await load("")
        for name in ["drawing.svg", "back\\slash.pdf", "folder.pages", "dot.png", "huge.zip", "run.sh"] {
          await window.editor.attach(folder.appending(path: name), limit: 10 * 1024 * 1024)
        }
        await pause(400)
        let written = await source()
        let found = written.components(separatedBy: "](").dropFirst().map { String($0.prefix { $0 != ")" }) }
        expect(found == ["assets/drawing.svg", "assets/back-slash.pdf", "assets/dot.png"], "attached \(written)")
        expect(written.contains("[back\\\\slash]"), "the label lost the person's name: \(written)")
        let drawn = await js("[...document.querySelectorAll('.cm-content .picture img')].filter(i => i.complete && i.naturalWidth > 0).length") as? Int
        expect(drawn == 2, "WebKit drew \(drawn ?? 0) of the two pictures")
      }),
      ("the slash list with a scroll bar that is always shown, in the narrowest window", {
        // Only this process is told the style; no system setting changes.
        let method = class_getClassMethod(NSScroller.self, #selector(getter: NSScroller.preferredScrollerStyle))!, real = method_getImplementation(method)
        for (name, style) in [("legacy", NSScroller.Style.legacy), ("overlay", .overlay)] {
          let forced: @convention(block) (AnyObject) -> Int = { _ in style.rawValue }
          method_setImplementation(method, imp_implementationWithBlock(forced))
          NotificationCenter.default.post(name: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil)
          window.window!.setContentSize(Metric.minimumWindow)
          await load("")
          await type("/")
          await pause(500)
          expect(NSScroller.preferredScrollerStyle == style, "the style was not forced to \(name)")
          await until("the slash list has commands") { !window.editor.slash.items.isEmpty }
          guard let view = window.editor.slashPanel.contentView else { fail("no slash list") }
          let longest = "A command with a name far too long to fit on one line of this list"
          let long = try! JSONDecoder().decode(CommandInfo.self, from: Data("{\"id\":\"long-name\",\"label\":\"\(longest)\",\"category\":\"Format\"}".utf8))
          window.editor.slash.items.insert(long, at: 0)
          await pause(500)
          await pause(200)
          // Down past the fold and back: the selected row has to stay in view.
          for step in [10, 0] {
            window.editor.slash.index = step
            await pause(400)
            let clip = views(NSScrollView.self, in: view).first!.contentView.bounds, top = CGFloat(step) * Metric.slash.row
            expect(top >= clip.minY - 1 && top + Metric.slash.row <= clip.maxY + 1, "row \(step) is out of view: \(clip)")
          }
          if let shots, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: image)
            try? image.representation(using: .png, properties: [:])?.write(to: shots.appending(path: "slash-\(name)-scroll-bar.png"))
          }
          if name == "legacy" { expect(views(NSScroller.self, in: view).contains { !$0.isHidden && $0.frame.height > $0.frame.width }, "no scroll bar is shown") }
          await key("\u{1B}", 53)
        }
        method_setImplementation(method, real)
        NotificationCenter.default.post(name: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil)
        window.window!.setContentSize(Metric.window)
      }),
      ("tightest line spacing in every bundled family", {
        window.window!.setContentSize(Metric.window)
        await load("Áçcénts Ågÿpq, jumping quickly.\nÉ Ñ Ő ç ģ ǰ ß fjord.\n\nSecond paragraph with ÄÖÜ and gjpqy.")
        await model.call("style", ["scope": "document", "property": "lineSpacing", "value": "tight"])
        for family in model.catalogue.families {
          await model.call("style", ["scope": "document", "role": "body", "property": "family", "value": family.id])
          await model.call("style", ["scope": "document", "role": "title", "property": "family", "value": family.id])
          await model.call("run", ["id": "source"]); await model.call("run", ["id": "source"])
          await pause(300)
          let measured = await js("""
            (() => { const line = document.querySelector('.cm-content > .cm-line'), style = getComputedStyle(line), title = document.getElementById('title');
              return [parseFloat(style.lineHeight) / parseFloat(style.fontSize), title.scrollHeight - title.clientHeight]; })()
            """) as? [Double] ?? [0, 99]
          expect(measured[0] >= 1.149, "\(family.id): line height \(measured[0])")
          expect(measured[1] <= 0, "\(family.id): the title hides \(measured[1]) points")
          let configuration = WKSnapshotConfiguration()
          configuration.rect = CGRect(x: 0, y: 0, width: web.bounds.width, height: 320)
          if let shots, let image = try? await web.takeSnapshot(configuration: configuration), let tiff = image.tiffRepresentation {
            try? NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])?.write(to: shots.appending(path: "tight-\(family.id).png"))
          }
        }
        for role in ["body", "title"] { await model.call("style", ["scope": "document", "role": role, "property": "family", "value": NSNull()]) }
        await model.call("style", ["scope": "document", "property": "lineSpacing", "value": NSNull()])
      }),
      ("a toolbar button added back shows its state", {
        let toolbar = window.window!.toolbar!
        await load("- [ ] a task")
        let position = toolbar.items.firstIndex { $0.itemIdentifier.rawValue == "task" }!
        await until("the button shows on") { (toolbar.items[position].view as? NSButton)?.state == .on }
        toolbar.removeItem(at: position)
        toolbar.insertItem(withItemIdentifier: .init("task"), at: position)
        await pause(200)
        expect((toolbar.items[position].view as? NSButton)?.state == .on, "the button added back shows off")
      }),
      ("opening another pane ends the search", {
        await model.call("note", ["id": "shore"])
        model.run("find")
        await until("search opens") { model.pane == .find && window.inspectorVisible }
        // Typed over the last search's words, which the field selects.
        await until("the search field has the keyboard") { !window.editor.hasFocus }
        await type("the")
        await until("matches are marked") { await js("document.querySelectorAll('.cm-content .hit').length") as? Int ?? 0 > 0 }
        model.run("outline")
        await until("the outline shows") { model.pane == .outline }
        await until("the highlights are gone") { await js("document.querySelectorAll('.cm-content .hit').length") as? Int == 0 }
        window.closeInspector()
      }),
      ("pictures of the final looks", {
        guard shots != nil else { return }
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light", w = window.window!
        NSApp.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        func shot(_ name: String) async { await shoot(scheme + "-" + name) }
        w.setContentSize(Metric.window)
        window.closeInspector()
        await pause(400)
        // Four palettes, one of them custom, with the three treatments in turn.
        await model.call("note", ["id": "shore"])
        await model.call("savePalette", ["name": "Custom", "colors": ["#1d4e5f", "#e07a5f", "#f2cc8f", "#81b29a"]])
        let ids = model.catalogue.palettes.prefix(3).map(\.id) + ["custom-1"]
        for (index, (id, treatment)) in zip(ids, ["accent", "tinted", "expressive", "tinted"]).enumerated() {
          await model.call("style", ["scope": "document", "property": "palette", "value": id])
          await model.call("style", ["scope": "document", "property": "treatment", "value": treatment])
          _ = await js("scrollTo(0, 300); 1")
          await pause(300)
          await shot("20-palette\(index)-\(treatment)")
        }
        await model.call("style", ["scope": "document", "property": "treatment", "value": "accent"])
        // A bright and a dark picture scrolled under the floating controls.
        await model.call("note", ["id": "everything"])
        await pause(300)
        for (name, fill) in [("bright", "#ffffff"), ("dark", "#101010")] {
          let found = await js("""
            (() => { const image = document.querySelector('.cm-content img'); if (!image) return 0;
              image.src = URL.createObjectURL(new Blob(["<svg xmlns='http://www.w3.org/2000/svg' width='900' height='520'><rect width='900' height='520' fill='\(fill)'/><text x='40' y='80' font-size='40' fill='gray'>picture</text></svg>"], { type: "image/svg+xml" }));
              image.style.width = '100%'; image.style.height = '520px';
              scrollTo(0, image.getBoundingClientRect().top + scrollY + 60); return 1; })()
            """)
          expect(found as? Int == 1, "no picture in the note")
          await pause(400)
          // The first scroll ran before the picture had its size.
          _ = await js("(() => { const image = document.querySelector('.cm-content img'); scrollBy(0, image.getBoundingClientRect().top + 60); return 1; })()")
          await pause(300)
          let drawn = await js("document.querySelector('.cm-content img')?.naturalWidth ?? 0") as? Int ?? 0
          expect(drawn > 0, "the picture did not load")
          await shot("21-image-\(name)")
        }
        // The narrowest window, without and with the inspector, and a panel near each edge.
        await model.call("note", ["id": "shore"])
        _ = await js("scrollTo(0, 0); 1")
        for inspector in [false, true] {
          if inspector { model.run("appearance") } else { window.closeInspector() }
          w.setContentSize(Metric.minimumWindow)
          await pause(500)
          await shot("22-minimum-\(inspector ? "inspector" : "plain")")
          await drag(await edge("The morning ferry"), await edge("marked its path.", end: true))
          await shot("23-minimum-selection-\(inspector ? "inspector" : "plain")")
          await load("")
          await type("/h")
          await until("the slash list opens") { window.editor.slashPanel.isVisible }
          await shot("24-minimum-slash-\(inspector ? "inspector" : "plain")")
          await key("\u{1b}", 53)
          await model.call("note", ["id": "shore"])
        }
        window.closeInspector()
        w.setContentSize(Metric.window)
        await pause(400)
        // The system's increased-contrast look, simulated through the window's appearance.
        NSApp.appearance = NSAppearance(named: scheme == "dark" ? .accessibilityHighContrastDarkAqua : .accessibilityHighContrastAqua)
        await drag(await edge("The morning ferry"), await edge("marked its path.", end: true))
        await shot("25-high-contrast")
        NSApp.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
      }),
      ("a message sits at the bottom centre of the writing area, clear of the title, with the note list shown and hidden", {
        guard let notes = window.library?.notes, let w = window.window, let list = window.sidebar else { print("  NOT RUN: needs a library (give COMMONPLACE_DATA_DIR)"); return }
        w.setContentSize(Metric.window)
        await notes.start()
        let wasCollapsed = list.isCollapsed
        defer { list.isCollapsed = wasCollapsed }
        for hidden in [false, true] {
          list.isCollapsed = hidden
          await pause(500)
          await notes.openNote("missing")
          await pause(500)
          guard let card = views(NSView.self, in: window.editor.view).first(where: { String(describing: Swift.type(of: $0)).contains("NoticeBar") }) else { expect(false, "no message card (list \(hidden ? "hidden" : "shown"))"); continue }
          let area = window.editor.view, frame = card.convert(card.bounds, to: area), name = hidden ? "list hidden" : "list shown"
          expect(abs(frame.midX - area.bounds.midX) < 2, "\(name): the card is not centred (\(frame.midX) of \(area.bounds.midX))")
          // Non-flipped: the bottom of the area is y 0. The card is in its lower half and well below the title.
          expect(frame.maxY < area.bounds.height / 2, "\(name): the card is not at the bottom (top edge \(frame.maxY) of \(area.bounds.height))")
          expect(frame.minY >= 0 && frame.minX >= 0 && frame.maxX <= area.bounds.width, "\(name): the card leaves the writing area")
          // The brief message beside it, on the same glass as the toolbar (B3).
          model.received(.notice("The link was copied"))
          await shoot("B3-card-and-toast-\(hidden ? "list-hidden" : "list-shown")")
          notes.dismissNotice()
        }
      }),
      ("full screen keeps the toolbar, the top inset and the caret", {
        let w = window.window!
        await load("one two three")
        await pause(200)
        @MainActor func look() async -> (toolbar: Bool, top: Int, caret: Int) {
          let caret = await js("getSelection().anchorOffset") as? Int ?? -1
          return (w.toolbar?.isVisible ?? false, Int(web.safeAreaInsets.top.rounded()), caret)
        }
        let before = await look()
        guard await enterFullScreen(w) else { print("  NOT RUN: the system never finished entering full screen (no didEnter), so nothing here was checked"); return }
        await pause(1000)
        let during = await look()
        await shoot("full-screen")
        guard await leaveFullScreen(w) else { print("  NOT RUN: the system never finished leaving full screen (no didExit); the checks that follow are not trusted"); return }
        await pause(1000)
        let after = await look()
        print("  full screen before \(before), during \(during), after \(after)")
        expect(before.toolbar == after.toolbar && before.toolbar == during.toolbar, "the toolbar changed visibility: \(before.toolbar) \(during.toolbar) \(after.toolbar)")
        expect(before.caret == during.caret && during.caret == after.caret, "the caret moved: \(before.caret) \(during.caret) \(after.caret)")
        expect(before.top == after.top, "the top inset differs after: \(before.top) \(after.top)")
      }),
      ("full screen: the toolbar band is one even colour at every sample, inspector open or closed", {
        let w = window.window!, scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        NSApp.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        if let notes = window.library?.notes {
          await notes.start()
          if let first = notes.notes.first?.meta.id { await notes.openNote(first) }
        } else { await load("one two three") }
        guard await enterFullScreen(w) else { print("  NOT RUN: the system never finished entering full screen (no didEnter), so the band was not sampled"); return }
        await pause(1000)
        // The window fills the screen below any camera housing: its frame is the screen less the top safe area.
        guard let screen = w.screen, abs(w.frame.width - screen.frame.width) < bandTolerance, abs(w.frame.height - (screen.frame.height - screen.safeAreaInsets.top)) < bandTolerance else {
          print("  NOT RUN: the window does not fill the screen (\(w.frame) on \(screen_description(w)))"); _ = await leaveFullScreen(w); return
        }
        defer { Task { @MainActor in _ = await leaveFullScreen(w) } }
        // The capture is of the whole screen, so the window's top is this far down it.
        let gap = screen.frame.maxY - w.frame.maxY
        func level(_ c: NSColor) -> [CGFloat] { [c.redComponent, c.greenComponent, c.blueComponent].map { ($0 * 255).rounded() } }
        var compared = 0, blank = 0, listSkipped = 0
        // Four cases (two palettes, panel closed and open) of 3 pairs, or of 4 with the note list's edge in the band.
        let expected = 4 * ((window.library != nil && window.sidebar?.isCollapsed == false) ? 4 : 3)
        for (palette, treatment) in [("auto", "accent"), ("wada-1", "tinted")] {
          await model.call("style", ["scope": "document", "property": "palette", "value": palette])
          await model.call("style", ["scope": "document", "property": "treatment", "value": treatment])
          for inspector in [false, true] {
            if inspector { model.run("appearance") } else { window.closeInspector() }
            await pause(900)
            guard let (image, frame) = capture(w) else { continue }
            let rep = NSBitmapImageRep(cgImage: image), scale = CGFloat(rep.pixelsWide) / frame.width
            // A capture of a locked screen shows no window: nothing in it differs from its first pixel, where a real one has the toolbar's controls and the text.
            let grid = stride(from: 0, to: rep.pixelsWide, by: max(1, rep.pixelsWide / 40)).flatMap { x in stride(from: 0, to: rep.pixelsHigh, by: max(1, rep.pixelsHigh / 40)).compactMap { y in rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) } }
            guard let first = grid.first, grid.contains(where: { zip(level($0), level(first)).contains { abs($0 - $1) > bandTolerance } }) else { blank += 1; continue }
            // Across the left edge too: where the note list ends is where the owner saw a rectangle in another colour.
            let listEdge = (window.sidebar.map { $0.isCollapsed ? nil : $0.viewController.view.frame.width }) ?? nil
            let points = ([4, Metric.inspector.minimum - bandStep, Metric.inspector.minimum + bandStep]
              + (listEdge.map { [$0 - bandStep, $0 + bandStep] } ?? []) + [frame.width / 2]).map { CGFloat($0) }.sorted()
            let samples = points.compactMap { rep.colorAt(x: Int($0 * scale), y: Int((gap + (window.library == nil ? bandSample : bandEdge)) * scale))?.usingColorSpace(.sRGB) }
            expect(samples.count == points.count, "\(palette), inspector \(inspector): the band could not be sampled")
            let name = "\(palette), inspector \(inspector ? "open" : "closed"), \(scheme)"
            var counted = 0, across = 0
            for (index, (a, b)) in zip(samples, samples.dropFirst()).enumerated() {
              // The note list is its own surface by design: the band must be even on each side of it, not across it.
              if let listEdge, points[index] < listEdge, points[index + 1] >= listEdge { across += 1; continue }
              // The list column is its own surface by design, so the band is not compared across it.
              if #available(macOS 26, *), let listEdge, let column = window.noteList, !column.isCollapsed,
                points[index] < listEdge + column.viewController.view.frame.width || points[index + 1] < listEdge + column.viewController.view.frame.width { listSkipped += 1; across += 1; continue }
              counted += 1
              expect(zip(level(a), level(b)).allSatisfy { abs($0 - $1) <= bandTolerance }, "\(name): a step in the band, \(level(a)) beside \(level(b))")
            }
            expect(counted + across == points.count - 1, "\(name): only \(counted) of \(points.count - 1 - across) neighbouring pairs were compared")
            compared += counted
            await shoot("full-screen-\(scheme)-\(palette)-\(inspector ? "panel" : "plain")")
          }
        }
        window.closeInspector()
        await model.call("style", ["scope": "document", "property": "palette", "value": NSNull()])
        await model.call("style", ["scope": "document", "property": "treatment", "value": NSNull()])
        print("  \(scheme): compared \(compared) neighbouring pairs in the band, note list \(window.sidebar?.isCollapsed == false ? "shown" : "absent or hidden")")
        if blank > 0 { print("  NOT RUN for \(blank) of 4 cases: the capture shows no window (locked screen?). Compared \(compared) pairs.") }
        else { expect(compared + listSkipped == expected, "compared \(compared) neighbouring pairs, not the \(expected) this layout has") }
      }),
      ("list presentation walkthrough: duplicate titles, selection and status", {
        guard let library = window.library, let list = window.noteList else { fail("a synthetic library is required") }
        let notes = library.notes, state = library.sidebar
        window.window!.setContentSize(Metric.window)
        await pause(500)
        if list.isCollapsed { window.toggleNoteList(); await pause(500) }
        expect(!list.isCollapsed, "the wide note list is not visible")
        await notes.showScope(.all)
        notes.search("Trip")
        await pause(900)
        let matches = notes.notes.filter { $0.meta.title == "Trip" }
        expect(matches.count >= 2, "the fixture needs two notes named Trip")
        guard let target = matches.first, let table = Self.noteTable(in: list.viewController.view) else { fail("the fixture or note table is missing") }
        await notes.openNote(target.meta.id)
        await pause(500)
        @MainActor func selectedIDs() -> [String] {
          table.selectedRowIndexes.compactMap { index in
            table.rowView(atRow: index, makeIfNecessary: true)?.subviews.first(where: { $0 is NSTableCellView })?.accessibilityIdentifier()
          }
        }
        let selected = selectedIDs(), open = notes.openID
        expect(selected.count == 1, "the open synthetic note did not have a selected row")
        window.window?.makeFirstResponder(table)
        for group in ListGrouping.allCases {
          state.grouping = group
          for sort in ListSorting.allCases {
            state.sorting = sort
            await pause(400)
            expect(notes.query == "Trip" && notes.openID == open, "changing \(group.rawValue) / \(sort.rawValue) lost search or the open note")
            expect(selectedIDs() == selected, "changing \(group.rawValue) / \(sort.rawValue) lost the selected row")
          }
        }
        expect(window.focusIsInList, "changing presentation lost keyboard focus from the list")
        library.showInfo()
        await until("Note Info opens") { window.inspectorVisible && model.pane == .info }
        expect(notes.openModified != nil, "the open note has no last edited date")
        window.closeInspector()
        let w = window.window!, scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        @MainActor func compareStatus(_ size: String) async {
          await until("Saved before \(size) edit") { notes.stateText == "Saved" }
          let saved = window.stateSlot
          window.editor.focus()
          _ = await js("document.querySelector('.cm-content').focus(); 1")
          await type("x")
          await until("Edited in \(size)") { notes.stateText == "Edited" }
          let edited = window.stateSlot
          expect(abs(saved.minX - edited.minX) <= 1 && edited.width > 0, "\(size): Saved and Edited moved: \(saved), \(edited)")
          if let (image, _) = capture(w), let shots {
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: shots.appending(path: "presentation-\(scheme)-\(size)-edited.png"))
          }
          await until("Saved after \(size) edit") { notes.stateText == "Saved" }
        }
        w.setContentSize(Metric.window)
        await pause(500)
        for count in [false, true] {
          model.showDetails = count
          await pause(400)
          expect(w.toolbar?.items.contains(where: { $0.itemIdentifier.rawValue == "wordCount" }) == count,
            "wide word count visibility does not match the setting \(count)")
          print("  wide count \(count): state frame \(window.stateSlot)")
          await shoot("presentation-\(scheme)-wide-count-\(count)")
        }
        await compareStatus("wide")
        w.setContentSize(NSSize(width: 520, height: Metric.window.height))
        await pause(700)
        expect(list.isCollapsed, "the list did not collapse in the narrow window")
        expect(w.toolbar?.items.contains(where: { $0.itemIdentifier.rawValue == "newNote" }) == true,
          "New Note is missing when the list collapses")
        expect(w.toolbar?.items.contains(where: { $0.itemIdentifier.rawValue == "listViewOptions" }) == false,
          "View Options stays in the toolbar while the list is hidden")
        for count in [false, true] {
          model.showDetails = count
          await pause(400)
          expect(w.toolbar?.items.contains(where: { $0.itemIdentifier.rawValue == "wordCount" }) == false,
            "the count did not give way in the narrow window")
          print("  narrow count \(count): state frame \(window.stateSlot)")
          await shoot("presentation-\(scheme)-narrow-count-\(count)")
        }
        await compareStatus("narrow")
        w.setContentSize(Metric.window)
        state.grouping = .date; state.sorting = .edited
        notes.search("")
      }),
      ("the list's rows: swipe actions are Delete then Pin, and a pin moves its row without a reload", {
        guard let notes = window.library?.notes, let list = window.noteList else { return }
        window.editor.linkPopover?.close()  // The palette check ran "Link", which opens its form.
        await pause(300)
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        func shot(_ name: String) async { await shoot(scheme + "-" + name) }
        await notes.refresh()
        guard let table = Self.noteTable(in: list.viewController.view) else { fail("the note list has no table") }
        guard let target = notes.notes.last(where: { $0.meta.hasStableId }) else { print("  NOT RUN: no note with an id of its own in this library"); return }
        let id = target.meta.id
        @MainActor func row() -> Int? { (0..<table.numberOfRows).first { table.rowView(atRow: $0, makeIfNecessary: true)?.subviews.first(where: { $0 is NSTableCellView })?.accessibilityIdentifier() == "noteRow." + id } }
        @MainActor func titles() -> [String] { (0..<min(4, table.numberOfRows)).compactMap { table.rowView(atRow: $0, makeIfNecessary: true)?.subviews.first(where: { $0 is NSTableCellView })?.accessibilityLabel() } }
        // The system's swipe: Delete first (a full swipe takes it), then Pin; Pin from the leading edge.
        guard let delegate = table.delegate, let at = row() else { fail("the target note has no row (rows \(table.numberOfRows), notes \(notes.notes.count), query \"\(notes.query)\", collapsed \(list.isCollapsed), first \((0..<min(3, table.numberOfRows)).map { String(describing: table.rowView(atRow: $0, makeIfNecessary: true)?.subviews.map { Swift.type(of: $0) }) }))") }
        let trailing = delegate.tableView?(table, rowActionsForRow: at, edge: .trailing) ?? []
        expect(trailing.map(\.title) == ["Delete", "Pin"], "the trailing actions are \(trailing.map(\.title))")
        expect(trailing.first?.style == .destructive, "Delete is not the destructive first action")
        expect((delegate.tableView?(table, rowActionsForRow: at, edge: .leading) ?? []).map(\.title) == ["Pin"], "swiping right does not offer Pin")
        expect(trailing.allSatisfy { $0.backgroundColor != nil }, "an action has no colour of its own")
        await shot("rows-1-before-pin")
        let reloads = table.reloads
        let before = (table.numberOfRows, titles())
        print("  before pin: row \(at) of \(before.0)")
        await notes.setPinned(id, true)
        await pause(30)
        if let (image, _) = capture(window.window!), let shots {  // The move in flight.
          try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: shots.appending(path: "\(scheme)-rows-2-pin-in-flight.png"))
        }
        await pause(1200)
        expect(table.reloads == reloads, "pinning reloaded the whole list (\(table.reloads - reloads) times)")
        expect(notes.pinned == [id], "the note is not pinned: \(notes.pinned)")
        expect(notes.groups.first?.kind == .pinned && notes.groups.first?.notes.map(\.meta.id) == [id], "Pinned is not the first group, holding only this note")
        expect(row() == 1, "the pinned row is at \(row().map(String.init) ?? "none"), not just under the Pinned heading")
        expect(table.numberOfRows == before.0 + 1, "a heading was not added: \(table.numberOfRows) rows")
        let after = (delegate.tableView?(table, rowActionsForRow: row() ?? 0, edge: .trailing) ?? []).map(\.title)
        expect(after == ["Delete", "Unpin"], "the actions of a pinned row are \(after)")
        await shot("rows-3-after-pin")
        await notes.setPinned(id, false)
        await pause(500)
        expect(table.reloads == reloads, "unpinning reloaded the whole list")
        expect(notes.pinned.isEmpty && table.numberOfRows == before.0 && titles() == before.1, "unpinning did not put the list back as it was")
        // Searching changes rows one at a time too.
        notes.search("zzzz-no-such-note")
        await pause(700)
        expect(table.reloads == reloads, "a search reloaded the whole list")
        notes.search("")
        await pause(700)
        expect(table.reloads == reloads && table.numberOfRows == before.0, "clearing the search did not bring the rows back")
        expect(notes.notice == nil, "a notice appeared: \(notes.notice?.title ?? "")")
      }),
      ("the list takes several rows: Pin and Delete act on the whole selection, with one Undo", {
        guard let notes = window.library?.notes, let list = window.noteList else { return }
        await notes.refresh()
        guard let table = Self.noteTable(in: list.viewController.view) else { fail("the note list has no table") }
        @MainActor func cellID(_ row: Int) -> String? {
          table.rowView(atRow: row, makeIfNecessary: true)?.subviews.first(where: { $0 is NSTableCellView })?.accessibilityIdentifier()
        }
        // Only notes with an id of their own can be pinned (the menu disables Pin otherwise), and only they keep
        // their id through Delete and Undo. Notes without one are covered by the logic tests.
        let pinnable = Set(notes.notes.filter(\.meta.hasStableId).map { "noteRow." + $0.meta.id })
        let noteRows = (0..<table.numberOfRows).filter { cellID($0).map(pinnable.contains) == true }
        guard noteRows.count >= 3 else { print("  NOT RUN: fewer than three notes with their own id in this library"); return }
        window.window?.makeFirstResponder(table)
        await pause(300)
        var chosen = IndexSet()
        for row in [noteRows[0], noteRows[2]] { chosen.insert(row) }
        table.selectRowIndexes(chosen, byExtendingSelection: false)
        await pause(700)
        let ids = chosen.compactMap { cellID($0).map { String($0.dropFirst("noteRow.".count)) } }
        expect(ids.count == 2, "the chosen rows have no note ids")
        expect(table.selectedRowIndexes == chosen, "the selection is \(table.selectedRowIndexes), not the two rows chosen")
        if let open = notes.openID {
          expect(ids.contains(open), "the open note \(open) is not one of the selected")
        } else {
          fail("selecting rows opened no note")
        }
        // The menu bar's Pin acts on both, and the rows moving under Pinned keep the selection.
        expect(window.canPinTarget, "Pin is not offered for the selection")
        window.togglePin()
        await pause(1000)
        expect(ids.allSatisfy { notes.pinned.contains($0) }, "not every selected note was pinned: \(notes.pinned) for \(ids)")
        expect(table.selectedRowIndexes.count == 2, "pinning collapsed the selection to \(table.selectedRowIndexes)")
        window.togglePin()
        await pause(1000)
        expect(ids.allSatisfy { !notes.pinned.contains($0) }, "not every selected note was unpinned: \(notes.pinned)")
        expect(table.selectedRowIndexes.count == 2, "unpinning collapsed the selection")
        // Delete takes the whole selection, and one Undo brings it all back.
        let before = Set(notes.notes.map(\.meta.id))
        window.deleteNote()
        await pause(1800)
        expect(Set(notes.notes.map(\.meta.id)) == before.subtracting(ids), "the list after deleting is \(notes.notes.map(\.meta.id))")
        guard case .delete(let undo)? = notes.notice?.undo else { fail("no Undo was offered for the batch") }
        expect(undo.count == 2, "the Undo holds \(undo.count) entries, not 2")
        await notes.undoDelete()
        await pause(1800)
        expect(Set(notes.notes.map(\.meta.id)) == before, "the Undo did not bring both back: \(notes.notes.map(\.meta.id))")
      }),
      ("the three columns: sidebar, note list and note, with each hide state kept", {
        guard window.library != nil, let sidebar = window.sidebar, let list = window.noteList else { return }
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        func shot(_ name: String) async { await shoot(scheme + "-" + name) }
        let defaults = UserDefaults.standard
        window.window!.setContentSize(Metric.window)
        await pause(300)
        expect(!sidebar.isCollapsed && !list.isCollapsed, "the sidebar and the note list are not both showing at first")
        print("  widths: sidebar \(Int(sidebar.viewController.view.frame.width)), list \(Int(list.viewController.view.frame.width)), note \(Int(window.editor.view.frame.width))")
        expect(list.viewController.view.frame.width >= Metric.noteList.minimum, "the note list is narrower than its least")
        await shot("cols-1-all")
        window.toggleNoteList()
        await until("the note list hides") { list.isCollapsed }
        await pause(300)
        expect(defaults.bool(forKey: AppConfig.hiddenNoteListKey), "the hidden note list was not remembered")
        expect(!sidebar.isCollapsed, "hiding the list hid the sidebar")
        await shot("cols-2-no-list")
        window.toggleNoteList()
        window.toggleSidebarColumn()
        await until("the sidebar hides and the list returns") { sidebar.isCollapsed && !list.isCollapsed }
        await pause(300)
        expect(defaults.bool(forKey: AppConfig.hiddenSidebarKey) && !defaults.bool(forKey: AppConfig.hiddenNoteListKey), "the hidden sidebar was not remembered")
        await shot("cols-3-no-sidebar")
        window.toggleNoteList()
        await until("both hide") { sidebar.isCollapsed && list.isCollapsed }
        await pause(300)
        await shot("cols-4-note-only")
        window.focusSearch()
        await until("Search Notes brings the list back") { !list.isCollapsed }
        window.toggleSidebarColumn()
        await until("the sidebar returns") { !sidebar.isCollapsed }
        await pause(300)
        await shot("cols-5-restored")
        // Narrow: the sidebar steps aside first, then the note list; the choice made above is not touched, and they come back.
        let w = window.window!
        w.setContentSize(NSSize(width: 760, height: Metric.window.height))
        await until("the sidebar steps aside in a narrow window") { sidebar.isCollapsed && !list.isCollapsed }
        expect(!defaults.bool(forKey: AppConfig.hiddenSidebarKey), "the window's own hiding was remembered as a choice")
        await shot("cols-6-narrow-sidebar-aside")
        w.setContentSize(NSSize(width: 520, height: Metric.window.height))
        await until("the note list steps aside too when it is very narrow") { sidebar.isCollapsed && list.isCollapsed }
        await shot("cols-7-narrow-note-only")
        w.setContentSize(Metric.window)
        await until("the columns return with room") { !sidebar.isCollapsed && !list.isCollapsed }
        await shot("cols-8-widened-again")
        // Command-F follows the keyboard: in the list it searches notes, in the note it finds in the note.
        window.focusSearch()
        await pause(400)
        expect(window.focusIsInList, "the search field did not take the keyboard")
        model.run("find")
        await pause(500)
        expect(window.focusIsInList && !window.inspectorVisible, "Command-F in the list opened find in the note")
        window.editor.focus()
        await pause(300)
        model.run("find")
        await until("Command-F in the note finds in the note") { window.inspectorVisible && model.pane == .find }
        model.run("find")
        await pause(400)
        // Escape in the note (as Apple Notes): it closes what is open, then collapses a selection to its end, and it never
        // moves the keyboard. Command-Return is what moves it, to the open note's row in the list.
        await load("")
        await key("\r", 36)
        await type("words")
        window.editor.focus()
        await key("\u{1b}", 53)
        await pause(500)
        expect(!window.focusIsInList && window.editor.hasFocus, "Escape with nothing to close moved the keyboard out of the note")
        // With the command list open, Escape closes the list and the keyboard stays in the note.
        await load("")
        await key("\r", 36)
        await type("/")
        await until("the command list opens for the Escape check") { window.editor.slashPanel.isVisible }
        await key("\u{1b}", 53)
        await until("Escape closes the command list") { !window.editor.slashPanel.isVisible }
        await pause(400)
        expect(!window.focusIsInList && window.editor.hasFocus, "Escape with the command list open moved the keyboard out of the note")
        // A selection made with the editor's own keys: Escape collapses it (the first may only hide the selection tools).
        await load("one two three")
        window.closeInspector()
        await pause(400)
        window.editor.focus()
        await key("a", 0, [.command])
        await pause(400)
        let selected = await js("getSelection().toString()") as? String ?? ""
        expect(!selected.isEmpty, "Command-A selected nothing")
        for _ in 0..<3 where (await js("getSelection().isCollapsed") as? Bool) == false {
          await key("\u{1b}", 53)
          await pause(400)
        }
        expect(await js("getSelection().isCollapsed") as? Bool == true, "Escape did not collapse the selection")
        expect(!window.focusIsInList && window.editor.hasFocus, "Escape with a selection moved the keyboard out of the note")
        // Command-Return belongs to one menu item, which exists from the first moment (the bar is built in init), and
        // moves the keyboard to the open note's row.
        let owners = Self.menuItems(NSApp.mainMenu).filter { $0.keyEquivalent == "\r" && $0.keyEquivalentModifierMask == [.command] }
        expect(owners.count == 1 && owners.first?.identifier == MenuBuilder.goToListID, "Command-Return is not only Go to Note List: \(owners.map(\.title))")
        if let item = owners.first { _ = NSApp.sendAction(item.action!, to: item.target, from: item) }
        await until("Command-Return moves the keyboard to the list") { window.focusIsInList }
        window.editor.focus()
      }),
      ("a message is one line in a glass capsule with Undo and a small close, kept while the pointer is over it", {
        guard let notes = window.library?.notes, let w = window.window else { print("  NOT RUN: needs a library (give COMMONPLACE_DATA_DIR)"); return }
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        w.setContentSize(Metric.window)
        await notes.start()
        window.newNote()
        await pause(600)
        await notes.deleteOpenNote()
        await until("the Undo message shows") { notes.notice?.undo != nil }
        await pause(400)
        guard let capsule = views(NSView.self, in: window.editor.view).first(where: { String(describing: Swift.type(of: $0)).contains("NSGlassEffectView") || $0 is NSVisualEffectView }) else { expect(false, "no capsule"); return }
        expect(!capsule.isHiddenOrHasHiddenAncestor && capsule.frame.height <= 2 * Metric.noticeHeight, "the capsule is not one line (\(capsule.frame.height) high)")
        expect(capsule.frame.height >= Metric.noticeHeight - 1, "the capsule is smaller than its height token")
        await shoot(scheme + "-A-undo-capsule")
        // The pointer over it holds it; leaving starts the time again.
        notes.holdNotice(true)
        await pause(300)
        expect(notes.notice != nil, "the message went while held")
        notes.holdNotice(false)
        // Hidden columns and focus mode do not hide it.
        window.enterFocusMode()
        await until("focus hides the interface") { window.isChromeHidden }
        if #available(macOS 26, *) { expect(window.editor.pageBelowToolbar, "focus mode left the page under the toolbar") }
        expect(!capsule.isHiddenOrHasHiddenAncestor && notes.notice != nil, "focus mode hid the message")
        await shoot(scheme + "-A-undo-in-focus")
        window.leaveFocusMode()
        await until("focus leaves") { !window.isChromeHidden }
        expect(!window.editor.pageBelowToolbar, "leaving focus mode left the page below the toolbar")
        notes.dismissNotice()
        await until("the capsule hides when closed") { capsule.isHiddenOrHasHiddenAncestor }
      }),
      ("focus mode: three switches, the interface comes back exactly as it was, the exit shows at the top edge", {
        guard let w = window.window, let list = window.noteList, let sidebar = window.sidebar else { print("  NOT RUN: needs a library (give COMMONPLACE_DATA_DIR)"); return }
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        w.setContentSize(Metric.window)
        // The columns' hidden choices are remembered, so what this check sets is undone when it ends.
        defer {
          list.isCollapsed = false
          sidebar.isCollapsed = false
          UserDefaults.standard.removeObject(forKey: AppConfig.hiddenSidebarKey)
          UserDefaults.standard.removeObject(forKey: AppConfig.hiddenNoteListKey)
        }
        list.isCollapsed = false
        sidebar.isCollapsed = true
        await pause(600)
        UserDefaults.standard.removeObject(forKey: AppConfig.focusKeys.hideChrome)
        UserDefaults.standard.removeObject(forKey: AppConfig.focusKeys.paragraph)
        UserDefaults.standard.removeObject(forKey: AppConfig.focusKeys.typewriter)
        window.newNote()
        await pause(600)
        await load("One.\n\nTwo.\n\nThree.")
        let before = (list.isCollapsed, sidebar.isCollapsed, window.toolbarIsShown, window.inspectorVisible)
        window.enterFocusMode()
        await until("entering focus hides the interface and emphasizes the paragraph") { window.isChromeHidden && model.flags.emphasis == "paragraph" }
        expect(!model.flags.typewriter, "typewriter scrolling is on by default")
        expect(list.isCollapsed && sidebar.isCollapsed && window.toolbarShowsOnlyLeave, "the columns did not hide or the toolbar shows more than Leave Focus Mode")
        expect(UserDefaults.standard.bool(forKey: AppConfig.hiddenNoteListKey) == false, "hiding the list for focus was remembered as the person's own choice")
        await shoot(scheme + "-C-focus-hide-and-paragraph")
        await shoot(scheme + "-C-focus-exit-control")
        // Escape (the page's own) leaves all of it and puts back exactly what was showing.
        await key("\u{1b}", 53)
        await until("Escape leaves focus mode") { !window.isChromeHidden && model.flags.emphasis == "off" }
        await pause(500)
        let after = (list.isCollapsed, sidebar.isCollapsed, window.toolbarIsShown, window.inspectorVisible)
        expect(before == after, "the interface did not come back as it was: \(before) then \(after)")
        // Each part alone, and the choice is remembered.
        window.toggleFocus(.paragraph)
        await until("paragraph emphasis alone") { model.flags.emphasis == "paragraph" && !window.isChromeHidden }
        await shoot(scheme + "-C-paragraph-only")
        window.toggleFocus(.paragraph)
        await until("paragraph emphasis off") { model.flags.emphasis == "off" }
        window.toggleFocus(.typewriter)
        await until("typewriter alone") { model.flags.typewriter }
        await shoot(scheme + "-C-typewriter-only")
        window.toggleFocus(.typewriter)
        await until("typewriter off") { !model.flags.typewriter }
        window.toggleFocus(.hideChrome)
        await until("hide interface alone") { window.isChromeHidden && model.flags.emphasis == "off" }
        await shoot(scheme + "-C-hide-interface-only")
        window.toggleFocus(.hideChrome)
        await until("interface back") { !window.isChromeHidden }
        await pause(500)
        expect(!window.rememberedFocus(.hideChrome) && !window.rememberedFocus(.paragraph) && !window.rememberedFocus(.typewriter), "the choices were not remembered")
        window.enterFocusMode()
        await pause(400)
        expect(!window.isChromeHidden && !model.flags.typewriter && model.flags.emphasis == "off", "Enter Focus Mode did not use the remembered choices")
        for part in [WindowController.FocusPart.hideChrome, .paragraph] { UserDefaults.standard.removeObject(forKey: part.key) }
        UserDefaults.standard.removeObject(forKey: AppConfig.focusKeys.typewriter)
      }),
      ("the note list is drawn in the window's colour with a header, quiet headings and a rounded selected row", {
        guard window.library != nil, let w = window.window else { print("  NOT RUN: needs a library (give COMMONPLACE_DATA_DIR)"); return }
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        w.setContentSize(Metric.window)
        window.noteList?.isCollapsed = false
        await pause(500)
        let listItems = (w.toolbar?.items ?? []).map(\.itemIdentifier.rawValue)
        if let toggle = listItems.firstIndex(of: "NSToolbarToggleSidebarItem"), let divider = listItems.firstIndex(of: "listTrackingSeparator") {
          let between = listItems[(toggle + 1)..<divider].filter { $0 != "NSToolbarFlexibleSpaceItem" }
          expect(between == ["listViewOptions", "newNote"] || between == ["listViewOptions", "newTask"] || between.isEmpty,
            "the list's buttons are not View Options then Add before the list divider: \(between)")
        } else { expect(false, "the toolbar lacks the sidebar toggle or the list divider: \(listItems)") }
        // The header (place, count, search) is the list item's top accessory on macOS 26: the list reaches the column's top and the
        // system's top inset covers the toolbar and the accessory. Before that the header is a bar above the list, which starts below it.
        if #available(macOS 26, *) {
          expect(window.noteList?.topAlignedAccessoryViewControllers.count == 1, "the list's header is not the list's one top accessory")
        }
        if let column = window.noteList?.viewController.view, let table = Self.noteTable(in: column), let scroll = table.enclosingScrollView {
          let top = column.convert(scroll.frame, from: scroll.superview).minY, edge = column.isFlipped ? top : column.bounds.height - column.convert(scroll.frame, from: scroll.superview).maxY
          if #available(macOS 26, *) {
            expect(edge < Metric.barControl, "the list starts \(edge) pt below the top of the column: it should reach it, under the header bar")
            expect(scroll.contentInsets.top >= Metric.barControl, "the list's top inset (\(scroll.contentInsets.top) pt) does not cover the header")
          } else {
            expect(edge >= Metric.barControl, "the list starts \(edge) pt below the top of the column, not below its header")
          }
          if table.numberOfRows > 1 {
            let first = table.convert(table.rect(ofRow: 1), to: column), covered = column.convert(scroll.frame, from: scroll.superview).minY + scroll.contentInsets.top
            expect(first.minY >= covered - 1 || table.visibleRect.isEmpty || !column.isFlipped, "the first row is under the header")
          }
        } else { expect(false, "the note list's scroll view is missing") }
        if let table = Self.noteTable(in: window.noteList?.viewController.view) {
          expect(table.backgroundColor == .clear, "the table paints its own background")
        }
        window.focusListRow()
        await pause(400)
        await shoot(scheme + "-D-list-focused")
        window.editor.focus()
        await pause(400)
        await shoot(scheme + "-D-list-unfocused")
      }),
      ("a book's list tint is one color per pair, so the list does not reload for nothing", {
        let a = BookAppearance(color: "pair-orange"), b = BookAppearance(symbol: "leaf", color: "pair-orange")
        expect(a.listTint != nil && a.listTint === b.listTint, "the same pair gave two tint objects")
        expect(BookAppearance(color: "pair-orange").listTint !== BookAppearance(color: "pair-brick-red").listTint, "two pairs share a tint")
        expect(BookAppearance(color: "wada-carmine").listTint == nil, "an earlier ink has a tint")
      }),
      ("the palette in pictures: note open, then the list focused", {
        guard window.library != nil else { return }
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        window.editor.focus()
        model.run("commands")
        await until("the palette opens (note open)") { window.commandSearch.isVisible }
        await pause(500)
        await shoot(scheme + "-B-palette-note-open-empty")
        await type("note")
        await pause(500)
        await shoot(scheme + "-B-palette-note-open-typed")
        await type("qzxqzx")
        await pause(500)
        expect(window.commandSearch.palette.noMatches, "nothing matched, but the palette did not say so")
        await shoot(scheme + "-B-palette-no-results")
        await key("\u{1b}", 53)
        await until("closed") { !window.commandSearch.isVisible }
        window.focusListRow()
        await pause(300)
        model.run("commands")
        await until("the palette opens (list focused)") { window.commandSearch.isVisible }
        await pause(500)
        await shoot(scheme + "-B-palette-list-focused")
        await key("\u{1b}", 53)
        await until("closed again") { !window.commandSearch.isVisible }
        expect(window.focusIsInList, "the keyboard did not return to the list after the palette")
        window.editor.focus()
      }),
      ("the command palette (Command-K) lists commands then notes, and opens a note", {
        guard window.library != nil else { return }  // The notes are the library's: without one there is nothing to list.
        window.editor.linkPopover?.close()  // An earlier check may have left the link form open.
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light"
        func shot(_ name: String) async { await shoot(scheme + "-" + name) }
        await load("")
        await key("\r", 36)
        expect(model.shortcut("commands") == "⌘K" && model.shortcut("link") == "⇧⌘K", "the palette is not on Command-K and the link on Shift-Command-K")
        // A real key event, posted to the window as the system would: Command-K belongs to the palette, Shift-Command-K to the link.
        func owners(_ menu: NSMenu?, _ key: String, _ flags: NSEvent.ModifierFlags) -> [String] {
          (menu?.items ?? []).flatMap { item -> [String] in
            (item.keyEquivalent == key && item.keyEquivalentModifierMask == flags ? [item.title] : []) + owners(item.submenu, key, flags)
          }
        }
        expect(owners(NSApp.mainMenu, "k", .command) == ["Find Command…"], "Command-K is not only the palette's: \(owners(NSApp.mainMenu, "k", .command))")
        expect(owners(NSApp.mainMenu, "k", [.command, .shift]) == ["Link…"], "Shift-Command-K is not only the link's")
        // The key event as the system hands it to the app. In a window that is not truly in front (a test run) the menu bar
        // is what receives it, so the event goes to the menu bar's key handling, exactly as AppKit does for a real press.
        @MainActor func press(_ character: String, _ flags: NSEvent.ModifierFlags) -> Bool {
          let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.window!.windowNumber, context: nil, characters: character, charactersIgnoringModifiers: character.lowercased(), isARepeat: false, keyCode: 40)!
          return NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false
        }
        // The menu bar takes the key event. A test run is not truly in front, so AppKit does not then carry out the item's
        // action for a posted event; that step is the item's own action, run here as the menu would run it.
        expect(press("k", .command), "the menu bar did not take Command-K")
        let opened = window.commandSearch.openings
        if let item = NSApp.mainMenu?.items.compactMap({ $0.submenu?.items.first { $0.title == "Find Command…" } }).first {
          _ = NSApp.sendAction(item.action!, to: item.target, from: item)
        }
        await until("the palette's menu item opens it") { window.commandSearch.openings == opened + 1 }
        expect(!(await js("(() => { const f = document.querySelector('#linkform'); return !!f && f.offsetParent !== null; })()") as? Bool ?? false), "Command-K also opened the link form")
        window.commandSearch.resignKey()
        model.run("commands")
        await until("the palette opens") { window.commandSearch.isVisible }
        await pause(300)
        await shot("palette-1-commands")
        await type("Concrete")
        await pause(500)
        await shot("palette-2-commands-and-notes")
        if let notes = window.library?.notes {
          await key("\r", 36)
          await until("the note is opened from the palette") { notes.openID != nil && notes.openID == notes.notes.first(where: { $0.meta.title == "Concrete" })?.meta.id }
        }
        if window.library != nil { expect(!window.commandSearch.isVisible, "the palette stayed open after a choice") }
        window.commandSearch.resignKey()
        window.editor.focus()
        await pause(200)
        // Its commands are the menu bar's own items that can be used now, never a list kept apart.
        let offered = MenuBuilder.paletteCommands(NSApp.mainMenu)
        let names = offered.filter(\.command.isEnabled).map(\.command.title)
        for wanted in ["Settings…", "New Note", "Light Appearance", "Dark Appearance", "System Appearance", "Hide Interface", "Emphasize Paragraph", "Typewriter Scrolling", "Enter Focus Mode", "Edit Markdown Source"] {
          if wanted == "Edit Markdown Source", !names.contains(wanted) { expect(names.contains { $0.localizedCaseInsensitiveContains("source") }, "no command for Markdown source: \(names)"); continue }
          expect(names.contains(wanted), "the palette cannot offer \(wanted)")
        }
        if window.library != nil {
          for wanted in ["Pin Note", "Delete Note", "Show in Finder", "Go to Note List", "Search Notes", "Show Recently Deleted"] where !wanted.hasPrefix("Pin") || window.canPinTarget {
            expect(names.contains(wanted), "the palette cannot offer \(wanted) with a note open")
          }
        }
        // Escape closes it and the keyboard returns to the note.
        await load("")
        await key("\r", 36)
        await type("words words")
        model.run("commands")
        await until("the palette opens again") { window.commandSearch.isVisible }
        await key("\u{1b}", 53)
        await until("Escape closes the palette") { !window.commandSearch.isVisible }
        await until("the keyboard returns to the note") { window.editor.hasFocus }
        expect(await js("document.activeElement?.closest('.cm-editor') !== null") as? Bool == true, "the page lost its own focus after the palette closed")
        // (A test run is not truly in front, so what Escape does in the page after the palette is not checked here; see the hand-over note.)
      }),
    ]
  }
#endif
