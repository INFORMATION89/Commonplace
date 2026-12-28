import AppKit
import CommonplaceCore

/// The window Quick Sticky writes in. Command-Return is Done here, ahead of the page and the menu bar.
final class QuickPanel: NSPanel {
  var done: () -> Void = {}
  var model: EditorModel?
  override var canBecomeMain: Bool { false }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.charactersIgnoringModifiers == "\r", event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
      done()
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
  override func cancelOperation(_ sender: Any?) { performClose(sender) }
}

/// Quick Sticky (LIBRARY_UI "Mac Quick Sticky"): one small window over its own editor page, for a capture that goes
/// to Loose Notes. `QuickSession` holds the rules for the text; this is the window around it.
@MainActor final class QuickSticky: NSObject, NSWindowDelegate {
  private let notes: NotesModel
  private let store: any NoteStoring
  private let drafts: QuickDraftStore
  /// Brings the main window forward.
  var showMain: () -> Void = {}
  private let model = EditorModel()
  private let editor: EditorController
  private let transport: WebTransport
  private let panel: QuickPanel
  private var session: QuickSession?
  private var saving: Task<Void, Never>?
  /// The app to go back to.
  private var previous: NSRunningApplication?
  private var queue = QuickQueue()
  /// The person has been told the editor is silent, so asking again goes ahead.
  private var warned = false
  private let message = NSTextField(wrappingLabelWithString: "")
  private let colors = NSPopUpButton(frame: .zero, pullsDown: false)
  private let float = NSButton()

