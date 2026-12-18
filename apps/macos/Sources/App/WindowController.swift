import SwiftUI

private extension NSToolbarItem.Identifier {
  static let listTrackingSeparator = Self("listTrackingSeparator")
  static let newNote = Self("newNote"), format = Self("format"), insert = Self("insert"), options = Self("options"), inspectorButton = Self("inspectorButton")
  static let quickAppearance = Self("quickAppearance"), practice = Self("practice"), place = Self("place")
}

/// One window: the writing area, a docked inspector and the toolbar.
final class WindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSMenuDelegate, NSToolbarItemValidation {
  let model: EditorModel
  let editor: EditorController
  /// The notes of the library; nil in the self-test build, which writes on the page's practice notes.
  let library: Library?
  let split = NSSplitViewController()
  private(set) var sidebar: NSSplitViewItem?
  /// The list of notes, between the sidebar and the note.
  private(set) var noteList: NSSplitViewItem?
  private var collapseWatch: [NSKeyValueObservation] = []
  /// True while the window itself hides or returns a column for its width (not the person's choice, so not remembered).
  /// True while the window itself hides or shows columns to fit its width; that is not the person's choice and is not
  /// remembered. A plain box, because the watchers below are not tied to the main actor.
  private final class Adaptation: @unchecked Sendable { var on = false }
  private let adaptation = Adaptation()
  private var keyMonitor: Any?
  private(set) var inspector: NSSplitViewItem!
  private(set) var popover: NSPopover?
  private(set) var popoverKind = ""
  private(set) lazy var commandSearch = CommandSearchPanel(model: model, notes: library?.notes)
  private var settings: NSWindowController?
  private var toolbarVisible: NSKeyValueObservation?
  private var exitFocus: NSTitlebarAccessoryViewController?
  /// Reopen the docked inspector once there is room for it again.
  private var waitingForRoom = false
  private var inspectorBeforeFocus = false
  /// Whether the panel was already open when search took it over.
  private var openBeforeSearch = false
  /// Commands offered as optional toolbar buttons.
  private let optional = ["task", "bold", "italic", "strikethrough", "link", "bullet", "number", "quote", "table", "attachment", "undo", "redo",
    "outline", "info", "appearance", "find", "focus.chrome", "focus.paragraph", "focus.typewriter", "source", "commands"]

  init(model: EditorModel, library: Library?) {
    self.model = model
    self.library = library
    editor = EditorController(model: model, pictures: library?.pictures)
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: Metric.window),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    super.init(window: window)
    window.isReleasedWhenClosed = false
    window.contentMinSize = Metric.minimumWindow
    // Without this AppKit draws its own title-bar background and a line under it.
    window.titlebarAppearsTransparent = true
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
    if let library {
      let places = NSHostingController(rootView: LibrarySidebar(notes: library.notes, search: { [weak self] in self?.focusSearch() }))
      places.sizingOptions = []
      let item = NSSplitViewItem(sidebarWithViewController: places)
      item.minimumThickness = Metric.sidebar.minimum
      item.maximumThickness = Metric.sidebar.maximum
      item.canCollapse = true
      sidebar = item
      let notesList = NSHostingController(rootView: Sidebar(notes: library.notes, library: library, state: library.sidebar))
      notesList.sizingOptions = []
      let listItem = NSSplitViewItem(viewController: notesList)
      listItem.minimumThickness = Metric.noteList.minimum
      listItem.maximumThickness = Metric.noteList.maximum
      listItem.canCollapse = true
      noteList = listItem
      // The choice of hidden columns is remembered.
      let defaults = UserDefaults.standard
      item.isCollapsed = defaults.bool(forKey: AppConfig.hiddenSidebarKey)
      listItem.isCollapsed = defaults.bool(forKey: AppConfig.hiddenNoteListKey)
      collapseWatch = [
        item.observe(\.isCollapsed, options: .new) { [adaptation] _, change in
          if !adaptation.on, let hidden = change.newValue { UserDefaults.standard.set(hidden, forKey: AppConfig.hiddenSidebarKey) }
        },
        listItem.observe(\.isCollapsed, options: .new) { [adaptation] _, change in
          if !adaptation.on, let hidden = change.newValue { UserDefaults.standard.set(hidden, forKey: AppConfig.hiddenNoteListKey) }
        },
      ]
      split.splitViewItems = [item, listItem, main, inspector]
    } else {
      split.splitViewItems = [main, inspector]
    }
    window.contentViewController = split
    window.setContentSize(Metric.window)
    window.center()
    // The list opens at its ideal width, not the least it may have.
    if sidebar != nil {
      split.view.layoutSubtreeIfNeeded()
      // The column widths are remembered by the split view itself; the first time they start at their ideal.
      split.splitView.autosaveName = AppConfig.columnsAutosaveName
      if UserDefaults.standard.object(forKey: "NSSplitView Subview Frames " + AppConfig.columnsAutosaveName) == nil {
        split.splitView.setPosition(Metric.sidebar.ideal, ofDividerAt: 0)
        split.splitView.setPosition(Metric.sidebar.ideal + Metric.noteList.ideal, ofDividerAt: 1)
      }
    }
    editor.notices = library?.notes

