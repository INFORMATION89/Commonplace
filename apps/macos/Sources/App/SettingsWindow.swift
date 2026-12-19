import SwiftUI

@MainActor enum SettingsWindow {
  static func make(_ model: EditorModel, changed: @escaping () -> Void) -> NSWindowController {
    let tabs = NSTabViewController()
    tabs.tabStyle = .toolbar
    func add(_ title: String, _ symbol: String, _ view: some View) {
      let controller = NSHostingController(rootView: view.frame(maxWidth: .infinity, maxHeight: .infinity))
      controller.sizingOptions = []
      controller.preferredContentSize = Metric.settings
      controller.title = title
      let item = NSTabViewItem(viewController: controller)
      item.label = title
      item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
      tabs.addTabViewItem(item)
    }
    add("General", "gearshape", GeneralSettings(model: model, changed: changed))
    add("Appearance", "paintpalette", AppearanceControls(model: model, scope: .application) {
      Text("These choices apply to every note. A notebook, note, section or paragraph can override any of them.").font(.callout).foregroundStyle(.secondary)
    })
    add("Shortcuts", "keyboard", ShortcutSettings(model: model))
    let window = NSWindow(contentViewController: tabs)
    window.styleMask = [.titled, .closable]
    window.toolbarStyle = .preference
    // The tabs are the top row, as in the example the owner shared: no window title above them.
    window.titleVisibility = .hidden
    window.isReleasedWhenClosed = false
    window.setContentSize(Metric.settings)
    window.center()
    return NSWindowController(window: window)
  }
}

