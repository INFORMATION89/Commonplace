import SwiftUI

private extension NSToolbarItem.Identifier {
  static let format = Self("format"), insert = Self("insert"), options = Self("options"), search = Self("search")
  static let quickAppearance = Self("quickAppearance"), practice = Self("practice")
}

/// One window: the writing area, a docked inspector and the toolbar.
final class WindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSMenuDelegate, NSToolbarItemValidation {
  let model: EditorModel
  let editor: EditorController
  let split = NSSplitViewController()
  private(set) var inspector: NSSplitViewItem!
  private(set) var popover: NSPopover?
  private(set) var popoverKind = ""
  private(set) lazy var commandSearch = CommandSearchPanel(model: model)
  private var settings: NSWindowController?
  private var exitFocus: NSTitlebarAccessoryViewController?
  /// Reopen the docked inspector once there is room for it again.
  private var waitingForRoom = false
  private var inspectorBeforeFocus = false
  /// Commands offered as optional toolbar buttons.
  private let optional = ["task", "bold", "italic", "strikethrough", "link", "bullet", "number", "quote", "table", "image", "undo", "redo",
    "outline", "info", "appearance", "inspector", "focus.chrome", "focus.paragraph", "focus.typewriter", "source", "commands"]

  init(model: EditorModel) {
    self.model = model
    editor = EditorController(model: model)
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: Metric.window),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    super.init(window: window)
    window.isReleasedWhenClosed = false
    window.contentMinSize = Metric.minimumWindow
    // Since macOS 26 the toolbar is already clear and fades text scrolling
    // under it. A transparent title bar would switch that fade off.
    if #unavailable(macOS 26) { window.titlebarAppearsTransparent = true }
    window.titlebarSeparatorStyle = .none
    window.toolbarStyle = .unified
    window.delegate = self

    let main = NSSplitViewItem(viewController: editor)
    main.minimumThickness = Metric.minimumEditor
    let panel = NSHostingController(rootView: Inspector(model: model, window: self))
    panel.sizingOptions = []
    inspector = NSSplitViewItem(inspectorWithViewController: panel)
    inspector.minimumThickness = Metric.inspector.minimum
    inspector.maximumThickness = Metric.inspector.maximum
    inspector.canCollapse = true
    inspector.isCollapsed = true
    split.splitViewItems = [main, inspector]
    window.contentViewController = split
    window.setContentSize(Metric.window)
    window.center()

    let toolbar = NSToolbar(identifier: "writing")
    toolbar.delegate = self
    toolbar.allowsUserCustomization = true
    toolbar.autosavesConfiguration = false
    toolbar.displayMode = .iconOnly
    window.toolbar = toolbar

