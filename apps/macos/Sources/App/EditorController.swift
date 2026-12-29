import UniformTypeIdentifiers
import Quartz
import SwiftUI
import WebKit

/// Adds shared commands to WebKit's own context menu. Spelling, dictionary,
/// clipboard and services stay exactly as the system provides them.
final class WritingView: WKWebView {
  var extend: (NSMenu) -> Void = { _ in }
  /// With a transparent title bar the page's own layer shows above the first
  /// line. It takes the paper colour, so nothing but paper is ever seen there.
  override func updateLayer() {
    super.updateLayer()
    layer?.backgroundColor = underPageBackgroundColor.cgColor
  }
  override var underPageBackgroundColor: NSColor! { didSet { needsDisplay = true } }
  /// Not opaque, so the page's paper colour shows in the strip the toolbar covers, and the toolbar's
  /// glass stays translucent over it.
  override var isOpaque: Bool { false }
  private static let browser: Set<String> = ["WKMenuItemIdentifierReload", "WKMenuItemIdentifierGoBack", "WKMenuItemIdentifierGoForward",
    "WKMenuItemIdentifierOpenLinkInNewWindow", "WKMenuItemIdentifierDownloadLinkedFile", "WKMenuItemIdentifierOpenImageInNewWindow", "WKMenuItemIdentifierDownloadImage"]

  override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
    super.willOpenMenu(menu, with: event)
    for item in menu.items where Self.browser.contains(item.identifier?.rawValue ?? "") { menu.removeItem(item) }
    extend(menu)
  }
}

/// The writing pane behind the page. While focus mode holds the page narrower than the pane, its side bands are drawn in the
/// page's colour, and a click or scroll there goes to the page as one at its nearest edge.
final class PageView: NSView {
  weak var page: NSView?
  var paper: NSColor? { didSet { needsDisplay = true } }
  override var wantsUpdateLayer: Bool { true }
  override func updateLayer() { layer?.backgroundColor = paper?.cgColor }
  override func mouseDown(with event: NSEvent) { forward(event) { $0.mouseDown(with: $1) } }
  override func mouseDragged(with event: NSEvent) { forward(event) { $0.mouseDragged(with: $1) } }
  override func mouseUp(with event: NSEvent) { forward(event) { $0.mouseUp(with: $1) } }
  override func scrollWheel(with event: NSEvent) { page?.scrollWheel(with: event) }

  private func forward(_ event: NSEvent, to send: (NSView, NSEvent) -> Void) {
    guard let page else { return }
    let box = page.convert(page.bounds, to: nil).intersection(convert(bounds, to: nil))
    var point = event.locationInWindow
    point.x = min(max(point.x, box.minX + Metric.bandClickInset), box.maxX - Metric.bandClickInset)
    guard let moved = NSEvent.mouseEvent(with: event.type, location: point, modifierFlags: event.modifierFlags, timestamp: event.timestamp,
      windowNumber: event.windowNumber, context: nil, eventNumber: event.eventNumber, clickCount: event.clickCount, pressure: event.pressure)
    else { return }
    if event.type == .leftMouseDown { window?.makeFirstResponder(page) }
    send(page, moved)
  }
}

/// Owns the writing area and everything anchored to a place in the text.
final class EditorController: NSViewController, WKNavigationDelegate, WKScriptMessageHandler, NSPopoverDelegate {
  let model: EditorModel
  private(set) var web: WritingView!
  private let page = Bundle.main.url(forResource: "index", withExtension: "html")
  let slash = SlashModel()
  private(set) lazy var tools: FloatingPanel = {
    let panel = FloatingPanel(SelectionTools(model: model), shape: Capsule())
    panel.fadesOut = true
    return panel
  }()
  /// The "/" command list: real glass in a panel that never takes the keyboard, so the note keeps the caret and the typing.
  private(set) lazy var slashPanel: FloatingPanel = {
    let panel = FloatingPanel(SlashList(model: model, slash: slash), shape: RoundedRectangle(cornerRadius: Metric.slash.corner, style: .continuous))
    panel.easesResize = true
    return panel
  }()
  /// Leaving the window (another window or app in front) takes the list away.
  private var slashWatch: NSObjectProtocol?
  private(set) var linkPopover: NSPopover?
  /// Every transient message of the app, drawn over the writing area so it shows with the note list hidden or in focus mode.
  var messages = MessageCenter() { didSet { installNotices() } }
  /// What the Undo in a message does.
  var undo: () async -> Void = {}
  /// What a sync message offers: Review, Sign in again or Restore.
  var noticeAction: (Notice.Action) -> Void = { _ in }
  /// What the button that shows a message's note does, and what it is called.
  var reveal: (String) async -> Void = { _ in }
  var showPlaceTitle: (String) -> String = { _ in "Show" }
  private var noticeHost: NSView?
  /// How many messages the page has sent, so a caller can tell whether it explained a refusal.
  private var notices = 0
  /// The page's own colour, for everything drawn to match it.
  var paper: NSColor? {
    didSet { if let paper { web.underPageBackgroundColor = paper; (view as? PageView)?.paper = paper } }
  }
  private let files = TemporaryFiles()
  private var previewed: URL?
  /// Requests that belong to the window: panels, toolbar and settings.
  var present: (String) -> Void = { _ in }
  var isReady: () -> Void = {}
  /// What the page reports about the open note (docs/specs/EDITOR_HOST.md), and the end of its process.
  var onPageEvent: (EditorModel.Request) -> Void = { _ in }
  var onProcessEnded: () -> Void = {}
  /// Said in the middle of the window while no note is open.
  private let emptyNote = NSTextField(labelWithString: "No note open.\nPress ⌘N to write one.")
  var isEmpty = false { didSet { emptyNote.isHidden = !isEmpty } }
  /// Serves the library's pictures. Present when the page works on a library; absent for the self-test's practice notes.
  private let pictures: AttachmentScheme?

