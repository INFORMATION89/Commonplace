import SwiftUI
import CommonplaceCore

/// The command palette (⌘K): commands by name with their shortcuts, then the library's notes by title.
final class CommandSearchPanel: NSPanel, NSWindowDelegate {
  private let model: EditorModel
  private let notes: NotesModel?
  init(model: EditorModel, notes: NotesModel?) {
    self.model = model
    self.notes = notes
    super.init(contentRect: NSRect(origin: .zero, size: Metric.commandSearch), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
    title = "Find Command"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isReleasedWhenClosed = false
    isMovable = false
    delegate = self
    for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { standardWindowButton(button)?.isHidden = true }
  }
  override var canBecomeKey: Bool { true }
  /// How many times it has been opened (for the self-test, which cannot hold a panel in front on a locked screen).
  private(set) var openings = 0
  func open(over window: NSWindow) {
    openings += 1
    contentViewController = NSHostingController(rootView: CommandSearch(model: model, notes: notes) { [weak self] choice in
      self?.finish()
      switch choice {
      case .command(let id): self?.model.run(id)
      case .note(let id): if let notes = self?.notes { Task { await notes.openNote(id) } }
      case nil: break
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea())
    setContentSize(Metric.commandSearch)
    setFrameOrigin(NSPoint(x: window.frame.midX - frame.width / 2, y: max(window.frame.minY, window.frame.maxY - frame.height - 10 * Metric.gap)))
    window.addChildWindow(self, ordered: .above)
    makeKeyAndOrderFront(nil)
  }
  private func finish() {
    guard isVisible else { return }
    let owner = parent
    owner?.removeChildWindow(self)
    orderOut(nil)
    owner?.makeKey()
  }
  func windowDidResignKey(_ notification: Notification) { finish() }
}

enum PaletteChoice: Hashable {
  case command(String)
  case note(String)
}

private struct CommandSearch: View {
  let model: EditorModel
  let notes: NotesModel?
  let done: (PaletteChoice?) -> Void
  @State private var text = ""
  @State private var found: [String] = []
  @State private var index = 0
  /// Notes whose titles contain what was typed (nothing until something is typed), after the commands.
  private var noteHits: [NoteHit] {
    guard let notes, !text.isEmpty else { return [] }
    return Array(notes.notes.filter { ($0.meta.title.isEmpty ? AppConfig.untitledName : $0.meta.title).localizedCaseInsensitiveContains(text) }.prefix(AppConfig.paletteNotes))
  }
  private var choices: [PaletteChoice] { found.map { .command($0) } + noteHits.map { .note($0.meta.id) } }

  var body: some View {
    VStack(spacing: 0) {
      SearchField(prompt: "Find a Command", text: $text, focus: 1, onMove: { step in
        if !choices.isEmpty { index = (index + step + choices.count) % choices.count }
      }, onReturn: { _ in if choices.indices.contains(index) { done(choices[index]) } }, onCancel: { done(nil) })
        .controlSize(.large)
        .padding(1.5 * Metric.gap)
      Divider()
      ScrollViewReader { scroll in
        ScrollView {
          LazyVStack(spacing: 0) {
            if !found.isEmpty { header("Commands") }
            ForEach(Array(found.enumerated()), id: \.element) { position, id in row(id, position == index) }
            if !noteHits.isEmpty { header("Notes") }
            ForEach(Array(noteHits.enumerated()), id: \.element.meta.id) { position, hit in noteRow(hit, found.count + position == index) }
          }
          .padding(4)
        }
        .onChange(of: index) { _, index in if choices.indices.contains(index) { scroll.scrollTo(choices[index]) } }
      }
      if choices.isEmpty && !text.isEmpty { Text("No matching commands").foregroundStyle(.secondary).padding() }
    }
    .background(.regularMaterial)
    .task(id: text) {
      let next = await model.call("filter", ["text": text, "available": true]) as? [String] ?? []
      guard !Task.isCancelled else { return }
      found = next.filter { $0 != "commands" }
      index = 0
    }
  }
  private func header(_ title: String) -> some View {
    Text(title).font(.caption).foregroundStyle(.secondary).textCase(nil)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Metric.gap).padding(.top, Metric.gap / 2)
      .accessibilityAddTraits(.isHeader)
  }
  private func noteRow(_ hit: NoteHit, _ selected: Bool) -> some View {
    Button { done(.note(hit.meta.id)) } label: {
      HStack {
        Image(systemName: "doc.text").frame(width: 1.3 * Metric.swatch)
        Text(hit.meta.title.isEmpty ? AppConfig.untitledName : hit.meta.title).lineLimit(1)
        Text(Breadcrumb(path: hit.meta.path, title: hit.meta.title).folders.joined(separator: Breadcrumb.separator)).foregroundStyle(.secondary).font(.callout).lineLimit(1)
        Spacer()
      }
      .padding(.horizontal, Metric.gap).frame(height: Metric.slash.row)
      .background(selected ? Color.accentColor.opacity(Metric.currentRow) : .clear, in: .rect(cornerRadius: Metric.corner))
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .id(PaletteChoice.note(hit.meta.id))
  }
  private func row(_ id: String, _ selected: Bool) -> some View {
    let command = model.command(id)
    return Button { done(.command(id)) } label: {
      HStack {
        Image(systemName: Symbol.names[id] ?? "circle.fill").imageScale(Symbol.names[id] == nil ? .small : .medium).frame(width: 1.3 * Metric.swatch)
        Text(command?.name ?? id)
        Text(command?.category ?? "").foregroundStyle(.secondary).font(.callout)
        Spacer()
        Text(model.shortcut(id)).foregroundStyle(.secondary)
      }
      .padding(.horizontal, Metric.gap).frame(height: Metric.slash.row)
      .background(selected ? Color.accentColor.opacity(Metric.currentRow) : .clear, in: .rect(cornerRadius: Metric.corner))
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .id(PaletteChoice.command(id))
  }
}
