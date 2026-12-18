import CommonplaceCore
import SwiftUI

/// What the palette shows and which row is chosen. The ranking is `PaletteRanking` (tested); this holds the state.
@Observable @MainActor final class PaletteModel {
  var text = "" { didSet { if text != oldValue { refresh() } } }
  private(set) var sections: [PaletteSection] = []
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

  var items: [PaletteItem] { sections.flatMap(\.items) }
  /// The height of the rows and headings, up to what fits before it scrolls.
  var listHeight: CGFloat {
    let full = sections.reduce(CGFloat(0)) { $0 + Metric.palette.header + CGFloat($1.items.count) * Metric.palette.row }
    let most = CGFloat(Metric.palette.rows) * Metric.palette.row + 2 * Metric.palette.header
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
    let next: [PaletteSection]
    if text.trimmingCharacters(in: .whitespaces).isEmpty {
      // Suggested commands come from the menus named in the config, in their order.
      let suggested = commands.filter { command in AppConfig.paletteSuggestedMenus.contains { command.menu == $0 || command.menu.hasPrefix($0 + " ›") } }
      next = PaletteRanking.suggestions(recent: recent(), commands: suggested, commandLimit: AppConfig.paletteSuggested)
    } else {
      next = PaletteRanking.results(query: text, notes: find(text), commands: commands, noteLimit: AppConfig.paletteNotes, commandLimit: AppConfig.paletteCommands)
    }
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
  private var top: CGFloat = 0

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
    let host = NSHostingView(rootView: PaletteView(palette: palette, choose: { [weak self] in self?.choose($0) }, cancel: { [weak self] in self?.finish() }))
    host.sizingOptions = []
    contentView = Glass.shell(around: host, corner: Metric.palette.corner, fitsContent: false)
    palette.resized = { [weak self] in self?.fit() }
  }
  override var canBecomeKey: Bool { true }
  /// How many times it has been opened (for the self-test, which cannot hold a panel in front on a locked screen).
  private(set) var openings = 0

  /// Open when closed, close when open: the same shortcut does both.
  func toggle(over window: NSWindow) { if isVisible { finish() } else { open(over: window) } }

  func open(over window: NSWindow) {
    openings += 1
    previous = window.firstResponder
    // Read the menus first: once the palette is the key window they would be checked against it.
    let entries = MenuBuilder.paletteCommands(NSApp.mainMenu)
    menuItems = Dictionary(entries.map { ($0.command.id, $0.item) }, uniquingKeysWith: { first, _ in first })
    palette.open(commands: entries, recent: recents, find: { [weak self] in self?.notes?.findNotes($0) ?? [] })
    top = max(window.frame.minY + Metric.palette.field, window.frame.maxY - 0.16 * window.frame.height)
    fit(centeredOn: window)
    window.addChildWindow(self, ordered: .above)
    makeKeyAndOrderFront(nil)
  }

  private func fit(centeredOn window: NSWindow? = nil) {
    let list = palette.listHeight
    let height = Metric.palette.field + (list > 0 ? list + Metric.gap : 0)
    let x = window.map { $0.frame.midX - Metric.palette.width / 2 } ?? frame.minX
    setFrame(NSRect(x: x, y: top - height, width: Metric.palette.width, height: height), display: true)
  }

  private func choose(_ item: PaletteItem?) {
    guard let item else { return finish() }
    switch item {
    case .note(let hit):
      finish()
      if let notes { Task { await notes.openNote(hit.meta.id) } }
    case .command(let command):
      let menuItem = menuItems[command.id]
      finish()
      // The window has the keyboard again: the item is run as if it had been chosen from the menu.
      if let menuItem, let action = menuItem.action { NSApp.sendAction(action, to: menuItem.target, from: menuItem) }
    }
  }

  func finish() {
    guard isVisible else { return }
    // End the typing in the palette's field first: while its text input stays active the page's keys (Escape) go nowhere.
    makeFirstResponder(nil)
    let owner = parent
    owner?.removeChildWindow(self)
    orderOut(nil)
    owner?.makeKey()
    restore(previous)
    previous = nil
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
        Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
        SearchField(prompt: "Search notes and commands", text: $palette.text, focus: palette.focusTick, onMove: { palette.move($0) },
          onReturn: { _ in choose(palette.current) }, onCancel: cancel, large: true)
      }
      .padding(.horizontal, 2 * Metric.gap)
      .frame(height: Metric.palette.field)
      if !palette.sections.isEmpty {
        list
          .padding(.bottom, Metric.gap / 2)
      } else if !palette.text.isEmpty {
        Text("No Results").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.bottom, Metric.gap)
      }
    }
  }

  private var list: some View {
    ScrollViewReader { scroll in
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(palette.sections) { section in
            Text(section.title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, alignment: .leading).frame(height: Metric.palette.header, alignment: .bottom)
              .padding(.horizontal, 2 * Metric.gap).accessibilityAddTraits(.isHeader)
            ForEach(section.items) { item in row(item) }
          }
        }
        .padding(.horizontal, Metric.gap / 2)
      }
      .scrollIndicators(.never)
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
      HStack(spacing: Metric.gap + 4) {
        icon(item).frame(width: 1.4 * Metric.swatch)
        switch item {
        case .note(let hit):
          Text(hit.meta.title.isEmpty ? AppConfig.untitledName : hit.meta.title).lineLimit(1)
          let place = NoteFolders(path: hit.meta.path).line
          if !place.isEmpty { Text(place).font(.callout).opacity(0.7).lineLimit(1) }
          Spacer(minLength: 0)
        case .command(let command):
          Text(command.title).lineLimit(1)
          Text(command.menu).font(.callout).opacity(0.7).lineLimit(1)
          Spacer(minLength: 0)
          Text(command.shortcut).opacity(0.7)
        }
      }
      .padding(.horizontal, Metric.gap + 2)
      .frame(height: Metric.palette.row)
      .foregroundStyle(selected ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor)) : AnyShapeStyle(.primary))
      .background(selected ? Color(nsColor: .selectedContentBackgroundColor) : .clear, in: .rect(cornerRadius: Metric.palette.row / 2 - 4, style: .continuous))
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
