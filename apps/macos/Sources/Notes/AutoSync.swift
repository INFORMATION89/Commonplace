import Foundation
import Observation

/// When an automatic sync happens (docs/specs/SYNC_CONTRACT.md section 9). It only decides and asks
/// `SyncController`. Nothing here waits on a timer of its own: the app calls `tick` once a second, and a test moves
/// the clock and calls it.
@MainActor @Observable final class AutoSync {
    @ObservationIgnored let sync: SyncController
    /// A half-typed title, an open dialog: a sync the check asks for waits for these.
    @ObservationIgnored var personBusy: () async -> Bool = { false }

    /// "Checking for newer notes" is showing.
    private(set) var isChecking = false

    @ObservationIgnored private var checkAsked = false
    @ObservationIgnored private var checkWants = false
    @ObservationIgnored private var changeDue: Date?
    @ObservationIgnored private var unsentSince: Date?
    @ObservationIgnored private var lastTyped = Date.distantPast
    @ObservationIgnored private var lastCheck = Date.distantPast
    @ObservationIgnored private var lastStart = Date.distantPast
    @ObservationIgnored private var working = false

    init(sync: SyncController) {
        self.sync = sync
        sync.changedLocally = { [weak self] in
            guard let self else { return }
            self.changeDue = self.sync.now().addingTimeInterval(AppConfig.autoAfterChange)
            if self.unsentSince == nil { self.unsentSince = self.sync.now() }
        }
    }

    func typed() { lastTyped = sync.now() }

    /// The app opened or came to the front, or the connection came back.
    func checkNow() async {
        checkAsked = true
        await tick()
    }

    /// Does whatever is due.
    func tick() async {
        guard !working, sync.mayStart() else { return }
        working = true
        defer {
            working = false
            isChecking = false
        }
        let time = sync.now()
        if !sync.hasUnsent {
            unsentSince = nil
            changeDue = nil
        } else if unsentSince == nil {
            // Left unsent by an earlier run.
            unsentSince = .distantPast
        }
        if checkAsked || time.timeIntervalSince(lastCheck) >= AppConfig.autoCheckEvery {
            let first = checkAsked
            checkAsked = false
            lastCheck = time
            isChecking = first || isChecking
            if await sync.hasRemoteChanges() { checkWants = true }
            if let since = unsentSince, time.timeIntervalSince(since) >= AppConfig.autoUnsentLongest {
                checkWants = true
            }
        }
        let after = changeDue.map { time >= $0 } ?? false
        var asked = checkWants && time.timeIntervalSince(lastTyped) >= AppConfig.autoTypingPause
        guard after || asked, time.timeIntervalSince(lastStart) >= AppConfig.autoStartGap, sync.mayStart()
        else { return }
        // Asked only now: answering can ask the page, which is not for every tick of a wait.
        if asked, await personBusy() {
            asked = false
            guard after else { return }
        }
        // The answer took a turn, in which something else may have begun.
        guard sync.mayStart() else { return }
        lastStart = time
        let trigger: SyncEvent.Trigger = asked ? .check : .afterChange
        checkWants = false
        changeDue = nil
        unsentSince = nil
        isChecking = trigger == .check
        _ = await sync.sync(trigger)
    }

    /// Quitting, or the Mac going to sleep: one last sync when something is unsent. It returns when the sync ends
    /// or when `limit` does, whichever is first.
    func leaving(limit: @escaping @MainActor () async -> Void) async {
        guard sync.mayStart(leaving: true), sync.hasUnsent else { return }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            var finished = false
            let finish = {
                guard !finished else { return }
                finished = true
                done.resume()
            }
            Task {
                _ = await self.sync.sync(.leaving)
                finish()
            }
            Task {
                await limit()
                if !finished { self.sync.cancel() }
                finish()
            }
        }
    }
}
