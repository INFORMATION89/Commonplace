import CommonplaceCore
import Foundation
@preconcurrency import PSC

enum SyncStatus { case done, needsConfirmation, signInAgain, cancelled, problem }

/// Many removals waiting for the person's yes.
struct DeletionBatch: Equatable {
    var id: String
    var count: UInt64
    var total: UInt64
}

struct SyncResult {
    var status: SyncStatus
    var message: String
    var report: SyncReport?
    var deletions: DeletionBatch?
    var conflictsUnknown = false
    /// Nothing for the person to do: a later try may work.
    var fixesItself = false
    var askedToWait: Date?
}

struct SignInCode: Equatable {
    var page: URL
    var code: String
}

/// Runs PSC for this library: connect, sync with writes held, confirm removals and disconnect.
@MainActor final class SyncController {
    private let paths: AppPaths
    private let store: NoteStore
    private let notes: NotesModel
    private let services: KeychainServices
    private let budget: UInt64
    private var client: Psc?

    /// Test hooks: between the two passes, after PSC returns while writes are still held, and before a
    /// connection that is not cancelled yet is completed.
    var beforeSecondPass: () async -> Void = {}
    var afterSync: () async -> Void = {}
    var beforeCompleteConnect: () async -> Void = {}
    /// Told when anything a screen would show changes.
    var changed: () -> Void = {}

    private(set) var settings: SyncSettings?
    private(set) var isSyncing = false
    /// The running sync started by itself.
    private(set) var isAutomatic = false
    @ObservationIgnored private var interrupted = false
    @ObservationIgnored private var released: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored var now: () -> Date = { Date() }
    /// Told when the app changes something that syncs. Set by `AutoSync`.
    @ObservationIgnored var changedLocally: () -> Void = {}
    /// The person's own action stopped the running sync.
    var isInterrupted: Bool { interrupted }
    private(set) var isStopping = false
    private(set) var isConnecting = false
    private var cancellation = SyncCancellation()
    private var connectAttempt = 0
    private var cancelWaiting: (() -> Void)?

    init(
        paths: AppPaths, store: NoteStore, notes: NotesModel, services: KeychainServices = KeychainServices(),
        budget: UInt64 = AppConfig.syncBudgetMilliseconds
    ) {
        (self.paths, self.store, self.notes, self.services, self.budget) = (
            paths, store, notes, services, budget
        )
        settings = SyncFile.load(SyncSettings.self, from: paths.syncSettings)
        store.holds = { [weak self] path, isFolder, deletion in
            self?.holdReason(path, isFolder: isFolder, deletion: deletion)
        }
        notes.stopSync = { [weak self] in _ = await self?.stop() }
        notes.goFirst = { [weak self] in await self?.makeWay() }
        store.changing = { [weak self] in self?.noteChanged() }
        store.didDelete = { [weak self] in self?.noteDeleted($0, $1) }
        store.didRestore = { [weak self] in self?.noteRestored($0) }
    }

    /// The settings a connect form starts from.
    var suggested: SyncSettings {
        settings ?? SyncFile.load(SyncSettings.self, from: paths.syncDefaults) ?? SyncSettings()
    }

    private var busy: Bool { isSyncing || isConnecting }

    /// PSC takes its lease only on a folder named by its real path, and otherwise answers as if it were busy.
    static func canSync(_ paths: AppPaths) -> Bool {
        [paths.library, paths.pscData].allSatisfy {
            let given = URL(filePath: $0.path(percentEncoded: false))
            return given.standardizedFileURL.resolvingSymlinksInPath().path == given.path
        }
    }

    // MARK: Connect

