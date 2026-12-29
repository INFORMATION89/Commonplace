import CommonplaceCore
import Foundation
@preconcurrency import PSC
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Automatic sync (docs/specs/SYNC_CONTRACT.md section 9), by the rows of 9.11 that apply to the Mac. Folder route,
// a clock the tests move, and hooks in place of waiting.

@MainActor private final class Clock {
    var time = Date(timeIntervalSince1970: 1_800_000_000)
    func pass(_ seconds: TimeInterval) { time += seconds }
}

/// A device that has finished its first Sync now, with automatic sync on the test's clock.
@MainActor private struct Auto {
    let device: Device
    let auto: AutoSync
    let clock = Clock()

    init(_ device: Device) {
        self.device = device
        auto = AutoSync(sync: device.sync)
        device.sync.now = { [clock] in clock.time }
        device.notes.typed = { [auto] in auto.typed() }
    }

    var syncs: Int { device.sync.history.events.filter { $0.kind == "sync" }.count }

    /// The check, then whatever it asks for.
    func checkLater() async {
        clock.pass(AppConfig.autoCheckEvery)
        await auto.tick()
    }
}

/// Two connected devices holding the same eight fillers and "Idea", both past their first Sync now.
@MainActor private func armed() async throws -> (World, Auto, Auto) {
    let world = try World()
    let (first, second) = try await world.pair()
    try world.fill(first)
    try first.write("Idea.md", "start\n")
    try await first.syncApproving()
    try await second.syncApproving()
    return (world, Auto(first), Auto(second))
}

@MainActor private func edit(_ device: Device, _ title: String, to text: String) async throws {
    let id = try #require(await device.id(title))
    let note = try device.store.read(id)
    _ = try device.store.save(id, text: text, baseHash: note.hash)
}

@Suite(.serialized) @MainActor struct AutoSyncTests {
    // MARK: When it syncs

    @Test func connectAndWaitWithoutSyncNowSendsNothing() async throws {
        let world = try World()
        let device = try world.start("a")
        await world.connect(device, "Mac", createNew: true)
        let run = Auto(device)
        _ = try device.store.create(title: "New", folder: "")
        let shared = world.sharedFiles()
        await run.auto.checkNow()
        for _ in 0..<5 { await run.checkLater() }
        await run.auto.leaving {}
        #expect(run.syncs == 0)
        #expect(world.sharedFiles() == shared)
    }

    @Test func aChangeGoesThirtySecondsLaterAndAtMostOnceAMinute() async throws {
        let (world, first, _) = try await armed()
        defer { withExtendedLifetime(world) {} }
        // Holds back what a check asks for, so only the change's own timer is seen.
        first.auto.personBusy = { true }
        await first.auto.tick()
        let start = first.syncs
        try await edit(first.device, "Idea", to: "one\n")
        first.clock.pass(AppConfig.autoAfterChange - 1)
        await first.auto.tick()
        #expect(first.syncs == start)
        first.clock.pass(1)
        await first.auto.tick()
        #expect(first.syncs == start + 1)
        try await edit(first.device, "Idea", to: "two\n")
        first.clock.pass(AppConfig.autoAfterChange)
        await first.auto.tick()
        #expect(first.syncs == start + 1)
        first.clock.pass(AppConfig.autoStartGap)
        await first.auto.tick()
        #expect(first.syncs == start + 2)
    }

    @Test func aSyncTheCheckAsksForWaitsForTypingAndAnOpenQuestion() async throws {
        let (world, _, second) = try await armed()
        defer { withExtendedLifetime(world) {} }
        var busy = true
        second.auto.personBusy = { busy }
        second.auto.typed()
        second.clock.pass(AppConfig.autoTypingPause - 1)
        await second.auto.checkNow()
        #expect(second.syncs == 1)
        second.clock.pass(1)
        await second.auto.tick()
        #expect(second.syncs == 1)
        busy = false
        await second.auto.tick()
        #expect(second.syncs == 2)
    }

    @Test func switchedOffNothingIsCheckedOrSent() async throws {
        let (world, first, _) = try await armed()
        defer { withExtendedLifetime(world) {} }
        first.device.sync.setAutomatic(false)
        try await edit(first.device, "Idea", to: "kept here\n")
        let before = first.syncs
        await first.auto.checkNow()
        await first.checkLater()
        await first.auto.leaving {}
        #expect(first.syncs == before)
    }