    let toolbar = NSToolbar(identifier: "writing")
    toolbar.delegate = self
    toolbar.allowsUserCustomization = true
    toolbar.autosavesConfiguration = false
    toolbar.displayMode = .iconOnly
    window.toolbar = toolbar
    toolbarVisible = toolbar.observe(\.isVisible) { [weak self] _, _ in MainActor.assumeIsolated { self?.refreshTitle() } }

    model.stateChanged = { [weak self] in self?.refresh() }
    library?.notes.changed = { [weak self] in self?.refresh() }
    library?.notes.stateChanged = { [weak self] in if self?.library?.notes.stateText != self?.shownState { self?.refreshTitle() } }
    editor.present = { [weak self] in self?.present($0) }
    editor.isReady = { [weak self] in self?.connected() }
    // Escape in the note: the page first closes what is open or clears the selection; once there is nothing left to do,
    // the next Escape moves the keyboard to the note's row in the list.
    if library != nil {
      keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
        guard let self, event.keyCode == 53, event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty, event.window === self.window,
          self.editor.hasFocus, self.model.flags.chrome == false, self.nothingNativeIsOpen
        else { return event }
        // Read before the page handles the key, so a popup or a selection that this Escape closes still counts as open.
        let ids = AppConfig.pagePopupIDs.map { "'\($0)'" }.joined(separator: ",")
        let idle = "(() => { const s = getSelection(); const open = [\(ids)].some(id => { const e = document.getElementById(id); return e && !e.hidden; }); return s.isCollapsed && !open; })()"
        self.model.web?.evaluateJavaScript(idle) { [weak self] result, _ in
          if result as? Bool == true { MainActor.assumeIsolated { self?.focusListRow() } }
        }
        return event
      }
    }
    // The menu bar (New Note, Quit, …) works from the first moment; it is rebuilt with every command once the page has loaded.
    NSApp.mainMenu = MenuBuilder.bar(model, self)
  }
  required init?(coder: NSCoder) { nil }

  /// No native popover or floating panel (the command list, the selection tools) is showing: Escape has nothing else to close.
  private var nothingNativeIsOpen: Bool {
    popover == nil && !editor.slashPanel.isVisible && !editor.tools.isVisible && !commandSearch.isVisible
  }

  private func connected() {
    NSApp.mainMenu = MenuBuilder.bar(model, self)
    rebuildToolbarItems()
    refresh()
    editor.focus()
  }

  // MARK: Title, colour and focus

  /// In full screen AppKit draws a transparent toolbar over a full-height inspector as a
  /// rectangle in another colour at the far left (measured, whatever the window's
  /// background is). A standard toolbar there is one even band, so the transparent
  /// title bar is only for the windowed look.
  func windowWillEnterFullScreen(_ notification: Notification) { window?.titlebarAppearsTransparent = false }
  /// True once the system has finished entering full screen, false once it has finished leaving.
  private(set) var isInFullScreen = false
  func windowDidEnterFullScreen(_ notification: Notification) { isInFullScreen = true }
  func windowDidExitFullScreen(_ notification: Notification) { isInFullScreen = false }
  func windowDidFailToEnterFullScreen(_ window: NSWindow) { window.titlebarAppearsTransparent = true }
  func windowWillExitFullScreen(_ notification: Notification) { window?.titlebarAppearsTransparent = true }
  func windowDidFailToExitFullScreen(_ window: NSWindow) { window.titlebarAppearsTransparent = false }

  private func refresh() {
    guard let window else { return }
    refreshTitle()
    if let paper = model.colors.flatMap({ NSColor(hex: $0.paper) }), window.backgroundColor != paper {
      window.backgroundColor = paper
      editor.paper = paper
    }
    if let menu = NSApp.mainMenu { MenuBuilder.rebind(menu) }
    refreshToolbar()
    if model.flags.chrome != (exitFocus != nil) { setFocus(model.flags.chrome) }
    if let notes = library?.notes { editor.isEmpty = notes.openID == nil }
  }

  /// The saved state last drawn in the subtitle.
  private var shownState = ""

  private func refreshTitle() {
    guard let window else { return }
    // The window's title is the note's name and its subtitle the save state (and the word count if asked for), so
    // the state stays in view however far the note is scrolled.
    let crumb = library?.notes.openBreadcrumb ?? Breadcrumb(path: "", title: model.note.title)
    let title = crumb.full
    if window.title != title { window.title = title }
    let saved = library?.notes.stateText ?? ""
    shownState = saved
    let details = [model.showDetails ? "\(model.statistics.words.formatted()) words" : nil, saved.isEmpty ? nil : saved]
    let subtitle = model.flags.source ? "Markdown Source" : details.compactMap { $0 }.joined(separator: " · ")
    if window.subtitle != subtitle { window.subtitle = subtitle }
    // From macOS 26 the toolbar floats over the text, and the system title
    // would collide with text scrolling behind it. The same words then sit in
    // their own capsule in the toolbar. Earlier systems keep the native title.
    let inToolbar = Self.titleInToolbar && window.toolbar?.isVisible == true
    window.titleVisibility = inToolbar ? .hidden : .visible
    showName(crumb, subtitle, nameVisible: !(library?.notes.titleInView ?? true), shown: inToolbar)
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

  /// Narrower than the note, the inspector and the columns that are showing need: the inspector opens as a popover.
  var isCompact: Bool {
    let columns = (sidebar.map { $0.isCollapsed ? 0 : Metric.sidebar.minimum } ?? 0) + (noteList.map { $0.isCollapsed ? 0 : Metric.noteList.minimum } ?? 0)
    return (window?.frame.width ?? 0) < Metric.minimumEditor + Metric.inspector.minimum + columns
  }
  var inspectorVisible: Bool { !inspector.isCollapsed || (popover != nil && popoverKind == "inspector") }

  private func setInspector(_ open: Bool) {
    guard inspector.isCollapsed == open else { return }
    var still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    #if SELF_TEST
    // A locked screen draws no animation frames, so a test run would never see the panel arrive.
    still = still || ProcessInfo.processInfo.environment["W1_UNATTENDED"] != nil
    #endif
    if still { inspector.isCollapsed = !open } else { inspector.animator().isCollapsed = !open }
  }
  /// Hides or shows a column, animated unless Reduce Motion (or a test run on a locked screen) asks for none.
  private func setCollapsed(_ item: NSSplitViewItem?, _ collapsed: Bool) {
    guard let item, item.isCollapsed != collapsed else { return }
    var still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    #if SELF_TEST
    still = still || ProcessInfo.processInfo.environment["W1_UNATTENDED"] != nil
    #endif
    if still { item.isCollapsed = collapsed } else { item.animator().isCollapsed = collapsed }
  }
  func show(_ pane: Pane) {
    if model.flags.chrome { model.run("focus.chrome"); inspectorBeforeFocus = false }
    model.pane = pane
    if isCompact {
      guard popoverKind != "inspector" || popover == nil else { return }
      present(Inspector(model: model, window: self).frame(width: Metric.popover.width, height: Metric.popover.height), kind: "inspector", from: .inspectorButton)
    } else { setInspector(true) }
  }
  func closeInspector() {
    if popoverKind == "inspector" { closePopover() }
    waitingForRoom = false
    setInspector(false)
    model.send("endSearch")
    model.pane = model.lastPane
    editor.focus()
  }
  /// Leaving search returns to the pane that was showing, or closes the panel
  /// that search itself opened.
  func closeSearch() {
    guard openBeforeSearch else { return closeInspector() }
    model.send("endSearch")
    model.pane = model.lastPane
    editor.focus()
  }
  /// Too narrow for the note and the columns showing: the note list goes first, then the sidebar, and they come back when
  /// there is room again (unless the person had hidden them).
  private func adaptColumns() {
    guard let window, let sidebar, let noteList else { return }
    let defaults = UserDefaults.standard
    let room = window.frame.width - (inspector.isCollapsed ? 0 : Metric.inspector.minimum) - Metric.minimumEditor
    let wantsList = !defaults.bool(forKey: AppConfig.hiddenNoteListKey), wantsSidebar = !defaults.bool(forKey: AppConfig.hiddenSidebarKey)
    let fitsList = room >= Metric.noteList.minimum
    let fitsBoth = room >= Metric.noteList.minimum + Metric.sidebar.minimum
    adaptation.on = true
    defer { adaptation.on = false }
    let showList = wantsList && fitsList, showSidebar = wantsSidebar && (fitsBoth || (!showList && room >= Metric.sidebar.minimum))
    if noteList.isCollapsed == showList { noteList.isCollapsed = !showList }
    if sidebar.isCollapsed == showSidebar { sidebar.isCollapsed = !showSidebar }
  }
  func windowDidResize(_ notification: Notification) {
    adaptColumns()
    fitName()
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
      // With focus in the note list, the shortcut searches the notes; in the note it finds in the note.
      if library != nil, id == "find", focusIsInList { focusSearch(); return }
      // The shortcut that opened search also closes it, once focus is already in it.
      if id == "find", inspectorVisible, model.pane == .find, !editor.hasFocus, !model.flags.chrome { closeSearch(); return }
      if model.pane != .find || !inspectorVisible { openBeforeSearch = inspectorVisible }
      model.replacing = id == "replace" || model.replacing
      show(.find)
      model.searchFocus += 1
    case "outline", "info", "appearance":
      let pane = Pane(rawValue: id)!
      if inspectorVisible, model.pane == pane { closeInspector() } else { show(pane) }
    case "inspector": if inspectorVisible { closeInspector() } else { show(model.lastPane) }
    case "commands": if let window { commandSearch.open(over: window) }
    case "notelist": toggleNoteList()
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
  func closePopover() {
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

  static var titleInToolbar: Bool { if #available(macOS 26, *) { true } else { false } }
  /// The note's name in the toolbar's leading corner, where the system gives
  /// it a capsule of its own. It shrinks first, then gives way, and clicks pass
  /// through it so the title bar drags and zooms as usual.
  private let placeLabel = TitleLabel(labelWithString: "")
  /// The folders before the name, and the save state after it: always shown. The name between them fades in when the
  /// note's own title scrolls out of view and out when it returns.
  private let folderLabel = TitleLabel(labelWithString: "")
  private let stateLabel = TitleLabel(labelWithString: "")
  private var crumb = Breadcrumb(path: "", title: "")
  /// Where the title's three parts are drawn, in the toolbar item's own coordinates (for the self-test).
  /// The save-state word as drawn in the title (for the self-test).
  var stateWord: String { stateLabel.stringValue.replacingOccurrences(of: " — ", with: "") }
  var crumbFrames: (folders: CGRect, name: CGRect, state: CGRect, whole: CGRect) {
    crumbHolder.layoutSubtreeIfNeeded()
    return (folderLabel.frame, placeLabel.frame, stateLabel.frame, crumbHolder.frame)
  }
  private var crumbState = ""
  private var crumbNameVisible = false

  private let crumbHolder = NSStackView()
  private lazy var placeWidth = placeLabel.widthAnchor.constraint(equalToConstant: 0)
  private var animateName = false
  private lazy var stateWidth = stateLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 0)
  private lazy var nameWidth = crumbHolder.widthAnchor.constraint(lessThanOrEqualToConstant: Metric.title.path + 2 * Metric.gap)
  /// Whether the name has room beside the other buttons.
  private var nameFits = true
  private var nameShown = false
  private lazy var placeItem: NSToolbarItem = {
    let item = NSToolbarItem(itemIdentifier: .place)
    placeLabel.font = .titleBarFont(ofSize: 0)
    placeLabel.rename = { [weak self] in self?.renameNote() }
    placeLabel.lineBreakMode = .byTruncatingTail
    placeLabel.maximumNumberOfLines = 1
    placeLabel.cell?.wraps = false
    placeLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    for label in [folderLabel, stateLabel] {
      label.font = .titleBarFont(ofSize: 0)
      label.textColor = .secondaryLabelColor
      label.lineBreakMode = .byTruncatingTail
      label.maximumNumberOfLines = 1
      label.cell?.wraps = false
      label.rename = { [weak self] in self?.renameNote() }
      label.setAccessibilityElement(false)
      label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }
    folderLabel.rename = {}
    stateLabel.rename = {}
    placeLabel.textColor = .labelColor
    placeLabel.alphaValue = 0
    placeLabel.setAccessibilityElement(true)
    placeLabel.setContentCompressionResistancePriority(.defaultLow + 1, for: .horizontal)
    let holder = crumbHolder
    holder.setViews([folderLabel, placeLabel, stateLabel], in: .leading)
    stateWidth.isActive = true
    placeWidth.priority = .defaultHigh
    placeWidth.isActive = true
    placeLabel.lineBreakMode = .byClipping
    stateLabel.alignment = .left
    holder.spacing = 0
    holder.edgeInsets = NSEdgeInsets(top: 0, left: Metric.gap, bottom: 0, right: Metric.gap)
    nameWidth.isActive = true
    holder.setAccessibilityElement(false)
    item.view = holder
    item.label = "Note"
    item.paletteLabel = "Note"
    item.visibilityPriority = .low
    return item
  }()
  private func showName(_ breadcrumb: Breadcrumb, _ subtitle: String, nameVisible: Bool, shown: Bool) {
    guard Self.titleInToolbar else { return }
    crumb = breadcrumb
    crumbState = subtitle
    nameShown = shown
    setNameVisible(nameVisible)
    // VoiceOver reads the whole path and the state, whatever is drawn.
    placeLabel.setAccessibilityLabel("Note: " + breadcrumb.spoken + (subtitle.isEmpty ? "" : ", " + subtitle))
    fitName()
  }
  /// The note's name fades in beside its folders as its width opens and the text after it slides over, and it rises a few
  /// points as it comes (and sinks as it goes), as a large title hands over to the bar's. All of it moves together, and a
  /// new change takes over from wherever the last one had got to. With Reduce Motion only the opacity changes, at once.
  private func setNameVisible(_ visible: Bool) {
    guard visible != crumbNameVisible else { return }
    crumbNameVisible = visible
    let target: CGFloat = visible ? 1 : 0
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      placeLabel.layer?.removeAllAnimations()
      placeLabel.alphaValue = target
      animateName = false
      return
    }
    animateName = true
    placeLabel.wantsLayer = true
    let layer = placeLabel.layer
    let current = (layer?.presentation()?.value(forKeyPath: "transform.translation.y") as? CGFloat) ?? (visible ? -Timing.nameRise : 0)
    let end: CGFloat = visible ? 0 : -Timing.nameRise
    layer?.setValue(end, forKeyPath: "transform.translation.y")
    let rise = CABasicAnimation(keyPath: "transform.translation.y")
    rise.fromValue = current
    rise.toValue = end
    rise.duration = Timing.nameFade
    rise.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    layer?.add(rise, forKey: "rise")
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Timing.nameFade
      context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      placeLabel.animator().alphaValue = target
    }
  }
  /// Draws the three parts into the room there is: the folders give way first, in the middle; the name is last to go.
  private func layoutCrumb(room: CGFloat) {
    let font = NSFont.titleBarFont(ofSize: 0)
    func width(_ text: String) -> CGFloat { ceil((text as NSString).size(withAttributes: [.font: font]).width) }
    let parts = crumb.parts(nameVisible: crumbNameVisible, state: crumbState) { width($0) <= room }
    // The state keeps room for the wider of its words, measured in the title bar's font, so "Saved" and "Edited" sit still.
    let dash = parts.state.hasPrefix(" — ") ? " — " : ""
    stateWidth.constant = AppConfig.stateWords.map { width(dash + $0) }.max() ?? 0
    // The name's width opens and closes with its opacity, and the text after it slides with it. A change of the width
    // already under way continues from where it is.
    let wanted: CGFloat = crumbNameVisible ? width(parts.name) : 0
    if placeWidth.constant != wanted {
      if animateName {
        NSAnimationContext.runAnimationGroup { context in
          context.duration = Timing.nameFade
          context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
          context.allowsImplicitAnimation = true
          placeWidth.animator().constant = wanted
        }
      } else {
        placeWidth.constant = wanted
      }
    }
    animateName = false
    if folderLabel.stringValue != parts.folders { folderLabel.stringValue = parts.folders }
    if placeLabel.stringValue != parts.name { placeLabel.stringValue = parts.name }
    if stateLabel.stringValue != parts.state { stateLabel.stringValue = parts.state }
    folderLabel.isHidden = parts.folders.isEmpty
    stateLabel.isHidden = parts.state.isEmpty
  }
  /// The name shrinks as the window narrows and leaves before it could push a
  /// button into the overflow menu. The room is what the buttons leave over.
  private func fitName() {
    guard Self.titleInToolbar, let window else { return }
    let main = window.frame.width - (inspector.isCollapsed ? 0 : inspector.viewController.view.frame.width)
      - (sidebar.map { $0.isCollapsed ? 0 : $0.viewController.view.frame.width } ?? 0)
      - (noteList.map { $0.isCollapsed ? 0 : $0.viewController.view.frame.width } ?? 0)
    let room = main - Metric.title.reserve
    // The path uses what the toolbar really has left, up to a sanity limit; only then does it shorten.
    let budget = min(Metric.title.path, max(0, room))
    nameWidth.constant = budget + 2 * Metric.gap
    layoutCrumb(room: budget)
    nameFits = room >= Metric.title.narrowest
    if #available(macOS 26, *), placeItem.isHidden == (nameShown && nameFits) { placeItem.isHidden = !(nameShown && nameFits) }
  }

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    (library == nil ? [] : [.toggleSidebar, .listTrackingSeparator]) + (Self.titleInToolbar ? [.place] : []) + (library == nil ? [] : [.newNote]) + [.flexibleSpace, .format, .init("task"), .insert, .options, .inspectorTrackingSeparator, .flexibleSpace, .inspectorButton]
  }
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.toggleSidebar, .listTrackingSeparator, .place, .newNote, .format, .insert, .options, .quickAppearance] + optional.map { .init($0) } + [.space, .flexibleSpace, .inspectorTrackingSeparator, .inspectorButton]
  }
  /// The inspector button always stays, always last. So does the note's name, always first.
  func toolbarImmovableItemIdentifiers(_ toolbar: NSToolbar) -> Set<NSToolbarItem.Identifier> { [.inspectorButton, .inspectorTrackingSeparator, .listTrackingSeparator, .place] }
  func toolbar(_ toolbar: NSToolbar, itemIdentifier: NSToolbarItem.Identifier, canBeInsertedAt index: Int) -> Bool {
    itemIdentifier == .inspectorButton || index <= (toolbar.items.firstIndex { $0.itemIdentifier == .inspectorTrackingSeparator } ?? toolbar.items.count)
  }
  func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
    switch id {
    case .listTrackingSeparator:
      return NSTrackingSeparatorToolbarItem(identifier: id, splitView: split.splitView, dividerIndex: 1)
    case .inspectorTrackingSeparator:
      return NSTrackingSeparatorToolbarItem(identifier: id, splitView: split.splitView, dividerIndex: split.splitViewItems.count - 2)
    case .place: return placeItem
    case .newNote: return button(id, "New Note", "square.and.pencil") { [weak self] in self?.newNote() }
    case .format: return button(id, "Text Styles", "textformat") { [weak self] in self?.showFormat() }
    case .quickAppearance: return button(id, "Quick Appearance", "paintbrush") { [weak self] in self?.showQuickAppearance() }
    case .inspectorButton: return button(id, "Inspector", "sidebar.trailing") { [weak self] in self?.model.run("inspector") }
    case .insert: return menu(id, "Insert", "plus")
    case .options: return menu(id, "Note Options", "ellipsis")
    default:
      guard optional.contains(id.rawValue) else { return nil }
      return toggle(id, model.command(id.rawValue)?.name ?? id.rawValue, Symbol.names[id.rawValue] ?? "circle")
    }
  }
  private func button(_ id: NSToolbarItem.Identifier, _ label: String, _ symbol: String, run: @escaping @MainActor () -> Void) -> NSToolbarItem {
    let item = ClosureToolbarItem(itemIdentifier: id, run: run)
    return name(item, label, symbol)
  }
  /// A command button that can show "on". It is a view so it stays in the shared
  /// glass capsule; a prominent item moves into its own. The page's state decides
  /// what it shows: pressing it only runs the command.
  private func toggle(_ id: NSToolbarItem.Identifier, _ label: String, _ symbol: String) -> NSToolbarItem {
    let item = ToggleToolbarItem(itemIdentifier: id, image: NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage()) { [weak self] in
      self?.model.run(id.rawValue)
    }
    item.label = label
    item.paletteLabel = label
    item.toolTip = label
    // A button added back shows the state now, not the one it left with.
    shownToolbar[id.rawValue] = nil
    if model.command(id.rawValue) != nil { item.show(on: model.state(id.rawValue).isOn, enabled: enabled(id), tip: model.tip(id.rawValue)) }
    return item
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
      let id = item.itemIdentifier == .inspectorButton ? "inspector" : item.itemIdentifier.rawValue
      guard model.command(id) != nil else { continue }
      let on = model.state(id).isOn, tip = model.tip(id), key = "\(on)|\(tip)|\(item.label)|\(enabled(item.itemIdentifier))"
      guard shownToolbar[item.itemIdentifier.rawValue] != key else { continue }
      shownToolbar[item.itemIdentifier.rawValue] = key
      item.toolTip = tip
      if let item = item as? ToggleToolbarItem { item.show(on: on, enabled: enabled(item.itemIdentifier), tip: tip) }
      else if item.image == nil { item.image = Symbol.image(id, item.label) }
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
    case "File": break
    case "Insert":
      menu.removeAllItems()
      MenuBuilder.add(MenuBuilder.ids(model, "Insert") + ["", "link"], to: menu, model)
    case "Note Options":
      menu.removeAllItems()
      // The library's own commands (New Note, Search Notes, Recently Deleted) live in the sidebar; this menu is the note's.
      for item in MenuBuilder.noteActions(self) where [MenuBuilder.renameNoteID, MenuBuilder.deleteNoteID].contains(item.identifier) { menu.addItem(item) }
      menu.addItem(.separator())
      menu.addItem(ActionItem("Quick Appearance…") { [weak self] in self?.showQuickAppearance() })
      // Focus is one switch here; what it emphasizes is chosen in Settings.
      MenuBuilder.add(["find", "outline", "info", "", "focus.chrome",""], to: menu, model)
      MenuBuilder.add(["codeLines", "source", "", "copyMarkdown", "pasteMarkdown"], to: menu, model)
      menu.addItem(.separator())
      menu.addItem(ActionItem("Customize Toolbar…") { [weak self] in self?.window?.runToolbarCustomizationPalette(nil) })
    default: break
    }
  }
  // MARK: Notes

  func newNote() { if let notes = library?.notes { Task { await notes.newNote(); editor.focus() } } }
  func deleteNote() { if let notes = library?.notes { Task { await notes.deleteOpenNote() } } }
  func renameNote() { model.send("focusTitle") }
  /// True when the keyboard is in the list of notes (its search field or its rows), never decided by the pointer.
  var focusIsInList: Bool {
    guard let list = noteList?.viewController.view else { return false }
    return (window?.firstResponder as? NSView)?.isDescendant(of: list) == true
  }
  /// Moves the keyboard to the open note's row in the list, if the list is showing.
  func focusListRow() {
    guard let list = noteList, !list.isCollapsed else { return }
    func table(_ view: NSView) -> NSTableView? { (view as? NSTableView) ?? view.subviews.lazy.compactMap(table).first }
    if let table = table(list.viewController.view) { window?.makeFirstResponder(table) }
  }
  func focusSearch() {
    guard let library else { return }
    if noteList?.isCollapsed == true { noteList?.isCollapsed = false }
    library.notes.hideDeletedIfShowing()
    library.sidebar.searchFocus += 1
  }
  /// View › Hide Note List: the list of notes, with the sidebar and the note as they are.
  func toggleNoteList() { setCollapsed(noteList, noteList?.isCollapsed == false) }
  func toggleSidebarColumn() { setCollapsed(sidebar, sidebar?.isCollapsed == false) }
  func toggleDeleted() {
    guard let notes = library?.notes else { return }
    Task { if notes.showingDeleted { await notes.hideDeleted() } else { await notes.showDeleted() } }
  }
  /// Leaving the window saves at once.
  func windowDidResignKey(_ notification: Notification) { if let notes = library?.notes { Task { await notes.save() } } }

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

