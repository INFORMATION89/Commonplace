import AppKit

/// A menu item that carries its own action, and can say when it is unavailable, checked or named differently.
@MainActor final class ActionItem: NSMenuItem, NSMenuItemValidation {
  private let run: @MainActor () -> Void
  /// Asked every time the menu is checked (and by the command palette): false greys the item out.
  var available: (@MainActor () -> Bool)?
  var checked: (@MainActor () -> Bool)?
  var retitle: (@MainActor () -> String)?
  /// Also works while the Quick Sticky window has the keyboard. The rest act on the main window, so they wait.
  var everywhere = false
  /// Acts on the notes the command target names (the list's selection or the open note), so the palette fixes them
  /// when it opens and checks them again before running.
  var usesTarget = false
  init(_ title: String, key: String = "", symbol: String? = nil, run: @escaping @MainActor () -> Void) {
    self.run = run
    super.init(title: title, action: #selector(choose), keyEquivalent: key)
    target = self
    if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: title) }
  }
  nonisolated required init(coder: NSCoder) { fatalError("Menus are built in code") }
  /// A command that cannot be used does nothing, whoever sends it.
  @objc private func choose() { if validateMenuItem(self) { run() } }
  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    if let retitle { let next = retitle(); if title != next { title = next } }
    if let checked { state = checked() ? .on : .off }
    if NSApp.keyWindow is QuickPanel, !everywhere { return false }
    return available?() ?? true
  }
}

/// A menu item for a shared command. Name, shortcut, availability and
/// check mark always come from the command catalogue.
@MainActor final class CommandItem: NSMenuItem, NSMenuItemValidation {
  let id: String
  private let main: EditorModel
  /// The editor with the keyboard: Quick Sticky's own while its window has it, so no command reaches the hidden note.
  private var model: EditorModel { (NSApp.keyWindow as? QuickPanel)?.model ?? main }
  private let live: Bool
  /// live: part of the menu bar, so its shortcut must work.
  init(_ id: String, _ model: EditorModel, live: Bool = false, title: String? = nil) {
    (self.id, main, self.live) = (id, model, live)
    super.init(title: title ?? main.command(id)?.label ?? id, action: #selector(choose), keyEquivalent: "")
    target = self
    image = Symbol.image(id, self.title)
    rebind()
  }
  nonisolated required init(coder: NSCoder) { fatalError("Menus are built in code") }
  func rebind() {
    guard let key = main.bindings[id]?.key.flatMap(KeyCombination.init) else {
      (keyEquivalent, keyEquivalentModifierMask) = ("", [])
      return
    }
    (keyEquivalent, keyEquivalentModifierMask) = (key.equivalent, key.modifiers)
  }
  @objc private func choose() {
    if live, let text = Self.fieldEditor, ["undo", "redo"].contains(id) {
      if id == "undo" { text.undoManager?.undo() } else { text.undoManager?.redo() }
    } else { model.run(id) }
  }
  /// Typing in a native field must not change the note behind it.
  private static var fieldEditor: NSTextView? { NSApp.keyWindow?.firstResponder as? NSTextView }
  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    let state = model.state(id)
    self.state = state.isMixed ? .mixed : state.isOn ? .on : .off
    if live, let text = Self.fieldEditor {
      if id == "undo" { return text.undoManager?.canUndo == true }
      if id == "redo" { return text.undoManager?.canRedo == true }
      if ["Format", "Paragraph", "Insert", "Table", "Edit"].contains(model.command(id)?.category) { return false }
    }
    return state.enabled
  }
}

