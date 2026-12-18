import AppKit

/// A menu item that carries its own action.
@MainActor final class ActionItem: NSMenuItem {
  private let run: @MainActor () -> Void
  init(_ title: String, key: String = "", run: @escaping @MainActor () -> Void) {
    self.run = run
    super.init(title: title, action: #selector(choose), keyEquivalent: key)
    target = self
  }
  nonisolated required init(coder: NSCoder) { fatalError("Menus are built in code") }
  @objc private func choose() { run() }
}

/// A menu item for a shared command. Name, shortcut, availability and
/// check mark always come from the command catalogue.
@MainActor final class CommandItem: NSMenuItem, NSMenuItemValidation {
  let id: String
  private let model: EditorModel
  private let live: Bool
  /// live: part of the menu bar, so its shortcut must work.
  init(_ id: String, _ model: EditorModel, live: Bool = false, title: String? = nil) {
    (self.id, self.model, self.live) = (id, model, live)
    super.init(title: title ?? model.command(id)?.label ?? id, action: #selector(choose), keyEquivalent: "")
    target = self
    image = Symbol.image(id, self.title)
    rebind()
  }
  nonisolated required init(coder: NSCoder) { fatalError("Menus are built in code") }
  func rebind() {
    guard let key = model.bindings[id]?.key.flatMap(KeyCombination.init) else {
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
  /// An empty identifier adds a separator.
  static func add(_ ids: [String], to menu: NSMenu, _ model: EditorModel, live: Bool = false) {
    for id in ids { menu.addItem(id.isEmpty ? .separator() : CommandItem(id, model, live: live)) }
  }
  static let renameNoteID = NSUserInterfaceItemIdentifier("note.rename")
  static let deleteNoteID = NSUserInterfaceItemIdentifier("note.delete")
  static let goToListID = NSUserInterfaceItemIdentifier("note.goToList")
  /// What can be done to the note list and the open note.
  static func noteActions(_ window: WindowController) -> [NSMenuItem] {
    guard window.library != nil else { return [] }
    let delete = ActionItem("Delete Note", key: "\u{8}") { window.deleteNote() }
    delete.identifier = Self.deleteNoteID
    delete.keyEquivalentModifierMask = [.command, .option]
    let rename = ActionItem("Rename Note", key: "r") { window.renameNote() }
    rename.keyEquivalentModifierMask = [.command, .shift]
    rename.identifier = Self.renameNoteID
    let search = ActionItem("Search Notes", key: "f") { window.focusSearch() }
    search.keyEquivalentModifierMask = [.command, .option]
    let deleted = ActionItem("Show Recently Deleted", key: "d") { window.toggleDeleted() }
    deleted.keyEquivalentModifierMask = [.command, .shift]
    // As in Apple Notes: Command-Return moves the keyboard from the note to its row in the list.
    let toList = ActionItem("Go to Note List", key: "\r") { window.focusListRow() }
    toList.keyEquivalentModifierMask = [.command]
    toList.identifier = Self.goToListID
    return [ActionItem("New Note", key: "n") { window.newNote() }, rename, delete, .separator(), search, deleted, toList]
  }

  static func bar(_ model: EditorModel, _ window: WindowController) -> NSMenu {
    let bar = NSMenu()
    func menu(_ title: String, _ build: (NSMenu) -> Void) {
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.submenu = NSMenu(title: title)
      build(item.submenu!)
      bar.addItem(item)
    }
    func system(_ menu: NSMenu, _ title: String, _ selector: String, _ key: String = "", _ flags: NSEvent.ModifierFlags = .command) {
      let item = NSMenuItem(title: title, action: Selector((selector)), keyEquivalent: key)
      item.keyEquivalentModifierMask = key.isEmpty ? [] : flags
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
      system($0, "About \(AppConfig.appName)", "orderFrontStandardAboutPanel:")
      $0.addItem(.separator())
      $0.addItem(ActionItem("Settings…", key: ",") { window.showSettings() })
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
        system($0, "Show Sidebar", "toggleSidebar:", "s", [.command, .control])
        shared($0, ["notelist"])
      }
      system($0, "Show Toolbar", "toggleToolbarShown:")
      system($0, "Customize Toolbar…", "runToolbarCustomizationPalette:")
      $0.addItem(.separator())
      shared($0, ["inspector", "outline", "info", "appearance", "", "source", "codeLines", "", "fold", "foldAll", "unfoldAll", ""])
      $0.addItem(submenu("Focus", ids(model, "Focus"), model, live: true))
      $0.addItem(.separator())
      system($0, "Enter Full Screen", "toggleFullScreen:", "f", [.command, .control])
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
