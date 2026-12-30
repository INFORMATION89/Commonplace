import WebKit
import SwiftUI

private extension NSToolbarItem.Identifier {
  static let listTrackingSeparator = Self("listTrackingSeparator")
  static let newNote = Self("newNote"), newTask = Self("newTask"), listViewOptions = Self("listViewOptions"), format = Self("format"), insert = Self("insert"), options = Self("options"), inspectorButton = Self("inspectorButton")
  static let leaveFocus = Self("leaveFocus")
  /// Marks where the inspector starts. Our own name, not the system's inspector separator: that one stops following the
  /// divider once the inspector is not full height (full screen), and the items then spread apart.
  static let inspectorDivider = Self("inspectorDivider")
  static let quickAppearance = Self("quickAppearance"), practice = Self("practice"), saveState = Self("saveState")
  static let wordCount = Self("wordCount"), statusSeparator = Self("statusSeparator")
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
  /// The list's header, hosted in the list item's top accessory (macOS 26 and later).
  private(set) var listBar: NSView?
  private var collapseWatch: [NSKeyValueObservation] = []
  /// True while the window itself hides or shows columns to fit its width; that is not the person's choice and is not
  /// remembered. A plain box, because the watchers below are not tied to the main actor.
  private final class Adaptation: @unchecked Sendable { var on = false }
  private let adaptation = Adaptation()
  private(set) var inspector: NSSplitViewItem!
  private(set) var popover: NSPopover?
  private(set) var popoverKind = ""
  /// The notes opened this run, newest first, for the palette's "Recent".
  private var recents = RecentNotes(limit: AppConfig.paletteRecent)
  private(set) lazy var commandSearch: CommandSearchPanel = {
    let panel = CommandSearchPanel(model: model, notes: library?.notes) { [weak self] in
      guard let self, let notes = self.library?.notes else { return [] }
      return self.recents.hits(in: notes.notes)
    }
    panel.captureTarget = { [weak self] in self?.captureCommandTarget() ?? .none }
    panel.run = { [weak self] item, offered, target in self?.runPaletteCommand(item, offeredAs: offered, target: target) }
    // Closing the palette gives the keyboard back to where it was; the page also needs telling, or it has forgotten it was typing.
    panel.restore = { [weak self] previous in
      guard let self, let window else { return }
      if previous == nil || (previous as? NSView).map({ $0.isDescendant(of: editor.web) }) == true {
        editor.focus()
        model.send("focus")
      } else if let previous, previous !== window { window.makeFirstResponder(previous) }
    }
    return panel
  }()
  private var settings: SettingsController?
  private var toolbarVisible: NSKeyValueObservation?
  private var contentArea: NSKeyValueObservation?
  /// The old page of the note, kept on top while focus mode changes it, then faded out (the cross-fade).
  /// What was showing before focus mode hid the interface, so leaving puts back exactly that.
  private struct ChromeLayout { var sidebar: Bool, list: Bool, inspector: Bool, toolbar: Bool }
  private var chromeBefore: ChromeLayout?
  /// True while the page's "hide interface" flag is mirrored by the window.
  private var chromeHidden: Bool { chromeBefore != nil }
  /// Set while the app itself turns "hide interface" off, so the page's Escape is told apart from it.
  private var expectChromeOff = false
  /// Reopen the docked inspector once there is room for it again.
  private var waitingForRoom = false
  /// Whether the panel was already open when search took it over.
  private var openBeforeSearch = false
  /// Commands offered as optional toolbar buttons.
  private let optional = ["task", "bold", "italic", "strikethrough", "link", "bullet", "number", "quote", "table", "attachment", "undo", "redo",
    "outline", "info", "appearance", "find", "focus.chrome", "focus.paragraph", "focus.typewriter", "source", "commands"]

  var quickSticky: QuickSticky?
  /// The File submenu keeps only a weak hold on its delegate.
  private(set) lazy var unfinishedQuickStickies = UnfinishedQuickStickies { [weak self] in self?.quickSticky }

  init(model: EditorModel, library: Library?) {
    self.model = model
    self.library = library
    editor = EditorController(model: model, pictures: library?.pictures)
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: Metric.window),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    super.init(window: window)
    window.isReleasedWhenClosed = false
    window.contentMinSize = Metric.minimumWindow
    window.toolbarStyle = .unified
    window.delegate = self