    func connect(
        _ requested: SyncSettings, createNew: Bool, showCode: @escaping (SignInCode) -> Void
    ) async -> SyncResult {
        guard !busy else { return SyncResult(status: .problem, message: SyncMessages.busy) }
        guard Self.canSync(paths) else {
            return SyncResult(status: .problem, message: SyncMessages.unsupportedPlace)
        }
        var wanted = requested.trimmed()
        (wanted.lastSync, wanted.lastResult) = (nil, nil)
        guard wanted.isComplete else {
            return SyncResult(status: .problem, message: "Fill in every field except the branch.")
        }
        isConnecting = true
        connectAttempt += 1
        let attempt = connectAttempt
        changed()
        // Whichever answers first: PSC, or the person cancelling.
        let (stream, answer) = AsyncStream<SyncResult>.makeStream()
        cancelWaiting = {
            answer.yield(SyncResult(status: .cancelled, message: SyncMessages.signInCancelled))
            answer.finish()
        }
        Task {
            let result = await self.performConnect(
                wanted, createNew: createNew, attempt: attempt, showCode: showCode)
            answer.yield(result)
            answer.finish()
        }
        var result = SyncResult(status: .cancelled, message: SyncMessages.signInCancelled)
        for await first in stream {
            result = first
            break
        }
        if attempt == connectAttempt {
            isConnecting = false
            cancelWaiting = nil
        }
        changed()
        return result
    }

    func cancelConnect() {
        guard isConnecting else { return }
        connectAttempt += 1
        isConnecting = false
        cancelWaiting?()
        cancelWaiting = nil
    }

    private func performConnect(
        _ wanted: SyncSettings, createNew: Bool, attempt: Int, showCode: (SignInCode) -> Void
    ) async -> SyncResult {
        do {
            let new = try create(wanted)
            let step = try await new.beginConnect(route: Self.route(wanted))
            guard attempt == connectAttempt else { return SyncResult(status: .cancelled, message: "") }
            if case .deviceCode(let page, let code) = step {
                guard let url = URL(string: page), url.scheme == "https", url.host() == "github.com" else {
                    return SyncResult(status: .problem, message: "The sign-in page was not GitHub's.")
                }
                showCode(SignInCode(page: url, code: code))
            }
            await beforeCompleteConnect()
            _ = try await new.completeConnect(response: Self.response(wanted, createNew: createNew))
            guard attempt == connectAttempt else {
                // Cancelled, and it went through all the same: nothing is left connected.
                if settings == nil, !isConnecting { try? new.disconnect(keepLocalFiles: true) }
                return SyncResult(status: .cancelled, message: "")
            }
            do {
                try SyncFile.store(wanted, to: paths.syncSettings)
            } catch {
                // An earlier connection stays, so its deletions and conflict copies stay held.
                if settings != nil {
                    return SyncResult(status: .problem, message: SyncMessages.signInNotSaved)
                }
                // Without its settings a first connection would be half there, so none of it is kept.
                try? new.disconnect(keepLocalFiles: true)
                try? FileManager.default.removeItem(at: paths.syncSettings)
                (client, settings) = (nil, nil)
                return SyncResult(status: .problem, message: SyncMessages.notKept)
            }
            client = new
            settings = wanted
            // Automatic sync waits for the next Sync now that finishes completely (9.3).
            change {
                $0.armed = nil
                $0.needsSignIn = nil
                $0.waitUntil = nil
                $0.waitNamed = nil
                $0.deletionsWaiting = nil
                $0.failures = nil
                $0.told = nil
            }
            // The connected page says so itself.
            return SyncResult(status: .done, message: "")
        } catch {
            return Self.failure(error)
        }
    }

    // MARK: Sync

    func sync(_ trigger: SyncEvent.Trigger = .syncNow) async -> SyncResult {
        guard settings != nil else { return SyncResult(status: .problem, message: SyncMessages.notConnected) }
        guard !busy else { return SyncResult(status: .problem, message: SyncMessages.busy) }
        guard Self.canSync(paths) else {
            return SyncResult(status: .problem, message: SyncMessages.unsupportedPlace)
        }
        if trigger == .syncNow, let until = namedWait {
            return SyncResult(status: .problem, message: SyncMessages.providerWait(until))
        }
        isSyncing = true
        isAutomatic = trigger != .syncNow
        interrupted = false
        cancellation = SyncCancellation()
        changed()
        let started = ContinuousClock.now
        var result = await run()
        if result.status == .cancelled, !isStopping {
            result.message = SyncMessages.stoppedOnItsOwn(after: ContinuousClock.now - started)
        }
        settleRoles()
        isSyncing = false
        isStopping = false
        isAutomatic = false
        remember(result)
        record(result, trigger)
        for waiting in released { waiting.resume() }
        released = []
        changed()
        return result
    }