  init(model: EditorModel, pictures: AttachmentScheme?) {
    self.model = model
    self.pictures = pictures
    super.init(nibName: nil, bundle: nil)
  }
  required init?(coder: NSCoder) { nil }

  /// The web view reaches from the split view's left edge to the pane's right one, clipped by the pane, and the page is
  /// told what lies over its left (`covered`). A sidebar or note list that slides then never changes the web view, which
  /// would show one frame of its old layout at the new width.
  private var startsAtPane: NSLayoutConstraint?
  private var startsAtWindow: NSLayoutConstraint?
  private var endsAtPane: NSLayoutConstraint?
  private var heldWidth: NSLayoutConstraint?
  /// The sidebar or note list is sliding, and the page has been told where it will end up.
  private var slidingSides = false
  /// Counts inspector slides, so that a settling one gives way to a newer one.
  private var holds = 0

  override func viewDidAppear() {
    super.viewDidAppear()
    var split = view.superview
    while let above = split, !(above is NSSplitView) { split = above.superview }
    guard let split, startsAtWindow?.isActive != true else { return }
    startsAtPane?.isActive = false
    startsAtWindow = web.leftAnchor.constraint(equalTo: split.leftAnchor)
    startsAtWindow?.isActive = true
    view.needsLayout = true
  }
  private var paneStart: CGFloat {
    guard startsAtWindow?.isActive == true, let split = startsAtWindow?.secondItem as? NSView else { return 0 }
    return max(0, view.convert(NSPoint.zero, to: split).x)
  }
  /// A sidebar or note list begins to slide and will move the pane's left edge by `delta`. The page eases there meanwhile.
  func slideSides(by delta: CGFloat) {
    guard isViewLoaded, startsAtWindow?.isActive == true else { return }
    slidingSides = true
    model.coveredLeft = max(0, model.coveredLeft + delta)
  }
  /// The inspector begins to slide and will change the pane's width by `-delta`. The page, holding one width, eases there
  /// meanwhile.
  func slideInspector(by delta: CGFloat) {
    guard isViewLoaded, let heldWidth else { return }
    let right = max(0, heldWidth.constant - (view.bounds.width + paneStart - delta))
    Task { await model.cover(right: right) }
  }
  /// While the inspector slides, the page's web view keeps one width. `gaining` is what a closing inspector
  /// gives the pane: the page takes it behind the inspector, once it has been told to keep its layout width.
  func holdPageWidth(gaining: CGFloat) async {
    guard isViewLoaded, web.frame.width > 0 else { return }
    holds += 1
    let held = heldWidth ?? web.widthAnchor.constraint(equalToConstant: web.frame.width)
    if heldWidth == nil { endsAtPane?.isActive = false; held.isActive = true; heldWidth = held }
    guard gaining > 0 else { return }
    if model.coveredRight == 0 { await model.cover(right: Metric.holdCovered) }
    guard heldWidth === held else { return }
    held.constant = max(held.constant, view.bounds.width + paneStart + gaining)
    view.layoutSubtreeIfNeeded()
    await model.cover(right: model.coveredRight)
  }
  /// The columns have stopped. The sides are sent as they are, and a held page, once at rest, takes the pane's width,
  /// which changes nothing on screen.
  func settlePage() {
    slidingSides = false
    model.coveredLeft = paneStart
    guard let heldWidth else { return }
    let slide = holds
    Task {
      await model.cover(right: max(0, heldWidth.constant - (view.bounds.width + paneStart)))
      guard slide == holds, self.heldWidth === heldWidth else { return }
      heldWidth.isActive = false
      self.heldWidth = nil
      endsAtPane?.isActive = true
      view.layoutSubtreeIfNeeded()
      await model.cover(right: 0)
    }
  }