    let main = NSSplitViewItem(viewController: editor)
    main.minimumThickness = Metric.minimumEditor
    let panel = NSHostingController(rootView: Inspector(model: model, notes: library?.notes, window: self))
    panel.sizingOptions = []
    inspector = NSSplitViewItem(inspectorWithViewController: panel)
    inspector.minimumThickness = Metric.inspector.minimum
    inspector.maximumThickness = Metric.inspector.maximum
    inspector.canCollapse = true
    inspector.isCollapsed = true
    if let library {
      let places = NSHostingController(
        rootView: LibrarySidebar(notes: library.notes, state: library.sidebar))
      places.sizingOptions = []
      let item = NSSplitViewItem(sidebarWithViewController: places)
      item.minimumThickness = Metric.sidebar.minimum
      item.maximumThickness = Metric.sidebar.maximum
      item.canCollapse = true
      sidebar = item
      // From macOS 26 the header is the list item's top accessory and the lists reach the column's top under it.
      var barAbove = true
      if #available(macOS 26, *) { barAbove = false }
      let notesList = NSHostingController(rootView: Sidebar(notes: library.notes, library: library, state: library.sidebar, barAbove: barAbove))
      notesList.sizingOptions = []
      let listItem = NSSplitViewItem(viewController: notesList)
      if #available(macOS 26, *) {
        let bar = ListBarAccessory(notes: library.notes, state: library.sidebar, column: { [weak notesList] in notesList?.viewIfLoaded })
        listItem.addTopAlignedAccessoryViewController(bar)
        listBar = bar.hostView
      }
      listItem.minimumThickness = Metric.noteList.minimum
      listItem.maximumThickness = Metric.noteList.maximum
      listItem.canCollapse = true
      // The note list keeps its width when the sidebar or the inspector hides or shows: the note (the lowest priority) takes
      // or gives the room, and the list slides.
      listItem.holdingPriority = Metric.listHolding
      noteList = listItem
      // The sidebar's hidden choice is remembered; the note list always starts visible, so its key is cleared
      // first (the owner asked for that). Hiding it again in this run still works as usual.
      let defaults = UserDefaults.standard
      defaults.set(false, forKey: AppConfig.hiddenNoteListKey)
      item.isCollapsed = defaults.bool(forKey: AppConfig.hiddenSidebarKey)
      listItem.isCollapsed = false
      collapseWatch = [
        item.observe(\.isCollapsed, options: .new) { [adaptation] _, change in
          if !adaptation.on, let hidden = change.newValue { UserDefaults.standard.set(hidden, forKey: AppConfig.hiddenSidebarKey) }
        },
        listItem.observe(\.isCollapsed, options: .new) { [weak self, adaptation] _, change in
          guard !adaptation.on, let hidden = change.newValue else { return }
          UserDefaults.standard.set(hidden, forKey: AppConfig.hiddenNoteListKey)
          MainActor.assumeIsolated { self?.refreshListItems() }
        },
      ]
      split.splitViewItems = [item, listItem, main, inspector]
    } else {
      split.splitViewItems = [main, inspector]
    }
    collapseWatch.append(inspector.observe(\.isCollapsed) { [weak self] _, _ in MainActor.assumeIsolated { self?.showInspectorDivider() } })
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
      // A width saved by an older build can be narrower than the column's minimum now: the label would truncate.
      if split.splitView.subviews.first?.frame.width ?? 0 < Metric.sidebar.minimum {
        split.splitView.setPosition(Metric.sidebar.ideal, ofDividerAt: 0)
      }
    }
    if let notes = library?.notes {
      editor.undo = { await notes.undoLast() }
      editor.reveal = { await notes.revealNote($0) }
      editor.showPlaceTitle = { notes.roles.isBook($0) ? "Show in Notebook" : "Show in Section" }
      editor.messages = notes.messages
    }
    Self.applyAppearanceMode(Self.appearanceMode)
    let toolbar = NSToolbar(identifier: "writing")
    toolbar.delegate = self
    toolbar.allowsUserCustomization = true
    toolbar.autosavesConfiguration = false
    toolbar.displayMode = .iconOnly
    window.toolbar = toolbar
    toolbarVisible = toolbar.observe(\.isVisible) { [weak self] _, _ in MainActor.assumeIsolated { self?.refreshTitle() } }
    // A toolbar that grows (it is empty until the page is ready) changes the safe area without laying the page out again,
    // and the page would keep the old covered height.
    contentArea = window.observe(\.contentLayoutRect) { [weak editor] _, _ in MainActor.assumeIsolated { editor?.view.needsLayout = true } }

    watchListItems()
    watchNewTask()
    model.stateChanged = { [weak self] in self?.refresh() }
    library?.focusNote = { [weak self] in self?.editor.focus() }
    library?.sidebar.focusNote = { [weak self] in self?.editor.focus() }
    library?.showInfo = { [weak self] in self?.show(.info) }
    library?.notes.changed = { [weak self] in self?.refresh() }
    library?.notes.stateChanged = { [weak self] in if self?.library?.notes.stateText != self?.shownState { self?.refreshTitle() } }
    editor.present = { [weak self] in self?.present($0) }
    editor.isReady = { [weak self] in self?.connected() }
    // The menu bar (New Note, Quit, …) works from the first moment; it is rebuilt with every command once the page has loaded.
    NSApp.mainMenu = MenuBuilder.bar(model, self)
  }
  required init?(coder: NSCoder) { nil }

  private func connected() {
    NSApp.mainMenu = MenuBuilder.bar(model, self)
    rebuildToolbarItems()
    refreshListItems()
    refresh()
    editor.focus()
  }

  /// The list's own buttons sit at the trailing end of the list column's part of the toolbar, before the list's tracking
  /// separator: View Options, then Add (New Task while the Tasks list is open). Recently Deleted has neither. While the list
  /// is hidden the toolbar carries Add alone, beside the window controls, so making a note never needs a shortcut.
  /// Only the items that differ are replaced, in the same place, so a toolbar the person rearranged never ends up with a
  /// missing or a doubled button.
  private func refreshListItems() {
    guard let toolbar = window?.toolbar, !toolbar.customizationPaletteIsRunning else { return }
    let situation = ListToolbar.Situation(hasLibrary: library != nil, focusMode: chromeBefore != nil, listHidden: noteList?.isCollapsed ?? false,
      showingDeleted: library?.notes.showingDeleted ?? false, showingTasks: library?.notes.showingTasks ?? false)
    let ids = toolbar.items.map(\.itemIdentifier.rawValue)
    if let plan = ListToolbar.plan(current: ids, toggle: NSToolbarItem.Identifier.toggleSidebar.rawValue, wanted: ListToolbar.wanted(situation)) {
      apply(plan, to: toolbar)
    }
    // Where a new note goes is in the tip, as it was in the header.
    if let notes = library?.notes, let add = toolbar.items.first(where: { $0.itemIdentifier == .newNote }), add.toolTip != AddMenu.help(notes) {
      add.toolTip = AddMenu.help(notes)
    }
  }

  /// The toolbar follows the open list itself: Tasks, Recently Deleted and the binder or book Add names change with no new note
  /// opened, so no other refresh is reached. Observation fires before the change lands, so the update waits a turn and re-arms.
  private func watchListItems() {
    guard let notes = library?.notes else { return }
    withObservationTracking {
      _ = notes.showingTasks
      _ = notes.showingDeleted
      _ = AddMenu.help(notes)
    } onChange: { [weak self] in
      Task { @MainActor in
        self?.refreshListItems()
        self?.watchListItems()
      }
    }
  }

  /// A new task is typed into the list: a hidden list column comes back for it, however it was asked for.
  private func watchNewTask() {
    guard let notes = library?.notes else { return }
    withObservationTracking {
      _ = notes.draftFocus
    } onChange: { [weak self] in
      Task { @MainActor in
        if self?.noteList?.isCollapsed == true { self?.noteList?.isCollapsed = false }
        self?.watchNewTask()
      }
    }
  }

  // MARK: Title, colour and focus

  /// In full screen a full-height inspector was drawn a second time as a pale rectangle at the far left (seen with the
  /// sidebar hidden), so there it starts below the toolbar.
  func windowWillEnterFullScreen(_ notification: Notification) { setInspectorFullHeight(false) }
  func windowWillExitFullScreen(_ notification: Notification) { setInspectorFullHeight(true) }
  func windowDidFailToEnterFullScreen(_ window: NSWindow) { setInspectorFullHeight(true) }
  func windowDidFailToExitFullScreen(_ window: NSWindow) { setInspectorFullHeight(false) }
  private func setInspectorFullHeight(_ full: Bool) {
    inspector.allowsFullHeightLayout = full
    showInspectorDivider()
  }
  private func showInspectorDivider() {
    guard let toolbar = window?.toolbar, !toolbar.customizationPaletteIsRunning,
      let plan = ListToolbar.inspectorEnd(current: toolbar.items.map(\.itemIdentifier.rawValue), divider: NSToolbarItem.Identifier.inspectorDivider.rawValue,
        button: NSToolbarItem.Identifier.inspectorButton.rawValue, plainSpace: !inspector.allowsFullHeightLayout && inspector.isCollapsed)
    else { return }
    apply(plan, to: toolbar)
  }
  private func apply(_ plan: ListToolbar.Plan, to toolbar: NSToolbar) {
    for index in plan.remove { toolbar.removeItem(at: index) }
    for (offset, id) in plan.insert.enumerated() { toolbar.insertItem(withItemIdentifier: .init(id), at: plan.insertAt + offset) }
  }
  /// True once the system has finished entering full screen, false once it has finished leaving.
  private(set) var isInFullScreen = false
  func windowDidEnterFullScreen(_ notification: Notification) { isInFullScreen = true }
  func windowDidExitFullScreen(_ notification: Notification) { isInFullScreen = false }

  private func refresh() {
    guard let window else { return }
    refreshTitle()
    if let paper = model.colors.flatMap({ NSColor(hex: $0.paper) }) {
      // Color Use tints the note's page only: the window, list and toolbar keep the plain page colour (Accent Only) or the
      // system's own, never a tint.
      // A page colored by its notebook reports a tinted paper; that tint is the page's alone, so the window then keeps the plain
      // colour too. The page takes the notebook's colors only while nothing else is chosen, so a chosen paper or look is as before.
      let accent = (model.appearance.settings["treatment"]?.value.string ?? "accent") == "accent"
      let automatic = (model.appearance.settings["palette"]?.value.string ?? "auto") == "auto"
      let tinted = !accent || library?.notes.openPaper != nil || (library?.notes.openNotebook != nil && automatic)
      let chrome = tinted ? NSColor.textBackgroundColor : paper
      if window.backgroundColor != chrome { window.backgroundColor = chrome }
      if editor.paper != paper { editor.paper = paper }
    }
    if let menu = NSApp.mainMenu { MenuBuilder.rebind(menu) }
    refreshToolbar()
    refreshListItems()
    if model.flags.chrome != chromeHidden {
      let leftByPage = chromeHidden && !model.flags.chrome && !expectChromeOff
      setChromeHidden(model.flags.chrome)
      expectChromeOff = false
      // Escape in the page turned the interface back on: the rest of focus mode ends with it.
      if leftByPage { leaveFocusMode() }
    }
    if let notes = library?.notes {
      editor.isEmpty = notes.openID == nil
      // Another note: the command list belonged to the one that was open.
      if notes.openID != listedNote { listedNote = notes.openID; editor.slashPanel.hide() }
      if let id = notes.openID { recents.opened(id) }
      if library?.sidebar.paper != window.backgroundColor { library?.sidebar.paper = window.backgroundColor }
    }
  }

  /// The note the "/" list was last known to belong to.
  private var listedNote: String?
  /// The saved state last drawn in the subtitle.
  private var shownState = ""

  private func refreshTitle() {
    guard let window else { return }
    // The window's title is the note's name, for the Window menu, Mission Control and VoiceOver; with a library it is not
    // drawn. The save state is a small label in the toolbar (the page's own title is the one seen above the text).
    let title = library?.notes.windowTitle ?? model.note.title
    if window.title != title { window.title = title }
    let saved = library?.notes.stateText ?? ""
    shownState = saved
    if library != nil {
      window.titleVisibility = .hidden
      window.subtitle = ""
      refreshStatus(saved: saved)
    } else {
      let details = [model.showDetails ? wordText : nil, saved.isEmpty ? nil : saved]
      let subtitle = model.flags.source ? "Markdown Source" : details.compactMap { $0 }.joined(separator: " · ")
      if window.subtitle != subtitle { window.subtitle = subtitle }
    }
  }

  private var wordText: String {
    let words = model.statistics.words
    return words == 1 ? "1 word" : "\(words.formatted()) words"
  }

  /// The status group: "✓ Saved · ≡ 34 words". The count follows "Show word count" and gives way on a narrow
  /// window before the save warning does. Every value is read once by VoiceOver, through the group's label.
  private func refreshStatus(saved: String) {
    let syncing = sync?.model.savingText
    let state = syncing ?? (model.flags.source ? AppConfig.sourceWord : saved)
    stateWordValue = state
    stateLabel.attributedStringValue = Self.status(state, symbol: Self.statusSymbol(state))
    stateLabel.setAccessibilityLabel(state)
    stateLabel.isHidden = state.isEmpty
    // No note open means no count to give; the status keeps its own place.
    let count = library != nil && model.showDetails && !state.isEmpty && (window?.frame.width ?? 0) >= Metric.statusCountMinimum
    let text = wordText
    wordLabel.attributedStringValue = Self.status(text, symbol: "text.alignleft")
    wordLabel.setAccessibilityLabel(text)
    refreshCount(count)
  }

  /// The count and its dot come and go together, so the status never ends in a bare separator.
  private func refreshCount(_ shown: Bool) {
    guard let toolbar = window?.toolbar else { return }
    let present = toolbar.items.contains { $0.itemIdentifier == .wordCount }
    guard shown != present else { return }
    if shown {
      let after = toolbar.items.firstIndex { $0.itemIdentifier == .saveState }.map { $0 + 1 } ?? toolbar.items.count
      toolbar.insertItem(withItemIdentifier: .statusSeparator, at: after)
      toolbar.insertItem(withItemIdentifier: .wordCount, at: after + 1)
    } else {
      if let index = toolbar.items.firstIndex(where: { $0.itemIdentifier == .wordCount }) { toolbar.removeItem(at: index) }
      if let index = toolbar.items.firstIndex(where: { $0.itemIdentifier == .statusSeparator }) { toolbar.removeItem(at: index) }
    }
  }

  /// The check is only for a confirmed save; the other states keep their own mark.
  private static func statusSymbol(_ state: String) -> String? {
    if state == "Syncing…" || state == "Will save after sync" { return "arrow.triangle.2.circlepath" }
    if state == AppConfig.sourceWord { return "chevron.left.slash.chevron.right" }
    return switch state {
    case "Saved": "checkmark.circle"
    case "Edited": "pencil.circle"
    case "Not saved": "exclamationmark.circle"
    case "Conflict: saved as a copy": "exclamationmark.triangle"
    default: nil
    }
  }

  // MARK: Focus mode

  /// The three parts of focus mode, each its own switch (View › Focus).
  enum FocusPart: CaseIterable { case hideChrome, paragraph, typewriter
    var key: String {
      switch self {
      case .hideChrome: AppConfig.focusKeys.hideChrome
      case .paragraph: AppConfig.focusKeys.paragraph
      case .typewriter: AppConfig.focusKeys.typewriter
      }
    }
    var fallback: Bool {
      switch self {
      case .hideChrome: AppConfig.focusDefaults.hideChrome
      case .paragraph: AppConfig.focusDefaults.paragraph
      case .typewriter: AppConfig.focusDefaults.typewriter
      }
    }
  }
  /// What entering focus mode turns on: the person's last choices, remembered on this Mac.
  func rememberedFocus(_ part: FocusPart) -> Bool {
    UserDefaults.standard.object(forKey: part.key) as? Bool ?? part.fallback
  }
  func focusPartOn(_ part: FocusPart) -> Bool {
    switch part {
    case .hideChrome: model.flags.chrome
    case .paragraph: model.flags.emphasis == "paragraph"
    case .typewriter: model.flags.typewriter
    }
  }
  /// Any part is on.
  var focusModeOn: Bool { FocusPart.allCases.contains(where: focusPartOn) || model.flags.emphasis != "off" }

  func toggleFocusMode() { if focusModeOn { leaveFocusMode() } else { enterFocusMode() } }
  func enterFocusMode() { applyFocus { rememberedFocus($0) } }
  func leaveFocusMode() { applyFocus { _ in false } }
  /// One switch: it also becomes what the next "Enter Focus Mode" turns on.
  func toggleFocus(_ part: FocusPart) {
    let next = !focusPartOn(part)
    UserDefaults.standard.set(next, forKey: part.key)
    applyFocus { $0 == part ? next : focusPartOn($0) }
  }
  /// Asks the page (the one that knows paragraph emphasis and typewriter scrolling) for what is wanted, and nothing else.
  private func applyFocus(_ wanted: (FocusPart) -> Bool) {
    let hide = wanted(.hideChrome), paragraph = wanted(.paragraph), typewriter = wanted(.typewriter)
    if model.flags.chrome != hide {
      expectChromeOff = !hide
      model.run("focus.chrome")
    }
    if (model.flags.emphasis == "paragraph") != paragraph || (!paragraph && model.flags.emphasis != "off") {
      model.run(paragraph ? "focus.paragraph" : "focus.\(model.flags.emphasis)")
    }
    if model.flags.typewriter != typewriter { model.run("focus.typewriter") }
  }

  /// Hides the sidebar, the list, the inspector and the toolbar, or puts back exactly what was showing.
  private func setChromeHidden(_ hidden: Bool) {
    guard let window else { return }
    closePopover()
    if hidden {
      guard chromeBefore == nil else { return }
      chromeBefore = ChromeLayout(sidebar: !(sidebar?.isCollapsed ?? true), list: !(noteList?.isCollapsed ?? true), inspector: !inspector.isCollapsed,
        toolbar: window.toolbar?.isVisible ?? true)
      editor.pageBelowToolbar = true
      showFocusToolbar(true, was: chromeBefore?.toolbar ?? true)
      collapseForFocus(sidebar: true, list: true, inspector: true)
    } else if let before = chromeBefore {
      chromeBefore = nil
      editor.pageBelowToolbar = false
      showFocusToolbar(false, was: before.toolbar)
      collapseForFocus(sidebar: !before.sidebar, list: !before.list, inspector: !before.inspector)
      adaptColumns()
    }
    editor.focus()
  }

  /// In focus mode the toolbar keeps one button, Leave Focus Mode, in the trailing place the inspector button has; the other
  /// items fade away with the system's own animation and come back the same way. Before macOS 15 (which cannot hide single
  /// items) the toolbar is hidden as a whole.
  private func showFocusToolbar(_ on: Bool, was visible: Bool) {
    guard let toolbar = window?.toolbar else { return }
    guard #available(macOS 15, *) else { return toolbar.isVisible = on ? false : visible }
    let leave = toolbar.items.firstIndex { $0.itemIdentifier == .leaveFocus }
    if on {
      if leave == nil { toolbar.insertItem(withItemIdentifier: .leaveFocus, at: toolbar.items.count) }
      toolbar.items.first { $0.itemIdentifier == .leaveFocus }?.isHidden = false
    } else if let leave {
      toolbar.items[leave].isHidden = true
      let gone = toolbar.items[leave]
      Task { [weak toolbar] in
        try? await Task.sleep(for: .seconds(Timing.focus))
        if let toolbar, !toolbar.items.contains(where: { $0.itemIdentifier == .leaveFocus && !$0.isHidden }), let at = toolbar.items.firstIndex(of: gone) { toolbar.removeItem(at: at) }
      }
    }
    for item in toolbar.items where !Self.staysInFocus.contains(item.itemIdentifier) { item.isHidden = on }
  }
  private static let staysInFocus: Set<NSToolbarItem.Identifier> = [.leaveFocus, .flexibleSpace, .space]
  /// True while the toolbar shows nothing but Leave Focus Mode (for the self-test).
  var toolbarShowsOnlyLeave: Bool {
    guard let toolbar = window?.toolbar else { return false }
    if #available(macOS 15, *) {
      return toolbar.items.contains { $0.itemIdentifier == .leaveFocus && !$0.isHidden }
        && toolbar.items.allSatisfy { Self.staysInFocus.contains($0.itemIdentifier) || $0.isHidden }
    }
    return !toolbar.isVisible
  }
  var toolbarIsShown: Bool {
    guard let toolbar = window?.toolbar else { return false }
    if #available(macOS 15, *) { return toolbar.isVisible && !toolbar.items.contains { $0.itemIdentifier == .leaveFocus } }
    return toolbar.isVisible
  }
  /// Changes the columns for focus mode. That is not the person's own choice of hidden columns, so it is not remembered.
  /// The columns move with the split view's own collapse; the page holds its own text width meanwhile.
  private func collapseForFocus(sidebar hideSidebar: Bool, list hideList: Bool, inspector hideInspector: Bool) {
    adaptation.on = true
    NSAnimationContext.runAnimationGroup({ _ in
      setCollapsed(sidebar, hideSidebar)
      setCollapsed(noteList, hideList)
      setInspector(!hideInspector)
    })
    DispatchQueue.main.async { [adaptation] in adaptation.on = false }
  }

  /// True while focus mode has the interface hidden.
  var isChromeHidden: Bool { chromeHidden }

  // MARK: Light, Dark, System

  /// Light, Dark or System: the menus and Settings both read this list.
  static let appearanceChoices: [(title: String, symbol: String, mode: String)] = [
    ("Light", "sun.max", "light"), ("Dark", "moon", "dark"), ("System", "circle.lefthalf.filled", "system"),
  ]
  static let appearanceDefault = "system"
  static var appearanceMode: String { UserDefaults.standard.string(forKey: AppConfig.appearanceModeKey) ?? appearanceDefault }
  static func applyAppearanceMode(_ mode: String) {
    NSApp.appearance = mode == "light" ? NSAppearance(named: .aqua) : mode == "dark" ? NSAppearance(named: .darkAqua) : nil
  }
  static func setAppearanceMode(_ mode: String) {
    UserDefaults.standard.set(mode, forKey: AppConfig.appearanceModeKey)
    applyAppearanceMode(mode)
  }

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
    if still { inspector.isCollapsed = !open } else { slide(inspector, collapsing: !open) }
  }
  /// Slides the columns as one animation while the page keeps its web view's width. Slides that overlap settle it once, with the last.
  private var slides = 0
  /// The inspector has been asked to slide and the page has not answered yet, so `isCollapsed` is still the old state.
  private var inspectorWaiting = false
  private func slide(_ item: NSSplitViewItem, collapsing: Bool) {
    // A second press before the slide starts would add the inspector's width twice.
    if item === inspector, inspectorWaiting { return }
    slides += 1
    // A column that has not been shown yet has no width: it opens at its narrowest.
    let width = max(item.viewController.view.frame.width, item === inspector ? item.minimumThickness : 0)
    let move = { [weak self] in
      Motion.columns({ item.animator().isCollapsed = collapsing }) {
        guard let self else { return }
        self.slides -= 1
        if self.slides == 0 { self.editor.settlePage() }
      }
    }
    guard item === inspector else {
      editor.slideSides(by: collapsing ? -width : width)
      return move()
    }
    // A closing panel waits for the page to paint the width it is about to uncover, but not for a page that never answers.
    inspectorWaiting = true
    let start = { [weak self] in
      guard let self, inspectorWaiting else { return }
      inspectorWaiting = false
      // The page's text and the inspector start together.
      editor.slideInspector(by: collapsing ? -width : width)
      move()
    }
    Task {
      await editor.holdPageWidth(gaining: collapsing ? width : 0)
      start()
    }
    Task {
      try? await Task.sleep(for: Motion.paintWait)
      start()
    }
  }
  /// Hides or shows a column, animated unless Reduce Motion (or a test run on a locked screen) asks for none.
  func setCollapsed(_ item: NSSplitViewItem?, _ collapsed: Bool) {
    guard let item, item.isCollapsed != collapsed else { return }
    var still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    #if SELF_TEST
    still = still || ProcessInfo.processInfo.environment["W1_UNATTENDED"] != nil
    #endif
    if still { item.isCollapsed = collapsed } else { slide(item, collapsing: collapsed) }
  }
  func show(_ pane: Pane) {
    if chromeHidden { chromeBefore?.inspector = false; expectChromeOff = true; model.run("focus.chrome") }
    model.pane = pane
    if isCompact {
      guard popoverKind != "inspector" || popover == nil else { return }
      present(Inspector(model: model, notes: library?.notes, window: self).frame(width: Metric.popover.width, height: Metric.popover.height), kind: "inspector", from: .inspectorButton)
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
  /// Find in the note, from the search button in the inspector's pane row.
  func searchInInspector() {
    if model.pane != .find || !inspectorVisible { openBeforeSearch = inspectorVisible }
    show(.find)
    model.searchFocus += 1
  }
  /// Too narrow for the note and the columns showing: the note list goes first, then the sidebar, and they come back when
  /// there is room again (unless the person had hidden them).
  private func adaptColumns() {
    guard let window, let sidebar, let noteList, !chromeHidden else { return }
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
    refreshListItems()
  }
  func windowDidResize(_ notification: Notification) {
    adaptColumns()
    refreshTitle()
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
    case "inspector": toggleInspector()
    case "commands": if let window { commandSearch.toggle(over: window) }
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
  /// Nil on the practice note, which has nothing to sync.
  var sync: SyncScreens? {
    didSet {
      library?.sidebar.sync = sync?.model
      editor.noticeAction = { [weak self] in self?.sync?.act($0) }
    }
  }

  func syncChanged() { refreshTitle() }

  func showSettings(_ pane: SettingsPane? = nil) {
    if settings == nil {
      settings = SettingsWindow.make(model, usesLibrary: library != nil, pane: pane, sync: sync) { [weak self] in self?.refresh() }
    } else if let pane {
      // The open window changes pane, so what was typed in it stays.
      settings?.select(pane)
    }
    settings?.showWindow(nil)
    settings?.window?.makeKeyAndOrderFront(nil)
  }

  // MARK: Toolbar

  /// Saved or Edited, as a small secondary label in the toolbar. The note's name is not here; it is the window's
  /// title, which is hidden visually and still read by the Window menu, Mission Control and VoiceOver.
  private let stateLabel = StateLabel(labelWithString: "")
  /// The save state as plain words (for the self-test); the label draws a symbol before them.
  private var stateWordValue = ""
  var stateWord: String { stateWordValue }
  /// The label frame in window coordinates (for the self-test).
  var stateSlot: CGRect { stateLabel.convert(stateLabel.bounds, to: nil) }
  /// The word count, shown while "Show word count" is on, a note is open and the window has room.
  private let wordLabel = NSTextField(labelWithString: "")
  /// The quiet dot between the save state and the word count.
  private let stateDot = NSTextField(labelWithString: "·")
  private lazy var stateItem: NSToolbarItem = {
    let item = NSToolbarItem(itemIdentifier: .saveState)
    configure(stateLabel)
    item.view = stateLabel
    item.label = "Save State"
    item.paletteLabel = "Save State"
    item.visibilityPriority = .standard
    return item
  }()
  private lazy var dotItem: NSToolbarItem = {
    let item = NSToolbarItem(itemIdentifier: .statusSeparator)
    configure(stateDot)
    stateDot.textColor = .tertiaryLabelColor
    stateDot.setAccessibilityHidden(true)
    item.view = stateDot
    item.label = "Separator"
    item.paletteLabel = "Separator"
    item.visibilityPriority = .low
    return item
  }()
  private lazy var wordItem: NSToolbarItem = {
    let item = NSToolbarItem(itemIdentifier: .wordCount)
    configure(wordLabel)
    item.view = wordLabel
    item.label = "Word Count"
    item.paletteLabel = "Word Count"
    item.visibilityPriority = .low
    return item
  }()
  private func configure(_ label: NSTextField) {
    label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    label.textColor = .secondaryLabelColor
    label.maximumNumberOfLines = 1
    label.cell?.wraps = false
    label.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
  }
  /// A symbol and its words in one plain label: the toolbar draws no glass around a text field.
  private static func status(_ words: String, symbol: String?) -> NSAttributedString {
    let value = NSMutableAttributedString()
    if let symbol, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(.init(pointSize: NSFont.smallSystemFontSize, weight: .regular)) {
      let attachment = NSTextAttachment()
      attachment.image = image
      value.append(NSAttributedString(attachment: attachment))
      value.append(NSAttributedString(string: "  "))
    }
    value.append(NSAttributedString(string: words, attributes: [
      .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.secondaryLabelColor,
    ]))
    return value
  }

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    // The standard space keeps the status off the list divider, the same gap the toolbar uses between items.
    (library == nil ? [] : [.toggleSidebar, .listTrackingSeparator]) + (library == nil ? [] : [.space, .saveState]) + [.flexibleSpace, .format, .init("task"), .insert, .options, .inspectorDivider, .flexibleSpace, .inspectorButton]
  }
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.toggleSidebar, .listTrackingSeparator, .saveState, .statusSeparator, .wordCount, .format, .insert, .options, .quickAppearance] + optional.map { .init($0) } + [.space, .flexibleSpace, .inspectorDivider, .inspectorButton]
  }
  /// The inspector button always stays, always last. So does the note's name, always first.
  func toolbarImmovableItemIdentifiers(_ toolbar: NSToolbar) -> Set<NSToolbarItem.Identifier> { [.inspectorButton, .inspectorDivider, .listTrackingSeparator, .saveState, .newNote, .newTask, .listViewOptions] }
  func toolbar(_ toolbar: NSToolbar, itemIdentifier: NSToolbarItem.Identifier, canBeInsertedAt index: Int) -> Bool {
    guard ListToolbar.allowsInsertion(of: itemIdentifier.rawValue, at: index, in: toolbar.items.map(\.itemIdentifier.rawValue),
      toggle: NSToolbarItem.Identifier.toggleSidebar.rawValue, divider: NSToolbarItem.Identifier.listTrackingSeparator.rawValue) else { return false }
    return itemIdentifier == .inspectorButton || index <= (toolbar.items.firstIndex { $0.itemIdentifier == .inspectorDivider } ?? toolbar.items.count)
  }
  func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
    switch id {
    case .listTrackingSeparator:
      return NSTrackingSeparatorToolbarItem(identifier: id, splitView: split.splitView, dividerIndex: 1)
    case .inspectorDivider:
      return NSTrackingSeparatorToolbarItem(identifier: id, splitView: split.splitView, dividerIndex: split.splitViewItems.count - 2)
    case .saveState: return stateItem
    case .statusSeparator: return dotItem
    case .wordCount: return wordItem
    case .newNote: return menu(id, AddMenu.title, "plus")
    case .listViewOptions: return menu(id, "View Options", "line.3.horizontal.decrease")
    case .newTask:
      return button(id, "New Task", "plus") { [weak self] in if let notes = self?.library?.notes { Task { await notes.startTask() } } }
    case .format: return button(id, "Text Styles", "textformat") { [weak self] in self?.showFormat() }
    case .quickAppearance: return button(id, "Quick Appearance", "paintbrush") { [weak self] in self?.showQuickAppearance() }
    case .inspectorButton: return button(id, "Inspector", "sidebar.trailing") { [weak self] in self?.model.run("inspector") }
    case .leaveFocus:
      let shortcut = MenuBuilder.shortcut(titled: ["Leave Focus Mode", "Enter Focus Mode"], in: NSApp.mainMenu)
      let item = button(id, "Leave Focus Mode", "arrow.down.right.and.arrow.up.left") { [weak self] in self?.leaveFocusMode() }
      if !shortcut.isEmpty { item.toolTip = "Leave Focus Mode (\(shortcut))" }
      return item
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
      if id.rawValue == "focus.chrome" { self?.toggleFocusMode() } else { self?.model.run(id.rawValue) }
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
    case AddMenu.title:
      menu.removeAllItems()
      guard let notes = library?.notes else { return }
      for item in AddMenu.items(notes, focusNote: { [weak self] in self?.editor.focus() }) { menu.addItem(item) }
    case "View Options":
      menu.removeAllItems()
      guard let library else { return }
      for item in ListViewMenu.items(library.sidebar, library.notes) { menu.addItem(item) }
    case "Insert":
      menu.removeAllItems()
      MenuBuilder.add(MenuBuilder.ids(model, "Insert") + ["", "link"], to: menu, model)
    case "Note Options":
      menu.removeAllItems()
      // The library's own commands (New Note, Search Notes, Recently Deleted) live in the sidebar; this menu is the note's.
      for item in MenuBuilder.noteActions(self, target: { [weak self] in [self?.library?.notes.openID].compactMap { $0 } }) where [MenuBuilder.renameNoteID, MenuBuilder.pinNoteID, MenuBuilder.deleteNoteID].contains(item.identifier) { menu.addItem(item) }
      menu.addItem(.separator())
      menu.addItem(ActionItem("Quick Appearance…") { [weak self] in self?.showQuickAppearance() })
      // Focus Mode is one switch here; its parts are in View › Focus.
      MenuBuilder.add(["find", "outline"], to: menu, model)
      if let notes = library?.notes, let id = notes.openID {
        for item in StickyMenu.items(id, stable: notes.openHasStableID, notes) { menu.addItem(item) }
      }
      MenuBuilder.add(["info", ""], to: menu, model)
      menu.addItem(MenuBuilder.focusItems(self)[0])
      menu.addItem(.separator())
      MenuBuilder.add(["codeLines", "source", "", "copyMarkdown", "pasteMarkdown"], to: menu, model)
      menu.addItem(.separator())
      menu.addItem(ActionItem("Customize Toolbar…") { [weak self] in self?.window?.runToolbarCustomizationPalette(nil) })
    default: break
    }
  }
  // MARK: Notes

  func newNote() { if let notes = library?.notes { Task { await notes.newNote(); editor.focus() } } }
  func newSticky() { if let notes = library?.notes { Task { await notes.newSticky(); editor.focus() } } }
  /// Where the keyboard is, as far as the note commands care.
  var commandFocus: CommandFocus {
    guard let field = window?.firstResponder as? NSView else { return .note }
    if let table = noteTable, field.isDescendant(of: table) { return .rows }
    if focusIsInList { return .aside }
    if let places = sidebar?.viewController.view, field.isDescendant(of: places) { return .aside }
    return .note
  }
  /// The notes a palette command was offered for, while it runs: the commands then read this, not the keyboard.
  private var paletteTarget: CommandTarget?
  /// What the note commands would act on right now, for the palette to keep.
  func captureCommandTarget() -> CommandTarget {
    let focus = commandFocus
    let hidden = focus != .note && (library?.notes.showingDeleted == true || library?.notes.showingTasks == true)
    return CommandTarget(focus: focus, selected: hidden ? [] : selectedNoteIDs, open: library?.notes.openID)
  }
  /// Runs a command chosen in the palette. A note command still acts on the notes it was offered for, under the name
  /// it was offered by; if those are gone, another note is open, or it would now do something else, nothing runs.
  func runPaletteCommand(_ item: NSMenuItem, offeredAs offered: String, target: CommandTarget) {
    guard let action = item.action else { return }
    if let item = item as? ActionItem, item.usesTarget {
      paletteTarget = target
      defer { paletteTarget = nil }
      guard let notes = library?.notes else { return }
      guard target.verdict(open: notes.openID, exists: notes.hasNote) == .run,
        item.validateMenuItem(item), CommandTarget.agrees(offered: offered, now: item.title)
      else {
        notes.notice = CommandTarget.staleMessage
        return
      }
      NSApp.sendAction(action, to: item.target, from: item)
      return
    }
    NSApp.sendAction(action, to: item.target, from: item)
  }
  /// The notes the note commands act on. Empty means no note command is offered.
  var commandNoteIDs: [String] {
    if let paletteTarget { return paletteTarget.ids }
    let focus = commandFocus
    // Recently Deleted has its own actions, on its entries only.
    if focus != .note, library?.notes.showingDeleted == true || library?.notes.showingTasks == true { return [] }
    return focus.targets(selected: selectedNoteIDs, open: library?.notes.openID)
  }
  /// The binder or book row under the keyboard.
  var selectedContainer: ContainerRow? {
    guard commandFocus == .rows, let table = noteTable, let coordinator = table.delegate as? NoteListCoordinator else { return nil }
    return coordinator.selectedContainer
  }
  func deleteNote(_ target: [String]? = nil) {
    guard let notes = library?.notes else { return }
    let ids = target ?? commandNoteIDs
    Task {
      if ids.count > 1 {
        await notes.deleteNotes(ids)
      } else if let id = ids.first {
        await notes.deleteNote(id)
      }
    }
  }
  /// The title belongs to the open note: only when that is the one target.
  func renameNote(_ target: [String]? = nil) {
    guard let open = library?.notes.openID, (target ?? commandNoteIDs) == [open] else { return }
    model.send("focusTitle")
  }

  /// Asks where to file the one note the command acts on, then moves it.
  func moveNote(_ target: [String]? = nil) {
    let ids = target ?? commandNoteIDs
    guard let notes = library?.notes, ids.count == 1, let id = ids.first else { return }
    // The open note's title only when it is the one being moved.
    let title = notes.notes.first { $0.meta.id == id }?.meta.title ?? (id == notes.openID ? notes.openTitle : "")
    library?.sidebar.moving = SidebarState.MoveRequest(id: id, title: title)
  }

  /// A book is created under the selected binder row, else the binder in view; its role is stored, so it shows while empty.
  func newBook() {
    guard let library else { return }
    let row = selectedContainer.flatMap { $0.isBook ? nil : $0.path }
    library.sidebar.askName(under: row ?? library.notes.newBookParent)
  }
  func newBinder() { library?.sidebar.askName(under: "", binder: true) }
  /// Whether every note the Pin command would act on is pinned.
  func isPinned(_ ids: [String]) -> Bool {
    guard let pinned = library?.notes.pinned else { return false }
    return !ids.isEmpty && ids.allSatisfy { pinned.contains($0) }
  }
  /// Every note can be pinned: one whose file has no id line is given that line when it is pinned.
  func canPin(_ ids: [String]) -> Bool { library != nil && !ids.isEmpty }
  var canPinTarget: Bool { canPin(commandNoteIDs) }
  /// "Pin Note"/"Pin Notes" for the menu, matching what the command acts on.
  func pinTitle(_ ids: [String]) -> String {
    (isPinned(ids) ? "Unpin " : "Pin ") + (ids.count > 1 ? "Notes" : "Note")
  }
  func togglePin(_ target: [String]? = nil) {
    guard let notes = library?.notes else { return }
    let ids = target ?? commandNoteIDs
    guard !ids.isEmpty else { return }
    let pin = !ids.allSatisfy { notes.pinned.contains($0) }
    Task { for id in ids { await notes.setPinned(id, pin) } }
  }
  func showOpenNoteInFinder() {
    guard let path = library?.notes.openPath, let url = library?.folder?.appending(path: path) else { return }
    NSWorkspace.shared.activateFileViewerSelecting([url])
  }
  /// True when the keyboard is in the list of notes (its search field or its rows), never decided by the pointer.
  var focusIsInList: Bool {
    guard let list = noteList?.viewController.view, let field = window?.firstResponder as? NSView else { return false }
    // The search field is in the header, which on macOS 26 is the list item's accessory, not inside its view.
    return field.isDescendant(of: list) || listBar.map(field.isDescendant(of:)) == true
  }
  /// The notes selected in the list, when the keyboard is in it (and never from the pointer alone).
  var selectedNoteIDs: [String] {
    guard focusIsInList, let list = noteList, !list.isCollapsed, let table = noteTable,
      let coordinator = table.delegate as? NoteListCoordinator
    else { return [] }
    return coordinator.selectedNoteIDs
  }
  /// The table of the list that is showing, wherever it sits in the column's view. The note list stays built under Tasks,
  /// hidden, so it is looked for first and hidden tables are passed over. A page drawn over the task list comes after it, so
  /// the search runs from the last view.
  private var noteTable: NSTableView? {
    guard let view = noteList?.viewController.view else { return nil }
    func table<T: NSTableView>(_ view: NSView, _ kind: T.Type) -> T? {
      view.isHidden ? nil : (view as? T) ?? view.subviews.reversed().lazy.compactMap { table($0, kind) }.first
    }
    return table(view, NoteTableView.self) ?? table(view, NSTableView.self)
  }
  /// Moves the keyboard to the open note's row in the list, if the list is showing.
  func focusListRow() {
    guard let list = noteList, !list.isCollapsed, let table = noteTable else { return }
    window?.makeFirstResponder(table)
  }
  func focusSearch() {
    guard let library else { return }
    if noteList?.isCollapsed == true { noteList?.isCollapsed = false }
    library.notes.hideDeletedIfShowing()
    library.sidebar.searchFocus += 1
  }
  /// View › Hide Note List: the list of notes, with the sidebar and the note as they are.
  func toggleNoteList() { setCollapsed(noteList, noteList?.isCollapsed == false) }
  func toggleInspector() { if inspectorVisible { closeInspector() } else { show(model.lastPane) } }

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

/// The save state in the toolbar. A click on it drags the window like the title bar behind it.
private final class StateLabel: NSTextField {
  override var mouseDownCanMoveWindow: Bool { true }
  override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

extension NSColor {
  convenience init?(hex: String) {
    guard hex.hasPrefix("#"), hex.count == 7, let value = Int(hex.dropFirst(), radix: 16) else { return nil }
    self.init(rgb: value)
  }
  /// An sRGB color from 0xRRGGBB.
  convenience init(rgb: Int) {
    self.init(srgbRed: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
  }
  var hex: String? {
    guard let color = usingColorSpace(.sRGB) else { return nil }
    return String(format: "#%02x%02x%02x", Int((color.redComponent * 255).rounded()), Int((color.greenComponent * 255).rounded()), Int((color.blueComponent * 255).rounded()))
  }
}