    func confirmDeletions(_ batch: DeletionBatch) async -> SyncResult {
        guard let client, !busy else { return SyncResult(status: .problem, message: SyncMessages.busy) }
        do {
            try client.confirmPendingDeletions(batchId: batch.id)
        } catch PscError.StaleDeletionBatch {
            // The files changed since: the next sync asks again with what is true now.
        } catch {
            return Self.failure(error)
        }
        return await sync()
    }

    /// Asks a running sync or sign-in to stop, and waits for PSC's safe stop. False when the wait ran out.
    @discardableResult func stop() async -> Bool {
        cancelConnect()
        guard isSyncing else { return true }
        isStopping = true
        cancellation.cancel()
        changed()
        let end = ContinuousClock.now + AppConfig.syncStopTimeout
        while isSyncing {
            if ContinuousClock.now >= end { return false }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return true
    }

    private func run() async -> SyncResult {
        if client == nil, let failed = await reconnect() { return failed }
        var (result, retry) = await syncOnce()
        if retry, !isStopping, !interrupted { (result, retry) = await syncOnce() }
        guard result.status == .done, !isStopping, !interrupted, copyWaiting() else { return result }
        // A second pass sends the new copies and lets them be renamed and deleted.
        await beforeSecondPass()
        let (second, _) = await syncOnce()
        if second.status == .needsConfirmation || second.status == .signInAgain { return second }
        if second.status == .done {
            result.report = second.report
            result.conflictsUnknown = second.conflictsUnknown
        }
        if copyWaiting() { result.message += " " + SyncMessages.copyHeld }
        return result
    }

    /// The sign-in is read here, before any hold.
    private func reconnect() async -> SyncResult? {
        guard let settings else { return SyncResult(status: .problem, message: SyncMessages.notConnected) }
        do {
            let new = try create(settings)
            if case .deviceCode = try await new.beginConnect(route: Self.route(settings)) {
                return SyncResult(status: .signInAgain, message: SyncMessages.signInAgain)
            }
            _ = try await new.completeConnect(response: Self.response(settings, createNew: false))
            client = new
            return nil
        } catch {
            return Self.failure(error)
        }
    }

    private func syncOnce() async -> (SyncResult, retry: Bool) {
        guard let client else { return (SyncResult(status: .problem, message: SyncMessages.busy), false) }
        if interrupted { return (SyncResult(status: .cancelled, message: SyncMessages.cancelled), false) }
        let deletedBefore = state.deleted ?? []
        let removedBefore = Set(removed().map(\.id))
        guard await notes.holdWrites() else {
            return (SyncResult(status: .problem, message: SyncMessages.saveFirst), false)
        }
        services.beginHold()
        let dates = editDates()
        var ownToSend = false
        if let dates { ownToSend = (try? await store.gate.writeInHold { dates.publish() }) ?? false }
        let datesBefore = dates?.stamps() ?? [:]
        let seen = copiesHere()
        let outcome: Result<SyncReport, any Error>
        do {
            let report = try await client.syncNow(budgetMs: nil, cancellation: cancellation)
            await afterSync()
            outcome = .success(report)
        } catch {
            outcome = .failure(error)
        }
        // What PSC changed among the dates files: the hold means nothing else did.
        let datesAfter = dates?.stamps() ?? [:]
        // After a failed or stopped sync too: some files may have arrived.
        if let dates { _ = try? await store.gate.writeInHold { dates.apply() } }
        services.endHold()
        var arrived = SyncArrived()
        if case .success(let report) = outcome {
            for conflict in report.conflicts {
                if conflict.path == AppConfig.syncExtraFile {
                    change { $0.rolesCopies = ($0.rolesCopies ?? []) + [conflict.copyPath] }
                } else if !EditDates.isDatesFile(conflict.path) {
                    arrived.conflicted[conflict.path] = conflict.copyPath
                }
            }
            if report.error == nil, Self.sawEverything(report), report.pendingDeletions.isEmpty {
                // Before the release: whatever is saved then is unsent again.
                change { $0.sent = true }
                guardDeletions(deletedBefore)
            }
        }
        for note in removed() where !removedBefore.contains(note.id) { arrived.removed[note.path] = note.id }
        arrived.putBack = { [weak self] id in _ = self?.putBack(id) }
        await notes.releaseWrites(arrived)
        await notes.refresh()

        switch outcome {
        case .failure(let error):
            return (Self.failure(error), false)
        case .success(var report):
            if let error = report.error {
                var failed = Self.failure(error)
                failed.report = report
                failed.askedToWait = failed.askedToWait ?? report.nextSuggestedSyncAt.flatMap(Self.date)
                let retry: Bool
                switch error {
                case .GuardUnavailable, .SyncInProgress, .StaleDeletionBatch: retry = true
                default: retry = false
                }
                return (failed, retry)
            }
            if Self.sawEverything(report), let seen { ConflictCopies(file: paths.syncCopies).remember(seen) }
            let waiting = conflicts()
            // The counts are of the person's files. Only dates files known to be among them come off.
            if let dates {
                let complete = Self.sawEverything(report) && report.pendingDeletions.isEmpty
                Self.leaveOutDates(
                    &report, sent: ownToSend && complete, own: "\(dates.device).json", datesBefore, datesAfter
                )
            }
            report.conflicts = (waiting ?? []).map { SyncConflict(path: $0.path, copyPath: $0.copyPath) }
            var result = SyncResult(status: .done, message: SyncMessages.summarize(report), report: report)
            result.conflictsUnknown = waiting == nil
            return (result, false)
        }
    }

    /// PSC gives totals only. This device's file is taken off what was sent when it was written for this sync,
    /// another device's off what was received or removed when it changed here. Conflicts and copies are left in.
    static func leaveOutDates(
        _ report: inout SyncReport, sent: Bool, own: String, _ before: [String: EditDates.Stamp],
        _ after: [String: EditDates.Stamp]
    ) {
        let conflicted = Set(report.conflicts.map(\.path))
        func other(_ name: String) -> Bool {
            name != own && !name.contains(AppConfig.syncCopyMark)
                && !conflicted.contains("\(AppConfig.syncDatesFolder)/\(name)")
        }
        let received = after.filter { other($0.key) && before[$0.key] != $0.value }.count
        let removed = before.keys.filter { other($0) && after[$0] == nil }.count
        func less(_ total: UInt64, _ count: Int) -> UInt64 { total - min(total, UInt64(count)) }
        report.uploaded = less(report.uploaded, sent ? 1 : 0)
        report.downloaded = less(report.downloaded, received)
        report.deleted = less(report.deleted, removed)
    }

    /// Nil when this device's ID cannot be kept: a new one each time would leave a file behind on every sync.
    private func editDates() -> EditDates? {
        if state.datesDevice == nil { change { $0.datesDevice = UUID().uuidString.lowercased() } }
        return state.datesDevice.map { EditDates(paths: paths, device: $0) }
    }

    static func failure(_ error: any Error) -> SyncResult {
        var result = plainFailure(error)
        switch error as? PscError {
        case .Offline, .ProviderError, .SyncInProgress, .GuardUnavailable, .StaleDeletionBatch, .Cancelled:
            result.fixesItself = true
        case .RateLimited(let seconds):
            result.fixesItself = true
            result.askedToWait = seconds.map { Date().addingTimeInterval(TimeInterval($0)) }
        default:
            break
        }
        return result
    }

    static func date(_ text: String) -> Date? {
        let format = ISO8601DateFormatter()
        if let date = format.date(from: text) { return date }
        format.formatOptions.insert(.withFractionalSeconds)
        return format.date(from: text)
    }

    private static func plainFailure(_ error: any Error) -> SyncResult {
        guard let error = error as? PscError else {
            return SyncResult(status: .problem, message: SyncMessages.failed)
        }
        switch error {
        case .ConfirmationRequired(let pending, let total, let batch):
            return SyncResult(
                status: .needsConfirmation, message: SyncMessages.describe(error),
                deletions: DeletionBatch(id: batch, count: pending, total: total))
        case .AuthExpired: return SyncResult(status: .signInAgain, message: SyncMessages.signInAgain)
        case .Cancelled: return SyncResult(status: .cancelled, message: SyncMessages.cancelled)
        default: return SyncResult(status: .problem, message: SyncMessages.describe(error))
        }
    }

    private func remember(_ result: SyncResult) {
        guard var settings else { return }
        if let report = result.report, result.status == .done, Self.sawEverything(report) {
            settings.lastSync = Date()
        }
        settings.lastResult = result.message
        self.settings = settings
        try? SyncFile.store(settings, to: paths.syncSettings)
    }

    // MARK: Disconnect

    /// Sends what is here first, so a removal is not undone by connecting again.
    func syncThenDisconnect(approve: (DeletionBatch) async -> Bool) async -> SyncResult {
        var result = await sync()
        while result.status == .needsConfirmation, let batch = result.deletions {
            guard await approve(batch) else {
                return SyncResult(status: .problem, message: "Nothing was removed. Sync did not finish.")
            }
            result = await confirmDeletions(batch)
        }
        if let why = Self.whyStillConnected(result) { return SyncResult(status: .problem, message: why) }
        return disconnect()
    }

    static func whyStillConnected(_ result: SyncResult) -> String? {
        guard result.status == .done, let report = result.report, Self.sawEverything(report) else {
            return "Still connected. \(result.message)"
        }
        if result.conflictsUnknown {
            return "Still connected, because conflicts could not be checked. \(result.message)"
        }
        if !report.conflicts.isEmpty {
            return "Still connected, so you can review the conflicts first. \(result.message)"
        }
        return nil
    }

    func disconnect() -> SyncResult {
        guard let settings else { return SyncResult(status: .done, message: "Not connected.") }
        guard !busy else { return SyncResult(status: .problem, message: SyncMessages.busy) }
        do {
            let current = try client ?? create(settings)
            try current.disconnect(keepLocalFiles: true)
        } catch {
            return Self.failure(error)
        }
        client = nil
        self.settings = nil
        // The decisions stay: the same files may be connected again.
        try? FileManager.default.removeItem(at: paths.syncSettings)
        try? FileManager.default.removeItem(at: paths.syncCopies)
        try? FileManager.default.removeItem(at: paths.syncState)
        try? FileManager.default.removeItem(at: paths.syncRolesBase)
        history.add(SyncEvent(time: now(), kind: "disconnect"))
        changed()
        return SyncResult(status: .done, message: "Disconnected. Your notes are still on this Mac.")
    }

    // MARK: Conflicts and holds

    /// Those still to decide, or nil when PSC's record could not be read.
    func conflicts() -> [Conflict]? {
        records().map(decisions.waiting)?.filter { $0.path != AppConfig.syncExtraFile }
    }

    /// A removal or rename made before the first sync would come back from the other side.
    var awaitsFirstSync: Bool {
        guard let settings else {
            return FileManager.default.fileExists(atPath: paths.syncSettings.path(percentEncoded: false))
        }
        return settings.lastSync == nil
    }

    /// Whether the note at `path` is a conflict copy that no sync has seen yet.
    func isHeld(_ path: String) -> Bool {
        guard let records = records() else { return path.localizedCaseInsensitiveContains(" (conflict ") }
        let copies = ConflictCopies(file: paths.syncCopies)
        return records.contains {
            $0.copyPath.caseInsensitiveCompare(path) == .orderedSame && copies.isHeld($0)
        }
    }

    private func holdReason(_ path: String, isFolder: Bool, deletion: Bool) -> String? {
        if awaitsFirstSync { return deletion ? SyncMessages.beforeDeletion : SyncMessages.beforeChange }
        guard settings != nil else { return nil }
        let held: Bool
        if isFolder {
            let inside = path.lowercased() + "/"
            guard let listed = try? store.search("") else { return SyncMessages.copyHeld }
            held = listed.contains { $0.meta.path.lowercased().hasPrefix(inside) && isHeld($0.meta.path) }
        } else {
            held = isHeld(path)
        }
        return held ? SyncMessages.copyHeld : nil
    }

    private var decisions: ConflictDecisions {
        ConflictDecisions(file: paths.syncDecisions, library: paths.library)
    }

    private func records() -> [Conflict]? {
        guard let settings else { return [] }
        do {
            let current = try client ?? create(settings)
            // Two writers of one dates file are joined by the app and are never a conflict to show (9.12).
            return ConflictDecisions.recorded(try current.listConflicts()).filter {
                !EditDates.isDatesFile($0.path)
            }
        } catch {
            return nil
        }
    }

    /// The recorded copies that are on disk now.
    private func copiesHere() -> [Conflict]? {
        records()?.filter { conflict in
            !conflict.pending
                && FileManager.default.fileExists(
                    atPath: paths.library.appending(path: conflict.copyPath).path(percentEncoded: false))
        }
    }

    private func copyWaiting() -> Bool {
        let copies = ConflictCopies(file: paths.syncCopies)
        return copiesHere()?.contains(where: copies.isHeld) ?? false
    }

    static func sawEverything(_ report: SyncReport) -> Bool {
        !report.incompleteListing && !report.staleFullReconcile
    }

    // MARK: PSC

    private func create(_ settings: SyncSettings) throws -> Psc {
        let config = Config(
            appId: AppConfig.syncAppID, appDisplayName: AppConfig.syncAppName,
            appFolderName: AppConfig.syncFolderName, appFormat: AppConfig.syncFormat,
            appVersion: AppConfig.appVersion, deviceLabel: settings.deviceLabel,
            localFolder: paths.library.path(percentEncoded: false),
            dataDir: paths.pscData.path(percentEncoded: false),
            providerClientIds: settings.sharedFolder == nil ? ["github": settings.clientId] : [:],
            settings: ConfigOverrides(
                maxFileSizeBytes: nil, githubMaxFileSizeBytes: nil, defaultSyncBudgetMs: budget,
                allowedExtensions: AppConfig.syncExtensions, ignoredNames: AppConfig.syncIgnoredNames,
                extraFilePath: AppConfig.syncExtraFile,
                extraFolderPath: AppConfig.syncDatesFolder))
        return try Psc(config: config, platformServices: services, fileCoordinator: store.files)
    }

    private static func route(_ settings: SyncSettings) -> Route {
        if settings.sharedFolder != nil { return .folder }
        return .gitHub(
            owner: settings.owner, repository: settings.repository,
            branch: settings.branch.isEmpty ? nil : settings.branch)
    }

    private static func response(_ settings: SyncSettings, createNew: Bool) -> ConnectResponse {
        if let folder = settings.sharedFolder {
            return createNew ? .initializeFolder(path: folder) : .folder(path: folder)
        }
        return createNew ? .initializeGitHub : .gitHub
    }
}

// MARK: - Automatic sync

extension SyncController {
    var state: SyncState { SyncFile.load(SyncState.self, from: paths.syncState) ?? SyncState() }