private struct GeneralSettings: View {
  @Bindable var model: EditorModel
  let changed: () -> Void
  @AppStorage(AppConfig.appearanceModeKey) private var appearanceMode = WindowController.appearanceDefault
  var body: some View {
    Form {
      Section {
        Picker("Appearance", selection: $appearanceMode) {
          ForEach(WindowController.appearanceChoices, id: \.mode) { Text($0.title).tag($0.mode) }
        }
        .onChange(of: appearanceMode) { _, mode in WindowController.applyAppearanceMode(mode) }
      }
      Section("Toolbar") {
        Toggle("Show word count", isOn: $model.showDetails)
      }
      Section("Focus") {
        Text("Focus Mode and its three parts (hide the interface, emphasize the paragraph, typewriter scrolling) are in View › Focus. These choose what the page emphasizes.").font(.callout).foregroundStyle(.secondary)
        ForEach(["focus.paragraph", "focus.sentence", "focus.typewriter"], id: \.self) { id in
          Toggle(model.command(id)?.name ?? id, isOn: Binding(get: { model.state(id).isOn }, set: { _ in model.run(id) }))
        }
      }
      SwipeSettings()
      Section {
        Text("This is a practice app. All settings return to their defaults when you quit.").foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    .onChange(of: [model.showDetails]) { changed() }
  }
}

/// Which actions a swipe on a note in the list shows on each side (the first is the one a full swipe runs).
private struct SwipeSettings: View {
  @AppStorage(AppConfig.swipeKeys.leading) private var leading = AppConfig.swipeDefaults.leading
  @AppStorage(AppConfig.swipeKeys.trailing) private var trailing = AppConfig.swipeDefaults.trailing

  var body: some View {
    side(AppConfig.swipeLabels.left, $trailing)
    side(AppConfig.swipeLabels.right, $leading)
  }

  private func side(_ title: String, _ stored: Binding<String>) -> some View {
    Section(title) {
      picker(AppConfig.swipeLabels.full, stored, slot: 0)
      picker(AppConfig.swipeLabels.second, stored, slot: 1)
    }
  }

  /// Only the second action may be "None".
  private func picker(_ label: String, _ stored: Binding<String>, slot: Int) -> some View {
    Picker(label, selection: Binding(
      get: { SwipeActions.parse(stored.wrappedValue).indices.contains(slot) ? SwipeActions.parse(stored.wrappedValue)[slot] : nil },
      set: { stored.wrappedValue = SwipeActions.setting(stored.wrappedValue, slot: slot, to: $0) })
    ) {
      if slot > 0 { Text(AppConfig.swipeLabels.none).tag(RowAction?.none) }
      ForEach(RowAction.allCases, id: \.self) { Text($0.title).tag(RowAction?.some($0)) }
    }
  }
}

// MARK: Shortcuts

private struct ShortcutSettings: View {
  let model: EditorModel
  @State private var text = ""
  @State private var found: [String]?
  @State private var recording: String?
  @State private var problem: Problem?
  struct Problem { let id: String; let key: String; let message: String; let replaces: Bool }

  var body: some View {
    // A standard grouped form, like the other pages: sections of labelled rows, with the search and Reset All in the first.
    Form {
      Section {
        HStack {
          SearchField(prompt: "Find a Command", text: $text)
          Button("Reset All") { problem = nil; model.send("resetKeys") }.disabled(!model.bindings.values.contains(where: \.custom))
        }
      } footer: {
        Text("Choose a shortcut, then press the new keys. Press Delete to remove it or Escape to cancel.")
      }
      ForEach(sections, id: \.0) { category, commands in
        Section(category) { ForEach(commands) { row($0) } }
      }
    }
    .formStyle(.grouped)
    .task(id: text) {
      let query = text.trimmingCharacters(in: .whitespaces)
      let next = query.isEmpty ? nil : await model.call("filter", ["text": query]) as? [String]
      if !Task.isCancelled { found = next }
    }
  }
  private var sections: [(String, [CommandInfo])] {
    if let found { return [("Results", found.compactMap(model.command))] }
    var order: [String] = []
    for command in model.commands where !order.contains(command.category) { order.append(command.category) }
    return order.map { category in (category, model.commands.filter { $0.category == category }) }
  }
  private func row(_ command: CommandInfo) -> some View {
    let binding = model.bindings[command.id]
    return VStack(alignment: .leading, spacing: 4) {
      LabeledContent(command.name) {
        HStack {
          // The arrow keeps its place whether or not it shows.
          Button { reset(command.id) } label: { Image(systemName: "arrow.uturn.backward.circle") }
            .buttonStyle(.borderless).help("Use the default").accessibilityLabel("Reset \(command.name)")
            .opacity(binding?.custom == true ? 1 : 0).allowsHitTesting(binding?.custom == true).accessibilityHidden(binding?.custom != true)
          KeyRecorder(label: binding?.label ?? "", recording: recording == command.id,
            begin: { problem = nil; recording = command.id }, cancel: { if recording == command.id { recording = nil } }) { key in
            recording = nil
            if let key { assign(command.id, key) } else { model.send("clearKey", ["id": command.id]) }
          }
          .accessibilityLabel("Shortcut for \(command.name), \(binding?.label.isEmpty == false ? binding!.label : "none")")
        }
      }
      if let problem, problem.id == command.id {
        HStack {
          Text(problem.message).foregroundStyle(.red).font(.callout)
          if problem.replaces { Button("Replace") { assign(problem.id, problem.key, replace: true) }.controlSize(.small) }
          Button("Cancel") { self.problem = nil }.controlSize(.small)
        }
      }
    }
  }
  private func assign(_ id: String, _ key: String, replace: Bool = false) {
    Task { report(id, key, await model.call("assignKey", ["id": id, "key": key, "replace": replace])) }
  }
  private func reset(_ id: String) {
    Task { report(id, model.bindings[id]?.standard ?? "", await model.call("resetKey", ["id": id])) }
  }
  private func report(_ id: String, _ key: String, _ result: Any?) {
    let result = result as? [String: Any]
    switch result?["problem"] as? String {
    case "conflict":
      let other = (result?["other"] as? String).flatMap { model.command($0)?.name } ?? "another command"
      problem = Problem(id: id, key: key, message: "Already used by \(other).", replaces: true)
    case "reserved": problem = Problem(id: id, key: key, message: "Reserved for the system or for editing text.", replaces: false)
    case "typing": problem = Problem(id: id, key: key, message: "Option alone types characters. Add Command or Control.", replaces: false)
    case "plain": problem = Problem(id: id, key: key, message: "Add Command, Control or Option.", replaces: false)
    default: problem = nil
    }
  }
}

/// Shows a shortcut and records the next key press while active.
private struct KeyRecorder: View {
  let label: String
  let recording: Bool
  let begin, cancel: () -> Void
  let record: (String?) -> Void
  @State private var monitor: Any?
  var body: some View {
    Button(action: recording ? cancel : begin) {
      Text(recording ? "Press Keys" : label.isEmpty ? "Add" : label).frame(minWidth: Metric.shortcutField)
        .foregroundStyle(label.isEmpty && !recording ? .secondary : .primary)
    }
    .onChange(of: recording) { _, recording in recording ? listen() : stop() }
    .onDisappear(perform: stop)
  }
  private func listen() {
    stop()
    monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
      guard event.type == .keyDown else { return event }
      switch KeyCombination.name(event) {
      case "Escape": cancel()
      case "Backspace", "Delete": record(nil)
      case let key?: record(key)
      case nil: break
      }
      return nil
    }
  }
  private func stop() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
  }
}
