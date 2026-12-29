import AppKit

/// The evaluation build of Commonplace: one window on its own library
/// (`~/Library/Application Support/Commonplace Evaluation`). It cannot open any other build's notes.
@main @MainActor
final class Evaluation: NSObject, NSApplicationDelegate {
  private var window: WindowController?
  private var library: Library?

  static func main() {
    let app = NSApplication.shared, delegate = Evaluation()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    #if SELF_TEST
      // The checking tool's window is never the front one, and has no Dock icon.
      if Measure.requested { app.setActivationPolicy(.accessory) }
    #endif
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // WebKit draws spelling underlines only when this is on, and it is off until someone chooses Edit > Spelling and
    // Grammar > Check Spelling While Typing. A default, not a write: that menu item still overrides it.
    UserDefaults.standard.register(defaults: [AppConfig.spellCheckKey: true])
    #if SELF_TEST
      if Measure.requested {
        Measure.prepare()
        guard let controller = open() else { return }
        window = controller
        return Measure.run(controller)
      }
      // The self-test drives the window on the editor's practice notes, never on a library, unless it is given a
      // throwaway folder (COMMONPLACE_DATA_DIR): then the checks that depend on the note list run with it.
      let throwaway = ProcessInfo.processInfo.environment[AppConfig.dataDirectoryVariable] != nil
      guard let controller = throwaway ? open() : WindowController(model: EditorModel(), library: nil) else { return }
      window = controller
      controller.showWindow(nil)
      NSApp.activate()
      if ProcessInfo.processInfo.environment["SELF_TEST_SIDEBAR"] == "hidden" { controller.sidebar?.isCollapsed = true }
      // A library build opens a note as the app does; a new library with no last place opens its first one.
      if let notes = library?.notes {
        Task {
          await notes.start()
          if notes.openID == nil, let first = notes.notes.first?.meta.id { await notes.openNote(first) }
        }
      }
      Checks.run(controller)
    #else
      guard let made = open() else { return }
      window = made
      made.showWindow(nil)
      NSApp.activate()
      if let notes = library?.notes {
        let started = Task { await notes.start() }
        ReminderCenter.shared.attach(notes, starting: started)
        Task { [weak self] in
          await started.value
          self?.window?.sync?.startAutomatic()
        }
        notes.tasksMayHaveChanged = { ReminderCenter.shared.sync() }
      }
      NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self, let notes = self.library?.notes else { return }
          Task {
            await notes.save()
            // Tried, with no promise: the Mac may sleep before it finishes.
            await self.window?.sync?.model.auto.leaving { try? await Task.sleep(for: AppConfig.quitSendWait) }
          }
        }
      }
    #endif
  }

    /// Opens the library and builds the window, or says why it cannot and quits.
    private func open() -> WindowController? {
      let store: NoteStore
      do {
        let paths = try AppPaths.evaluation()
        #if SELF_TEST
          // A folder that stands in for GitHub in the self-test. The normal app manages no such folder.
          let shared = [paths.root.appending(path: "practice-shared", directoryHint: .isDirectory)]
          try FileManager.default.createDirectory(at: shared[0], withIntermediateDirectories: true)
          store = try EvaluationLibrary.open(paths, testSharedFolders: shared)
        #else
          store = try EvaluationLibrary.open(paths)
        #endif
      } catch {
        let refused = (error as? AppPaths.Failure) == .otherLibrary
        // Never the error's own text: it can contain a folder or note name.
        stop(
          refused ? "This build only opens its own library" : "Your notes could not be opened",
          refused ? "The folder asked for belongs to another version of Commonplace. Nothing was changed." : "Nothing was changed. Quit and open Commonplace again.")
        return nil
      }
      #if SELF_TEST
        if Measure.requested { Measure.opened(store) }
      #endif
      NSSetUncaughtExceptionHandler { exception in
        if let paths = try? AppPaths.evaluation() { try? CrashLog.write(paths, kind: exception.name.rawValue, stack: exception.callStackSymbols) }
      }
      let model = EditorModel()
      let pictures = AttachmentScheme(store: store)
      let transport = WebTransport(model: model, reload: {})
      let notes = NotesModel(store: store, page: transport, places: DefaultsLastPlace())
      let library = Library(notes: notes, pictures: pictures, folder: (try? AppPaths.evaluation())?.library)
      self.library = library
      let controller = WindowController(model: model, library: library)
      transport.reload = { [weak controller] in controller?.editor.reloadPage() }
      // Which note New Task writes to, per library and on this Mac only.
      let tasksNoteKey = AppConfig.tasksNoteKey + "." + ((try? AppPaths.evaluation())?.library.path(percentEncoded: false) ?? "")
      notes.tasksNoteID = { UserDefaults.standard.string(forKey: tasksNoteKey) }
      notes.rememberTasksNote = { UserDefaults.standard.set($0, forKey: tasksNoteKey) }
      let folder = library.folder
      notes.isNameTaken = { name in folder.map { NewTask.isTaken(name, in: $0) } ?? false }
      model.holdLooks = { notes.beginLooksPreview() }
      model.releaseLooks = { notes.endLooksPreview($0, after: $1) }
      model.openSession = { notes.openSession }
      controller.editor.onPageEvent = { request in
        switch request {
        case .changed(let session, let revision): notes.pageChanged(session: session, revision: revision)
        case .titled(let session): notes.pageTitled(session: session)
        case .looks(let session): notes.pageLooksChanged(session: session)
        case .attach(let file): notes.pageAttach(file)
        case .mention(let request): notes.pageMention(request)
        case .complete(let session, let revision, let line, let text, let request):
          Task { await notes.completeFromPage(session: session, revision: revision, line: line, text: text, request: request) }
        case .chip(let session, let line, let text, let field, let rect):
          guard let item = notes.openTaskLine(session: session, line: line, text: text) else { break }
          guard item.task.canSchedule, !item.task.done else { notes.notice = TaskChoicePopUp.unavailableNotice; break }
          controller.editor.showChoices(item, field: field, at: rect, notes: notes)
        case .leave: controller.focusListRow()
        case .ready:
          notes.setPalettes(Dictionary(model.catalogue.palettes.map { ($0.id, $0.colors.compactMap { StickyScheme.hex($0.hex) }) }, uniquingKeysWith: { first, _ in first }))
        default: break
        }
      }
      controller.editor.taskItems = { target, rect, view in
        // The clicked line as the menu opened, never the caret's: a selection can end on another task.
        guard let session = target.session, target.revision != nil, let line = target.line, let text = target.text,
          let item = notes.schedulableTaskLine(session: session, line: line, text: text)
        else { return [] }
        return TaskChoicePopUp.items(item, beside: rect, of: view, notes: notes)
      }
      controller.editor.onProcessEnded = { Task { await notes.pageStopped() } }
      if let paths = try? AppPaths.evaluation() {
        #if SELF_TEST
          // The self-test never touches the real keychain.
          let services = KeychainServices(store: MemorySecrets())
        #else
          let services = KeychainServices()
        #endif
        let syncing = SyncScreenModel(
          sync: SyncController(paths: paths, store: store, notes: notes, services: services), notes: notes, paths: paths, store: store)
        controller.sync = SyncScreens(syncing, window: controller)
        let quick = QuickSticky(notes: notes, store: store, drafts: QuickDraftStore(folder: paths.drafts), pictures: pictures)
        quick.showMain = { [weak controller] in controller?.showWindow(nil) }
        controller.quickSticky = quick
        syncing.saveElsewhere = { [weak quick] in await quick?.save() == nil }
        GlobalShortcut.shared.pressed = { [weak quick] in quick?.invoke() }
        // A shortcut another app has taken since is shown as it was set; the File command still works.
        #if SELF_TEST
          if !Measure.requested { _ = GlobalShortcut.shared.restore() }
        #else
          _ = GlobalShortcut.shared.restore()
        #endif
      }
      return controller
    }

    private func stop(_ title: String, _ message: String) {
      #if SELF_TEST
        if Measure.requested { Measure.refuse(title) }
      #endif
      let alert = NSAlert()
      alert.messageText = title
      alert.informativeText = message
      alert.addButton(withTitle: "Quit")
      alert.runModal()
      NSApp.terminate(nil)
    }

  func applicationDidBecomeActive(_ notification: Notification) {
    if let notes = library?.notes {
      Task {
        await notes.refresh()
        await window?.sync?.model.auto.checkNow()
      }
    }
    #if !SELF_TEST
      ReminderCenter.shared.sync()
    #endif
  }

  func applicationDidResignActive(_ notification: Notification) {
    Task {
      await window?.quickSticky?.save()
      await library?.notes.save()
    }
  }

  /// Quitting waits for the save. A failed save keeps a recovery copy, and if even that fails the app stays open.
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard let notes = library?.notes else { return .terminateNow }
    Task {
      let (allowed, held) = await notes.quit(typed: { window?.quickSticky?.typed ?? 0 }) {
        await window?.quickSticky?.save()
      }
      // Closing the window is what asked to quit: cancelled, it needs a window to come back to.
      if !allowed { window?.showWindow(nil) }
      if !allowed, held != nil { window?.quickSticky?.reveal() }
      if allowed { await window?.sync?.sendBeforeQuitting() }
      NSApp.reply(toApplicationShouldTerminate: allowed)
    }
    return .terminateLater
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
