import SwiftUI

@MainActor enum SettingsWindow {
  /// Notifications need a library.
  static func listed(_ pane: SettingsPane, usesLibrary: Bool) -> Bool { usesLibrary || (pane != .notifications && pane != .sync) }

  /// The window opens on `pane`, or else on the one last shown.
  static func make(
    _ model: EditorModel, usesLibrary: Bool, pane: SettingsPane? = nil, sync: SyncScreens? = nil, changed: @escaping () -> Void
  ) -> SettingsController {
    let last = UserDefaults.standard.string(forKey: AppConfig.settingsPaneKey).flatMap(SettingsPane.init)
    let selection = SettingsSelection(pane ?? last.flatMap { listed($0, usesLibrary: usesLibrary) ? $0 : nil } ?? .general)
    let controller = NSHostingController(
      rootView: SettingsView(model: model, usesLibrary: usesLibrary, sync: sync, changed: changed, selection: selection))
    controller.sizingOptions = []
    controller.preferredContentSize = Metric.settings
    let window = NSWindow(contentViewController: controller)
    window.styleMask = [.titled, .closable, .fullSizeContentView]
    // The sidebar runs up into the titlebar, so the traffic lights sit on it, as in System Settings.
    window.titlebarAppearsTransparent = true
    window.titlebarSeparatorStyle = .none
    window.titleVisibility = .hidden
    window.isReleasedWhenClosed = false
    window.setContentSize(Metric.settings)
    window.center()
    return SettingsController(window: window, selection: selection)
  }
}

/// The chosen pane, which a command can also set on the open window.
@MainActor @Observable final class SettingsSelection {
  var pane: SettingsPane {
    didSet { if pane != oldValue { show() } }
  }
  /// The title is not drawn (the sidebar names the pane); the Window menu and VoiceOver read it.
  @ObservationIgnored weak var window: NSWindow? {
    didSet { show() }
  }
  init(_ pane: SettingsPane) { self.pane = pane }

  private func show() {
    window?.title = pane.name
    UserDefaults.standard.set(pane.rawValue, forKey: AppConfig.settingsPaneKey)
  }
}

final class SettingsController: NSWindowController {
  private let selection: SettingsSelection

  init(window: NSWindow, selection: SettingsSelection) {
    self.selection = selection
    super.init(window: window)
    selection.window = window
  }
  required init?(coder: NSCoder) { nil }

  func select(_ pane: SettingsPane) { selection.pane = pane }
}

/// The Settings window: a pane list on the left and the chosen pane on the right.
/// The same shape as System Settings and Craft, so panes can be added as the app grows.
private struct SettingsView: View {
  let model: EditorModel
  let usesLibrary: Bool
  let sync: SyncScreens?
  let changed: () -> Void
  let selection: SettingsSelection

  var body: some View {
    NavigationSplitView {
      List(selection: Binding<SettingsPane?>(get: { selection.pane }, set: { if let pane = $0 { selection.pane = pane } })) {
        Section("Settings") {
          ForEach(SettingsPane.allCases.filter { SettingsWindow.listed($0, usesLibrary: usesLibrary) }) { pane in
            Label(pane.name, systemImage: pane.symbol).tag(pane)
          }
        }
      }
      .listStyle(.sidebar)
      .navigationSplitViewColumnWidth(min: Metric.settingsSidebar.minimum, ideal: Metric.settingsSidebar.ideal, max: Metric.settingsSidebar.maximum)
    } detail: {
      switch selection.pane {
      case .general: GeneralSettings(model: model, usesLibrary: usesLibrary, changed: changed)
      case .writing: WritingSettings(model: model)
      case .appearance: AppearanceSettings(model: model)
      case .shortcuts: ShortcutSettings(model: model)
      case .notifications: NotificationSettings()
      case .sync: if let sync { SyncSettingsView(screens: sync) }
      }
    }
  }
}