  override func loadView() {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
    configuration.userContentController.add(WeakHandler(self), name: "commonplace")
    if let pictures {
      // The page starts with no notes and takes them from the app; its pictures come from the app's own address.
      configuration.userContentController.addUserScript(
        WKUserScript(source: "window.commonplaceLibrary = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
      configuration.setURLSchemeHandler(pictures, forURLScheme: AppConfig.attachmentScheme)
    }
    web = WritingView(frame: .zero, configuration: configuration)
    web.navigationDelegate = self
    web.allowsLinkPreview = false
    web.extend = { [weak self] in self?.extend($0) }
    web.translatesAutoresizingMaskIntoConstraints = false
    let view = PageView()
    view.wantsLayer = true
    view.page = web
    view.paper = paper
    view.addSubview(web)
    emptyNote.alignment = .center
    emptyNote.font = .preferredFont(forTextStyle: .title3)
    emptyNote.textColor = .secondaryLabelColor
    emptyNote.isHidden = true
    emptyNote.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(emptyNote)
    NSLayoutConstraint.activate([emptyNote.centerXAnchor.constraint(equalTo: view.centerXAnchor), emptyNote.centerYAnchor.constraint(equalTo: view.centerYAnchor)])
    // Text scrolls beneath the floating toolbar where the system draws its own edge
    // effect. Earlier systems keep the text below the toolbar. In focus mode (`pageBelowToolbar`) the page starts below it.
    topOnSafeArea = web.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor)
    topOnEdge = web.topAnchor.constraint(equalTo: view.topAnchor)
    var top: NSLayoutConstraint = topOnSafeArea
    if #available(macOS 26, *) { top = topOnEdge }
    let start = web.leftAnchor.constraint(equalTo: view.leftAnchor)
    startsAtPane = start
    let end = web.rightAnchor.constraint(equalTo: view.rightAnchor)
    // Below required: the page never sizes the pane.
    end.priority = .dragThatCannotResizeWindow
    endsAtPane = end
    view.clipsToBounds = true
    NSLayoutConstraint.activate([
      top, web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      start, end,
    ])
    self.view = view
    installNotices()
    // WebKit insets the page under a toolbar by itself and draws a line and a flat fill there. Setting the inset
    // once, to anything but zero, stops that; the page keeps its own text clear with `covered`.
    if #available(macOS 26, *) {
      web.obscuredContentInsets.top = 1
      web.obscuredContentInsets.top = 0
    }
    model.web = web
    model.received = { [weak self] in self?.handle($0) }
    load()
  }
  private func installNotices() {
    noticeHost?.removeFromSuperview()
    noticeHost = nil
    guard isViewLoaded else { return }
    let content = NSHostingView(rootView: NoticeBar(messages: messages, undo: { [weak self] in await self?.undo() },
      reveal: { [weak self] in await self?.reveal($0) },
      act: { [weak self] in self?.noticeAction($0) }, showPlaceTitle: { [weak self] in self?.showPlaceTitle($0) ?? "Show" }, present: { [weak self] in self?.presentNotice($0) }))
    // The system's glass capsule (the standard material before macOS 26) around the line.
    let shell = Glass.shell(around: content, corner: Metric.noticeHeight / 2, fitsContent: true)
    let host = NoticeHost(around: shell, messages: messages)
    // Keyboard focus inside the capsule holds it the same way.
    messages.pointerIsOver = { [weak host] in host?.hasPointer == true || host?.hasFocus == true }
    let bottom = host.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -Metric.noticeRest)
    noticeBottom = bottom
    host.isHidden = messages.current == nil
    host.alphaValue = messages.current == nil ? 0 : 1
    view.addSubview(host)
    NSLayoutConstraint.activate([
      host.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      // Bottom centre, in the one place every message has.
      bottom,
      host.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -4 * Metric.gap),
    ])
    noticeHost = host
  }
  private var noticeBottom: NSLayoutConstraint?
  /// A message comes in with a fade and a small rise, and goes with a shorter fade; with Reduce Motion it only fades.
  private func presentNotice(_ show: Bool) {
    guard let host = noticeHost, let bottom = noticeBottom else { return }
    let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    if show {
      host.isHidden = false
      if !still, host.alphaValue == 0 { bottom.constant = -Metric.noticeRest + Metric.noticeRise }
      view.layoutSubtreeIfNeeded()
      NSAnimationContext.runAnimationGroup { context in
        context.duration = Timing.messageIn
        context.allowsImplicitAnimation = true
        host.animator().alphaValue = 1
        bottom.animator().constant = -Metric.noticeRest
      }
    } else {
      NSAnimationContext.runAnimationGroup({ context in
        context.duration = Timing.messageOut
        host.animator().alphaValue = 0
      }, completionHandler: { [weak host, weak self] in
        MainActor.assumeIsolated { if self?.messages.current == nil { host?.isHidden = true } }
      })
    }
  }
  private var topOnSafeArea: NSLayoutConstraint!
  private var topOnEdge: NSLayoutConstraint!
  /// Focus mode (macOS 26): the page starts below the toolbar, so no text goes under it and the system draws no edge effect
  /// there (it showed a lighter strip across the top while the page was scrolled). Otherwise the text scrolls under the toolbar.
  var pageBelowToolbar = false {
    didSet {
      guard #available(macOS 26, *), isViewLoaded, pageBelowToolbar != oldValue else { return }
      topOnEdge.isActive = !pageBelowToolbar
      topOnSafeArea.isActive = pageBelowToolbar
      view.needsLayout = true
    }
  }
  override func viewDidLayout() {
    super.viewDidLayout()
    // The page runs under the toolbar and keeps its own text clear of it.
    if #available(macOS 26, *) { model.coveredTop = pageBelowToolbar ? 0 : view.safeAreaInsets.top }
    if !slidingSides { model.coveredLeft = paneStart }
  }
  func load() {
    slashPanel.hide()
    guard let page else { return fail() }
    web.loadFileURL(page, allowingReadAccessTo: page)
  }
  /// Starts the page afresh, after it stopped or stopped answering.
  func reloadPage() {
    model.reloading()
    load()
  }
  func focus() { view.window?.makeFirstResponder(web) }
  var hasFocus: Bool { (view.window?.firstResponder as? NSView)?.isDescendant(of: web) == true }

  // MARK: Places

  /// A rectangle reported by the page, in the web view's coordinates.
  func local(_ rect: ClientRect) -> NSRect {
    NSRect(x: rect.left, y: rect.top, width: max(1, rect.right - rect.left), height: rect.bottom - rect.top)
  }
  private func screen(_ rect: NSRect) -> NSRect { view.window?.convertToScreen(web.convert(rect, to: nil)) ?? .zero }
  /// Under the start of the "/" text, or above it when there is no room below, and never over the line being typed or the
  /// toolbar. When neither side holds every match it shows fewer rows and scrolls; with room for none it is hidden (the
  /// page still offers the rows then, which is why `SlashPlacement` gives up only when not even one row fits).
  private func placeSlash(at caret: NSRect) {
    guard let window = view.window else { return slashPanel.hide() }
    if slashWatch == nil {
      slashWatch = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.slashPanel.hide() }
      }
    }
    let line = screen(caret)
    // The list may run past the window's bottom and sides, as a menu does, but not above the visible text: the toolbar stays clear.
    var area = visibleText
    if let screenArea = window.screen?.visibleFrame {
      let top = min(area.maxY, screenArea.maxY)
      area = NSRect(x: screenArea.minX, y: screenArea.minY, width: screenArea.width, height: top - screenArea.minY)
    }
    guard area.height > 0 else { return slashPanel.hide() }
    // The side is chosen when the list opens and kept while it is open, so it never slides across the line being typed.
    guard let choice = SlashPlacement.choose(below: line.minY - Metric.gap - area.minY, above: area.maxY - line.maxY - Metric.gap,
      matches: slash.count, maxRows: Metric.slash.rows, row: slash.rowHeight, chrome: 2 * Metric.slash.inset,
      keptAbove: slashPanel.isShown ? slashAbove : nil)
    else { return slashPanel.hide() }
    slashAbove = choice.above
    slash.rows = choice.rows
    slashPanel.show(beside: line, within: area, above: choice.above, leading: true, over: window,
      glass: SlashList.glassSize(rows: min(slash.count, slash.rows), row: slash.rowHeight), eases: !choice.moved)
  }
  /// The side the open "/" list is on.
  private var slashAbove: Bool?
  private var visibleText: NSRect {
    var area = web.bounds
    area.origin.x += model.coveredLeft
    area.size.width -= model.coveredLeft
    area.origin.y += model.coveredTop
    area.size.height -= model.coveredTop
    return screen(area)
  }
  private func place(_ panel: FloatingPanel, _ rect: ClientRect?, above: Bool, leading: Bool) {
    guard let rect, let window = view.window else { return panel.hide() }
    panel.show(beside: screen(local(rect)), within: visibleText, above: above, leading: leading, over: window)
  }

  // MARK: Task choices

  /// The right-click menu's date, reminder and repeat items for the clicked line, at a place in the web view.
  var taskItems: (ContextTarget, NSRect, NSView) -> [NSMenuItem] = { _, _, _ in [] }

  func showChoices(_ item: NoteTask, field: TaskChoiceField, at rect: ClientRect, notes: NotesModel) {
    TaskChoicePopUp.show(item, field: field, beside: local(rect), of: web, notes: notes)
  }

  // MARK: Requests from the page

  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    guard message.frameInfo.isMainFrame, message.webView === web else { return }
    model.receive(message.body)
  }
  private func handle(_ request: EditorModel.Request) {
    switch request {
    case .ready:
      isReady()
      onPageEvent(request)
    // The link form stands alone: the bar waits until it has closed.
    case .tools(let rect): place(tools, linkPopover == nil ? rect : nil, above: true, leading: false)
    case .slash(let items, let index, let rect):
      // Only a new list or row is announced; the list following a scroll is not.
      let changed = !slashPanel.isShown || slash.notes != nil || slash.items.map(\.id) != items.map(\.id) || slash.index != index
      slash.items = items
      slash.notes = nil
      slash.query = nil
      slash.index = index
      if let rect, !items.isEmpty { placeSlash(at: local(rect)) } else { slashPanel.hide() }
      if changed, let command = items.indices.contains(index) ? items[index] : nil {
        NSAccessibility.post(element: web as Any, notification: .announcementRequested,
          userInfo: [.announcement: command.name, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
      }
    case .mentionList(let notes, let index, let query, let rect):
      let changed = !slashPanel.isShown || slash.notes != notes || slash.index != index
      slash.items = []
      slash.notes = notes
      slash.query = query
      slash.index = index
      if let rect { placeSlash(at: local(rect)) } else { slashPanel.hide() }
      if changed, rect != nil {
        let spoken = notes.indices.contains(index) ? "\(notes[index].title), \(notes[index].place)" : "No matching notes"
        NSAccessibility.post(element: web as Any, notification: .announcementRequested,
          userInfo: [.announcement: spoken, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
      }
    case .mention: onPageEvent(request)
    case .link(let draft): edit(draft)
    case .languages(let position, let current, let rect): chooseLanguage(position, current, local(rect))
    case .sizes(let position, let width, let choices, let rect): chooseSize(position, width, choices, local(rect))
    case .copy(let text):
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(text, forType: .string)
    case .paste(let command):
      if let text = NSPasteboard.general.string(forType: .string) { model.run(command, args: ["text": text]) }
    case .preview(let source): preview(source)
    case .stored(let source, let data): files.store(source, data)
    case .asset(let extensions, let limit): chooseFiles(extensions, limit)
    case .open(let url): if ["http", "https", "mailto"].contains(url.scheme?.lowercased()) { NSWorkspace.shared.open(url) }
    case .notice(let text): notices += 1; say(text)
    case .present(let id): present(id)
    case .bindings: model.stateChanged()
    case .leave: onPageEvent(request)
    case .changed, .titled, .looks, .attach, .complete, .chip: onPageEvent(request)
    }
  }
  private func say(_ text: String) {
    messages.show(Notice(kind: .info, title: text, message: ""))
  }

  /// Returns the keyboard to the note after a list or form closes, unless the person has already moved it elsewhere in the window.
  private func takeBackKeyboard() {
    guard let window = view.window, hasFocus || window.firstResponder === window else { return }
    window.makeKey()
    focus()
  }

  private func edit(_ draft: LinkDraft) {
    tools.hide()
    slashPanel.hide()
    let popover = NSPopover()
    // Stays while another app is in front, so an address opened from here does not cost what was typed.
    popover.behavior = .semitransient
    popover.delegate = self
    let form = LinkForm(draft: draft) { [weak self, weak popover] action in
      guard let self else { return false }
      switch action {
      case .save(let text, let url):
        let said = notices
        let saved = await model.call("link", ["text": text, "url": url, "from": draft.from, "to": draft.to]) as? Bool == true
        // A refusal the page explained itself needs no second message; a silent one is the address.
        if !saved { return notices != said }
      // The same route as a click on a link in the note. The form stays, with nothing saved.
      case .open(let url):
        model.received(.open(url))
        return true
      case .perform(let name): await model.call("linkAction", ["action": name, "position": draft.from])
      case .cancel: break
      }
      popover?.close()
      return true
    }
    let host = NSHostingController(rootView: form)
    host.sizingOptions = .preferredContentSize
    popover.contentSize = host.view.fittingSize
    popover.contentViewController = host
    linkPopover = popover
    popover.show(relativeTo: draft.rect.map(local) ?? visibleText, of: web, preferredEdge: .maxY)
  }
  func popoverDidClose(_ notification: Notification) {
    linkPopover = nil
    takeBackKeyboard()
  }

  private func chooseLanguage(_ position: Int, _ current: String, _ rect: NSRect) {
    let menu = NSMenu()
    for language in model.languages {
      let item = ActionItem(language.label) { [model] in model.send("language", ["position": position, "language": language.id]) }
      item.state = language.id == current ? .on : .off
      menu.addItem(item)
    }
    menu.popUp(positioning: menu.items.first { $0.state == .on }, at: NSPoint(x: rect.minX, y: rect.maxY), in: web)
  }
  /// A picture's width: Automatic, then the named sizes the page offers.
  private func chooseSize(_ position: Int, _ current: Int?, _ choices: [SizeChoice], _ rect: NSRect) {
    let menu = NSMenu()
    for choice in choices {
      let item = ActionItem(choice.label) { [model] in model.send("imageWidth", ["position": position, "width": choice.width as Any? ?? NSNull()]) }
      item.state = choice.width == current ? .on : .off
      menu.addItem(item)
    }
    menu.popUp(positioning: menu.items.first { $0.state == .on }, at: NSPoint(x: rect.minX, y: rect.maxY), in: web)
  }
  /// The system's own file panel. The page decides what is accepted; the copy
  /// stays temporary. A file over the limit is not even read.
  private func chooseFiles(_ extensions: [String], _ limit: Int) {
    guard let window = view.window else { return }
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.allowedContentTypes = extensions.compactMap { UTType(filenameExtension: $0) }
    panel.prompt = "Attach"
    panel.message = pictures == nil ? "A copy is kept until you quit." : "A copy is kept in the library's attachments folder."
    panel.beginSheetModal(for: window) { [weak self] response in
      MainActor.assumeIsolated {
        guard response == .OK else { return }
        let urls = panel.urls
        // One after another, so they arrive in the order chosen.
        Task { for url in urls { await self?.attach(url, limit: limit) } }
      }
    }
  }
  func attach(_ url: URL, limit: Int) async {
    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    // Too large: the page refuses it by size alone and says why.
    guard size <= limit, let data = try? Data(contentsOf: url) else { _ = await model.call("attachTooLarge", ["name": url.lastPathComponent, "size": size]); return }
    let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? ""
    _ = await model.call("attach", ["name": url.lastPathComponent, "type": type, "data": data.base64EncodedString()])
  }

  // MARK: Context menu

  private func extend(_ menu: NSMenu) {
    let target = model.context
    guard target.editor, !model.flags.source else { return }
    // What was clicked comes first: the link's actions lead the menu, the text actions follow.
    if let position = target.link {
      // A mention whose note is gone offers another note, or the words alone.
      let actions = switch target.mention {
      case "missing": [("Choose Another Note…", "choose"), ("Turn into Plain Text", "remove")]
      case "found": [("Open Note", "open"), ("Copy Link", "copy"), ("Turn into Plain Text", "remove")]
      default: [("Open Link", "open"), ("Copy Link", "copy"), ("Edit Link…", "edit"), ("Remove Link", "remove")]
      }
      for (offset, (title, action)) in actions.enumerated() {
        menu.insertItem(ActionItem(title) { [model] in model.send("linkAction", ["action": action, "position": position]) }, at: offset)
      }
      menu.insertItem(.separator(), at: actions.count)
    }
    var items: [NSMenuItem] = []
    if let position = target.picture {
      items.append(ActionItem(target.asFile == true ? "Show as Picture" : "Show as File") { [model] in model.send("run", ["id": "pictureForm", "args": ["position": position]]) })
      if target.asFile != true {
        items.append(ActionItem("Image Size…") { [model] in model.send("run", ["id": "imageSize", "args": ["position": position]]) })
      }
      items.append(.separator())
    }
    var task: [NSMenuItem] = []
    if let position = target.task {
      task.append(ActionItem(MenuBuilder.tasksTitle(tagged: target.tagged == true), symbol: Symbol.names["tasksTag"]) { [model] in
        model.send("run", ["id": "tasksTag", "args": ["position": position]])
      })
    }
    let pointer = web.convert(view.window?.mouseLocationOutsideOfEventStream ?? .zero, from: nil)
    task += taskItems(target, NSRect(origin: pointer, size: NSSize(width: 1, height: 1)), web)
    if !task.isEmpty { items += task + [.separator()] }
    if target.table && model.inTable { items += MenuBuilder.tableItems(model, line: target.tableLine) + [.separator()] }
    items += [MenuBuilder.submenu("Format", MenuBuilder.ids(model, "Format"), model),
      MenuBuilder.submenu("Paragraph", MenuBuilder.ids(model, "Paragraph"), model), MenuBuilder.submenu("Insert", MenuBuilder.ids(model, "Insert"), model), .separator()]
    // After the system's spelling and lookup items, before its clipboard group.
    let copy = menu.items.firstIndex { $0.identifier?.rawValue == "WKMenuItemIdentifierCopy" || $0.identifier?.rawValue == "WKMenuItemIdentifierPaste" } ?? 0
    for (offset, item) in items.enumerated() { menu.insertItem(item, at: copy + offset) }
  }

  // MARK: Quick Look

  private func preview(_ source: String) {
    guard let url = files.url(for: source), let panel = QLPreviewPanel.shared() else { return }
    previewed = url
    if panel.isVisible { panel.reloadData() } else { panel.makeKeyAndOrderFront(nil) }
  }
  // Quick Look calls these on the main thread, but its headers do not say so.
  override nonisolated func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { MainActor.assumeIsolated { previewed != nil } }
  override nonisolated func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
    MainActor.assumeIsolated { QLPreviewPanel.shared()?.dataSource = self }
  }
  override nonisolated func endPreviewPanelControl(_ panel: QLPreviewPanel!) { MainActor.assumeIsolated { previewed = nil } }

  // MARK: Page safety

  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
    action.targetFrame?.isMainFrame == true && action.request.url == page && [.other, .reload].contains(action.navigationType) ? .allow : .cancel
  }
  // With a library the app reloads the page and reopens the note from disk; the practice notes cannot be recovered.
  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { pictures == nil ? fail() : onProcessEnded() }
  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail() }
  func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
    if (error as? URLError)?.code != .cancelled { fail() }
  }
  private func fail() {
    tools.hide()
    slashPanel.hide()
    guard let window = view.window else { return }
    let alert = NSAlert()
    alert.messageText = pictures == nil ? "The practice note stopped" : "The editor could not start"
    alert.informativeText = pictures == nil ? "Its temporary edits cannot be recovered. You can start again with the original samples."
      : "Nothing was changed in your notes. Quit and open Commonplace again."
    alert.addButton(withTitle: pictures == nil ? "Restart Samples" : "Try Again")
    alert.addButton(withTitle: "Quit")
    alert.beginSheetModal(for: window) { [weak self] in $0 == .alertFirstButtonReturn ? self?.load() : NSApp.terminate(nil) }
  }
}