    func change(_ edit: (inout SyncState) -> Void) {
        var next = state
        edit(&next)
        try? SyncFile.store(next, to: paths.syncState)
    }

    var history: SyncHistory { SyncHistory(file: paths.syncHistory) }

    var hasUnsent: Bool { state.sent != true }

    var automatic: Bool { settings?.automatic != false }

    func noteChanged() {
        guard settings != nil else { return }
        if state.sent == true { change { $0.sent = false } }
        changedLocally()
    }

    func setAutomatic(_ on: Bool) {
        settings?.automatic = on
        if let settings { try? SyncFile.store(settings, to: paths.syncSettings) }
        if !on, isAutomatic { cancel() }
        changed()
    }

    /// Whether any automatic sync or check may start now. Leaving keeps only the waits a provider named.
    func mayStart(leaving: Bool = false) -> Bool {
        let state = self.state
        guard let settings, settings.automatic != false, settings.lastSync != nil, state.armed == true,
            !busy, state.needsSignIn != true, state.deletionsWaiting == nil, Self.canSync(paths)
        else { return false }
        if let until = state.waitUntil, until > now(), !leaving || state.waitNamed == true { return false }
        // Never between moving a folder and writing its role.
        // A record that cannot be read may be a move under way.
        do { return try store.readPendingMove() == nil } catch { return false }
    }