    @Test func whenGitHubAsksForAWaitNothingIsSentAndNotesKeepSaving() async throws {
        let (world, first, _) = try await armed()
        defer { withExtendedLifetime(world) {} }
        let until = first.clock.time.addingTimeInterval(600)
        first.device.sync.change {
            $0.waitUntil = until
            $0.waitNamed = true
        }
        try await edit(first.device, "Idea", to: "while waiting\n")
        let shared = world.sharedFiles()
        let before = first.syncs
        await first.auto.checkNow()
        await first.checkLater()
        await first.auto.leaving {}
        let asked = await first.device.sync.sync()
        #expect(asked.message == SyncMessages.providerWait(until))
        #expect(first.syncs == before)
        #expect(world.sharedFiles() == shared)
        #expect(first.device.read("Idea.md")?.hasSuffix("while waiting\n") == true)
        first.clock.pass(600)
        await first.auto.tick()
        #expect(first.syncs == before + 1)
    }

    // MARK: Two devices

    @Test func theSameNoteEditedOnBothKeepsBothAndOffersReview() async throws {
        let (world, first, second) = try await armed()
        defer { withExtendedLifetime(world) {} }
        try await edit(first.device, "Idea", to: "from the first\n")
        try await edit(second.device, "Idea", to: "from the second\n")
        await first.auto.checkNow()
        await second.auto.checkNow()
        let texts = second.device.names().compactMap { second.device.read($0) }
        #expect(
            texts.contains { $0.hasSuffix("from the first\n") }
                && texts.contains { $0.hasSuffix("from the second\n") })
        #expect(second.device.notes.notice?.action == .review)
    }

    @Test func anEditWinsOverADeleteOnTheOtherDevice() async throws {
        let (world, first, second) = try await armed()
        defer { withExtendedLifetime(world) {} }
        try await first.device.remove("Idea")
        try await edit(second.device, "Idea", to: "still wanted\n")
        await first.auto.checkNow()
        await second.auto.checkNow()
        first.clock.pass(AppConfig.autoStartGap)
        await first.auto.checkNow()
        #expect(first.device.read("Idea.md")?.hasSuffix("still wanted\n") == true)
        #expect(second.device.read("Idea.md")?.hasSuffix("still wanted\n") == true)
    }

    @Test func aNoteDeletedElsewhereIsRestoredFromRemovedBySync() async throws {
        let (world, first, second) = try await armed()
        defer { withExtendedLifetime(world) {} }
        try await first.device.remove("Idea")
        await first.auto.checkNow()
        await second.auto.checkNow()
        #expect(second.device.read("Idea.md") == nil)
        let entry = try #require(second.device.sync.removed().first)
        #expect(entry.path == "Idea.md")
        try second.device.write("Idea.md", "something else\n")
        #expect(await second.device.sync.restoreRemoved(entry.id) == SyncMessages.nameTaken("Idea.md"))
        #expect(second.device.sync.removed().count == 1)
        try FileManager.default.removeItem(at: second.device.file("Idea.md"))
        #expect(await second.device.sync.restoreRemoved(entry.id) == nil)
        #expect(second.device.read("Idea.md") == "start\n")
        #expect(second.device.sync.removed().isEmpty)
    }

    @Test func typingWhileASyncStartsByItselfIsKept() async throws {
        let (world, first, second) = try await armed()
        defer { withExtendedLifetime(world) {} }
        try await edit(first.device, "Idea", to: "from the first\n")
        await first.auto.checkNow()
        try await second.device.openTitled("Idea")
        second.device.sync.afterSync = {
            second.device.type("typed meanwhile\n")
            _ = await second.device.notes.save()
        }
        await second.auto.checkNow()
        #expect(second.device.page.text.hasSuffix("start\ntyped meanwhile\n"))
        let texts = second.device.names().compactMap { second.device.read($0) }
        #expect(texts.contains { $0.hasSuffix("from the first\n") })
        #expect(texts.contains { $0.hasSuffix("start\ntyped meanwhile\n") })
    }

    @Test(arguments: [true, false]) func aDeleteOrRenameWhileASyncRunsGoesFirst(deletes: Bool) async throws {
        let (world, first, _) = try await armed()
        defer { withExtendedLifetime(world) {} }
        let id = try #require(await first.device.id("Filler 1"))
        try await edit(first.device, "Idea", to: "changed\n")
        let latch = Latch()
        first.device.sync.afterSync = { await latch.wait() }
        let running = Task { await first.auto.checkNow() }
        await until { latch.reached }
        let action = Task {
            if deletes {
                await first.device.notes.deleteNotes([id])
            } else {
                await first.device.notes.openNote(id)
                await first.device.title("Renamed")
            }
        }
        await until { first.device.sync.isInterrupted }
        latch.open()
        await action.value
        await running.value
        #expect(first.device.read("Filler 1.md") == nil)
        if !deletes { #expect(first.device.read("Renamed.md") == "1\n") }
        #expect(first.device.notes.notice?.title != NotesModel.busyTitle)
    }

    @Test func manyDeletionsPauseAutomaticSyncAndEditsTravelAfterTheAnswer() async throws {
        let world = try World()
        let (a, b) = try await world.pair()
        for index in 1...70 { try a.write("Note \(index).md", "\(index)\n") }
        try await a.syncApproving()
        try await b.syncApproving()
        let (first, second) = (Auto(a), Auto(b))
        for index in 1...60 { try await a.remove("Note \(index)") }
        await first.auto.checkNow()
        #expect(a.sync.state.deletionsWaiting == 60)
        let asked = await a.sync.sync()
        #expect(await a.sync.confirmDeletions(try #require(asked.deletions)).status == .done)
        try await edit(b, "Note 70", to: "edited on the other\n")
        await second.auto.checkNow()
        #expect(b.sync.state.deletionsWaiting == 60)
        #expect(b.names().count == 70)
        let syncs = second.syncs
        await second.checkLater()
        #expect(second.syncs == syncs)
        let waiting = await b.sync.sync()
        #expect(await b.sync.confirmDeletions(try #require(waiting.deletions)).status == .done)
        #expect(b.sync.state.deletionsWaiting == nil)
        try await a.syncApproving()
        #expect(a.read("Note 70.md")?.hasSuffix("edited on the other\n") == true)
    }

    @Test func aSectionOnOneAndANotebookOnTheOtherBothArrive() async throws {
        let (world, first, second) = try await armed()
        defer { withExtendedLifetime(world) {} }
        try first.device.store.saveRoles(LibraryRoles(roles: ["Work": .binder]).text())
        try second.device.store.saveRoles(LibraryRoles(roles: ["Diary": .book]).text())
        await first.auto.checkNow()
        await second.auto.checkNow()
        // The merged file is a change of the second device's own: it goes after the usual 30 seconds.
        second.clock.pass(AppConfig.autoStartGap)
        await second.auto.tick()
        first.clock.pass(AppConfig.autoStartGap)
        await first.auto.checkNow()
        let both = LibraryRoles(roles: ["Work": .binder, "Diary": .book])
        for device in [first.device, second.device] {
            #expect(try LibraryRoles(text: device.store.readRoles()) == both)
        }
        #expect(second.device.sync.conflicts()?.isEmpty == true)
        #expect(world.sharedFiles().allSatisfy { !RolesMerge.isCopy($0) })
    }

    @Test func aDeletedNoteThatComesBackIsKeptAndAutomaticSyncGoesOff() async throws {
        let (world, first, _) = try await armed()
        defer { withExtendedLifetime(world) {} }
        try await first.device.remove("Idea")
        try first.device.write("Idea.md", "start\n")
        await first.auto.checkNow()
        #expect(first.device.read("Idea.md") == "start\n")
        #expect(!first.device.sync.automatic)
        #expect(first.device.notes.notice?.message == SyncMessages.cameBack)
    }

    // MARK: From the safety review

    @Test func looksTakenByTheTitleCheckAreStillSaved() async throws {
        let world = try World()
        defer { withExtendedLifetime(world) {} }
        let device = try world.start("a")
        try device.write("Idea.md", "start\n")
        try await device.openTitled("Idea")
        let session = try #require(device.page.session)
        device.page.looks = #"{"version":1,"notes":{"x":{"widths":{"a":1}}}}"#
        device.notes.pageLooksChanged(session: session)
        #expect(await device.notes.titleIsHalfTyped() == false)
        #expect(await device.notes.save().isSafe)
        #expect(try device.store.readLooks().text.contains("widths"))
    }

    @Test func thePageIsAskedOnlyWhenASyncWouldStart() async throws {
        let (world, first, second) = try await armed()
        defer { withExtendedLifetime(world) {} }
        try await edit(first.device, "Idea", to: "one\n")
        await first.auto.checkNow()
        try await edit(second.device, "Filler 1", to: "two\n")
        await second.auto.checkNow()
        var asked = 0
        first.auto.personBusy = {
            asked += 1
            return true
        }
        // The other side changed, but a sync has only just started: nothing is asked while that gap lasts.
        await first.auto.checkNow()
        await first.auto.tick()
        #expect(asked == 0)
        first.clock.pass(AppConfig.autoStartGap)
        await first.auto.tick()
        #expect(asked == 1)
    }

    @Test(arguments: ["sticky", "tint", "appearance", "binder color"])
    func aChangeToDetailsDuringASyncGoesFirst(action: String) async throws {
        let (world, first, _) = try await armed()
        defer { withExtendedLifetime(world) {} }
        let notes = first.device.notes
        let id = try #require(await first.device.id("Filler 1"))
        try first.device.write("Binder/Inside.md", "inside\n")
        await notes.refresh()
        try await edit(first.device, "Idea", to: "changed\n")
        let latch = Latch()
        first.device.sync.afterSync = { await latch.wait() }
        let running = Task { await first.auto.checkNow() }
        await until { latch.reached }
        let change = Task {
            switch action {
            case "sticky": await notes.setSticky(id, true)
            case "tint": await notes.setTint("red", of: id)
            case "appearance": _ = await notes.setAppearance(BookAppearance(), book: "Binder")
            default: _ = await notes.setBinderColor(nil, binder: "Binder")
            }
        }
        await until { first.device.sync.isInterrupted }
        latch.open()
        await change.value
        await running.value
        #expect(notes.notice?.title != NotesModel.busyTitle)
        #expect(notes.notice?.kind != .error)
    }

    @Test(arguments: [false, true]) func aNoteDeletedElsewhereWhileTypingKeepsItsName(taken: Bool)
        async throws
    {
        let (world, first, second) = try await armed()
        defer { withExtendedLifetime(world) {} }
        try await second.device.openTitled("Idea")
        try await first.device.remove("Idea")
        try await first.device.syncApproving()
        second.device.sync.afterSync = {
            second.device.type("typed during the sync\n")
            _ = await second.device.notes.save()
            if taken { try? second.device.write("Idea.md", "another\n") }
        }
        await second.auto.checkNow()
        let typed = second.device.names().filter {
            second.device.read($0)?.hasSuffix("typed during the sync\n") == true
        }
        if taken {
            #expect(second.device.read("Idea.md") == "another\n")
            #expect(typed.count == 1 && typed != ["Idea.md"])
            #expect(second.device.notes.notice?.message.contains("was left as it is") == true)
        } else {
            #expect(typed == ["Idea.md"])
            #expect(second.device.sync.removed().isEmpty)
        }
    }

    @Test func aMoveRecordThatCannotBeReadHoldsSync() async throws {
        let (world, first, _) = try await armed()
        defer { withExtendedLifetime(world) {} }
        #expect(first.device.sync.mayStart())
        try FileManager.default.createDirectory(
            at: first.device.paths.state.appending(path: AppConfig.pendingMoveFile),
            withIntermediateDirectories: true)
        #expect(!first.device.sync.mayStart())
    }

    // MARK: Quitting

    @Test func quittingSendsWhatIsUnsentAndQuitNowDoesNotWait() async throws {
        let (world, first, _) = try await armed()
        defer { withExtendedLifetime(world) {} }
        try await edit(first.device, "Idea", to: "before quitting\n")
        let latch = Latch()
        first.device.sync.afterSync = { await latch.wait() }
        // The limit ends at once, as Quit Now does: this returns while the sync is still running.
        await first.auto.leaving { await until { latch.reached } }
        #expect(first.device.sync.isSyncing)
        #expect(first.device.read("Idea.md")?.hasSuffix("before quitting\n") == true)
        latch.open()
        await until { !first.device.sync.isSyncing }
        let before = first.syncs
        await first.auto.leaving {}
        #expect(first.syncs == before + (first.device.sync.hasUnsent ? 1 : 0))
    }
}

extension Device {
    /// The person finished typing a new title.
    func title(_ name: String) async {
        page.typedTitle = name
        notes.pageTitled(session: page.session ?? "")
        await until { read("\(name).md") != nil }
    }
}