extension EditorController: @preconcurrency QLPreviewPanelDataSource {
  func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { previewed == nil ? 0 : 1 }
  func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! { previewed as NSURL? }
}

private final class WeakHandler: NSObject, WKScriptMessageHandler {
  weak var target: WKScriptMessageHandler?
  init(_ target: WKScriptMessageHandler) { self.target = target }
  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    target?.userContentController(controller, didReceive: message)
  }
}

/// Copies for Quick Look in a private temporary folder, removed on quit.
@MainActor final class TemporaryFiles {
  private let folder = FileManager.default.temporaryDirectory.appending(path: "CommonplaceW1-" + UUID().uuidString, directoryHint: .isDirectory)
  private var urls: [String: URL] = [:]

  func store(_ source: String, _ data: Data) {
    let name = URL(fileURLWithPath: source).lastPathComponent
    guard !name.isEmpty, name != "/", name != ".." else { return }
    let url = folder.appending(path: name, directoryHint: .notDirectory)
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      try data.write(to: url)
      urls[source] = url
    } catch { urls[source] = nil }
    if urls.count == 1 {
      NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [folder] _ in
        try? FileManager.default.removeItem(at: folder)
      }
    }
  }
  func url(for source: String) -> URL? { urls[source] }
}

// MARK: Link form

