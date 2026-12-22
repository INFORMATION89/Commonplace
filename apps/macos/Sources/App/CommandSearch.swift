import CommonplaceCore
import SwiftUI

/// What the palette shows and which row is chosen. The ranking is `PaletteRanking` (tested); this holds the state.
@Observable @MainActor final class PaletteModel {
  var text = "" { didSet { if text != oldValue { refresh() } } }
  private(set) var sections: [PaletteSection] = []
  /// Something was typed and nothing matched: "No Results" has its own room above the suggestions.
  private(set) var noMatches = false
  var index = 0
  /// Raised each time the palette opens, so the field takes the keyboard again.
  private(set) var focusTick = 0
  /// The pictures of the menu items, by command.
  private(set) var icons: [String: NSImage] = [:]
  private(set) var commands: [PaletteCommand] = []
  private var recent: () -> [NoteHit] = { [] }
  private var find: (String) -> [NoteHit] = { _ in [] }
  /// Raised when the number of rows changes, so the panel can change its height.
  @ObservationIgnored var resized: () -> Void = {}
  /// How many rows fit: the window's room, set by the panel before it measures.
  var rowLimit = Metric.palette.rows

  var items: [PaletteItem] { sections.flatMap(\.items) }
  var emptyHeight: CGFloat { noMatches ? Metric.palette.empty : 0 }
  /// The height of the rows and headings, up to what fits before it scrolls.
  var listHeight: CGFloat {
    let full = sections.reduce(CGFloat(0)) { $0 + Metric.palette.header + CGFloat($1.items.count) * Metric.palette.row }
    let most = CGFloat(rowLimit) * Metric.palette.row + CGFloat(sections.count) * Metric.palette.header
    return min(full, most)
  }

  func open(commands entries: [(command: PaletteCommand, item: NSMenuItem)], recent: @escaping () -> [NoteHit], find: @escaping (String) -> [NoteHit]) {
    // Only what can be used now is kept, in menu order; its pictures come from the menu items.
    commands = PaletteRanking.available(entries.map(\.command))
    icons = Dictionary(entries.compactMap { entry in entry.item.image.map { (entry.command.id, $0) } }, uniquingKeysWith: { first, _ in first })
    self.recent = recent
    self.find = find
    focusTick += 1
    let again = text.isEmpty
    text = ""
    if again { refresh() }
  }

  func refresh() {
    var next: [PaletteSection]
    var empty = false
    let compact = text.trimmingCharacters(in: .whitespaces).isEmpty
    // Suggested commands come from the menus named in the config, in their order.
    func suggested(_ recent: [NoteHit]) -> [PaletteSection] {
      let fit = commands.filter { command in AppConfig.paletteSuggestedMenus.contains { command.menu == $0 || command.menu.hasPrefix($0 + " ›") } }
      let limit = compact ? Metric.palette.compact : AppConfig.paletteSuggested
      return PaletteRanking.suggestions(recent: compact ? Array(recent.prefix(limit)) : recent, commands: fit, commandLimit: limit)
    }
    if compact {
      next = suggested(recent())
    } else {
      next = PaletteRanking.results(query: text, notes: find(text), commands: commands, noteLimit: AppConfig.paletteNotes, commandLimit: AppConfig.paletteCommands)
      // Nothing matched: say so, and still offer the suggestions (as Spotlight does).
      if next.isEmpty { empty = true; next = suggested([]) }
    }
    noMatches = empty
    sections = next
    index = 0
    resized()
  }

  func move(_ step: Int) {
    let count = items.count
    if count > 0 { index = (index + step + count) % count }
  }
  var current: PaletteItem? { items.indices.contains(index) ? items[index] : nil }
}