    model.stateChanged = { [weak self] in self?.refresh() }
    editor.present = { [weak self] in self?.present($0) }
    editor.isReady = { [weak self] in self?.connected() }
  }
  required init?(coder: NSCoder) { nil }

  private func connected() {
    NSApp.mainMenu = MenuBuilder.bar(model, self)
    rebuildToolbarItems()
    refresh()
    editor.focus()
  }

  // MARK: Title, colour and focus

  private func refresh() {
    guard let window else { return }
    // The large title belongs to the page. Until it scrolls away, the window
    // shows only where the note is.
    let name = model.note.title.isEmpty ? "Untitled" : model.note.title, place = "Practice Notes", atTop = model.titleVisible
    let title = atTop && model.showLocation ? place : name
    if window.title != title { window.title = title }
    window.titleVisibility = atTop && !model.showLocation ? .hidden : .visible
    let details = [model.showLocation && !atTop ? place : nil, model.showDetails ? "\(model.statistics.words.formatted()) words" : nil]
    let subtitle = model.flags.source ? "Markdown Source" : details.compactMap { $0 }.joined(separator: " · ")
    if window.subtitle != subtitle { window.subtitle = subtitle }
    if let paper = model.colors.flatMap({ NSColor(hex: $0.paper) }), window.backgroundColor != paper {
      window.backgroundColor = paper
      editor.web.underPageBackgroundColor = paper
    }
    if let menu = NSApp.mainMenu { MenuBuilder.rebind(menu) }
    refreshToolbar()
    if model.flags.chrome != (exitFocus != nil) { setFocus(model.flags.chrome) }
  }

  private func setFocus(_ hidden: Bool) {
    guard let window else { return }
    closePopover()
    window.toolbar?.isVisible = !hidden
    if hidden {
      inspectorBeforeFocus = !inspector.isCollapsed
      setInspector(false)
      let button = NSButton(title: "Show Toolbar", target: self, action: #selector(leaveFocus))
      button.bezelStyle = .accessoryBarAction
      button.controlSize = .small
      button.toolTip = "Leave focus (Escape)"
      let accessory = NSTitlebarAccessoryViewController()
      accessory.layoutAttribute = .trailing
      let holder = NSStackView(views: [button])
      holder.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: Metric.gap)
      holder.frame.size = holder.fittingSize
      accessory.view = holder
      window.addTitlebarAccessoryViewController(accessory)
      exitFocus = accessory
    } else {
      exitFocus?.removeFromParent()
      exitFocus = nil
      setInspector(inspectorBeforeFocus)
    }
    editor.focus()
  }
  @objc private func leaveFocus() { model.run("focus.chrome") }

  // MARK: Inspector

  var isCompact: Bool { (window?.frame.width ?? 0) < Metric.compactBelow }
  var inspectorVisible: Bool { !inspector.isCollapsed || (popover != nil && popoverKind == "inspector") }

  private func setInspector(_ open: Bool) {
    guard inspector.isCollapsed == open else { return }
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { inspector.isCollapsed = !open } else { inspector.animator().isCollapsed = !open }
  }
  func show(_ pane: Pane) {
    if model.flags.chrome { model.run("focus.chrome"); inspectorBeforeFocus = false }
    model.pane = pane
    if isCompact {
      guard popoverKind != "inspector" || popover == nil else { return }
      present(Inspector(model: model, window: self).frame(width: Metric.popover.width, height: Metric.popover.height), kind: "inspector", from: .search)
    } else { setInspector(true) }
  }
  func closeInspector() {
    if popoverKind == "inspector" { closePopover() }
    waitingForRoom = false
    setInspector(false)
    model.send("endSearch")
    editor.focus()
  }
  func windowDidResize(_ notification: Notification) {
    if isCompact, !inspector.isCollapsed {
      inspector.isCollapsed = true
      waitingForRoom = true
    } else if !isCompact, waitingForRoom {
      waitingForRoom = false
      inspector.isCollapsed = false
    }
  }

  // MARK: Panels requested by commands

  private func present(_ id: String) {
    switch id {
    case "find", "replace":
      // The shortcut that opened search also closes it, once focus is already in it.
      if id == "find", inspectorVisible, model.pane == .find, !editor.hasFocus, !model.flags.chrome { closeInspector(); return }
      model.replacing = id == "replace" || model.replacing
      show(.find)
      model.searchFocus += 1
    case "outline", "info", "appearance":
      let pane = Pane(rawValue: id)!
      if inspectorVisible, model.pane == pane { closeInspector() } else { show(pane) }
    case "inspector": if inspectorVisible { closeInspector() } else { show(model.pane) }
    case "commands": if let window { commandSearch.open(over: window) }
    default: break
    }
  }
  private func present(_ content: some View, kind: String, from item: NSToolbarItem.Identifier) {
    let same = popover != nil && popoverKind == kind
    closePopover()
    guard !same else { return }
    let next = NSPopover()
    next.behavior = kind == "inspector" ? .semitransient : .transient
    next.delegate = self
    // Measure first: a popover that grows after it opens leaves its button.
    let host = NSHostingController(rootView: content)
    host.sizingOptions = .preferredContentSize
    next.contentSize = host.view.fittingSize
    next.contentViewController = host
    popover = next
    popoverKind = kind
    if let anchor = window?.toolbar?.visibleItems?.first(where: { $0.itemIdentifier == item }) { next.show(relativeTo: anchor) }
    else { next.show(relativeTo: NSRect(x: editor.view.bounds.midX, y: editor.view.safeAreaRect.maxY, width: 1, height: 1), of: editor.view, preferredEdge: .minY) }
  }
  private func closePopover() {
    popover?.close()
    popover = nil
  }
  func showFormat() { present(FormatPopover(model: model) { [weak self] in self?.closePopover(); self?.editor.focus() }, kind: "format", from: .format) }
  func showQuickAppearance() {
    present(QuickAppearance(model: model) { [weak self] in self?.closePopover(); self?.show(.appearance) }, kind: "appearance",
      from: window?.toolbar?.visibleItems?.contains { $0.itemIdentifier == .quickAppearance } == true ? .quickAppearance : .options)
  }
  func showSettings() {
    if settings == nil { settings = SettingsWindow.make(model) { [weak self] in self?.refresh() } }
    settings?.showWindow(nil)
    settings?.window?.makeKeyAndOrderFront(nil)
  }

  // MARK: Toolbar

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.flexibleSpace, .format, .init("task"), .insert, .options, .inspectorTrackingSeparator, .flexibleSpace, .search]
  }
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.format, .insert, .options, .quickAppearance] + optional.map { .init($0) } + [.space, .flexibleSpace, .inspectorTrackingSeparator, .search]
  }
  /// Search always stays, always last.
  func toolbarImmovableItemIdentifiers(_ toolbar: NSToolbar) -> Set<NSToolbarItem.Identifier> { [.search, .inspectorTrackingSeparator] }
  func toolbar(_ toolbar: NSToolbar, itemIdentifier: NSToolbarItem.Identifier, canBeInsertedAt index: Int) -> Bool {
    itemIdentifier == .search || index <= (toolbar.items.firstIndex { $0.itemIdentifier == .inspectorTrackingSeparator } ?? toolbar.items.count)
  }
  func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
    switch id {
    case .inspectorTrackingSeparator:
      return NSTrackingSeparatorToolbarItem(identifier: id, splitView: split.splitView, dividerIndex: 0)
    case .format: return button(id, "Text Styles", "textformat") { [weak self] in self?.showFormat() }
    case .quickAppearance: return button(id, "Quick Appearance", "paintbrush") { [weak self] in self?.showQuickAppearance() }
    case .search: return button(id, "Search", "magnifyingglass") { [weak self] in self?.model.run("find", teach: true) }
    case .insert: return menu(id, "Insert", "plus")
    case .options: return menu(id, "Note Options", "ellipsis")
    default:
      guard optional.contains(id.rawValue) else { return nil }
      return button(id, model.command(id.rawValue)?.name ?? id.rawValue, Symbol.names[id.rawValue] ?? "circle") { [weak self] in self?.model.run(id.rawValue, teach: true) }
    }
  }
  private func button(_ id: NSToolbarItem.Identifier, _ label: String, _ symbol: String, run: @escaping @MainActor () -> Void) -> NSToolbarItem {
    let item = ClosureToolbarItem(itemIdentifier: id, run: run)
    return name(item, label, symbol)
  }
  private func menu(_ id: NSToolbarItem.Identifier, _ label: String, _ symbol: String) -> NSToolbarItem {
    let item = NSMenuToolbarItem(itemIdentifier: id)
    item.showsIndicator = false
    item.menu = NSMenu(title: label)
    item.menu.delegate = self
    return name(item, label, symbol)
  }
  private func name(_ item: NSToolbarItem, _ label: String, _ symbol: String) -> NSToolbarItem {
    item.label = label
    item.paletteLabel = label
    item.toolTip = label
    item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
    item.isBordered = true
    return item
  }
  /// Names come from the page, which loads after the toolbar exists.
  private func rebuildToolbarItems() {
    for item in window?.toolbar?.items ?? [] {
      guard let command = model.command(item.itemIdentifier.rawValue) else { continue }
      item.label = command.name
      item.paletteLabel = command.name
    }
  }
  /// What each toolbar item last showed. This runs on every caret move, and
  /// writing an unchanged image, tip or style makes the system re-animate the
  /// button, which looked like flicker while moving through text.
  private var shownToolbar: [String: String] = [:]
  private func refreshToolbar() {
    for item in window?.toolbar?.items ?? [] {
      let id = item.itemIdentifier == .search ? "find" : item.itemIdentifier.rawValue
      guard model.command(id) != nil else { continue }
      let on = model.state(id).isOn, tip = model.tip(id), key = "\(on)|\(tip)|\(item.label)"
      guard shownToolbar[item.itemIdentifier.rawValue] != key else { continue }
      shownToolbar[item.itemIdentifier.rawValue] = key
      item.toolTip = tip
      if item.image == nil { item.image = Symbol.image(id, item.label) }
      if #available(macOS 26, *) { let style: NSToolbarItem.Style = on ? .prominent : .plain; if item.style != style { item.style = style } }
      item.menuFormRepresentation?.state = on ? .on : .off
    }
    window?.toolbar?.validateVisibleItems()
  }
  func validateToolbarItem(_ item: NSToolbarItem) -> Bool { enabled(item.itemIdentifier) }
  func enabled(_ id: NSToolbarItem.Identifier) -> Bool {
    if [.format, .insert].contains(id) { return model.ready && !model.flags.source }
    return model.command(id.rawValue) == nil || model.state(id.rawValue).enabled
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    switch menu.title {
    case "File":
      if menu.items.first?.submenu != nil { menu.removeItem(at: 0); menu.insertItem(MenuBuilder.notes(model), at: 0) }
    case "Insert":
      menu.removeAllItems()
      MenuBuilder.add(MenuBuilder.ids(model, "Insert") + ["", "link"], to: menu, model)
    case "Note Options":
      menu.removeAllItems()
      menu.addItem(MenuBuilder.notes(model))
      menu.addItem(.separator())
      menu.addItem(ActionItem("Quick Appearance…") { [weak self] in self?.showQuickAppearance() })
      MenuBuilder.add(["outline", "info", ""], to: menu, model)
      menu.addItem(MenuBuilder.submenu("Focus", MenuBuilder.ids(model, "Focus"), model))
      MenuBuilder.add(["codeLines", "source", "", "copyMarkdown", "pasteMarkdown"], to: menu, model)
      menu.addItem(.separator())
      menu.addItem(ActionItem("Customize Toolbar…") { [weak self] in self?.window?.runToolbarCustomizationPalette(nil) })
    default: break
    }
  }
  func windowWillClose(_ notification: Notification) {
    editor.tools.hide()
    editor.slashPanel.hide()
  }
}

