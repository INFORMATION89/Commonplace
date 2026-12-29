import AppKit
import Network
import SwiftUI

/// The sync questions and sheets. What they say and decide is in SyncScreenModel.
@MainActor final class SyncScreens {
  let model: SyncScreenModel
  private weak var window: WindowController?
  private var conflictSheet: NSWindow?

  static let disconnectText = """
    Sync first so your other devices get your latest changes.

    If you disconnect without syncing, changes and deletions not synced yet stay on this Mac, and are sent if it reconnects to the same repository.

    Disconnect forgets the sign-in on this Mac. Your notes stay here.
    """

  init(_ model: SyncScreenModel, window: WindowController) {
    (self.model, self.window) = (model, window)
    model.changed = { [weak window] in window?.syncChanged() }
  }

  /// The window the person is in: Settings when it is in front, else the main one.
  private var front: NSWindow? { NSApp.keyWindow.flatMap { $0.canBecomeMain ? $0 : nil } ?? window?.window }

  private var ticking: Task<Void, Never>?
  private var network: NWPathMonitor?

  /// Starts automatic sync, once the library is open. Nothing is sent until the person has turned it on (9.3).
  func startAutomatic() {
    let auto = model.auto
    let notes = model.notes
    auto.personBusy = { [weak notes] in
      if NSApp.modalWindow != nil || NSApp.windows.contains(where: { $0.attachedSheet != nil }) {
        return true
      }
      guard let notes else { return false }
      if notes.taskDraft != nil || !notes.taskRenames.isEmpty { return true }
      return await notes.titleIsHalfTyped()
    }
    model.sync.announceConflicts()
    ticking = Task {
      await auto.checkNow()
      while !Task.isCancelled {
        try? await Task.sleep(for: AppConfig.autoTick)
        await auto.tick()
      }
    }
    let network = NWPathMonitor()
    var connected = true
    network.pathUpdateHandler = { path in
      MainActor.assumeIsolated {
        let now = path.status == .satisfied
        if now, !connected { Task { await auto.checkNow() } }
        connected = now
      }
    }
    network.start(queue: .main)
    self.network = network
  }

  static func sendingQuestion() -> NSAlert {
    let alert = NSAlert()
    alert.messageText = "Sending your last changes"
    alert.informativeText =
      "Your notes are saved on this Mac. What is not sent now is sent the next time Commonplace opens."
    alert.addButton(withTitle: "Quit Now")
    return alert
  }

  /// Quitting with something unsent: one last sync, for up to ten seconds or until Quit Now.
  func sendBeforeQuitting() async {
    guard model.sync.mayStart(leaving: true), model.sync.hasUnsent, let window, let parent = window.window
    else { return }
    window.showWindow(nil)
    let alert = Self.sendingQuestion()
    let pressed = Task { _ = await alert.beginSheetModal(for: parent) }
    await model.auto.leaving {
      let timer = Task {
        try? await Task.sleep(for: AppConfig.quitSendWait)
        if !Task.isCancelled { parent.endSheet(alert.window) }
      }
      await pressed.value
      timer.cancel()
    }
    parent.endSheet(alert.window)
  }

  var commandTitle: String { model.isSyncing ? "Stop Syncing" : "Sync Now" }

  /// The File command and the Settings button.
  func command() {
    if model.isSyncing {
      Task { await model.sync.stop() }
    } else if model.settings == nil {
      window?.showSettings(.sync)
    } else {
      Task { await syncNow() }
    }
  }

  private func syncNow() async {
    var result = await model.sync.sync()
    while result.status == .needsConfirmation, let batch = result.deletions {
      model.reload()
      guard await approve(batch) else {
        report("Nothing was removed. Sync did not finish.")
        return
      }
      result = await model.sync.confirmDeletions(batch)
    }
    if let words = model.finished(result) { report(words) }
  }

  /// One quiet message, where the app's other messages show.
  private func report(_ words: String) {
    window?.library?.notes.notice = Notice(kind: .warning, title: "Sync", message: words)
  }

  // MARK: Questions