    var namedWait: Date? {
        guard state.waitNamed == true, let until = state.waitUntil, until > now() else { return nil }
        return until
    }

    /// The person's own action goes first: an automatic sync stops, and this returns once it has. The last upload
    /// cannot be stopped, so then the action waits for it to finish.
    func makeWay() async {
        guard isSyncing, isAutomatic else { return }
        interrupted = true
        cancel()
        await withCheckedContinuation { released.append($0) }
    }

    func cancel() { cancellation.cancel() }

    /// One small request: whether the other side changed. It holds nothing and writes nothing.
    func hasRemoteChanges() async -> Bool {
        if client == nil, let failed = await reconnect() {
            after(failed, .check)
            return false
        }
        do {
            switch try await client?.checkForChanges() {
            case .changed: return true
            case .rateLimited(let until):
                wait(until.flatMap(Self.date), named: true)
            default: break
            }
        } catch {
            after(Self.failure(error), .check)
        }
        return false
    }

    private func wait(_ until: Date?, named: Bool) {
        change {
            $0.failures = ($0.failures ?? 0) + 1
            let longer = AppConfig.autoRetryFirst * pow(2, Double(($0.failures ?? 1) - 1))
            $0.waitUntil = until ?? now().addingTimeInterval(min(longer, AppConfig.autoRetryLongest))
            $0.waitNamed = named && until != nil
        }
    }