/// The command palette (⌘K): a floating glass panel in the system's Spotlight style. A native search field, then the notes
/// opened last and suggestions, or what matches. Its commands are the menu bar's own items.
final class CommandSearchPanel: NSPanel, NSWindowDelegate {
  private let notes: NotesModel?
  private let recents: () -> [NoteHit]
  let palette = PaletteModel()
  /// The menu items behind the commands shown, by id.
  private var menuItems: [String: NSMenuItem] = [:]
  /// Where the keyboard was when the palette opened; it goes back there when the palette closes.
  private var previous: NSResponder?
  /// Gives the keyboard back to where it was (the window knows how to wake the page's own focus).
  var restore: (NSResponder?) -> Void = { _ in }
  /// The notes the note commands were offered for when the palette opened, and how a chosen command is run on them.
  var captureTarget: () -> CommandTarget = { .none }
  var run: (NSMenuItem, String, CommandTarget) -> Void = { _, _, _ in }
  private var target = CommandTarget.none
  private var top: CGFloat = 0
  /// The window the palette sits over, so a later result can refit within its current size.
  private weak var host: NSWindow?
  /// The glass surface, so its appearance and tint can follow the app's own Light/Dark choice.
  private var shell: NSView?

  init(model: EditorModel, notes: NotesModel?, recents: @escaping () -> [NoteHit]) {
    self.notes = notes
    self.recents = recents
    super.init(contentRect: NSRect(origin: .zero, size: NSSize(width: Metric.palette.width, height: Metric.palette.field)), styleMask: [.borderless], backing: .buffered, defer: true)
    title = "Command Palette"
    isOpaque = false
    backgroundColor = .clear
    if #available(macOS 26, *) { hasShadow = false } else { hasShadow = true }
    isReleasedWhenClosed = false
    isMovable = false
    animationBehavior = .none
    delegate = self
    NotificationCenter.default.addObserver(self, selector: #selector(hostResized(_:)), name: NSWindow.didResizeNotification, object: nil)
    let host = NSHostingView(rootView: PaletteView(palette: palette, choose: { [weak self] in self?.choose($0) }, cancel: { [weak self] in self?.finish() }))
    host.sizingOptions = []
    // The glass sits inside a transparent margin: its rounded shadow needs room to draw, or the window's
    // rectangular bounds cut it into a square edge around the corners.
    let shell = Glass.shell(around: host, corner: Metric.palette.corner, fitsContent: false, tint: Metric.paletteTint)
    self.shell = shell
    let container = NSView()
    shell.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(shell)
    NSLayoutConstraint.activate([
      shell.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Metric.glassShadow),
      shell.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Metric.glassShadow),
      shell.topAnchor.constraint(equalTo: container.topAnchor, constant: Metric.glassShadow),
      shell.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Metric.glassShadow),
    ])
    contentView = container
    palette.resized = { [weak self] in
      self?.fit()
      // The list is only built once there is something in it, so its backdrop is cleared again then.
      DispatchQueue.main.async { if let self, let content = self.contentView { self.clearScrollBackgrounds(content) } }
    }
  }
  override var canBecomeKey: Bool { true }
  /// How many times it has been opened (for the self-test, which cannot hold a panel in front on a locked screen).
  private(set) var openings = 0

  /// Open when closed, close when open: the same shortcut does both.
  func toggle(over window: NSWindow) { if isVisible && !closing { finish() } else { open(over: window) } }

  func open(over window: NSWindow) {
    openings += 1
    previous = window.firstResponder
    target = captureTarget()
    // The palette follows the app's own Light/Dark/System choice, not the system's alone.
    let look = window.effectiveAppearance
    appearance = look
    if #available(macOS 26, *), let glass = shell as? NSGlassEffectView {
      glass.appearance = look
      glass.tintColor = Self.glassTint(for: look)
    }
    // Read the menus first: once the palette is the key window they would be checked against it.
    let entries = MenuBuilder.paletteCommands(NSApp.mainMenu)
    menuItems = Dictionary(entries.map { ($0.command.id, $0.item) }, uniquingKeysWith: { first, _ in first })
    palette.open(commands: entries, recent: recents, find: { [weak self] in self?.notes?.findNotes($0) ?? [] })
    top = max(window.frame.minY + Metric.palette.field, window.frame.maxY - 0.16 * window.frame.height)
    fit(centeredOn: window)
    window.addChildWindow(self, ordered: .above)
    closing = false
    makeKeyAndOrderFront(nil)
    comeIn()
    // SwiftUI's scrolling view paints an opaque rectangle inside the glass; let the glass show through.
    DispatchQueue.main.async { [weak self] in
      guard let self, let content = self.contentView else { return }
      self.clearScrollBackgrounds(content)
    }
  }

  /// The tint resolved for the appearance the palette draws in. `windowBackgroundColor` is dynamic, and left alone
  /// it resolves against the system's appearance instead of the app's own Light/Dark choice.
  private static func glassTint(for appearance: NSAppearance) -> NSColor {
    var color = NSColor.windowBackgroundColor.withAlphaComponent(Metric.paletteTint)
    appearance.performAsCurrentDrawingAppearance {
      color = NSColor.windowBackgroundColor.withAlphaComponent(Metric.paletteTint).usingColorSpace(.sRGB) ?? color
    }
    return color
  }

  private func clearScrollBackgrounds(_ view: NSView) {
    if let scroll = view as? NSScrollView {
      scroll.drawsBackground = false
      scroll.backgroundColor = .clear
    }
    for child in view.subviews { clearScrollBackgrounds(child) }
  }

  /// It fades in and grows slightly, like Spotlight; with Reduce Motion it only fades.
  private func comeIn() {
    guard !Motion.still else { return alphaValue = 1 }
    let full = frame
    let scale = Timing.paletteScale
    let small = NSRect(x: full.midX - full.width * scale / 2, y: full.maxY - full.height * scale, width: full.width * scale, height: full.height * scale)
    alphaValue = 0
    setFrame(small, display: false)
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Timing.paletteIn
      animator().alphaValue = 1
      animator().setFrame(full, display: true)
    }
  }
  private var closing = false

  @objc private func hostResized(_ notification: Notification) {
    guard let window = notification.object as? NSWindow, window === host, isVisible else { return }
    top = max(window.frame.minY + Metric.palette.field, window.frame.maxY - 0.16 * window.frame.height)
    fit()
  }

  private func fit(centeredOn window: NSWindow? = nil) {
    if let window { host = window }
    // Within a small window the panel narrows and shortens; the field stays at the top.
    // The glass plus its shadow margin has to fit inside the window it sits over.
    let width = host.map { min(Metric.palette.width, max(Metric.palette.minWidth, $0.frame.width - 2 * Metric.glassShadow)) } ?? frame.width - 2 * Metric.glassShadow
    if let host {
      let room = top - host.frame.minY - Metric.panelMargin - Metric.palette.field - Metric.gap - palette.emptyHeight
      let rows = (room - CGFloat(palette.sections.count) * Metric.palette.header) / Metric.palette.row
      palette.rowLimit = max(1, min(Metric.palette.rows, Int(rows)))
    }
    let list = palette.listHeight
    let below = list + palette.emptyHeight
    let height = Metric.palette.field + (below > 0 ? below + Metric.gap : 0)
    let x = host.map { $0.frame.midX - width / 2 } ?? frame.minX
    // The glass keeps the place it had; the window grows around it for the shadow.
    let margin = Metric.glassShadow
    setFrame(NSRect(x: x - margin, y: top - height - margin, width: width + 2 * margin, height: height + 2 * margin), display: true)
  }

  private func choose(_ item: PaletteItem?) {
    guard let item else { return finish() }
    switch item {
    case .note(let hit):
      finish()
      if let notes { Task { await notes.jumpToNote(hit.meta.id) } }
    case .command(let command):
      let menuItem = menuItems[command.id]
      finish()
      // The window has the keyboard again: the item is run as if it had been chosen from the menu, on what it was offered for.
      if let menuItem { run(menuItem, command.title, target) }
    }
  }

  func finish() {
    guard isVisible, !closing else { return }
    // End the typing in the palette's field first: while its text input stays active the page's keys (Escape) go nowhere.
    makeFirstResponder(nil)
    let owner = parent
    owner?.removeChildWindow(self)
    owner?.makeKey()
    restore(previous)
    previous = nil
    // It fades out quickly (the keyboard is already back in the note).
    guard !Motion.still else { return orderOut(nil) }
    closing = true
    ignoresMouseEvents = true
    NSAnimationContext.runAnimationGroup({ context in
      context.duration = Timing.paletteOut
      animator().alphaValue = 0
    }, completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.closing else { return }
        self.closing = false
        self.ignoresMouseEvents = false
        self.orderOut(nil)
      }
    })
  }
  func windowDidResignKey(_ notification: Notification) { finish() }
}