struct LinkForm: View {
  enum Action { case save(String, String), open(URL), perform(String), cancel }
  let draft: LinkDraft
  let act: (Action) async -> Bool
  @State private var text = ""
  @State private var url = ""
  @State private var shown = LinkText.custom
  @State private var invalid = false
  @FocusState private var editing: Bool

  var body: some View {
    Form {
      TextField("Text", text: Binding(get: { text }, set: { words in text = words; shown = .custom }))
      // Its own row, so the words and the address each have the whole width.
      LabeledContent("Show") {
        Menu(shown.label) {
          ForEach(LinkText.allCases) { choice in
            let preview = choice.words(for: url)
            Toggle(preview.map { "\(choice.label): \($0)" } ?? choice.label,
              isOn: Binding(get: { shown == choice }, set: { _ in choose(choice) }))
              .disabled(choice != .custom && preview == nil)
          }
        }
        .fixedSize()
        .accessibilityLabel("Text display")
        .accessibilityValue(shown.label)
      }
      HStack {
        TextField("Address", text: $url, prompt: Text("example.com")).focused($editing)
          .onChange(of: url) { invalid = false; if let words = shown.words(for: url) { text = words } }
        Button { if let destination { Task { _ = await act(.open(destination)) } } } label: { Image(systemName: "arrow.up.forward.square") }
          .buttonStyle(.borderless)
          .disabled(destination == nil)
          .help("Open Link")
          .accessibilityLabel("Open Link")
        Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url, forType: .string) } label: { Image(systemName: "doc.on.doc") }
          .buttonStyle(.borderless)
          .disabled(url.isEmpty)
          .help("Copy Address")
          .accessibilityLabel("Copy Address")
      }
      if invalid { Text("Enter a web or email address.").foregroundStyle(.red).font(.callout) }
      // One row, or two when the labels would not fit.
      ViewThatFits(in: .horizontal) {
        HStack { remove; Spacer(); confirm }
        VStack(alignment: .trailing) { confirm; remove }.frame(maxWidth: .infinity, alignment: .trailing)
      }
    }
    .padding()
    .frame(width: Metric.linkForm)
    .onAppear {
      text = draft.text
      url = draft.url
      shown = LinkText.starting(text: draft.text, address: draft.url)
      editing = true
    }
  }
  private var destination: URL? { LinkText.destination(url) }
  @ViewBuilder private var remove: some View {
    if draft.existing { Button("Remove Link", role: .destructive) { perform("remove") }.fixedSize() }
  }
  private var confirm: some View {
    HStack {
      Button("Cancel", role: .cancel) { Task { _ = await act(.cancel) } }.keyboardShortcut(.cancelAction)
      Button(draft.existing ? "Save" : "Add Link", action: save).keyboardShortcut(.defaultAction).disabled(url.isEmpty)
    }
    .fixedSize()
  }
  private func choose(_ choice: LinkText) {
    shown = choice
    if let words = choice.words(for: url) { text = words }
  }
  private func perform(_ name: String) { Task { _ = await act(.perform(name)) } }
  private func save() { Task { invalid = !(await act(.save(text, url))) } }
}