    /// Keeps the record of one sync, then does what its result means for the next.
    private func record(_ result: SyncResult, _ trigger: SyncEvent.Trigger) {
        let report = result.report
        history.add(
            SyncEvent(
                time: now(), trigger: trigger, result: "\(result.status)", uploaded: report?.uploaded,
                downloaded: report?.downloaded, deleted: report?.deleted, renamed: report?.renamed,
                conflicts: report.map { $0.conflicts.count }))
        after(result, trigger)
    }

    private func after(_ result: SyncResult, _ trigger: SyncEvent.Trigger) {
        // Stopped by the person or their own action: nothing went wrong.
        if interrupted && result.status != .done { return }
        let quiet = trigger == .syncNow
        switch result.status {
        case .done:
            let complete = result.report.map(Self.sawEverything) ?? false
            change {
                $0.failures = nil
                $0.waitUntil = nil
                $0.waitNamed = nil
                $0.needsSignIn = nil
                $0.deletionsWaiting = nil
                $0.told = $0.told?.filter { $0.hasPrefix("conflict:") }
                if trigger == .syncNow, complete { $0.armed = true }
            }
        case .needsConfirmation:
            change { $0.deletionsWaiting = Int(result.deletions?.count ?? 0) }
        case .signInAgain:
            change { $0.needsSignIn = true }
            tell("signIn", quiet: quiet, title: "Sign in again", SyncMessages.signInAgain, .signIn)
        case .cancelled, .problem:
            wait(result.askedToWait, named: result.askedToWait != nil)
            if result.status == .problem, !result.fixesItself {
                tell("problem:" + result.message, quiet: quiet, title: "Sync", result.message, nil)
            }
        }
        announceConflicts(quiet: quiet)
    }