@MainActor enum MenuBuilder {
  static func ids(_ model: EditorModel, _ category: String) -> [String] { model.commands.filter { $0.category == category }.map(\.id) }
  static func submenu(_ title: String, _ ids: [String], _ model: EditorModel, live: Bool = false) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.submenu = NSMenu(title: title)
    add(ids, to: item.submenu!, model, live: live)
    return item
  }
  static func tasksTitle(tagged: Bool) -> String { tagged ? "Remove from Tasks" : "Add to Tasks" }
  /// An empty identifier adds a separator.
  static func add(_ ids: [String], to menu: NSMenu, _ model: EditorModel, live: Bool = false) {
    for id in ids { menu.addItem(id.isEmpty ? .separator() : CommandItem(id, model, live: live)) }
  }
  /// The right-click menu inside a table: flat groups with separators, built from the page's own `table.*` commands. A
  /// group shows only the commands the page offers; a submenu holds the alignments and the moves.
  static func tableItems(_ model: EditorModel, line: String? = nil) -> [NSMenuItem] {
    let known = Set(model.commands.map(\.id))
    func commands(_ ids: [String]) -> [NSMenuItem] { ids.filter(known.contains).map { CommandItem($0, model) } }
    func group(_ title: String, _ ids: [String]) -> [NSMenuItem] {
      let inside = commands(ids)
      guard !inside.isEmpty else { return [] }
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.submenu = NSMenu(title: title)
      inside.forEach { item.submenu?.addItem($0) }
      return [item]
    }
    // With a whole row or column selected, deleting it comes first.
    let first = line.flatMap { AppConfig.tableLineDelete[$0] }
    var layout = AppConfig.tableMenu
    if let first { layout.insert(.commands([first]), at: 0) }
    let groups: [[NSMenuItem]] = layout.map { entry in
      switch entry {
      case .commands(let ids): commands(ids.filter { $0 != first || ids.count == 1 })
      case .submenu(let title, let ids): group(title, ids)
      }
    }
    return groups.filter { !$0.isEmpty }.enumerated().flatMap { ($0.offset == 0 ? [] : [NSMenuItem.separator()]) + $0.element }
  }
  static let renameFolderID = NSUserInterfaceItemIdentifier("folder.rename")
  static let moveFolderID = NSUserInterfaceItemIdentifier("folder.move")
  static let renameNoteID = NSUserInterfaceItemIdentifier("note.rename")
  static let deleteNoteID = NSUserInterfaceItemIdentifier("note.delete")
  static let pinNoteID = NSUserInterfaceItemIdentifier("note.pin")
  static let finderNoteID = NSUserInterfaceItemIdentifier("note.finder")
  static let goToListID = NSUserInterfaceItemIdentifier("note.goToList")
  /// What can be done to the note list and the open note.
  static func noteActions(_ window: WindowController, target: (@MainActor () -> [String])? = nil) -> [NSMenuItem] {
    guard window.library != nil else { return [] }
    let target = target ?? { window.commandNoteIDs }
    let open: @MainActor () -> Bool = {
      guard let id = window.library?.notes.openID else { return false }
      return target() == [id]
    }
    let delete = ActionItem("Delete Note", key: "\u{8}", symbol: "trash") { window.deleteNote(target()) }
    delete.usesTarget = true
    delete.identifier = Self.deleteNoteID
    delete.keyEquivalentModifierMask = [.command, .option]
    delete.available = { !target().isEmpty }
    let rename = ActionItem("Rename Note", key: "r", symbol: "pencil") { window.renameNote(target()) }
    rename.usesTarget = true
    rename.keyEquivalentModifierMask = [.command, .shift]
    rename.identifier = Self.renameNoteID
    rename.available = open
    // As in Apple Notes: Shift-Command-P. A note that has never been edited has no id to pin by yet.
    let pin = ActionItem("Pin Note", key: "p", symbol: "pin") { window.togglePin(target()) }
    pin.usesTarget = true
    pin.keyEquivalentModifierMask = [.command, .shift]
    pin.identifier = Self.pinNoteID
    pin.retitle = { window.pinTitle(target()) }
    pin.available = { window.canPin(target()) }
    let finder = ActionItem("Show in Finder", symbol: "folder") { window.showOpenNoteInFinder() }
    finder.identifier = Self.finderNoteID
    finder.usesTarget = true
    finder.available = { open() && window.library?.notes.openPath != nil && window.library?.folder != nil }
    let binder = ActionItem("Show in Section", symbol: "folder") {
      guard let notes = window.library?.notes, let path = notes.openPath else { return }
      let folders = NoteFolders(path: path)
      guard !folders.isEmpty else { return }
      Task { await notes.jumpToContainer(folders.names.joined(separator: "/")) }
    }
    binder.retitle = {
      guard let notes = window.library?.notes, let folders = notes.openFolders else { return "Show in Section" }
      return notes.roles.isBook(folders.names.joined(separator: "/")) ? "Show in Notebook" : "Show in Section"
    }
    binder.available = { open() && window.library?.notes.openFolders?.isEmpty == false }
    binder.usesTarget = true
    let info = ActionItem("Note Info", symbol: "info.circle") { window.show(.info) }
    info.available = open
    info.usesTarget = true
    let search = ActionItem("Search Notes", key: "f", symbol: "magnifyingglass") { window.focusSearch() }
    search.keyEquivalentModifierMask = [.command, .option]
    // The field says what it searches: the tasks while Tasks shows, the notes everywhere else (Recently Deleted included).
    search.retitle = { window.library?.notes.showingTasks == true ? "Search Tasks" : "Search Notes" }
    let deleted = ActionItem("Show Recently Deleted", key: "d", symbol: "trash.circle") { window.toggleDeleted() }
    deleted.keyEquivalentModifierMask = [.command, .shift]
    deleted.retitle = { window.library?.notes.showingDeleted == true ? "Hide Recently Deleted" : "Show Recently Deleted" }
    // As in Apple Notes: Command-Return moves the keyboard from the note to its row in the list.
    let toList = ActionItem("Go to Note List", key: "\r", symbol: "list.bullet") { window.focusListRow() }
    toList.keyEquivalentModifierMask = [.command]
    toList.identifier = Self.goToListID
    let move = ActionItem("Move To…", key: "m", symbol: "tray.and.arrow.up") { window.moveNote(target()) }
    // Not Shift-Command-M: that is Inline Code in the editor.
    move.keyEquivalentModifierMask = [.command, .option]
    move.available = { target().count == 1 }
    move.usesTarget = true
    let book = ActionItem("New Notebook…", key: "b", symbol: "book.pages") { window.newBook() }
    book.keyEquivalentModifierMask = [.command, .shift]
    book.available = { window.library != nil }
    let newBinder = ActionItem("New Section…", symbol: "folder.badge.plus") { window.newBinder() }
    newBinder.available = { window.library != nil }
    // The binder or book row chosen in the note list, else the one the sidebar shows.
    let folder: @MainActor () -> String? = { window.selectedContainer?.path ?? window.library?.notes.chosenFolder }
    func folderCommand(_ verb: String, _ ending: String, symbol: String, _ run: @escaping @MainActor (SidebarState, SidebarState.InfoRequest) -> Void) -> ActionItem {
      let kind: @MainActor () -> String = {
        guard let path = folder(), let notes = window.library?.notes else { return "Section" }
        return notes.roles.isBook(path) ? "Notebook" : "Section"
      }
      let item = ActionItem("\(verb) Section\(ending)", symbol: symbol) {
        if let path = folder(), let state = window.library?.sidebar { run(state, SidebarState.InfoRequest(id: path)) }
      }
      item.retitle = { "\(verb) \(kind())\(ending)" }
      item.available = { folder() != nil }
      return item
    }
    let renameFolder = folderCommand("Rename", "…", symbol: "pencil") { $0.renaming = $1 }
    renameFolder.identifier = Self.renameFolderID
    let moveFolder = folderCommand("Move", " To…", symbol: "tray.and.arrow.up") { $0.movingFolder = $1 }
    moveFolder.identifier = Self.moveFolderID
    let deleteFolder = folderCommand("Delete", "…", symbol: "trash") { state, request in
      state.deletingFolder = window.library?.notes.folderDeletion(request.id)
    }
    // One rule for the three things the Add menu makes: there has to be a library to put them in.
    let hasLibrary: @MainActor () -> Bool = { window.library != nil }
    let note = ActionItem("New Note", key: "n", symbol: "square.and.pencil") { window.newNote() }
    note.available = hasLibrary
    let sticky = ActionItem("New Sticky", symbol: "note") { window.newSticky() }
    sticky.available = hasLibrary
    let newTask = ActionItem("New Task", key: "n", symbol: "checklist") { if let notes = window.library?.notes { Task { await notes.startTask() } } }
    newTask.keyEquivalentModifierMask = [.command, .option]
    newTask.available = hasLibrary
    // Two ways out of a folder move that could not be finished or decided: forgetting its record changes nothing else,
    // finishing it writes the labels of the new place.
    let forget = ActionItem("Forget Unfinished Folder Move", symbol: "arrow.uturn.backward.circle") {
      Task { await window.library?.notes.forgetUnfinishedMove() }
    }
    forget.available = { window.library?.notes.hasUnfinishedMove == true }
    let finishMove = ActionItem("Finish Unfinished Folder Move", symbol: "checkmark.circle") {
      guard let notes = window.library?.notes else { return }
      Task { @MainActor in
        // The old folder is still there: its labels would replace those of the new one, so the person is asked first.
        if let move = notes.unfinishedMoveWithBothFolders() {
          let alert = NSAlert()
          alert.messageText = "Move the labels of “\(move.from)” to “\(move.to)”?"
          alert.informativeText = "Both folders exist. The color, order and notebook details of “\(move.from)” move to “\(move.to)” and replace the ones it has now. No note is changed."
          alert.addButton(withTitle: "Move Labels")
          alert.addButton(withTitle: "Cancel")
          guard alert.runModal() == .alertFirstButtonReturn else { return }
          await notes.finishUnfinishedMove(replacingLabelsAtOldPlace: true)
        } else {
          await notes.finishUnfinishedMove()
        }
      }
    }
    finishMove.available = { window.library?.notes.hasUnfinishedMove == true }
    let quick = ActionItem("Quick Sticky", symbol: "note.text.badge.plus") { window.quickSticky?.invoke() }
    quick.available = { window.quickSticky != nil }
    quick.everywhere = true
    let unfinished = NSMenuItem(title: "Unfinished Quick Stickies", action: nil, keyEquivalent: "")
    unfinished.submenu = NSMenu(title: unfinished.title)
    unfinished.submenu?.delegate = window.unfinishedQuickStickies
    // Set Due Date and Set Reminder act on the task line holding the caret.
    var dates: [NSMenuItem] = []
    let caret = { () -> NoteTask? in
      // The caret is the open note's, so these commands are for the open note and its target alone.
      guard open(), let notes = window.library?.notes, let at = window.editor.model.taskLine,
        let task = notes.openTaskLine(session: at.session, line: at.line, text: at.text), task.task.canSchedule, !task.task.done
      else { return nil }
      return task
    }
    for (title, symbol, focus) in [("Set Due Date…", "calendar", ScheduleSheet.Focus.due), ("Set Reminder…", "bell", .reminder)] {
      let item = ActionItem(title, symbol: symbol) {
        if let task = caret(), let notes = window.library?.notes { ScheduleSheet.present(task, notes: notes, focus: focus) }
      }
      item.usesTarget = true
      item.available = { caret() != nil }
      dates.append(item)
    }
    // The line holding the caret, tagged for Tasks or not: the page says which, and whether either can be done.
    let tag = ActionItem(tasksTitle(tagged: false), symbol: Symbol.names["tasksTag"]) { window.editor.model.run("tasksTag") }
    tag.retitle = { tasksTitle(tagged: window.editor.model.state("tasksTag").isOn) }
    tag.available = { open() && window.editor.model.state("tasksTag").enabled }
    dates.append(tag)
    return [note, newTask, sticky, quick, unfinished, finishMove, forget, newBinder, book, renameFolder, moveFolder, deleteFolder, rename, pin, delete, move, binder, info, finder] + dates + [.separator(), search, deleted, toList]
  }

  /// Focus Mode as three separate switches (and one that turns the remembered set on or off together).
  static func focusItems(_ window: WindowController) -> [NSMenuItem] {
    let mode = ActionItem("Enter Focus Mode", key: "f", symbol: "scope") { window.toggleFocusMode() }
    mode.keyEquivalentModifierMask = [.command, .shift]
    mode.retitle = { window.focusModeOn ? "Leave Focus Mode" : "Enter Focus Mode" }
    func part(_ title: String, _ symbol: String, _ part: WindowController.FocusPart) -> ActionItem {
      let item = ActionItem(title, symbol: symbol) { window.toggleFocus(part) }
      item.checked = { window.focusPartOn(part) }
      return item
    }
    return [mode, .separator(), part("Hide Interface", "rectangle.center.inset.filled", .hideChrome),
      part("Emphasize Paragraph", "text.aligncenter", .paragraph), part("Typewriter Scrolling", "arrow.up.and.down.text.horizontal", .typewriter)]
  }

  /// Light, Dark or System, remembered.
  static func appearanceModeItems() -> [NSMenuItem] {
    WindowController.appearanceChoices.map { choice in
      let item = ActionItem(choice.title + " Appearance", symbol: choice.symbol) { WindowController.setAppearanceMode(choice.mode) }
      item.checked = { WindowController.appearanceMode == choice.mode }
      return item
    }
  }

  /// The commands the palette offers: the menu bar's own items that can be used right now (never a list kept apart), with
  /// the item that runs each. Collected before the palette takes the keyboard, so the checks see the window the person was in.
  static func paletteCommands(_ bar: NSMenu?) -> [(command: PaletteCommand, item: NSMenuItem)] {
    var found: [(PaletteCommand, NSMenuItem)] = []
    func walk(_ menu: NSMenu, _ path: [String]) {
      menu.update()
      for item in menu.items where !item.isSeparatorItem && !item.isHidden {
        if let submenu = item.submenu { walk(submenu, path + [item.title]); continue }
        guard let action = item.action else { continue }
        let ours = item is ActionItem || ((item as? CommandItem).map { $0.id != "commands" } ?? false)
        guard ours || AppConfig.paletteSystemActions.contains(NSStringFromSelector(action)) else { continue }
        let name = path.joined(separator: " › ")
        found.append((PaletteCommand(id: name + "/" + item.title, title: item.title, menu: name, shortcut: shortcutText(item),
          symbol: nil, isEnabled: item.isEnabled), item))
      }
    }
    for top in bar?.items ?? [] { if let menu = top.submenu { walk(menu, [top.title]) } }
    return found
  }
  /// The shortcut of the first menu item with one of these titles (for tooltips that name it).
  static func shortcut(titled titles: [String], in bar: NSMenu?) -> String {
    func find(_ menu: NSMenu) -> NSMenuItem? {
      for item in menu.items {
        if titles.contains(item.title) { return item }
        if let submenu = item.submenu, let found = find(submenu) { return found }
      }
      return nil
    }
    return bar.flatMap(find).map(shortcutText) ?? ""
  }
  /// A shortcut as the menu shows it: ⌃⌥⇧⌘ then the key.
  static func shortcutText(_ item: NSMenuItem) -> String {
    guard !item.keyEquivalent.isEmpty else { return "" }
    let flags = item.keyEquivalentModifierMask
    let marks = [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")].filter { flags.contains($0.0) }.map(\.1).joined()
    let names: [String: String] = ["\r": "↩", "\u{8}": "⌫", "\u{7f}": "⌦", "\t": "⇥", "\u{1b}": "⎋", " ": "Space"]
    return marks + (names[item.keyEquivalent] ?? item.keyEquivalent.uppercased())
  }

  static func bar(_ model: EditorModel, _ window: WindowController) -> NSMenu {
    let bar = NSMenu()
    func menu(_ title: String, _ build: (NSMenu) -> Void) {
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.submenu = NSMenu(title: title)
      build(item.submenu!)
      bar.addItem(item)
    }
    func system(_ menu: NSMenu, _ title: String, _ selector: String, _ key: String = "", _ flags: NSEvent.ModifierFlags = .command, symbol: String? = nil) {
      let item = NSMenuItem(title: title, action: Selector((selector)), keyEquivalent: key)
      item.keyEquivalentModifierMask = key.isEmpty ? [] : flags
      if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title) }
      menu.addItem(item)
    }
    func nested(_ parent: NSMenu, _ title: String, _ build: (NSMenu) -> Void) {
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.submenu = NSMenu(title: title)
      build(item.submenu!)
      parent.addItem(item)
    }
    func shared(_ menu: NSMenu, _ ids: [String]) { add(ids, to: menu, model, live: true) }

    menu(AppConfig.appName) {
      let about = ActionItem("About \(AppConfig.appName)") {
        NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(string: AppConfig.aboutNote, attributes: [
          .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.labelColor,
        ])])
      }
      about.everywhere = true
      $0.addItem(about)
      $0.addItem(.separator())
      let settings = ActionItem("Settings…", key: ",", symbol: "gearshape") { window.showSettings() }
      settings.everywhere = true
      $0.addItem(settings)
      $0.addItem(.separator())
      let services = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
      services.submenu = NSMenu(title: "Services")
      NSApp.servicesMenu = services.submenu
      $0.addItem(services)
      $0.addItem(.separator())
      system($0, "Hide \(AppConfig.appName)", "hide:", "h")
      system($0, "Hide Others", "hideOtherApplications:", "h", [.command, .option])
      system($0, "Show All", "unhideAllApplications:")
      $0.addItem(.separator())
      system($0, "Quit \(AppConfig.appName)", "terminate:", "q")
    }
    menu("File") {
      $0.delegate = window
      for item in noteActions(window) { $0.addItem(item) }
      if window.library != nil { $0.addItem(.separator()) }
      if let sync = window.sync {
        let now = ActionItem(sync.commandTitle, symbol: "arrow.triangle.2.circlepath") { sync.command() }
        now.retitle = { sync.commandTitle }
        now.everywhere = true
        $0.addItem(now)
        $0.addItem(.separator())
      }
      system($0, "Close", "performClose:", "w")
    }
    menu("Edit") {
      shared($0, ["undo", "redo", ""])
      system($0, "Cut", "cut:", "x")
      system($0, "Copy", "copy:", "c")
      shared($0, ["copyMarkdown"])
      system($0, "Paste", "paste:", "v")
      shared($0, ["pastePlain", "pasteMarkdown"])
      system($0, "Delete", "delete:")
      system($0, "Select All", "selectAll:", "a")
      $0.addItem(.separator())
      shared($0, ["moveUp", "moveDown", "selectBlock", ""])
      nested($0, "Find") { shared($0, ["find", "replace", "findNext", "findPrevious", "findSelection"]) }
      nested($0, "Spelling and Grammar") {
        system($0, "Show Spelling and Grammar", "showGuessPanel:", ":")
        system($0, "Check Document Now", "checkSpelling:", ";")
        $0.addItem(.separator())
        system($0, "Check Spelling While Typing", "toggleContinuousSpellChecking:")
        system($0, "Check Grammar With Spelling", "toggleGrammarChecking:")
        system($0, "Correct Spelling Automatically", "toggleAutomaticSpellingCorrection:")
      }
      nested($0, "Substitutions") {
        system($0, "Smart Quotes", "toggleAutomaticQuoteSubstitution:")
        system($0, "Smart Dashes", "toggleAutomaticDashSubstitution:")
        system($0, "Text Replacement", "toggleAutomaticTextReplacement:")
      }
      nested($0, "Transformations") { shared($0, ["upperCase", "lowerCase", "capitalize"]) }
      nested($0, "Speech") {
        system($0, "Start Speaking", "startSpeaking:")
        system($0, "Stop Speaking", "stopSpeaking:")
      }
    }
    menu("Format") {
      shared($0, ids(model, "Format") + [""] + ids(model, "Paragraph").flatMap { ["bullet", "quote", "toggleTask", "indent"].contains($0) ? ["", $0] : [$0] })
    }
    menu("Insert") {
      shared($0, ids(model, "Insert"))
      $0.addItem(.separator())
      $0.addItem(submenu("Table", ids(model, "Table"), model, live: true))
    }
    menu("View") {
      shared($0, ["commands", ""])
      if window.library != nil {
        // Control-Command-arrows: Command-[ and Command-] already set the list level in the editor.
        let back = ActionItem("Back", key: String(UnicodeScalar(NSLeftArrowFunctionKey)!), symbol: "chevron.backward") { Task { await window.library?.notes.goBack() } }
        back.available = { window.library?.notes.canGoBack == true }
        let forward = ActionItem("Forward", key: String(UnicodeScalar(NSRightArrowFunctionKey)!), symbol: "chevron.forward") { Task { await window.library?.notes.goForward() } }
        forward.available = { window.library?.notes.canGoForward == true }
        for item in [back, forward] { item.keyEquivalentModifierMask = [.control, .command] }
        $0.addItem(back)
        $0.addItem(forward)
        $0.addItem(.separator())
        system($0, "Show Sidebar", "toggleSidebar:", "\\", [.command], symbol: "sidebar.leading")
        // The older and the second shortcuts: ordinary menu items that stay out of the menu, so each layout's own key mapping applies.
        let sidebarAlso = ActionItem("Show Sidebar", key: "s") { window.toggleSidebarColumn() }
        sidebarAlso.keyEquivalentModifierMask = [.command, .control]
        let inspectorAlso = ActionItem("Show Inspector", key: "\\") { window.toggleInspector() }
        inspectorAlso.keyEquivalentModifierMask = [.command, .option]
        for item in [sidebarAlso, inspectorAlso] {
          item.isHidden = true
          item.allowsKeyEquivalentWhenHidden = true
          $0.addItem(item)
        }
        shared($0, ["notelist"])
        if let library = window.library { nested($0, "List Options") { menu in
          // Built again each time it opens: what it offers follows where the list is.
          let options = ListOptionsMenu(library)
          menu.delegate = options
          objc_setAssociatedObject(menu, &ListOptionsMenu.owner, options, .OBJC_ASSOCIATION_RETAIN)
          options.menuNeedsUpdate(menu)
        } }
      }
      system($0, "Show Toolbar", "toggleToolbarShown:", symbol: "menubar.rectangle")
      system($0, "Customize Toolbar…", "runToolbarCustomizationPalette:", symbol: "slider.horizontal.3")
      $0.addItem(.separator())
      shared($0, ["inspector", "outline", "info", "appearance", "", "source", "codeLines", "", "fold", "foldAll", "unfoldAll", ""])
      nested($0, "Focus") { for item in focusItems(window) { $0.addItem(item) } }
      nested($0, "Appearance Mode") { for item in appearanceModeItems() { $0.addItem(item) } }
      $0.addItem(.separator())
      system($0, "Enter Full Screen", "toggleFullScreen:", "f", [.command, .control], symbol: "arrow.up.left.and.arrow.down.right")
    }
    menu("Window") {
      system($0, "Minimize", "performMiniaturize:", "m")
      system($0, "Zoom", "performZoom:")
      NSApp.windowsMenu = $0
    }
    menu("Help") { NSApp.helpMenu = $0 }
    return bar
  }
  static func rebind(_ menu: NSMenu) {
    for item in menu.items {
      (item as? CommandItem)?.rebind()
      if let submenu = item.submenu { rebind(submenu) }
    }
  }
}