enum SettingsPane: String, CaseIterable, Identifiable {
  case general, writing, appearance, shortcuts, notifications, sync
  var id: String { rawValue }
  var name: String {
    switch self {
    case .general: "General"
    case .writing: "Writing"
    case .appearance: "Appearance"
    case .shortcuts: "Shortcuts"
    case .notifications: "Notifications"
    case .sync: "Sync"
    }
  }
  var symbol: String {
    switch self {
    case .general: "gearshape"
    case .writing: "pencil.line"
    case .appearance: "paintpalette"
    case .shortcuts: "keyboard"
    case .notifications: "bell"
    case .sync: "arrow.triangle.2.circlepath"
    }
  }
}

private struct GeneralSettings: View {
  @Bindable var model: EditorModel
  let usesLibrary: Bool
  let changed: () -> Void
  @AppStorage(AppConfig.appearanceModeKey) private var appearanceMode = WindowController.appearanceDefault
  var body: some View {
    Form {
      Section {
        Picker("App Appearance", selection: $appearanceMode) {
          ForEach(WindowController.appearanceChoices, id: \.mode) { Text($0.title).tag($0.mode) }
        }
        .onChange(of: appearanceMode) { _, mode in WindowController.applyAppearanceMode(mode) }
      }
      Section("Toolbar") {
        Toggle("Show word count", isOn: $model.showDetails)
      }
      if usesLibrary {
        Section("Quick Sticky") { QuickShortcutSetting() }
      }
      Section {
        Text("Appearance, focus, swipe, word count and shortcut choices are remembered on this Mac. "
          + (usesLibrary
            ? "Notes and looks are saved in the evaluation library."
            : "Practice notes are not saved and disappear when you quit."))
          .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    // A consistent breath below the last section in every pane.
    .contentMargins(.bottom, Metric.gap, for: .scrollContent)
    .onChange(of: [model.showDetails]) { changed() }
  }
}

/// Focus and the list's swipe actions.
private struct WritingSettings: View {
  let model: EditorModel
  var body: some View {
    Form {
      Section {
        Text("Choose what the page emphasizes. Turn Focus Mode on, and hide the interface, in View › Focus.")
          .font(.callout).foregroundStyle(.secondary)
        ForEach(["focus.paragraph", "focus.sentence", "focus.typewriter"], id: \.self) { id in
          Toggle(model.command(id)?.name ?? id, isOn: Binding(get: { model.state(id).isOn }, set: { _ in model.run(id) }))
        }
      } header: {
        Text("Focus")
      } footer: {
        // They are alternatives, not layers: one emphasis is active at a time.
        Text("Paragraph dims everything outside the paragraph at the caret; Sentence narrows that to the current sentence.")
      }
      LinkSettings(model: model)
      SwipeSettings()
    }
    .formStyle(.grouped)
    // A consistent breath below the last section in every pane.
    .contentMargins(.bottom, Metric.gap, for: .scrollContent)
  }
}

/// How a new link is named, each choice with what it would write.
private struct LinkSettings: View {
  @Bindable var model: EditorModel
  var body: some View {
    Section {
      Picker("Default Display", selection: $model.linkDisplay) {
        ForEach(LinkText.allCases.filter { $0 != .custom }) { choice in
          VStack(alignment: .leading) {
            Text(choice.label)
            Text(choice.words(for: AppConfig.linkExample) ?? "").font(.caption).foregroundStyle(.secondary)
          }
          .tag(choice)
        }
      }
      .pickerStyle(.radioGroup)
    } header: {
      Text("Links")
    } footer: {
      Text("For links pasted from now on. Names already in your notes stay as they are.")
    }
  }
}

/// The note's own look controls, shared with the inspector.
private struct AppearanceSettings: View {
  let model: EditorModel
  var body: some View {
    AppearanceControls(model: model, scope: .application, styleLayout: .grid) {
      Text("These choices apply to every note. The open note can override any of them.")
        .font(.callout).foregroundStyle(.secondary)
    }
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
    // A consistent breath below the last section in every pane.
    .contentMargins(.bottom, Metric.gap, for: .scrollContent)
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
    return VStack(alignment: .leading, spacing: Metric.gap / 2) {
      LabeledContent(command.name) {
        HStack {
          // The arrow keeps its place whether or not it shows.
          SymbolButton(symbol: "arrow.uturn.backward.circle") { reset(command.id) }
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
