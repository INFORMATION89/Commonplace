#if SELF_TEST
  import AppKit
  import QuartzCore
  import WebKit

  /// The invented notes a run works on. Everything is made up and lives in a temporary folder.
  @MainActor enum MeasureLibrary {
    static func fill(_ store: NoteStore, folder: URL) throws {
      let calendar = Day.calendar(), now = Date()
      func day(_ offset: Int) -> String { Day(calendar.date(byAdding: .day, value: offset, to: now)!, calendar).written }
      func add(_ title: String, _ body: String, in binder: String = "", daysAgo: Int) throws {
        let made = try store.create(title: title, folder: binder)
        _ = try store.save(made.meta.id, text: made.text + body + "\n", baseHash: made.hash)
        try FileManager.default.setAttributes([.modificationDate: calendar.date(byAdding: .day, value: -daysAgo, to: now)!],
          ofItemAtPath: folder.appending(path: made.meta.path).path(percentEncoded: false))
      }
      try store.ensureFolder("Garden")
      // Long enough to scroll well past the toolbar.
      try add("Long walk", (1...60).map { "Step \($0) along the water, looking slowly." }.joined(separator: "\n\n"), daysAgo: 300)
      // Enough of each age for the note list to scroll past its date headings.
      let prose = "The path runs beside the water, and the light changes every few minutes. Nothing is lost by looking slowly."
      for number in 1...40 {
        try add(String(format: "Sample note %02d", number), [String](repeating: prose, count: 1 + number % 4).joined(separator: "\n\n"),
          in: number % 5 == 0 ? "Garden" : "", daysAgo: number <= 5 ? 0 : number <= 10 ? 1 : number <= 20 ? 4 : number <= 30 ? 20 : 200)
      }
      // Short first groups, so a heading changes early in a scroll.
      let groups: [(String, Int, (Int) -> String)] = [
        ("Overdue", 5, { "📅 \(day(-1 - $0 % 3))" }), ("Today", 5, { _ in "📅 \(day(0))" }),
        ("Upcoming", 12, { "📅 \(day(1 + $0))" }), ("Someday", 12, { _ in "#task" }),
      ]
      for (name, count, when) in groups {
        try add("\(name) jobs", (1...count).map { "- [ ] \(name) job \($0) \(when($0))" }.joined(separator: "\n"), daysAgo: 0)
      }
    }
  }

  /// Add a scenario by adding one entry here and its name to `measure.sh`.
  @MainActor enum MeasureScenarios {
    private static var controller: WindowController { Measure.controller }
    private static var notes: NotesModel { Measure.notes }

    static let all: [String: @MainActor () async -> Void] = [
      "switch-tasks": { await switching() },
      "switch-deleted": { await recentlyDeleted(0) },
      "switch-deleted-200": { await recentlyDeleted(200) },
      "switch-views": views,
      "switch-inspector": inspector,
      "switch-note": noteToNote,
      "sidebar": sidebar,
      "widths": widths,
      "scroll-notes": { await scrolling(tasks: false) },
      "scroll-tasks": { await scrolling(tasks: true) },
      "fades": fades,
      "task-click": timeClick,
      "task-menu": menuTarget,
      "task-delete": deleteTask,
      "hidden-keys": hiddenKeys,
      "task-draft": draft,
      "toolbar-line": MeasureToolbar.line,
      "toolbar-covered": MeasureToolbar.coveredTop,
      "toolbar-inspector": MeasureToolbar.inspector,
      "toolbar-fullscreen": MeasureToolbar.fullScreenLayout,
    ]

    // MARK: Places

    private static func showNotes() async {
      await notes.showScope(.all)
      await Measure.until("the note list shows") { !notes.showingTasks && !notes.showingDeleted }
    }
    private static func showTasks() async {
      await notes.showTasks()
      await Measure.until("Tasks shows") { notes.showingTasks && !notes.tasks.isEmpty }
    }
    private static func showDeleted() async {
      await notes.showDeleted()
      await Measure.until("Recently Deleted shows") { notes.showingDeleted }
    }
    private static var onNotes: Bool { !notes.showingTasks && !notes.showingDeleted }

    // MARK: Switch timing

    private static func switching() async {
      await Measure.series("Notes to Tasks", reset: showNotes, action: { Task { await notes.showTasks() } }, arrived: { notes.showingTasks })
      await Measure.series("Tasks to Notes", reset: showTasks, action: { Task { await notes.showScope(.all) } }, arrived: { onNotes })
      await showTasks()
      await Measure.pause(400)
      await Measure.shoot("tasks")
      await showNotes()
      await Measure.pause(400)
      await Measure.shoot("notes")
    }

    private static func recentlyDeleted(_ count: Int) async {
      do {
        for number in 0..<count {
          let made = try Measure.store.create(title: "Thrown away \(number)", folder: "")
          _ = try Measure.store.delete(made.meta.id)
        }
      } catch { return Measure.failures.append("the deleted notes could not be made") }
      await notes.refresh()
      await showTasks()
      await Measure.series("Tasks to Recently Deleted (\(count))", reset: showTasks, action: { Task { await notes.showDeleted() } }, arrived: { notes.showingDeleted })
      Measure.check(notes.deleted.count == count, "Recently Deleted lists \(count)")
      await Measure.series("Recently Deleted (\(count)) to Tasks", reset: showDeleted, action: { Task { await notes.showTasks() } }, arrived: { notes.showingTasks })
      await Measure.series("Notes to Recently Deleted (\(count))", reset: showNotes, action: { Task { await notes.showDeleted() } }, arrived: { notes.showingDeleted })
      // The two parts of the switch that are not the view, timed on their own. The app's own leave step is private,
      // so this is only its save.
      var saving: [Double] = [], listing: [Double] = []
      for _ in 0...Measure.repeats {
        await showTasks()
        var start = CACurrentMediaTime()
        _ = await notes.save()
        saving.append(CACurrentMediaTime() - start)
        start = CACurrentMediaTime()
        _ = try? Measure.store.listDeleted()
        listing.append(CACurrentMediaTime() - start)
      }
      let save = Measure.milliseconds(saving.sorted()[saving.count / 2]), list = Measure.milliseconds(listing.sorted()[listing.count / 2])
      var values: [String: Any] = ["save_note_ms": save, "list_deleted_ms": list]
      var line = "saving the open note \(save) ms, listDeleted \(list) ms"
      if let total = Measure.measures.first(where: { $0["name"] as? String == "Tasks to Recently Deleted (\(count))" })?["median_ms"] as? Double {
        let rest = max(0, ((total - save - list) * 10).rounded() / 10)
        values["view_and_commit_ms"] = rest
        line += ", the rest (view and commit) \(rest) ms of \(total) ms"
      }
      Measure.record("Recently Deleted split (\(count))", values, line)
      await showDeleted()
      await Measure.shoot("recently-deleted")
    }

    private static func views() async {
      await showTasks()
      for (from, to) in [(TaskView.all, TaskView.today), (.today, .upcoming), (.upcoming, .all)] {
        await Measure.series("\(from.rawValue) to \(to.rawValue)", reset: { notes.taskView = from }, action: { notes.taskView = to }, arrived: { notes.taskView == to })
        await Measure.pause(400)
        await Measure.shoot("tasks-\(to.rawValue.lowercased())")
      }
    }

    private static func inspector() async {
      let panes: [Pane] = [.info, .outline, .appearance, .find]
      await Measure.series("open the inspector", reset: { controller.closeInspector() }, action: { controller.show(.info) },
        arrived: { controller.inspectorVisible })
      for (index, from) in panes.enumerated() {
        let to = panes[(index + 1) % panes.count]
        await Measure.series("inspector \(from.label) to \(to.label)", reset: { controller.show(from) }, action: { controller.show(to) },
          arrived: { controller.model.pane == to })
      }
      await Measure.shoot("inspector")
    }

    private static func noteToNote() async {
      let ids = notes.notes.prefix(2).map(\.meta.id)
      guard ids.count == 2 else { return Measure.failures.append("there are not two notes") }
      await Measure.series("one note to another", reset: { await notes.openNote(ids[0]) }, action: { Task { await notes.openNote(ids[1]) } },
        arrived: { notes.openID == ids[1] })
      await Measure.pause(400)
      await Measure.shoot("second-note")
      // The note is drawn by the web page, in its own process: this is opening it, then until the page has made two frames.
      var painted: [Double] = []
      for _ in 0...Measure.repeats {
        await notes.openNote(ids[0])
        await Measure.pause(400)
        let start = CACurrentMediaTime()
        var end: Double?
        await notes.openNote(ids[1])
        Task {
          _ = try? await controller.editor.web.callAsyncJavaScript(
            "await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))", arguments: [:], in: nil, contentWorld: .page)
          end = CACurrentMediaTime()
        }
        for _ in 0..<200 where end == nil { await Measure.pause(10) }
        guard let end else { return Measure.skip("page painted: the covered page drew no frames") }
        painted.append(end - start)
      }
      let rest = painted.dropFirst().sorted()
      Measure.record("one note to another, open and page painted", ["first_visit_ms": Measure.milliseconds(painted[0]),
        "median_ms": Measure.milliseconds(rest[rest.count / 2]), "worst_ms": Measure.milliseconds(rest[rest.count - 1])],
        "first \(Measure.milliseconds(painted[0])) ms, median \(Measure.milliseconds(rest[rest.count / 2])) ms, worst \(Measure.milliseconds(rest[rest.count - 1])) ms")
    }

    // MARK: Columns

    private static func sidebarHidden(_ hidden: Bool) async {
      if controller.sidebar?.isCollapsed != hidden { controller.toggleSidebarColumn() }
      await Measure.pause(600)
    }

    private static func sidebar() async {
      guard controller.sidebar != nil else { return Measure.failures.append("there is no sidebar") }
      await Measure.series("hide the sidebar", reset: { await sidebarHidden(false) }, action: { controller.toggleSidebarColumn() },
        arrived: { controller.sidebar?.isCollapsed == true })
      await Measure.series("show the sidebar", reset: { await sidebarHidden(true) }, action: { controller.toggleSidebarColumn() },
        arrived: { controller.sidebar?.isCollapsed == false })
      await sidebarHidden(false)
      await Measure.film("hide-sidebar") { controller.toggleSidebarColumn() }
      Measure.check(controller.sidebar?.isCollapsed == true, "the sidebar hid")
      await Measure.film("show-sidebar") { controller.toggleSidebarColumn() }
      Measure.check(controller.sidebar?.isCollapsed == false, "the sidebar showed")
      await sidebarPlaces()
    }

    /// How wide a sidebar row's words are drawn, against how wide they are in the regular weight.
    /// Bold words come out a few percent wider.
    private static func spread(sidebarRow row: Int, _ words: String) -> Double? {
      func table(_ view: NSView) -> NSTableView? { (view as? NSTableView) ?? view.subviews.lazy.compactMap(table).first }
      guard let list = controller.sidebar.flatMap({ table($0.viewController.view) }), row < list.numberOfRows, let image = Measure.grab() else { return nil }
      let rect = list.convert(list.rect(ofRow: row), to: nil)
      let scale = CGFloat(image.width) / Measure.window.frame.width
      // Past the icon, which is the same weight whether the row is bold or not.
      let area = CGRect(x: (rect.minX + rect.width * 0.25) * scale, y: (Measure.window.frame.height - rect.maxY) * scale,
        width: rect.width * 0.7 * scale, height: rect.height * scale).integral
      guard let crop = image.cropping(to: area) else { return nil }
      var grey = [UInt8](repeating: 0, count: crop.width * crop.height)
      let drawn = grey.withUnsafeMutableBytes { buffer in
        CGContext(data: buffer.baseAddress, width: crop.width, height: crop.height, bitsPerComponent: 8, bytesPerRow: crop.width,
          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?
          .draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height)) != nil
      }
      // The words are what differs from the row behind them: darker in light, lighter in dark.
      guard drawn, let back = grey.first.map(Int.init), let most = grey.map({ abs(Int($0) - back) }).max(), most > 0 else { return nil }
      let lit = (0..<crop.width).filter { x in (0..<crop.height).contains { abs(Int(grey[$0 * crop.width + x]) - back) > most / 2 } }
      guard let first = lit.first, let last = lit.last else { return nil }
      let regular = words.size(withAttributes: [.font: NSFont.systemFont(ofSize: NSFont.systemFontSize)]).width
      return Double(last - first + 1) / Double(scale) / Double(regular)
    }

    /// Whether a list reaches the column's top, under the header bar, so the system draws header and first heading as one.
    private static func reachesTop(_ identifier: String) -> Bool? {
      func list(_ view: NSView) -> NSTableView? {
        if let table = view as? NSTableView, table.accessibilityIdentifier() == identifier { return table }
        return view.subviews.lazy.compactMap(list).first
      }
      guard let scroll = Measure.window.contentView.flatMap(list)?.enclosingScrollView else { return nil }
      return scroll.contentInsets.top > 0
    }

    /// A picture of each kind of place chosen, and the menu commands for the chosen binder.
    private static func sidebarPlaces() async {
      await showTasks()
      if #available(macOS 26, *) {
        if let reaches = reachesTop("taskList") {
          Measure.check(reaches, "the task list reaches under the header, as the note list does")
        } else {
          Measure.skip("the task list was not found")
        }
      }
      await Measure.shoot("chosen-tasks")
      // All Notes is chosen by the app and then left: it is lettered like the unchosen row under it.
      await showNotes()
      await Measure.pause(900)
      await showTasks()
      await Measure.pause(900)
      if let all = spread(sidebarRow: 1, "All Notes"), let loose = spread(sidebarRow: 2, "Loose Notes") {
        let wider = all / loose
        Measure.record("sidebar.lettering", ["allNotesAgainstLooseNotes": wider],
          "All Notes is drawn \(String(format: "%.3f", wider)) times as wide, for its words, as Loose Notes")
        Measure.check(wider < 1.022, "All Notes is not bold once another place is chosen")
      } else {
        Measure.skip("the sidebar rows could not be photographed")
      }
      await showDeleted()
      await Measure.shoot("chosen-deleted")
      await showNotes()
      guard let binder = notes.binders.first(where: { !notes.roles.isBook($0) }) else { return Measure.skip("folder menus: there is no binder") }
      await notes.showScope(.binder(binder))
      await Measure.shoot("chosen-binder")
      let file = NSApp.mainMenu?.items.compactMap(\.submenu).first { $0.title == "File" }
      for (id, request) in [(MenuBuilder.renameFolderID, { controller.library?.sidebar.renaming }), (MenuBuilder.moveFolderID, { controller.library?.sidebar.movingFolder })] {
        guard let item = file?.items.first(where: { $0.identifier == id }) as? ActionItem else { Measure.failures.append("the File menu lacks \(id.rawValue)"); continue }
        Measure.check(item.validateMenuItem(item) && item.title.contains("Section"), "\(id.rawValue) is offered for a section")
        _ = item.target?.perform(item.action)
        Measure.check(request()?.id == binder, "\(id.rawValue) asks about the chosen binder")
        controller.library?.sidebar.renaming = nil
        controller.library?.sidebar.movingFolder = nil
        await Measure.pause(600)
        await showNotes()
        Measure.check(!item.validateMenuItem(item), "\(id.rawValue) is greyed with no binder chosen")
        await notes.showScope(.binder(binder))
      }
      await showNotes()
    }

    private static func widths() async {
      for width in [Metric.noteList.minimum, Metric.noteList.ideal, Metric.noteList.maximum] {
        await Measure.setListWidth(width)
        let found = controller.noteList?.viewController.view.frame.width ?? 0
        Measure.check(abs(found - width) < 1.5, "the list is \(Int(width)) points wide (found \(Int(found)))")
        await showNotes()
        await Measure.shoot("notes-\(Int(width))")
        await showTasks()
        await Measure.shoot("tasks-\(Int(width))")
      }
    }

    // MARK: Scrolling

    private static func listScroll() -> NSScrollView? {
      let found: [NSScrollView] = Checks.views(NSScrollView.self, in: controller.noteList?.viewController.view)
      return found.filter { $0.documentView is NSTableView && !$0.isHiddenOrHasHiddenAncestor }.max { $0.frame.height < $1.frame.height }
    }

    /// A wheel movement handed straight to the list, so its own scrolling runs; nothing is posted to the system.
    private static func wheel(_ scroll: NSScrollView, _ points: Int) {
      if let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(-points), wheel2: 0, wheel3: 0),
        let made = NSEvent(cgEvent: event) { scroll.scrollWheel(with: made) }
    }

    private static func scrolling(tasks: Bool) async {
      if tasks { await showTasks(); notes.taskView = .all } else { await showNotes() }
      await Measure.pause(600)
      guard let scroll = listScroll() else { return Measure.failures.append("the list has no scroll view") }
      var frames: [(label: String, image: CGImage)] = []
      var offset: CGFloat { scroll.contentView.bounds.origin.y }
      let top = offset
      func take(_ what: String) {
        if let image = Measure.grab() { frames.append(("\(what) at \(Int(offset - top))", image)) }
      }
      func toTop() async {
        wheel(scroll, -100_000)
        await Measure.pause(700)
      }
      take("top")
      for step in 1...30 {
        wheel(scroll, 12)
        await Measure.pause(40)
        if step % 2 == 0 { take("slow") }
      }
      Measure.check(offset > top + 100, "the list scrolled")
      Measure.sheet("slow", frames)
      frames = []
      await toTop()
      take("top")
      for _ in 1...6 {
        wheel(scroll, 120)
        await Measure.pause(8)
        take("fast")
      }
      await Measure.pause(700)
      take("settled")
      Measure.sheet("fast", frames)
      frames = []
      await toTop()
      take("top")
      for _ in 1...3 {
        for _ in 1...5 {
          wheel(scroll, 12)
          await Measure.pause(30)
        }
        await Measure.pause(600)
        take("stopped")
      }
      for _ in 1...6 {
        for _ in 1...3 {
          wheel(scroll, -10)
          await Measure.pause(30)
        }
        take("back up")
      }
      await Measure.pause(700)
      take("settled")
      Measure.sheet("stop-and-back", frames)
    }

    // MARK: Fades

    private static func fades() async {
      if Motion.still { return Measure.skip("fades: Reduce Motion is on, so nothing fades") }
      await showNotes()
      await Measure.pause(500)
      await Measure.film("notes-to-tasks") { Task { await notes.showTasks() } }
      notes.taskView = .all
      await Measure.pause(500)
      await Measure.film("all-to-today") { notes.taskView = .today }
      await Measure.film("today-to-upcoming") { notes.taskView = .upcoming }
      await Measure.film("tasks-to-deleted") { Task { await notes.showDeleted() } }
      await Measure.film("deleted-to-tasks") { Task { await notes.showTasks() } }
      await Measure.film("tasks-to-notes") { Task { await notes.showScope(.all) } }
      await Measure.film("notes-to-binder") { Task { await notes.showScope(.binder("Garden")) } }
      controller.show(.info)
      await Measure.pause(700)
      await Measure.film("inspector-info-to-outline") { controller.show(.outline) }
    }

    // MARK: Actions

    /// A menu opened from a row's button acts on that row's task, after another task is chosen and the list reorders.
    private static func menuTarget() async {
      for (button, line) in [("first", "Today"), ("last", "Mark as Done")] {
        notes.openedTask = nil
        guard await clickTask(), let table = listScroll()?.documentView as? NSTableView, let asked = notes.openedTask,
          let row = table.rowView(atRow: clicked, makeIfNecessary: false)
        else { return Measure.failures.append("no task row to open a menu from") }
        let buttons = anchors(in: row).sorted { $0.convert(NSPoint.zero, to: nil).x < $1.convert(NSPoint.zero, to: nil).x }
        guard let anchor = button == "first" ? buttons.first : buttons.last else { return Measure.failures.append("the row has no menu button") }
        var menu: NSMenu?
        TaskMenu.opened = { menu = $0 }
        defer { TaskMenu.opened = nil }
        click(at: anchor.convert(NSPoint(x: anchor.bounds.midX, y: anchor.bounds.midY), to: nil))
        await Measure.until("the menu is built") { menu != nil }
        guard let menu, let index = menu.items.firstIndex(where: { $0.title.hasPrefix(line) }) else {
          return Measure.failures.append("the menu has no \(line)")
        }
        let before = files()
        notes.openedTask = notes.tasks.first { $0.id != asked.id }
        UserDefaults.standard.set(true, forKey: AppConfig.taskSortReversedKey)
        await Measure.pause(400)
        menu.performActionForItem(at: index)
        await Measure.pause(1500)
        UserDefaults.standard.set(false, forKey: AppConfig.taskSortReversedKey)
        let changed = files().flatMap { path, text in
          zip((before[path] ?? "").components(separatedBy: "\n"), text.components(separatedBy: "\n")).filter { $0 != $1 }
        }
        Measure.check(changed.count == 1 && changed[0].0.utf8.elementsEqual(asked.task.line.utf8),
          "\(line) from a row's menu changes that row's task only (\(changed.count) lines changed)")
      }
    }

    private static func anchors(in view: NSView) -> [TaskChipButton] {
      if let button = view as? TaskChipButton { return button.opensMenu && !button.isHidden ? [button] : [] }
      return view.subviews.flatMap(anchors)
    }

    /// Clicks a task, then times how long the next clicks take to choose a row.
    private static func timeClick() async {
      guard await clickTask(), let table = listScroll()?.documentView as? NSTableView else { return }
      var row = 1
      await Measure.series("Click a task", reset: { notes.openedTask = nil }, action: {
        row = row == 1 ? 2 : 1
        click(table, row: row)
      }, arrived: { notes.taskSelection != nil })
    }

    /// A click on a row's title, queued so the app's own event loop delivers it.
    private static func click(_ table: NSTableView, row: Int) {
      let rect = table.convert(table.rect(ofRow: row), to: nil)
      click(at: NSPoint(x: rect.minX + rect.width * 0.4, y: rect.midY + rect.height * 0.15))
    }

    private static func click(at point: NSPoint) {
      let window = Measure.window
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        NSApp.postEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber, context: nil, eventNumber: 3, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!, atStart: false)
      }
    }

    /// The table row that `clickTask` clicked last.
    private static var clicked = 0

    /// Clicks the first task row. True when the row was chosen.
    private static func clickTask() async -> Bool {
      await showTasks()
      notes.taskView = .all
      await Measure.pause(800)
      let window = Measure.window
      let open = notes.openID
      guard let table = listScroll()?.documentView as? NSTableView, table.numberOfRows > 2 else {
        Measure.failures.append("the task list has no rows")
        return false
      }
      // The window is not really in front, so AppKit would drop the click as the one
      // that brings it there. Let the view under the pointer take it.
      let first: @convention(block) (NSView, NSEvent?) -> Bool = { _, _ in true }
      let one = table.convert(table.rect(ofRow: 1), to: nil)
      let cell = window.contentView?.superview?.hitTest(NSPoint(x: one.midX, y: one.midY))
      var view = cell
      while let each = view {
        class_replaceMethod(type(of: each), #selector(NSView.acceptsFirstMouse(for:)), imp_implementationWithBlock(first), "B@:@")
        view = each.superview
      }
      // Row 0 is the first heading, after any room left above it.
      for row in 1..<min(table.numberOfRows, 5) where notes.taskSelection == nil {
        click(table, row: row)
        clicked = row
        await Measure.pause(500)
      }
      let chosen = notes.taskSelection != nil
      Measure.check(chosen, "a click on a task row highlights it")
      Measure.check(notes.showingTasks && notes.openID == open, "the click opened no note and stayed in Tasks")
      await Measure.shoot("task-clicked")
      return chosen
    }

    private static func files() -> [String: String] {
      let root = Measure.library!
      var found: [String: String] = [:]
      for name in FileManager.default.enumerator(atPath: root.path(percentEncoded: false))?.compactMap({ $0 as? String }) ?? [] where name.hasSuffix(".md") {
        found[name] = try? String(contentsOf: root.appending(path: name), encoding: .utf8)
      }
      return found
    }

    private static func press(_ characters: String, _ code: UInt16) {
      for type in [NSEvent.EventType.keyDown, .keyUp] {
        Measure.window.sendEvent(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: Measure.window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!)
      }
    }

    /// The note and task lists stay built while another page shows. Keys pressed there must not reach them.
    private static func hiddenKeys() async {
      let before = files()
      func pressAll(_ place: String) async {
        // Delete, Forward Delete, Space and Return: each changes a note or a task in the list that has it.
        for (characters, code) in [("\u{7F}", 51), ("\u{F728}", 117), (" ", 49), ("\r", 36), ("d", 2), ("r", 15)] as [(String, UInt16)] {
          press(characters, code)
          await Measure.pause(300)
        }
        // Edit > Delete, sent where the menu would send it.
        _ = Measure.window.firstResponder?.tryToPerform(#selector(NSText.delete(_:)), with: nil)
        await Measure.pause(500)
        Measure.check((Measure.window.childWindows ?? []).allSatisfy { !$0.isVisible }, "keys pressed \(place) open no date panel")
        let targets = controller.commandNoteIDs
        Measure.check(targets.isEmpty || targets == [notes.openID].compactMap { $0 }, "note commands \(place) name no note but the open one")
        Measure.check(files() == before, "keys pressed \(place) change no note file")
      }
      guard await clickTask() else { return }
      await showNotes()
      await Measure.pause(500)
      await pressAll("in Notes, after a task was chosen,")
      controller.focusListRow()
      await Measure.pause(300)
      Measure.check(controller.focusIsInList, "the note list had the keyboard")
      await showTasks()
      await Measure.pause(500)
      Measure.check((Measure.window.firstResponder as? NSView)?.isHiddenOrHasHiddenAncestor != true, "the hidden note list gave up the keyboard")
      await pressAll("in Tasks, after the note list had the keyboard,")
      await showDeleted()
      await Measure.pause(500)
      controller.focusListRow()
      await Measure.pause(300)
      await pressAll("in Recently Deleted, after Go to Note List,")

      // The arrows work in the list now showing.
      await showNotes()
      await Measure.pause(500)
      controller.focusListRow()
      await Measure.pause(300)
      let open = notes.openID
      press("\u{F701}", 125)
      await Measure.pause(600)
      Measure.check(notes.openID != open, "Down moves in the note list after coming back")
      // With nothing chosen, so that the click is made again.
      notes.openedTask = nil
      guard await clickTask() else { return }
      let chosen = notes.taskSelection
      press("\u{F701}", 125)
      await Measure.pause(400)
      Measure.check(notes.taskSelection != chosen, "Down moves in Tasks after coming back")
    }

    /// New Task from the note list, and leaving Tasks with a typed one, with its date panel open or closed.
    private static func draft() async {
      var typing: Bool {
        let field = (Measure.window.firstResponder as? NSText)?.delegate as? NSTextField
        return field?.placeholderString == "New task"
      }
      func lines(_ word: String) -> Int {
        files().values.flatMap { $0.components(separatedBy: "\n") }.filter { $0.contains(word) }.count
      }
      func begin(_ word: String, _ visit: String) async {
        await showNotes()
        controller.focusListRow()
        await Measure.pause(400)
        await notes.startTask()
        await Measure.pause(800)
        Measure.check(typing, "New Task from Notes, \(visit), gives the new row the keyboard")
        for letter in word { press(String(letter), 0) }
        await Measure.pause(300)
        Measure.check(notes.taskDraft?.text == word, "typing goes into it (\(visit)): \(notes.taskDraft?.text ?? "no row")")
      }
      let leaves: [(String, () async -> Void)] = [("Notes", showNotes), ("Recently Deleted", showDeleted)]
      var number = 0
      for panel in [false, true] {
        for (place, leave) in leaves {
          number += 1
          let word = "typed\(number)"
          await begin(word, number == 1 ? "first visit" : "visit \(number)")
          if panel {
            NotificationCenter.default.post(name: Measure.openDraftPanel, object: nil)
            await Measure.pause(800)
            Measure.check(!(Measure.window.childWindows ?? []).isEmpty, "the date panel is open")
          }
          await leave()
          await Measure.pause(1200)
          let with = panel ? "open" : "closed"
          Measure.check(lines(word) == 1, "leaving for \(place) with the panel \(with) adds the task once (\(lines(word)))")
          Measure.check(notes.taskDraft == nil, "no typed row is left behind")
          Measure.check((Measure.window.childWindows ?? []).allSatisfy { !$0.isVisible }, "no panel stays up")
          Measure.check((Measure.window.firstResponder as? NSView)?.isHiddenOrHasHiddenAncestor != true, "the keyboard is not in a hidden view")
          Measure.check(!typing, "the hidden new row gave up the keyboard")
        }
      }
      let before = files()
      await showNotes()
      await notes.startTask()
      await Measure.pause(800)
      await showNotes()
      await Measure.pause(1200)
      Measure.check(files() == before && notes.taskDraft == nil, "an empty new task adds nothing")
    }

    private static func deleteTask() async {
      guard await clickTask(), let item = notes.openedTask else { return }
      let before = files()
      var after = before
      var start = CACurrentMediaTime()
      func send(_ characters: String, _ code: UInt16) async {
        start = CACurrentMediaTime()
        press(characters, code)
        for _ in 0..<150 where after == before {
          await Measure.pause(20)
          after = files()
        }
      }
      // What a Mac keyboard's Delete key sends.
      await send("\u{7F}", 51)
      Measure.check(after != before, "the Delete key removes the chosen task")
      // Forward Delete, so that Delete and Undo are still checked when that fails.
      if after == before {
        await Measure.shoot("delete-did-nothing")
        await send("\u{F728}", 117)
      }
      let changed = before.keys.filter { before[$0] != after[$0] }
      Measure.check(changed.count == 1, "deleting changed one note file (changed \(changed.count))")
      guard changed.count == 1, let name = changed.first else { return }
      let took = Measure.milliseconds(CACurrentMediaTime() - start)
      Measure.record("delete key to the file written", ["ms": took], "\(took) ms")
      let old = before[name]!.components(separatedBy: "\n"), new = (after[name] ?? "").components(separatedBy: "\n")
      let line = old[min(item.task.number, old.count - 1)]
      Measure.check(old.count == new.count + 1 && old.filter { $0 != line } == new && line.contains("- [ ]"), "exactly the chosen task's line is gone")
      await Measure.shoot("deleted")
      await notes.undoLast()
      for _ in 0..<150 where files() != before { await Measure.pause(20) }
      Measure.check(files() == before, "Undo puts every note file back byte for byte")
      await Measure.shoot("undone")
    }
  }
#endif