/// Converts between the shared key names and AppKit's.
struct KeyCombination {
  let equivalent: String
  let modifiers: NSEvent.ModifierFlags
  private static let special: [(name: String, code: Int)] = [("ArrowUp", NSUpArrowFunctionKey), ("ArrowDown", NSDownArrowFunctionKey),
    ("ArrowLeft", NSLeftArrowFunctionKey), ("ArrowRight", NSRightArrowFunctionKey), ("Home", NSHomeFunctionKey), ("End", NSEndFunctionKey),
    ("PageUp", NSPageUpFunctionKey), ("PageDown", NSPageDownFunctionKey), ("Enter", 13), ("Backspace", 8), ("Delete", NSDeleteFunctionKey), ("Tab", 9), ("Escape", 27)]
    + (1...20).map { ("F\($0)", NSF1FunctionKey + $0 - 1) }
  private static let masks: [(String, NSEvent.ModifierFlags)] = [("Mod", .command), ("Ctrl", .control), ("Alt", .option), ("Shift", .shift)]

  init?(_ name: String) {
    var rest = name[...], flags: NSEvent.ModifierFlags = []
    while let (prefix, mask) = Self.masks.first(where: { rest.hasPrefix($0.0 + "-") && rest.count > $0.0.count + 1 }) {
      flags.insert(mask)
      rest = rest.dropFirst(prefix.count + 1)
    }
    guard !rest.isEmpty else { return nil }
    modifiers = flags
    if let key = Self.special.first(where: { $0.name == rest }), let scalar = UnicodeScalar(key.code) { equivalent = String(scalar) }
    else { equivalent = String(rest) }
  }
  /// The shared name for a pressed key, or nil for a modifier alone.
  static func name(_ event: NSEvent) -> String? {
    guard let base = event.characters(byApplyingModifiers: []), let scalar = base.unicodeScalars.first else { return nil }
    let code = Int(scalar.value) == 127 ? 8 : Int(scalar.value) == 3 ? 13 : Int(scalar.value)
    let key = special.first { $0.code == code }?.name ?? base.lowercased()
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    return (masks.filter { flags.contains($0.1) }.map(\.0) + [key]).joined(separator: "-")
  }
}