// MARK: Messages from the app

/// Holds the message capsule. With nothing to say it takes no clicks, even while still fading or if a fade never ends.
private final class NoticeHost: NSView {
  private let messages: MessageCenter
  init(around content: NSView, messages: MessageCenter) {
    self.messages = messages
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    addSubview(content)
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: leadingAnchor), content.trailingAnchor.constraint(equalTo: trailingAnchor),
      content.topAnchor.constraint(equalTo: topAnchor), content.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }
  required init?(coder: NSCoder) { nil }
  override func hitTest(_ point: NSPoint) -> NSView? { messages.current == nil ? nil : super.hitTest(point) }
  var hasFocus: Bool { (window?.firstResponder as? NSView)?.isDescendant(of: self) == true }
  /// The pointer is on the capsule, in the active app, with no other window over it.
  var hasPointer: Bool {
    guard NSApp.isActive, !isHiddenOrHasHiddenAncestor, let window, window.isVisible else { return false }
    let point = NSEvent.mouseLocation
    guard NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0) == window.windowNumber else { return false }
    return bounds.contains(convert(window.convertPoint(fromScreen: point), from: nil))
  }
}

/// A failure, warning or Undo from the notes model, as one line in a capsule: the text, a plain Undo or Show button and a
/// small close.
/// Every message goes by itself after the time `AppConfig` gives its kind and stays while the pointer is over it. It takes
/// clicks only on itself.
private struct NoticeBar: View {
  let messages: MessageCenter
  let undo: () async -> Void
  let reveal: (String) async -> Void
  let act: (Notice.Action) -> Void
  let showPlaceTitle: (String) -> String
  /// Hides the glass around it while there is nothing to say.
  let present: (Bool) -> Void