  static func deletionQuestion(_ batch: DeletionBatch) -> NSAlert {
    let alert = NSAlert()
    alert.messageText = "Remove \(batch.count) of \(batch.total) notes?"
    alert.informativeText =
      "Syncing would remove them so that this Mac and GitHub match. Choose Cancel to remove nothing. "
      + "Earlier versions stay in the GitHub repository's history."
    let cancel = alert.addButton(withTitle: "Cancel")
    alert.addButton(withTitle: "Remove").hasDestructiveAction = true
    // Return cancels too: nothing approves by itself. A button holds one key, so Escape has its own unseen one.
    cancel.keyEquivalent = "\r"
    let escape = NSButton(title: "", target: cancel, action: #selector(NSButton.performClick(_:)))
    escape.keyEquivalent = "\u{1b}"
    escape.frame = .zero
    (escape.isBordered, escape.isTransparent) = (false, true)
    escape.setAccessibilityElement(false)
    alert.accessoryView = escape
    return alert
  }

  static func disconnectQuestion() -> NSAlert {
    let alert = NSAlert()
    alert.messageText = "Disconnect from GitHub?"
    alert.informativeText = disconnectText
    alert.addButton(withTitle: "Sync, then disconnect")
    alert.addButton(withTitle: "Disconnect without syncing")
    alert.addButton(withTitle: "Cancel")
    return alert
  }

  private func ask(_ alert: NSAlert) async -> NSApplication.ModalResponse {
    guard let front else { return .abort }
    return await alert.beginSheetModal(for: front)
  }

  private func approve(_ batch: DeletionBatch) async -> Bool {
    await ask(Self.deletionQuestion(batch)) == .alertSecondButtonReturn
  }

  func disconnect() {
    Task {
      let result: SyncResult
      switch await ask(Self.disconnectQuestion()) {
      case .alertFirstButtonReturn: result = await model.sync.syncThenDisconnect { await self.approve($0) }
      case .alertSecondButtonReturn: result = model.sync.disconnect()
      default: return
      }
      model.message = result.message
      model.reload()
      // Still connected: said where the person can see it, whichever window asked.
      if model.settings != nil { report(result.message) }
    }
  }

  /// What a sync message offers.
  func act(_ action: Notice.Action) {
    switch action {
    case .review: reviewConflicts()
    case .signIn:
      window?.showSettings(.sync)
      if let settings = model.settings, !model.isConnecting {
        Task { await model.connect(settings, createNew: false) }
      }
    case .restoreRemoved(let id): Task { await model.restoreRemoved(id) }
    }
  }

  // MARK: Conflicts

  func reviewConflicts() {
    guard conflictSheet == nil, let front else { return }
    let view = ConflictsView(model: model, sync: { [weak self] in self?.command() }) { [weak self] in self?.closeConflicts() }
    let sheet = NSWindow(contentViewController: NSHostingController(rootView: view))
    sheet.title = "Conflicts"
    sheet.styleMask = [.titled, .resizable]
    sheet.setContentSize(Metric.conflictSheet)
    conflictSheet = sheet
    front.beginSheet(sheet) { [weak self] _ in self?.conflictSheet = nil }
  }

  private func closeConflicts() {
    guard let sheet = conflictSheet else { return }
    sheet.sheetParent?.endSheet(sheet)
  }
}

/// The conflicts to decide, and the two versions of the chosen one side by side. Nothing here edits a note.
struct ConflictsView: View {
  let model: SyncScreenModel
  let sync: () -> Void
  let close: () -> Void
  @State private var chosen: String?
  @State private var pair: ConflictPair?
  @State private var note: String?
  @State private var dismissing = false

  private var conflict: Conflict? { model.conflicts.first { $0.copyPath == chosen } ?? model.conflicts.first }