extension WindowController: NSPopoverDelegate {
  func popoverDidClose(_ notification: Notification) {
    guard notification.object as? NSPopover === popover || popover == nil else { return }
    if popoverKind == "inspector" { model.send("endSearch") }
    popover = nil
    popoverKind = ""
  }
}

private final class ClosureToolbarItem: NSToolbarItem {
  private let run: @MainActor () -> Void
  init(itemIdentifier: NSToolbarItem.Identifier, run: @escaping @MainActor () -> Void) {
    self.run = run
    super.init(itemIdentifier: itemIdentifier)
    target = self
    action = #selector(choose)
  }
  @objc private func choose() { run() }
  override func validate() {
    isEnabled = (toolbar?.delegate as? WindowController)?.enabled(itemIdentifier) ?? true
  }
}

extension NSColor {
  convenience init?(hex: String) {
    guard hex.hasPrefix("#"), hex.count == 7, let value = Int(hex.dropFirst(), radix: 16) else { return nil }
    self.init(srgbRed: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1)
  }
  var hex: String? {
    guard let color = usingColorSpace(.sRGB) else { return nil }
    return String(format: "#%02x%02x%02x", Int((color.redComponent * 255).rounded()), Int((color.greenComponent * 255).rounded()), Int((color.blueComponent * 255).rounded()))
  }
}