private struct PaletteView: View {
  @Bindable var palette: PaletteModel
  let choose: (PaletteItem?) -> Void
  let cancel: () -> Void
  @State private var pointer = NSEvent.mouseLocation

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: Metric.gap) {
        Image(systemName: "magnifyingglass").font(.title3).foregroundStyle(.secondary).accessibilityHidden(true)
        SearchField(prompt: "Search notes and commands", text: $palette.text, focus: palette.focusTick, onMove: { palette.move($0) },
          onReturn: { _ in choose(palette.current) }, onCancel: cancel, large: true)
      }
      .padding(.horizontal, Metric.paletteInsets.text)
      .frame(height: Metric.palette.field)
      if palette.noMatches {
        Text("No Results").foregroundStyle(.secondary).frame(maxWidth: .infinity).frame(height: Metric.palette.empty)
      }
      if !palette.sections.isEmpty {
        list
          .padding(.bottom, Metric.gap / 2)
      }
    }
    // The glass is the only surface: no pane or row may paint its own rectangle over it.
    .background(.clear)
  }

  private var list: some View {
    ScrollViewReader { scroll in
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(palette.sections) { section in
            // Centred in its band: at the bottom the title all but touched the first row of its section.
            Text(section.title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, alignment: .leading).frame(height: Metric.palette.header, alignment: .center)
              .padding(.horizontal, Metric.paletteInsets.text).accessibilityAddTraits(.isHeader)
            ForEach(section.items) { item in row(item) }
          }
        }
        .padding(.horizontal, Metric.paletteInsets.list)
      }
      .scrollIndicators(.never)
      .scrollContentBackground(.hidden)
      .background(.clear)
      .onChange(of: palette.index) { _, index in
        if palette.items.indices.contains(index) { scroll.scrollTo(palette.items[index].id) }
      }
    }
    .frame(height: palette.listHeight)
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Results")
  }

  private func row(_ item: PaletteItem) -> some View {
    let position = palette.items.firstIndex { $0.id == item.id } ?? -1
    let selected = position == palette.index
    return Button { choose(item) } label: {
      HStack(spacing: Metric.paletteInsets.icon) {
        icon(item).frame(width: Metric.paletteInsets.iconWidth).accessibilityHidden(true)
        switch item {
        case .note(let hit):
          Text(hit.meta.title.isEmpty ? AppConfig.untitledName : hit.meta.title).lineLimit(1)
          let place = NoteFolders(path: hit.meta.path).line
          if !place.isEmpty { Text(place).font(.callout).foregroundStyle(.secondary).lineLimit(1) }
          Spacer(minLength: 0)
        case .command(let command):
          Text(command.title).lineLimit(1)
          Text(command.menu).font(.callout).foregroundStyle(.secondary).lineLimit(1)
          Spacer(minLength: 0)
          Text(command.shortcut).foregroundStyle(.secondary)
        }
      }
      .padding(.horizontal, Metric.paletteInsets.row)
      .frame(height: Metric.palette.row)
      .foregroundStyle(selected ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor)) : AnyShapeStyle(.primary))
      .background(selected ? Color(nsColor: .selectedContentBackgroundColor) : .clear, in: .rect(cornerRadius: Metric.paletteInsets.chosenCorner, style: .continuous))
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    // The highlight follows the pointer as well as the arrow keys; rows sliding under a still pointer do not count.
    .onContinuousHover { phase in
      guard case .active = phase, NSEvent.mouseLocation != pointer else { return }
      pointer = NSEvent.mouseLocation
      if position >= 0, position != palette.index { palette.index = position }
    }
    .accessibilityAddTraits(selected ? .isSelected : [])
    .id(item.id)
  }

  @ViewBuilder private func icon(_ item: PaletteItem) -> some View {
    switch item {
    case .note: Image(systemName: "doc.text").imageScale(.large)
    case .command(let command):
      if let image = palette.icons[command.id] { Image(nsImage: image).renderingMode(.template).imageScale(.large) }
      else { Image(systemName: "command").imageScale(.large) }
    }
  }
}
