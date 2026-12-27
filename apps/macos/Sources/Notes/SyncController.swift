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
            answer.yield(SyncResult(status: .cancelled, message: "Sign-in cancelled."))
            answer.finish()
        }
        Task {
            let result = await self.performConnect(
                wanted, createNew: createNew, attempt: attempt, showCode: showCode)
            answer.yield(result)
            answer.finish()
        }
        var result = SyncResult(status: .cancelled, message: "Sign-in cancelled.")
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
            return SyncResult(status: .done, message: "Connected. Press Sync now to send your notes.")
        } catch {
            return Self.failure(error)
        }
    }

    // MARK: Sync

    func sync() async -> SyncResult {
        guard settings != nil else { return SyncResult(status: .problem, message: SyncMessages.notConnected) }
        guard !busy else { return SyncResult(status: .problem, message: SyncMessages.busy) }
        guard Self.canSync(paths) else {
            return SyncResult(status: .problem, message: SyncMessages.unsupportedPlace)
        }
        isSyncing = true
        cancellation = SyncCancellation()
        changed()
        let started = ContinuousClock.now
        var result = await run()
        if result.status == .cancelled, !isStopping {
            result.message = SyncMessages.stoppedOnItsOwn(after: ContinuousClock.now - started)
        }
        isSyncing = false
        isStopping = false
        remember(result)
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
        if retry, !isStopping { (result, retry) = await syncOnce() }
        guard result.status == .done, !isStopping, copyWaiting() else { return result }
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
        guard await notes.holdWrites() else {
            return (SyncResult(status: .problem, message: SyncMessages.saveFirst), false)
        }
        services.beginHold()
        let seen = copiesHere()
        let outcome: Result<SyncReport, any Error>
        do {
            let report = try await client.syncNow(budgetMs: nil, cancellation: cancellation)
            await afterSync()
            outcome = .success(report)
        } catch {
            outcome = .failure(error)
        }
        services.endHold()
        await notes.releaseWrites()
        await notes.refresh()

        switch outcome {
        case .failure(let error):
            return (Self.failure(error), false)
        case .success(var report):
            if let error = report.error {
                var failed = Self.failure(error)
                failed.report = report
                let retry: Bool
                switch error {
                case .GuardUnavailable, .SyncInProgress, .StaleDeletionBatch: retry = true
                default: retry = false
                }
                return (failed, retry)
            }
            if Self.sawEverything(report), let seen { ConflictCopies(file: paths.syncCopies).remember(seen) }
            let waiting = conflicts()
            report.conflicts = (waiting ?? []).map { SyncConflict(path: $0.path, copyPath: $0.copyPath) }
            var result = SyncResult(status: .done, message: SyncMessages.summarize(report), report: report)
            result.conflictsUnknown = waiting == nil
            return (result, false)
        }
    }

    static func failure(_ error: any Error) -> SyncResult {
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
        changed()
        return SyncResult(status: .done, message: "Disconnected. Your notes are still on this Mac.")
    }

    // MARK: Conflicts and holds

    /// Those still to decide, or nil when PSC's record could not be read.
    func conflicts() -> [Conflict]? { records().map(decisions.waiting) }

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
            return ConflictDecisions.recorded(try current.listConflicts())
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
                allowedExtensions: AppConfig.syncExtensions, ignoredNames: AppConfig.syncIgnoredNames))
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