  private static func title(_ action: Notice.Action) -> String {
    switch action {
    case .review: "Review"
    case .signIn: "Sign in again"
    case .restoreRemoved: "Restore"
    }
  }

  var body: some View {
    Group {
      if let notice = messages.current {
        HStack(spacing: Metric.noticePadding.spacing) {
          if notice.kind != .info { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow).accessibilityHidden(true) }
          Text(Self.line(notice)).font(.callout).lineLimit(notice.undo == nil || notice.kind != .info ? 3 : 1).truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
          if notice.undo != nil {
            Button { Task { await undo() } } label: { Text("Undo").reach(y: 3) }
              .buttonStyle(.plain).reached(y: 3).font(.callout.weight(.semibold)).foregroundStyle(Color.accentColor)
              .accessibilityIdentifier("undoDelete")
          }
          if let action = notice.action {
            Button {
              messages.dismiss()
              act(action)
            } label: { Text(Self.title(action)).reach(y: 3) }
            .buttonStyle(.plain).reached(y: 3).font(.callout.weight(.semibold)).foregroundStyle(
              Color.accentColor
            )
            .accessibilityIdentifier("syncMessageAction")
          }
          if let shown = notice.reveal {
            Button {
              messages.dismiss()
              Task { await reveal(shown.note) }
            } label: { Text(showPlaceTitle(shown.folder)).reach(y: 3) }
            .buttonStyle(.plain).reached(y: 3).font(.callout.weight(.semibold)).foregroundStyle(Color.accentColor)
            .accessibilityIdentifier("showPlace")
          }
          if !notice.files.isEmpty {
            Button { NSWorkspace.shared.activateFileViewerSelecting(notice.files) } label: { Text("Show in Finder").reach(y: 3) }
              .buttonStyle(.plain).reached(y: 3).font(.callout.weight(.semibold)).foregroundStyle(Color.accentColor)
          }
          Button { messages.dismiss() } label: {
            Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary)
              .frame(width: Metric.clickMin, height: Metric.clickMin).contentShape(.rect)
          }
          .buttonStyle(.plain)
          // Takes the room of the 18 pt it always had.
          .reached(x: 1, y: 1)
          .help("Close")
          .accessibilityLabel("Close")
          .accessibilityIdentifier("dismissNotice")
        }
        .padding(.leading, Metric.gap * 2)
        .padding(.trailing, Metric.noticePadding.trailing)
        .frame(minHeight: Metric.noticeHeight)
        .frame(maxWidth: Metric.notice, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
        .help(Self.line(notice))
        .onHover { messages.hold($0) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Self.line(notice))
        .accessibilityIdentifier("notice")
      }
    }
    .onChange(of: messages.current, initial: true) { _, notice in
      present(notice != nil)
      // VoiceOver says it when it appears, without moving the keyboard.
      if let notice {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
          userInfo: [.announcement: Self.line(notice), .priority: NSAccessibilityPriorityLevel.high.rawValue])
      }
    }
  }
  static func line(_ notice: Notice) -> String { notice.message.isEmpty ? notice.title : notice.title + ": " + notice.message }
}