  private static func title(_ path: String) -> String { ((path as NSString).lastPathComponent as NSString).deletingPathExtension }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        List(selection: $chosen) {
          ForEach(model.conflicts, id: \.copyPath) { Text(Self.title($0.path)).tag($0.copyPath) }
        }
        .frame(width: Metric.conflictList)
        .accessibilityLabel("Conflicts")
        Divider()
        detail.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      Divider()
      buttons.padding()
    }
    .frame(minWidth: Metric.conflictSheet.width, minHeight: Metric.conflictSheet.height)
    .onAppear { show() }
    .onChange(of: chosen) { note = nil; show() }
    .onChange(of: model.conflicts) { if pair?.conflict != conflict { show() } }
    .confirmationDialog("Hide this conflict? No files will be changed or deleted.", isPresented: $dismissing) {
      Button("Dismiss conflict") { dismiss() }
      Button("Cancel", role: .cancel) {}
    }
  }

  @ViewBuilder private var detail: some View {
    if let conflict {
      VStack(alignment: .leading, spacing: Metric.gap) {
        Text("Two versions of “\(Self.title(conflict.path))”").font(.headline)
        if let note { Text(note).foregroundStyle(.secondary) }
        if let pair {
          HStack(spacing: Metric.gap) {
            version("This Mac’s version", pair.thisMac.text)
            version("The other version", pair.other.text)
          }
        } else if conflict.pending {
          Text("This copy is still being synced. Sync once more, then try again.")
          Button("Sync now", action: sync).disabled(model.isSyncing)
          Spacer()
        } else {
          Text("One of the two versions is missing or cannot be read.")
          Button("Dismiss") { dismissing = true }
          Spacer()
        }
      }
    } else {
      Text("No conflicts to review.").foregroundStyle(.secondary)
    }
  }

  private func version(_ name: String, _ text: String) -> some View {
    VStack(alignment: .leading) {
      Text(name).font(.subheadline).foregroundStyle(.secondary)
      // A constant binding: the text scrolls and can be selected, and typing changes nothing.
      TextEditor(text: .constant(text)).font(.body).border(.separator).accessibilityLabel("\(name), read only")
    }
  }

  private var buttons: some View {
    HStack {
      Button("Decide Later", action: close).keyboardShortcut(.cancelAction)
      Spacer()
      Button("Keep the Other") { apply(.keepOther) }.disabled(pair == nil)
      Button("Keep This Mac’s") { apply(.keepThisDevice) }.disabled(pair == nil)
      Button("Keep Both") { apply(.keepBoth) }.disabled(pair == nil)
    }
  }

  private func show() {
    guard let conflict else { pair = nil; return }
    pair = model.pair(conflict)
  }

  private func apply(_ choice: ConflictChoice) {
    guard let shown = pair else { return }
    Task {
      switch await model.apply(shown, choice) {
      case .done: note = nil
      case .changed: note = "A version changed while you were looking. Here are the current ones."
      case .held: note = "This copy is still being synced. Sync once more, then try again."
      case .failed: note = "The choice could not be applied. Nothing was lost."
      }
      show()
      if model.conflicts.isEmpty { close() }
    }
  }

  private func dismiss() {
    guard let conflict else { return }
    Task {
      if await model.dismiss(conflict) != .done { note = "The conflict could not be dismissed. Review it again." }
      show()
    }
  }
}

/// Settings › Sync.
struct SyncSettingsView: View {
  let screens: SyncScreens
  @State private var owner = ""
  @State private var repository = ""
  @State private var branch = ""
  @State private var clientId = ""
  @State private var device = ""
  @State private var isNew = false

  private var model: SyncScreenModel { screens.model }

  var body: some View {
    Form {
      if let settings = model.settings {
        connected(settings)
      } else {
        connectForm
      }
    }
    .formStyle(.grouped)
    .contentMargins(.bottom, Metric.gap, for: .scrollContent)
    .onAppear {
      let start = model.sync.suggested
      (owner, repository, branch) = (start.owner, start.repository, start.branch)
      (clientId, device) = (start.clientId, start.deviceLabel)
    }
    .onChange(of: model.code) {
      if model.code != nil { AccessibilityNotification.Announcement("Waiting for GitHub").post() }
    }
    .onChange(of: model.isConnecting) {
      if !model.isConnecting { AccessibilityNotification.Announcement(model.message ?? "Connected").post() }
    }
  }