    /// Each problem is said once. After Sync now its own screen has already said it.
    private func tell(
        _ key: String, quiet: Bool, title: String, _ message: String, _ action: Notice.Action?
    ) {
        guard !(state.told ?? []).contains(key) else { return }
        change { $0.told = ($0.told ?? []) + [key] }
        if !quiet { notes.notice = Notice(kind: .warning, title: title, message: message, action: action) }
    }

    func announceConflicts(quiet: Bool = false) {
        let fresh = (conflicts() ?? []).map { "conflict:" + $0.copyPath }
            .filter { !(state.told ?? []).contains($0) }
        guard !fresh.isEmpty else { return }
        change { $0.told = ($0.told ?? []) + fresh }
        // The open note's own message says more, and also offers Review.
        if !quiet, notes.notice?.action != .review {
            notes.notice = Notice(
                kind: .warning, title: "Sync", message: SyncMessages.bothKept, action: .review)
        }
    }

    // MARK: Deletions

    func noteDeleted(_ path: String, _ hash: String) {
        history.add(SyncEvent(time: now(), kind: "delete"))
        guard settings != nil else { return }
        change { $0.deleted = ($0.deleted ?? []) + [.init(path: path, hash: hash)] }
    }

    func noteRestored(_ path: String) {
        history.add(SyncEvent(time: now(), kind: "restore"))
        change { $0.deleted?.removeAll { $0.path == path } }
    }