  init(notes: NotesModel, store: any NoteStoring, drafts: QuickDraftStore, pictures: AttachmentScheme) {
    self.notes = notes
    self.store = store
    self.drafts = drafts
    editor = EditorController(model: model, pictures: pictures)
    transport = WebTransport(model: model, reload: {})
    panel = QuickPanel(
      contentRect: NSRect(origin: .zero, size: Metric.quickSticky),
      styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
    super.init()
    build()
    transport.reload = { [weak self] in self?.editor.reloadPage() }
    editor.onPageEvent = { [weak self] in self?.received($0) }
    editor.onProcessEnded = { [weak self] in self?.pageStopped() }
    notes.papersChanged = { [weak self] in self?.repaint() }
    notes.claim = { [weak self] in await self?.handOver($0) }
    notes.writesReleased = { [weak self] in self?.saveAfterHold() }
    notes.saveBeforeHold = { [weak self] in await self?.saveBeforeHold() ?? true }
    // Once another window of the app is used, closing this one has no other app to go back to.
    NotificationCenter.default.addObserver(
      self, selector: #selector(windowBecameKey), name: NSWindow.didBecomeKeyNotification, object: nil)
  }

  private func build() {
    panel.model = model
    panel.done = { [weak self] in self?.done() }
    panel.delegate = self
    panel.title = "Quick Sticky"
    panel.titleVisibility = .hidden
    panel.titlebarAppearsTransparent = true
    panel.isReleasedWhenClosed = false
    panel.hidesOnDeactivate = false
    panel.isFloatingPanel = false
    panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    panel.contentMinSize = Metric.quickStickyMinimum

    float.setButtonType(.pushOnPushOff)
    float.bezelStyle = .accessoryBarAction
    float.image = NSImage(systemSymbolName: "pin", accessibilityDescription: "Float on Top")
    float.toolTip = "Float on Top"
    float.target = self
    float.action = #selector(toggleFloat)
    let accessory = NSTitlebarAccessoryViewController()
    accessory.view = float
    accessory.layoutAttribute = .trailing
    panel.addTitlebarAccessoryViewController(accessory)

    colors.menu?.addItem(NSMenuItem(title: "Use Inherited", action: nil, keyEquivalent: ""))
    colors.menu?.addItem(.separator())
    for paper in Sticky.papers {
      let item = NSMenuItem(title: paper.name, action: nil, keyEquivalent: "")
      item.image = StickyMenu.swatch(paper)
      item.representedObject = paper.id
      colors.menu?.addItem(item)
    }
    colors.target = self
    colors.action = #selector(chooseColor)
    colors.setAccessibilityLabel("Sticky Color")
    colors.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

    let place = NSTextField(labelWithString: "Loose Notes")
    place.textColor = .secondaryLabelColor
    place.lineBreakMode = .byTruncatingTail
    place.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    let open = NSButton(title: "Open in Commonplace", target: self, action: #selector(openInApp))
    let finish = NSButton(title: "Done", target: self, action: #selector(done))
    finish.toolTip = "Done (⌘Return)"
    let footer = NSStackView()
    footer.setViews([colors, place], in: .leading)
    footer.setViews([open, finish], in: .trailing)
    footer.spacing = Metric.gap
    message.textColor = .secondaryLabelColor
    message.font = .preferredFont(forTextStyle: .callout)
    message.isHidden = true

    let root = NSViewController()
    root.view = NSView(frame: NSRect(origin: .zero, size: Metric.quickSticky))
    root.addChild(editor)
    let stack = NSStackView(views: [editor.view, message, footer])
    stack.orientation = .vertical
    stack.spacing = Metric.gap
    stack.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: Metric.gap, right: 0)
    stack.translatesAutoresizingMaskIntoConstraints = false
    root.view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: root.view.safeAreaLayoutGuide.topAnchor),
      stack.bottomAnchor.constraint(equalTo: root.view.bottomAnchor),
      stack.leadingAnchor.constraint(equalTo: root.view.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: root.view.trailingAnchor),
      editor.view.widthAnchor.constraint(equalTo: stack.widthAnchor),
      message.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -2 * Metric.gap),
      footer.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -2 * Metric.gap),
    ])
    panel.contentViewController = root
    panel.setContentSize(Metric.quickSticky)
    panel.center()
  }

  // MARK: Showing

  /// The shortcut and File › Quick Sticky: the capture in progress, or the oldest unsaved one, or a new one.
  func invoke() {
    remember()
    if session != nil { return front() }
    present(queue.next(drafts.all(), openID: notes.openID))
  }

  var unfinished: [QuickDraft] { drafts.all().filter { $0.key != session?.capture.draft.key } }

  func resume(_ draft: QuickDraft) {
    remember()
    Task {
      // The one on screen keeps its own draft if it cannot be saved now.
      if let session {
        let outcome = await session.settle()
        guard self.session === session else { return }
        // Held: this capture stays, so it saves on release.
        if case .busy = outcome {
          report(outcome)
          return front()
        }
        switch session.closing(after: outcome, warned: warned) {
        case .end, .hide: break
        case .stay:
          warned = true
          report(outcome)
          return front()
        case .typing:
          show(outcome.message ?? QuickSession.stillSaving)
          saveSoon()
          return front()
        }
      }
      retire()
      present(draft)
    }
  }

  /// Writes are about to be held: what was typed goes into its note first. False when it could not.
  private func saveBeforeHold() async -> Bool {
    guard let session else { return true }
    saving?.cancel()
    let outcome = await session.settle()
    guard self.session === session else { return true }
    return report(outcome) && !session.isBehind
  }

  /// Writes were held: what waited is saved now. A closed window whose text is in the note ends its capture.
  private func saveAfterHold() {
    guard let session else { return }
    saving?.cancel()
    Task {
      let outcome = await session.settle()
      guard self.session === session else { return }
      let saved = report(outcome)
      if session.isBehind { return saveSoon() }
      // A sync may have changed or removed the note, with nothing unsaved here.
      let title = session.capture.draft.title ?? ""
      let reloaded = saved ? await session.reload() : .unchanged
      guard self.session === session else { return }
      if reloaded == .gone {
        hide()
        retire()
        notes.quickStickyGone(title)
        return await notes.refresh()
      }
      guard saved, !panel.isVisible else { return }
      retire()
      await notes.refresh()
    }
  }

  private func remember() {
    let front = NSWorkspace.shared.frontmostApplication
    if front != .current {
      previous = front
    } else if !panel.isKeyWindow {
      previous = nil
    }
  }

  @objc private func windowBecameKey(_ notification: Notification) {
    if notification.object as? NSWindow !== panel { previous = nil }
  }

  private func present(_ draft: QuickDraft?) {
    let capture = QuickCapture(store: store, drafts: drafts, restoring: draft)
    capture.wrote = { [weak self] id in self?.notes.noteWrittenElsewhere(id) }
    // The main editor already holds this note: it takes the text, and there is no second editor.
    if let id = draft?.noteID, id == notes.openID {
      if notes.refusedWhileHeld() {
        NSApp.activate()
        return showMain()
      }
      do { try capture.save() } catch {
        queue.hold(capture.draft.key)
        notes.notice = Notice(
          kind: .warning, title: "A Quick Sticky was not saved",
          message: "Its text is kept on this Mac, under File › Unfinished Quick Stickies.")
      }
      NSApp.activate()
      showMain()
      Task { await notes.refresh() }
      return
    }
    let next = QuickSession(capture: capture, page: transport) { [weak self] id, tint in
      self?.notes.markQuickSticky(id, tint: tint) ?? false
    }
    session = next
    repaint()
    show(nil)
    front()
    Task { await open(next) }
  }

  private func open(_ next: QuickSession) async {
    let opened = await next.open()
    guard session === next else { return }
    guard opened else { return show("The editor did not start. Close this window and try again.") }
    editor.focus()
    model.send("focus")
  }

  private func front() {
    // Key first, so activating the app does not hand the keyboard to another window on the way.
    panel.makeKeyAndOrderFront(nil)
    NSApp.activate()
    editor.focus()
  }

  private func hide() {
    // Read first: ordering out makes another window key, which forgets it.
    let back = previous
    panel.orderOut(nil)
    if NSApp.keyWindow == nil || NSApp.isActive { back?.activate() }
  }

  private func retire() {
    saving?.cancel()
    session = nil
    warned = false
    notes.quickStickyResolved()
  }

  private func show(_ text: String?) {
    message.stringValue = text ?? ""
    message.isHidden = text == nil
    if let text {
      NSAccessibility.post(
        element: panel, notification: .announcementRequested,
        userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
  }

  /// The window wears the paper and the page a light tint of it. `chosen` is a pick not stored yet.
  private func repaint(chosen: String?? = nil) {
    guard let session else { return }
    let draft = session.capture.draft
    let stored = draft.noteID.flatMap { notes.details.stickies[$0] }
    let tint = chosen ?? stored.map(\.tint) ?? draft.tint
    let sticky = notes.stickyPaper(tint: tint, note: draft.noteID)
    let index = tint == nil ? 0 : colors.itemArray.firstIndex { $0.representedObject as? String == sticky.paper.id } ?? 0
    colors.selectItem(at: index)
    // Converted to a note meanwhile: no paper.
    let converted = session.isMarked && stored == nil
    panel.backgroundColor = converted ? .windowBackgroundColor
      : NSColor.windowBackgroundColor.blended(withFraction: Metric.quickStickyWash, of: NSColor(hex: sticky.css) ?? .windowBackgroundColor)
    session.show(paper: converted ? nil : sticky.css)
  }

  // MARK: Text

  private func received(_ request: EditorModel.Request) {
    switch request {
    case .changed(let id, _): if id == session?.session { textChanged() }
    case .titled(let id): if id == session?.session { textChanged() }
    case .attach(let file):
      Task { await transport.attached(request: file.request, link: nil, message: "Open in Commonplace to add a file.") }
    case .complete(let id, let revision, let line, let text, let request):
      guard let session, id == session.session else { break }
      Task {
        switch await session.complete(revision: revision, line: line, text: text, request: request) {
        case .changed: break
        case .expired: show("That repeating task was not completed: the request waited too long. Check its box again.")
        case .refused: show("That repeating task was not completed. Change its dates in the text.")
        case .unanswered: show("The editor did not answer, so the task may or may not have been completed. Check its date.")
        }
      }
    case .chip: show("Open this note in Commonplace to change the task’s dates.")
    // Escape, once the page has closed its own menus.
    case .leave: close()
    default: break
    }
  }

  /// Kept privately at once; put in the note when typing pauses.
  private func textChanged() {
    guard let session else { return }
    typed += 1
    session.edited()
    saveSoon()
  }

  private func saveSoon() {
    guard let session else { return }
    saving?.cancel()
    saving = Task {
      await session.take()
      try? await Task.sleep(for: AppConfig.autosavePause)
      guard !Task.isCancelled, self.session === session else { return }
      report(await session.save())
    }
  }

  /// Says what went wrong, never naming the text in a log. True when nothing did.
  @discardableResult private func report(_ outcome: QuickSession.Outcome) -> Bool {
    show(outcome.message)
    if outcome.quitNotice == nil, session?.isBehind == false {
      warned = false
      notes.quickStickyResolved()
    }
    return outcome == .saved
  }

  private func pageStopped() {
    if session?.pageStopped() == true {
      show(QuickSession.lostMessage)
      notes.notice = Notice(kind: .warning, title: "Check your Quick Sticky", message: QuickSession.lostMessage)
    }
    editor.reloadPage()
    if let session { Task { await open(session) } }
  }

  // MARK: Commands

  @objc private func done() {
    finish { [weak self] _ in self?.hide() }
  }

  @objc private func openInApp() {
    finish { [weak self] id in
      guard let self else { return }
      panel.orderOut(nil)
      NSApp.activate()
      showMain()
      if let id { Task { await self.notes.openNote(id) } }
    }
  }

  /// Saves and ends the capture; on any trouble the window stays with its text.
  private func finish(_ then: @escaping (String?) -> Void) {
    guard let session else { return then(nil) }
    saving?.cancel()
    Task {
      let outcome = await session.settle()
      guard self.session === session else { return }
      let saved = report(outcome)
      if session.isBehind {
        show(outcome.message ?? QuickSession.stillSaving)
        return saveSoon()
      }
      guard saved else { return }
      let id = session.capture.draft.noteID
      retire()
      then(id)
      await notes.refresh()
    }
  }

  /// A saved capture ends here, so the next one is new. Otherwise it stays, with its text.
  private func close() {
    saving?.cancel()
    Task {
      guard let session else { return hide() }
      let outcome = await session.settle()
      guard self.session === session else { return }
      report(outcome)
      switch session.closing(after: outcome, warned: warned) {
      case .end:
        retire()
        hide()
        await notes.refresh()
      // The window stays, so the message is seen.
      case .stay: warned = true
      case .hide: hide()
      // The pending save was cancelled above.
      case .typing:
        show(outcome.message ?? QuickSession.stillSaving)
        saveSoon()
      }
    }
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    close()
    return false
  }

  /// The main editor is about to open this note.
  /// Nil when the main editor may open the note. Otherwise why the window keeps it: its text is not in the note yet.
  /// The reason says only what is true: that the text is still in the window, and that it may be missing words.
  private func handOver(_ id: String) async -> Notice? {
    guard let session, session.capture.draft.noteID == id else { return nil }
    saving?.cancel()
    let outcome = await session.settle()
    // Held: the window keeps the capture and saves it on release, and the note is not opened meanwhile.
    if case .busy = outcome {
      report(outcome)
      return NotesModel.busyNotice()
    }
    let told = outcome.handOverMessage.map {
      Notice(kind: .warning, title: "Check what you typed in Quick Sticky", message: $0)
    }
    // With the text in neither place, or typing not yet taken, the window keeps it.
    guard outcome.isKept, !session.isBehind else {
      report(outcome)
      // A silent page says so above; words it can still give are saved after a pause.
      if !outcome.isSilent { saveSoon() }
      return told
        ?? Notice(
          kind: .warning, title: "Quick Sticky is still saving this note",
          message: "Try again in a moment. What you typed is still in its window.")
    }
    // Anything not in the note stays in its draft, and is offered again.
    if let told { notes.notice = told }
    retire()
    panel.orderOut(nil)
    return nil
  }

  /// Changes reported by the page, over every capture: a quit looks at it to see typing that came after its save.
  private(set) var typed = 0

  /// Leaving the app or quitting. The notice is why a quit should wait, when words would be lost.
  @discardableResult func save() async -> Notice? {
    guard let session else { return nil }
    let settled = await session.settle()
    let outcome = session.forQuit(settled)
    report(outcome)
    // Held for words the page can still give: take them.
    if session.isBehind, !settled.isSilent { saveSoon() }
    return outcome.quitNotice
  }

  /// Puts the window in front, with its message.
  func reveal() {
    guard session != nil else { return }
    front()
  }

  @objc private func toggleFloat() {
    panel.level = float.state == .on ? .floating : .normal
  }

  @objc private func chooseColor() {
    guard let session, let item = colors.selectedItem else { return }
    let tint = item.representedObject as? String
    repaint(chosen: .some(tint))
    Task {
      await session.setTint(tint)
      // A note already marked keeps its stored choice until it is removed there.
      if tint == nil, let id = session.capture.draft.noteID { await notes.setTint(nil, of: id) }
    }
  }
}

/// File › Unfinished Quick Stickies: captures whose text is not in a note yet, each listed on its own.
@MainActor final class UnfinishedQuickStickies: NSObject, NSMenuDelegate {
  private let quick: () -> QuickSticky?
  init(_ quick: @escaping () -> QuickSticky?) { self.quick = quick }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    let drafts = quick()?.unfinished ?? []
    for draft in drafts {
      let name = draft.title ?? StickyLines.of(draft.body).first
      let item = ActionItem(name) { [quick] in quick()?.resume(draft) }
      item.everywhere = true
      menu.addItem(item)
    }
    if drafts.isEmpty {
      let none = NSMenuItem(title: "None", action: nil, keyEquivalent: "")
      none.isEnabled = false
      menu.addItem(none)
    }
  }
}