  @ViewBuilder private var connectForm: some View {
    Section("Connect to GitHub") {
      TextField("Repository owner", text: $owner)
        .autocorrectionDisabled()
      TextField("Repository name", text: $repository)
        .autocorrectionDisabled()
      TextField("Branch", text: $branch, prompt: Text("Empty for the default"))
        .autocorrectionDisabled()
      TextField("GitHub App client ID", text: $clientId)
        .autocorrectionDisabled()
      Text("Shown as “Client ID” on your GitHub App’s settings page on GitHub.")
        .font(.caption).foregroundStyle(.secondary)
      TextField("Name of this Mac", text: $device)
    }
    .disabled(model.isConnecting)
    Section {
      Toggle("This repository is new and empty", isOn: $isNew).disabled(model.isConnecting)
    } footer: {
      Text("Turn this on for the first device only.").foregroundStyle(.secondary)
    }
    Section { signIn { connect(createNew: isNew) } }
  }

  @ViewBuilder private func signIn(_ start: @escaping () -> Void) -> some View {
    if model.isConnecting {
      if let code = model.code {
        LabeledContent("Enter this code on GitHub") {
          HStack {
            Text(code.code).font(.title2.monospaced()).textSelection(.enabled)
            Button("Copy") {
              NSPasteboard.general.clearContents()
              NSPasteboard.general.setString(code.code, forType: .string)
            }
            .accessibilityLabel("Copy code")
          }
        }
        Button("Open GitHub") { NSWorkspace.shared.open(code.page) }
        HStack {
          ProgressView().controlSize(.small).accessibilityHidden(true)
          Text("Waiting for GitHub. This can take a few seconds after you enter the code.")
            .foregroundStyle(.secondary)
        }
      } else {
        HStack {
          ProgressView().controlSize(.small).accessibilityHidden(true)
          Text("Contacting GitHub…")
        }
      }
      Button("Cancel") { model.sync.cancelConnect() }
    } else {
      Button("Connect", action: start)
    }
    if let message = model.message { Text(message).foregroundStyle(.secondary) }
  }

  @ViewBuilder private func connected(_ settings: SyncSettings) -> some View {
    Section {
      LabeledContent("Repository", value: "\(settings.owner)/\(settings.repository)" + (settings.branch.isEmpty ? "" : " (branch \(settings.branch))"))
      LabeledContent("This Mac", value: settings.deviceLabel)
      LabeledContent("Last successful sync", value: settings.lastSync?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
      LabeledContent("Last result", value: model.isSyncing ? "Syncing…" : settings.lastResult ?? "None yet")
      if settings.lastSync == nil, !model.isSyncing, !model.needsSignIn {
        Text("Press Sync now to send your notes.")
      }
    } header: {
      if model.needsSignIn {
        Text("Connected")
      } else {
        Label("Connected", systemImage: "checkmark.circle.fill")
      }
    }
    if model.needsSignIn || model.isConnecting {
      Section("Sign in again") { signIn { Task { await model.connect(settings, createNew: false) } } }
    }
    if !model.conflicts.isEmpty {
      Section {
        LabeledContent("Conflicts to review", value: model.conflicts.count.formatted())
        Button("Review conflicts") { screens.reviewConflicts() }
      }
    }
    Section {
      Toggle(
        "Sync automatically",
        isOn: Binding(get: { model.automatic }, set: { model.sync.setAutomatic($0) }))
      if let line = model.statusLine { Text(line).foregroundStyle(.secondary) }
    } footer: {
      if model.automatic, model.sync.state.armed != true {
        Text("Starts after your next Sync now finishes.").foregroundStyle(.secondary)
      }
    }
    Section {
      HStack {
        Button(screens.commandTitle) { screens.command() }.disabled(model.isStopping || model.isConnecting)
        Spacer()
        Button("Disconnect…") { screens.disconnect() }.disabled(model.isSyncing || model.isConnecting)
      }
      if model.isStopping { Text(SyncMessages.stopping).foregroundStyle(.secondary) }
      if let message = model.message, !model.needsSignIn { Text(message).foregroundStyle(.secondary) }
    }
  }

  private func connect(createNew: Bool) {
    Task {
      await model.connect(
        owner: owner, repository: repository, branch: branch, clientId: clientId, device: device, createNew: createNew)
    }
  }
}
