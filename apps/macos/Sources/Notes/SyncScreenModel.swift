import Foundation
import Observation
import PSC

/// What the sync screens show, and the decisions they make. The windows and sheets are in the app.
@MainActor @Observable final class SyncScreenModel {
    @ObservationIgnored let sync: SyncController
    @ObservationIgnored let notes: NotesModel
    @ObservationIgnored private let resolver: ConflictResolver
    /// Saves Quick Sticky. False when its text could not be saved.
    @ObservationIgnored var saveElsewhere: () async -> Bool = { true }
    /// When syncing happens by itself.
    @ObservationIgnored let auto: AutoSync
    /// Notes removed here because they were deleted elsewhere.
    private(set) var removed: [RemovedNote] = []
    private(set) var automatic = true
    private(set) var deletionsWaiting: Int?
    /// Told when the toolbar's status may be out of date.
    @ObservationIgnored var changed: () -> Void = {}

    private(set) var settings: SyncSettings?
    private(set) var isSyncing = false
    private(set) var isStopping = false
    private(set) var isConnecting = false
    private(set) var code: SignInCode?
    private(set) var conflicts: [Conflict] = []
    /// The last connect or disconnect answer, shown under the form.
    var message: String?
    private(set) var needsSignIn = false

    init(sync: SyncController, notes: NotesModel, paths: AppPaths, store: NoteStore) {
        (self.sync, self.notes) = (sync, notes)
        resolver = ConflictResolver(paths: paths, store: store)
        auto = AutoSync(sync: sync)
        sync.changed = { [weak self] in self?.reload() }
        notes.typed = { [weak auto] in auto?.typed() }
        reload()
    }

    func reload() {
        settings = sync.settings
        (isSyncing, isStopping, isConnecting) = (sync.isSyncing, sync.isStopping, sync.isConnecting)
        // Reading PSC's record while it works would only get in its way.
        if !isSyncing, !isConnecting {
            conflicts = sync.conflicts() ?? []
            removed = sync.removed()
        }
        (automatic, deletionsWaiting) = (sync.automatic, sync.state.deletionsWaiting)
        if sync.state.needsSignIn == true { needsSignIn = true }
        changed()
    }

    // MARK: Words

    /// The line under the sidebar, or nil.
    var statusLine: String? {
        if auto.isChecking { return SyncMessages.checking }
        return deletionsWaiting.map(SyncMessages.waiting)
    }

    func restoreRemoved(_ id: String) async {
        if let words = await sync.restoreRemoved(id) {
            notes.notice = Notice(kind: .warning, title: "Sync", message: words)
        }
        reload()
    }

    func forgetRemoved(_ id: String) async {
        if let words = await sync.forgetRemoved(id) {
            notes.notice = Notice(kind: .warning, title: "Sync", message: words)
        }
        reload()
    }

    /// The Info pane's line.
    var infoText: String {
        if isSyncing { return "Syncing…" }
        guard let settings else { return "Off" }
        if needsSignIn { return "Sign in again" }
        if !conflicts.isEmpty { return "Conflicts to review: \(conflicts.count)" }
        guard let last = settings.lastSync else { return "Not synced yet" }
        return "Synced \(last.formatted(date: .abbreviated, time: .shortened))"
    }

    /// What the save state shows while a sync runs, or nil.
    var savingText: String? {
        guard isSyncing else { return nil }
        return notes.hasUnsavedChanges ? "Will save after sync" : "Syncing…"
    }

    // MARK: Connect and sync

    /// The fields of the connect form. The shared-folder route cannot be chosen here.
    func connect(
        owner: String, repository: String, branch: String, clientId: String, device: String, createNew: Bool
    ) async {
        var wanted = SyncSettings()
        (wanted.owner, wanted.repository, wanted.branch) = (owner, repository, branch)
        (wanted.clientId, wanted.deviceLabel) = (clientId, device)
        await connect(wanted, createNew: createNew)
    }

    func connect(_ wanted: SyncSettings, createNew: Bool) async {
        message = nil
        let result = await sync.connect(wanted, createNew: createNew) { [weak self] in self?.code = $0 }
        code = nil
        message = result.message.isEmpty ? nil : result.message
        if result.status == .done { needsSignIn = false }
        reload()
    }

    /// What to say after a sync, or nil when there is nothing the person must hear.
    func finished(_ result: SyncResult) -> String? {
        needsSignIn = result.status == .signInAgain
        message = nil
        reload()
        switch result.status {
        case .done:
            if result.conflictsUnknown { return "\(result.message) Conflicts could not be checked." }
            if !conflicts.isEmpty { return "\(result.message) Open Sync settings to review conflicts." }
            return nil
        case .cancelled: return isStopping ? nil : result.message
        case .needsConfirmation: return nil
        case .signInAgain, .problem: return result.message
        }
    }

    // MARK: Conflicts

    func pair(_ conflict: Conflict) -> ConflictPair? { resolver.open(conflict) }

    /// Saves what is being typed first, so the choice is made on what the person really has.
    func apply(_ shown: ConflictPair, _ choice: ConflictChoice) async -> ConflictResolution {
        let involved = [shown.conflict.path, shown.conflict.copyPath]
        if let open = notes.openPath,
            involved.contains(where: { $0.caseInsensitiveCompare(open) == .orderedSame })
        {
            guard await notes.save().isSafe, !notes.hasUnsavedChanges else { return .failed }
        }
        guard await saveElsewhere() else { return .failed }
        let result = resolver.apply(
            shown, choice,
            held: sync.isSyncing || sync.awaitsFirstSync || sync.isHeld(shown.conflict.copyPath))
        await notes.refresh()
        reload()
        return result
    }

    func dismiss(_ conflict: Conflict) async -> ConflictResolution {
        let result = resolver.dismiss(conflict)
        reload()
        return result
    }

    #if SELF_TEST
        /// Made-up conflicts for the self-test's picture.
        func showPractice(_ made: [Conflict]) { conflicts = made }
    #endif
}