private final class ToggleToolbarItem: NSToolbarItem {
  private let run: @MainActor () -> Void
  private let button = NSButton()
  private var on = false
  init(itemIdentifier: NSToolbarItem.Identifier, image: NSImage, run: @escaping @MainActor () -> Void) {
    self.run = run
    super.init(itemIdentifier: itemIdentifier)
    button.image = image
    button.imagePosition = .imageOnly
    button.bezelStyle = .toolbar
    button.setButtonType(.pushOnPushOff)
    button.target = self
    button.action = #selector(choose)
    view = button
    let entry = NSMenuItem(title: "", action: #selector(choose), keyEquivalent: "")
    entry.target = self
    menuFormRepresentation = entry
  }
  override var label: String { didSet { menuFormRepresentation?.title = label; button.setAccessibilityLabel(label) } }
  @objc private func choose() {
    button.state = on ? .on : .off
    run()
  }
  func show(on: Bool, enabled: Bool, tip: String) {
    self.on = on
    button.state = on ? .on : .off
    button.isEnabled = enabled
    button.toolTip = tip
    menuFormRepresentation?.state = on ? .on : .off
    menuFormRepresentation?.isEnabled = enabled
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

/// Draws the name but leaves every click to the title bar behind it.
/// The note's name in the toolbar. A double click edits the title in the note; a single click drags the window.
private final class TitleLabel: NSTextField {
  var rename: () -> Void = {}
  override var mouseDownCanMoveWindow: Bool { true }
  override func mouseDown(with event: NSEvent) {
    if event.clickCount == 2 { rename() } else { window?.performDrag(with: event) }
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
