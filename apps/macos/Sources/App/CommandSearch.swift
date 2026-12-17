import SwiftUI

/// Every available command by name, with its shortcut.
final class CommandSearchPanel: NSPanel, NSWindowDelegate {
  private let model: EditorModel
  init(model: EditorModel) {
    self.model = model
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
  func open(over window: NSWindow) {
    contentViewController = NSHostingController(rootView: CommandSearch(model: model) { [weak self] id in
      self?.finish()
      if let id { self?.model.run(id) }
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

private struct CommandSearch: View {
  let model: EditorModel
  let done: (String?) -> Void
  @State private var text = ""
  @State private var found: [String] = []
  @State private var index = 0

  var body: some View {
    VStack(spacing: 0) {
      SearchField(prompt: "Find a Command", text: $text, focus: 1, onMove: { step in
        if !found.isEmpty { index = (index + step + found.count) % found.count }
      }, onReturn: { _ in if found.indices.contains(index) { done(found[index]) } }, onCancel: { done(nil) })
        .controlSize(.large)
        .padding(1.5 * Metric.gap)
      Divider()
      ScrollViewReader { scroll in
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(Array(found.enumerated()), id: \.element) { position, id in row(id, position == index) }
          }
          .padding(4)
        }
        .onChange(of: index) { _, index in if found.indices.contains(index) { scroll.scrollTo(found[index]) } }
      }
      if found.isEmpty && !text.isEmpty { Text("No matching commands").foregroundStyle(.secondary).padding() }
    }
    .background(.regularMaterial)
    .task(id: text) {
      let next = await model.call("filter", ["text": text, "available": true]) as? [String] ?? []
      guard !Task.isCancelled else { return }
      found = next.filter { $0 != "commands" }
      index = 0
    }
  }
  private func row(_ id: String, _ selected: Bool) -> some View {
    let command = model.command(id)
    return Button { done(id) } label: {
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
    .id(id)
  }
}