    /// A note deleted here that is back, unchanged, after the sync that should have sent the deletion is kept, and
    /// automatic sync goes off on this Mac (9.10).
    private func guardDeletions(_ sent: [SyncState.Deleted]) {
        guard !sent.isEmpty else { return }
        let back = sent.contains { store.hash(at: $0.path) == $0.hash }
        change { $0.deleted?.removeAll { sent.contains($0) } }
        guard back else { return }
        setAutomatic(false)
        notes.notice = Notice(kind: .error, title: "Sync", message: SyncMessages.cameBack)
    }

    /// Notes removed here because they were deleted elsewhere, newest first.
    func removed() -> [RemovedNote] {
        (try? current()?.listRemovedNotes()) ?? []
    }

    /// Back where it was, as an ordinary new note with the same bytes. Nil when done, else what to tell.
    func restoreRemoved(_ id: String) async -> String? {
        await makeWay()
        if let failed = putBack(id) { return failed }
        await notes.refresh()
        return nil
    }

    private func putBack(_ id: String) -> String? {
        do {
            guard let psc = try current(),
                let note = try psc.listRemovedNotes().first(where: { $0.id == id }),
                let data = try psc.readRemovedNote(id: id)
            else { return SyncMessages.removedGone }
            if FileManager.default.fileExists(
                atPath: paths.library.appending(path: note.path).path(percentEncoded: false))
            {
                return SyncMessages.nameTaken(note.path)
            }
            try store.restoreRemoved(note.path, data: data)
            noteRestored(note.path)
            // Listed again only until the next sync; the list already hides it while the same bytes are there.
            try? psc.forgetRemovedNote(id: id)
        } catch is LibraryBusy {
            return SyncMessages.busy
        } catch {
            return SyncMessages.restoreFailed
        }
        return nil
    }

    func forgetRemoved(_ id: String) async -> String? {
        await makeWay()
        do {
            try current()?.forgetRemovedNote(id: id)
        } catch {
            return Self.failure(error).message
        }
        history.add(SyncEvent(time: now(), kind: "delete"))
        return nil
    }

    private func current() throws -> Psc? {
        if let client { return client }
        guard let settings else { return nil }
        return try create(settings)
    }

    // MARK: Roles

    /// Puts this device's own role changes on top of the shared file, once the copy has been sent (9.7). A file
    /// that cannot be read whole is left alone, and so is its copy.
    private func settleRoles() {
        var remaining: [String] = []
        for copy in state.rolesCopies ?? [] {
            let file = paths.library.appending(path: copy)
            guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { continue }
            let held = isHeld(copy)
            guard !held, let mine = try? LibraryRoles.whole(text: String(contentsOf: file, encoding: .utf8)),
                let shared = try? LibraryRoles.whole(text: store.readRoles())
            else {
                remaining.append(copy)
                continue
            }
            let base =
                (try? LibraryRoles.whole(text: String(contentsOf: paths.syncRolesBase, encoding: .utf8)))
                ?? LibraryRoles()
            let merged = RolesMerge.merged(base: base, mine: mine, shared: shared)
            do {
                if merged != shared { try store.saveRoles(merged.text()) }
                try store.gate.write { try FileManager.default.removeItem(at: file) }
            } catch {
                remaining.append(copy)
            }
        }
        change { $0.rolesCopies = remaining.isEmpty ? nil : remaining }
        // What both sides now agree on.
        if remaining.isEmpty, !hasUnsent, let text = try? store.readRoles() {
            try? Data(text.utf8).write(to: paths.syncRolesBase, options: .atomic)
        }
        notes.rereadRoles()
    }
}
