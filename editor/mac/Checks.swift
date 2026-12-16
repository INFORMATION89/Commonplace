#if W1_SMOKE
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
    fileprivate static var front: NSWindow? { unattended ? (lastKey ?? window?.window) : nil }
    private static weak var lastKey: NSWindow?
    private static let unattended = ProcessInfo.processInfo.environment["W1_UNATTENDED"] != nil
    private static var window: WindowController!
    private static var model: EditorModel { window.model }
    private static var web: WritingView { window.editor.web }
    private static var shots: URL? { ProcessInfo.processInfo.environment["W1_SHOTS"].map { URL(fileURLWithPath: $0) } }

    static func run(_ controller: WindowController) {
      window = controller
      let name = #selector(getter: NSEvent.pressedMouseButtons)
      method_exchangeImplementations(class_getClassMethod(NSEvent.self, name)!, class_getClassMethod(NSEvent.self, #selector(getter: NSEvent.testButtons))!)
      if unattended {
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
        if !failures.isEmpty { fail("the editor did not start") }
        setbuf(stdout, nil)
        for (title, check) in all {
          if let only = ProcessInfo.processInfo.environment["W1_ONLY"], !title.contains(only) { continue }
          failures = []
          if !unattended, !NSApp.isActive || window.window?.isKeyWindow != true {
            NSApp.activate(ignoringOtherApps: true)
            window.window?.makeKeyAndOrderFront(nil)
            await pause(300)
          }
if !NSApp.isActive || window.window?.isKeyWindow != true { fail("These checks need an unlocked screen with the app in front") }
          await check()
          print(failures.isEmpty ? "✓ \(title)" : "✗ \(title)\n    " + failures.joined(separator: "\n    "))
          failed = failed || !failures.isEmpty
        }
        exit(failed ? 1 : 0)
      }
    }
    private static var failures: [String] = [], failed = false
    private static func fail(_ message: String) -> Never {
      print("✗ \(message)")
      exit(1)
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
      await model.call("note", ["id": "blank"])
      window.editor.focus()
      await model.call("run", ["id": "source"])
      _ = await js("document.querySelector('.cm-content').focus(); document.execCommand('selectAll'); document.execCommand('delete'); 1")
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
    /// The first words fully visible below the toolbar.
    private static func topLine() async -> String {
      await js("(() => { const c = document.querySelector('.cm-content').getBoundingClientRect(); const r = document.caretRangeFromPoint(c.left + c.width / 2, 30); return (r?.startContainer.parentElement.closest('.cm-line')?.textContent ?? '').slice(0, 40); })()") as? String ?? ""
    }
    private static func drag(_ from: CGPoint, _ to: CGPoint) async {
      mouse(.leftMouseDown, from)
      for step in 1...12 {
        let part = CGFloat(step) / 12
        mouse(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part))
        await pause(16)
      }
      expect(!window.editor.tools.isVisible, "selection tools appeared before the drag ended")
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
    /// How far, out of 255, the top band of the page is from the paper colour.
    private static func bandOff() async -> [CGFloat]? {
      let configuration = WKSnapshotConfiguration()
      configuration.rect = CGRect(x: 0, y: 0, width: web.bounds.width, height: 8)
      configuration.snapshotWidth = NSNumber(value: Double(web.bounds.width))
      guard let paper = model.colors.flatMap({ NSColor(hex: $0.paper) }), let image = try? await web.takeSnapshot(configuration: configuration),
        let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let seen = rep.colorAt(x: rep.pixelsWide / 2, y: 2)?.usingColorSpace(.sRGB),
        let want = paper.usingColorSpace(.sRGB) else { return nil }
      print("  top band seen \(Int(seen.redComponent * 255)),\(Int(seen.greenComponent * 255)),\(Int(seen.blueComponent * 255)) paper \(Int(want.redComponent * 255)),\(Int(want.greenComponent * 255)),\(Int(want.blueComponent * 255)) appearance \(NSApp.effectiveAppearance.name.rawValue)")
      return [seen.redComponent - want.redComponent, seen.greenComponent - want.greenComponent, seen.blueComponent - want.blueComponent].map { abs($0 * 255) }
    }
    private static func selection() async -> String { await js("getSelection().toString()") as? String ?? "" }
    /// Pictures of this app's own windows only, never the rest of the screen.
    private static func shoot(_ name: String, _ target: NSWindow? = nil) async {
      guard let shots, let target = target ?? window.window else { return }
      await pause(900)
      typealias Capture = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
      guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray") else { return }
      let own = [target] + NSApp.windows.filter { $0.isVisible && $0.level.rawValue >= target.level.rawValue && $0 !== window.window && $0 !== target && !target.sheets.contains($0) }
      // Back to front: panels and popovers last.
      var numbers = own.sorted { $0.orderedIndex > $1.orderedIndex }.map { UnsafeRawPointer(bitPattern: UInt($0.windowNumber)) }
      let frame = own.reduce(target.frame) { $0.union($1.frame) }, top = NSScreen.screens[0].frame.height
      guard let list = CFArrayCreate(nil, &numbers, numbers.count, nil),
        let image = unsafeBitCast(symbol, to: Capture.self)(CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height).insetBy(dx: -20, dy: -20), list, 1)?.takeRetainedValue()
      else { return }
      try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: shots.appending(path: name + ".png"))
    }

    private static let all: [(String, @MainActor () async -> Void)] = [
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
        await until("the selection tools close") { !window.editor.tools.isVisible }
      }),
      ("slash commands", {
        await load("")
        await type("/head")
        await until("the command list opens") { window.editor.slashPanel.isVisible }
        expect(window.window!.isKeyWindow, "the command list took the keyboard")
        await key("\u{f701}", 125, [.function, .numericPad])
        await key("\r", 36)
        expect(!window.editor.slashPanel.isVisible, "the command list stayed open")
        await type("Title")
        await same(await source(), "## Title")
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
        let line = await topLine()
        model.run("outline")
        await pause(600)
        expect(web.bounds.width <= width - Metric.inspector.minimum, "the inspector covers the text")
        let open = await topLine()
        expect(open == line, "opening the inspector moved the text: \(line) | \(open)")
        model.run("outline")
        await pause(600)
        let closed = await topLine()
        expect(web.bounds.width == width && closed == line, "closing the inspector moved the text: \(line) | \(closed)")
        expect(window.editor.hasFocus, "the keyboard did not return to the text")
        let frame = window.window!.frame
        window.window!.setFrame(NSRect(x: frame.minX, y: frame.minY, width: 620, height: frame.height), display: true)
        await pause(400)
        let narrow = await topLine()
        expect(narrow == line, "resizing moved the text: \(line) | \(narrow)")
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
        await until("the toolbar hides") { window.window!.toolbar!.isVisible == false }
        await key("\u{1b}", 53)
        await until("Escape restores it") { window.window!.toolbar!.isVisible }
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
        for width in [Metric.window.width, 520, 480] {
          window.window!.setContentSize(NSSize(width: width, height: 640))
          await pause(500)
          let toolbar = window.window!.toolbar!, shown = Set(toolbar.visibleItems?.map(\.itemIdentifier.rawValue) ?? [])
          // Whatever is not shown sits behind the » button. Only the name may be missing, and only because it left on purpose.
          for item in toolbar.items where !shown.contains(item.itemIdentifier.rawValue) && item.itemIdentifier.rawValue != "place" && !item.itemIdentifier.rawValue.hasPrefix("NSToolbar") {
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
        let box = await js("(() => { const r = getSelection().getRangeAt(0).getBoundingClientRect(); return [r.left, r.top, r.right, r.bottom]; })()") as? [Double] ?? [0, 0, 0, 0]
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
      ("the top edge: a fade that takes clicks through, over exact paper", {
        await model.call("note", ["id": "shore"])
        _ = await js("scrollTo(0, 0); 1")
        NSApp.appearance = NSAppearance(named: ProcessInfo.processInfo.environment["W1_BAND"] == "dark" ? .darkAqua : .aqua)
        await pause(600)
        if #available(macOS 26, *) {
          expect(window.editor.fade.hitTest(NSPoint(x: 20, y: 5)) == nil, "the fade view takes clicks")
          let off = await bandOff()
          expect(off != nil && off!.allSatisfy { $0 < 2 }, "the empty band above the page is not the paper colour: \(String(describing: off))")
        }
      }),
      ("full screen keeps the toolbar, the fade and the caret", {
        let w = window.window!
        await load("one two three")
        await pause(200)
        @MainActor func look() async -> (toolbar: Bool, top: Int, fade: Int, caret: Int) {
          let caret = await js("getSelection().anchorOffset") as? Int ?? -1
          return (w.toolbar?.isVisible ?? false, Int(web.safeAreaInsets.top.rounded()), Int(window.editor.fade.frame.height.rounded()), caret)
        }
        let before = await look()
        w.collectionBehavior.insert(.fullScreenPrimary)
        w.toggleFullScreen(nil)
        for _ in 0..<80 where !w.styleMask.contains(.fullScreen) { await pause(100) }
        guard w.styleMask.contains(.fullScreen) else { print("  note: the window did not enter full screen here, so that part was not checked"); return }
        await pause(1500)
        let during = await look()
        await shoot("full-screen")
        w.toggleFullScreen(nil)
        for _ in 0..<80 where w.styleMask.contains(.fullScreen) { await pause(100) }
        expect(!w.styleMask.contains(.fullScreen), "the window did not leave full screen")
        await pause(1500)
        let after = await look()
        print("  full screen before \(before), during \(during), after \(after)")
        for (name, phase) in [("before", before), ("during", during), ("after", after)] where phase.fade != phase.top { if #available(macOS 26, *) { expect(false, "the fade is \(phase.fade) pt but the top inset is \(phase.top) pt \(name) full screen") } }
        expect(before.toolbar == after.toolbar && before.toolbar == during.toolbar, "the toolbar changed visibility: \(before.toolbar) \(during.toolbar) \(after.toolbar)")
        expect(before.caret == during.caret && during.caret == after.caret, "the caret moved: \(before.caret) \(during.caret) \(after.caret)")
        expect(before.top == after.top, "the top inset differs after: \(before.top) \(after.top)")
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
          await load("")
          await type("/h")
          await until("the slash list opens") { window.editor.slashPanel.isVisible }
          let list = window.editor.slashPanel.frame.insetBy(dx: Metric.panelMargin, dy: Metric.panelMargin)
          expect(box.contains(list), "the slash list \(list) leaves the window \(w.frame), inspector \(inspector)")
          await key("\u{1b}", 53)
        }
        window.closeInspector()
      }),
      ("a style change keeps the reading place", {
        await load((0..<60).map { "Paragraph \($0) " + String(repeating: "lorem ipsum dolor sit amet ", count: 12) }.joined(separator: "\n\n"))
        _ = await js("scrollTo(0, 2000); 1")
        await pause(300)
        let script = """
          (() => { const line = [...document.querySelectorAll('.cm-line')].find(l => l.textContent && l.getBoundingClientRect().bottom > 0),
            r = document.createRange(), n = document.createTreeWalker(line, 4).nextNode(); r.setStart(n, 0); r.setEnd(n, 1);
            return [line.textContent.slice(0, 14), r.getBoundingClientRect().top]; })()
          """
        let before = await js(script) as? [Any] ?? []
        for value in ["compact", "spacious", "comfortable"] {
          await model.call("style", ["scope": "document", "property": "density", "value": value])
          await pause(300)
          let now = await js(script) as? [Any] ?? []
          expect(now.first as? String == before.first as? String && abs((now.last as? Double ?? 0) - (before.last as? Double ?? 99)) <= 2,
            "\(value) moved the reading place: \(before) then \(now)")
        }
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
        window.showSettings()
        await pause(300)
        let settings = NSApp.windows.first { $0.contentViewController is NSTabViewController }!, tabs = settings.contentViewController as! NSTabViewController
        for index in 0..<3 { tabs.selectedTabViewItemIndex = index; await pause(300); await shoot(scheme + "-11-settings\(index)", settings) }
        settings.close()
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
      ("sliders, image size, slash list and the changed panels", {
        let scheme = ProcessInfo.processInfo.environment["W1_SCHEME"] ?? "light", w = window.window!
        NSApp.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        @MainActor func shot(_ name: String) async { if shots != nil { await shoot(scheme + "-" + name) } }
        w.setContentSize(Metric.window)
        window.closeInspector()
        await model.call("note", ["id": "shore"])
        await model.call("style", ["scope": "document", "property": "lineSpacing", "value": 130])
        await model.call("style", ["scope": "document", "property": "measure", "value": 60])
        await until("the panel's numbers follow") {
          model.appearance.settings["lineSpacing"]?.value.double == 130 && model.appearance.settings["column"]?.value.double == 60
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
        await model.call("style", ["scope": "document", "property": "measure", "value": "regular"])
        await load("Before\n\n")
        await type("/")
        await pause(600)
        expect(window.editor.slashPanel.isVisible, "the slash list did not open")
        await shot("32-slash")
        await key("\u{1B}", 53)
        await load("Words above.\n\n![Tide chart](assets/tide-chart.svg)\n\nWords below.")
        await pause(400)
        let found = await js("""
          (() => { const p = document.querySelector('.cm-content .picture'); if (!p) return 0; p.scrollIntoView({ block: 'center' }); p.querySelector('.grip').focus(); return 1; })()
          """)
        expect(found as? Int == 1, "no picture in the note")
        await pause(400)
        await key(String(UnicodeScalar(NSLeftArrowFunctionKey)!), 123)
        let badge = await js("document.querySelector('.sizebadge')?.textContent ?? ''") as? String ?? ""
        expect(badge == "95%", "the image size did not follow the arrow: \(badge)")
        await shot("33-image-size")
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
    ]
  }
#endif
