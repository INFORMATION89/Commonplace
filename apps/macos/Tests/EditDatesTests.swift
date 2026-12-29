import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

/// The last edited dates that travel with sync (contract 9.12).
@Suite(.serialized) @MainActor struct EditDatesTests {
    private let old = Date(timeIntervalSince1970: 1_600_000_000)
    private let later = Date(timeIntervalSince1970: 1_650_000_000)

    private func date(_ device: Device, _ name: String) throws -> Date {
        let path = device.file(name).path(percentEncoded: false)
        return try #require(
            try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)
    }

    private func set(_ date: Date, _ device: Device, _ name: String) throws {
        try FileManager.default.setAttributes(
            [.modificationDate: date], ofItemAtPath: device.file(name).path(percentEncoded: false))
    }

    private func write(_ device: Device, _ name: String, _ text: String, _ edited: Date) throws {
        try device.write(name, text)
        try set(edited, device, name)
    }

    private func datesFiles(_ device: Device) -> [String] {
        let folder = device.file(AppConfig.syncDatesFolder).path(percentEncoded: false)
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted()
    }

    private func moved(_ result: SyncResult) throws -> UInt64 {
        let report = try #require(result.report)
        return UInt64(report.uploaded + report.downloaded + report.deleted + report.renamed)
    }

    @Test func aReceivedNoteKeepsItsDateInTheListSearchAndInfo() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try write(first, "Old.md", "old\n", old)
        try write(first, "Newer.md", "newer\n", later)
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(try date(second, "Old.md") == old)
        #expect(try date(second, "Newer.md") == later)
        #expect(try second.store.search("").map(\.meta.title) == ["Newer", "Old"])
        try await second.openTitled("Old")
        #expect(second.notes.openModified == old)
    }

    @Test func aRenamedNoteKeepsItsDate() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try write(first, "Idea.md", "start\n", old)
        try await first.syncApproving()
        try await second.syncApproving()
        try FileManager.default.moveItem(at: first.file("Idea.md"), to: first.file("Renamed.md"))
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(try date(second, "Renamed.md") == old)
    }

    @Test func aNoteEditedThereGetsTheNewDateAndItsOpenViewFollows() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try write(first, "Idea.md", "start\n", old)
        try await first.syncApproving()
        try await second.syncApproving()
        try await first.openTitled("Idea")
        try write(second, "Idea.md", "changed there\n", later)
        try await second.syncApproving()
        try await first.syncApproving()
        #expect(try date(first, "Idea.md") == later)
        #expect(first.notes.openModified == later)
        // Its next save still works.
        first.type("and here\n")
        #expect(await first.notes.save() == .saved)
        #expect(first.read("Idea.md")?.hasSuffix("changed there\nand here\n") == true)
        #expect(first.copyName == nil)
    }

    /// Both already have the note, the second with the time it arrived, as after a sync without this rule.
    @Test func notesFromBeforeTheRuleGetTheEarlierDateOnTheFirstSync() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try write(first, "Idea.md", "same\n", old)
        try write(second, "Idea.md", "same\n", later)
        try await second.openTitled("Idea")
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(try date(second, "Idea.md") == old)
        #expect(second.notes.openModified == old)
        try await first.syncApproving()
        #expect(try date(first, "Idea.md") == old)
    }

    @Test func aDamagedOrNewerFileIsIgnoredAndLeftAsItIs() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        let damaged = "\(AppConfig.syncDatesFolder)/damaged.json"
        let newer = "\(AppConfig.syncDatesFolder)/newer.json"
        try first.write(damaged, "not json")
        try first.write(newer, #"{"format":2,"edited":{}}"#)
        try write(first, "Idea.md", "start\n", old)
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(try date(second, "Idea.md") == old)
        #expect(second.read(damaged) == "not json")
        #expect(second.read(newer) == #"{"format":2,"edited":{}}"#)
    }

    @Test func aDateInTheFutureIsIgnored() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try write(first, "Idea.md", "start\n", old)
        let hash = Digest.hex(Data("start\n".utf8))
        try first.write(
            "\(AppConfig.syncDatesFolder)/wrong.json",
            #"{"format":1,"edited":{"\#(hash)":"2999-01-01T00:00:00Z"}}"#)
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(try date(second, "Idea.md") == old)
    }

    @Test func aDeviceRebuildsItsOwnDamagedFileAndKeepsOnlyNotesThatAreHere() async throws {
        let world = try World()
        let (first, _) = try await world.pair()
        try write(first, "Idea.md", "start\n", old)
        try await first.syncApproving()
        let own = try #require(datesFiles(first).first)
        let path = "\(AppConfig.syncDatesFolder)/\(own)"
        try first.write(path, "not json")
        try await first.syncApproving()
        #expect(first.read(path)?.contains(Digest.hex(Data("start\n".utf8))) == true)
        try write(first, "Idea.md", "edited\n", later)
        try await first.syncApproving()
        #expect(first.read(path)?.contains(Digest.hex(Data("start\n".utf8))) == false)
        #expect(first.read(path)?.contains(Digest.hex(Data("edited\n".utf8))) == true)
    }

    @Test func textAndBytesAreNeverTouched() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        let exact = Data(
            "\u{FEFF}---\r\nid: 11111111-1111-4111-8111-111111111111\r\nextra: kept\r\n---\r\nbody\r\n".utf8)
        try exact.write(to: first.file("Exact.md"))
        try set(old, first, "Exact.md")
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(try date(second, "Exact.md") == old)
        #expect(try Data(contentsOf: first.file("Exact.md")) == exact)
        #expect(try Data(contentsOf: second.file("Exact.md")) == exact)
    }

    @Test func aSyncThatOnlySetsDatesSendsNothingOnTheNext() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try write(first, "Idea.md", "start\n", old)
        try await first.syncApproving()
        try await second.syncApproving()
        #expect(try date(second, "Idea.md") == old)
        #expect(!second.sync.hasUnsent)
        #expect(try moved(try await second.syncApproving()) == 0)
    }

    @Test func twoDevicesWithNothingToSendChangeNothing() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try write(first, "Idea.md", "start\n", old)
        try write(second, "Other.md", "other\n", later)
        for device in [first, second, first, second] { try await device.syncApproving() }
        #expect(datesFiles(first).count == 2)
        let shared = try world.sharedFiles().map { try Data(contentsOf: world.shared.appending(path: $0)) }
        for device in [first, second, first, second] {
            #expect(try moved(try await device.syncApproving()) == 0)
        }
        #expect(
            try world.sharedFiles().map { try Data(contentsOf: world.shared.appending(path: $0)) } == shared)
    }

    /// Two writers of one file: a copied Mac or a restored backup.
    @Test func aConflictCopyOfADatesFileIsJoinedAndNeverShown() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        let shared = "\(AppConfig.syncDatesFolder)/twin.json"
        func contents(_ hash: String) -> String {
            #"{"format":1,"edited":{"\#(hash)":"2020-01-01T00:00:00Z"}}"#
        }
        try first.write(shared, contents("aaaa"))
        try await first.syncApproving()
        try await second.syncApproving()
        try first.write(shared, contents("bbbb"))
        try second.write(shared, contents("cccc"))
        try await first.syncApproving()
        let result = try await second.syncApproving()
        #expect(result.report?.conflicts == [])
        #expect(second.sync.conflicts() == [])
        try await second.syncApproving()
        try await first.syncApproving()
        #expect(datesFiles(second).filter { $0.contains(AppConfig.syncCopyMark) } == [])
        #expect(first.read(shared)?.contains("bbbb") == true)
        #expect(first.read(shared)?.contains("cccc") == true)
    }

    private func dates(_ device: Device) throws -> EditDates {
        let name = try #require(datesFiles(device).first)
        return EditDates(paths: device.paths, device: String(name.dropLast(".json".count)))
    }

    @Test func nothingChangedMeansNoWorkAndAStoppedSyncIsMadeUp() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try write(first, "Idea.md", "start\n", old)
        for device in [first, second, first, second] { try await device.syncApproving() }
        let dates = try dates(second)
        #expect(!dates.publish())
        #expect(!dates.apply())
        // As after a quit between a note's arrival and its date.
        try set(later, second, "Idea.md")
        #expect(dates.apply())
        #expect(try date(second, "Idea.md") == old)
    }

    @Test func aDateThatCouldNotBeSetIsSetByTheNextSync() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try write(first, "Idea.md", "same\n", old)
        try write(second, "Idea.md", "same\n", later)
        try await first.syncApproving()
        let file = second.file("Idea.md").path(percentEncoded: false)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file)
        try await second.syncApproving()
        #expect(try date(second, "Idea.md") == later)
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file)
        try await second.syncApproving()
        #expect(try date(second, "Idea.md") == old)
    }

    @Test func aCopyIsKeptWhenItsDatesCouldNotBeWritten() async throws {
        let world = try World()
        let (first, _) = try await world.pair()
        let original = "\(AppConfig.syncDatesFolder)/twin.json"
        let copy = "\(AppConfig.syncDatesFolder)/twin\(AppConfig.syncCopyMark)1).json"
        try first.write(original, #"{"format":1,"edited":{"aaaa":"2022-01-01T00:00:00Z"}}"#)
        try first.write(copy, #"{"format":1,"edited":{"aaaa":"2020-01-01T00:00:00Z"}}"#)
        let file = first.file(original).path(percentEncoded: false)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file) }
        _ = EditDates(paths: first.paths, device: "mine").apply()
        #expect(first.read(copy) != nil)
    }

    @Test func aFilePutInPlaceOfTheOneReadNeverGetsItsDate() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Idea.md")
        try Data("read\n".utf8).write(to: file)
        _ = try NoteStore.setFileDate(
            "Idea.md", in: folder, old, ifHash: Digest.hex(Data("read\n".utf8)),
            beforeSetting: { try? Data("another app's\n".utf8).write(to: file, options: .atomic) })
        let found = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))
        #expect(try #require(found[.modificationDate] as? Date) > later)
    }

    @Test func theCountsLeaveOutDatesFiles() async throws {
        let world = try World()
        let (first, second) = try await world.pair()
        try write(first, "Idea.md", "start\n", old)
        let sent = try await first.syncApproving()
        #expect(sent.message.hasPrefix("Sent 1, received 0,"), "\(sent.message)")
        let received = try await second.syncApproving()
        #expect(received.message.hasPrefix("Sent 0, received 1,"), "\(received.message)")
        try write(first, "Idea.md", "edited\n", later)
        let again = try await first.syncApproving()
        #expect(again.message.hasPrefix("Sent 1,"), "\(again.message)")
    }

    @Test func disconnectingDropsTheDeviceID() async throws {
        let world = try World()
        let (first, _) = try await world.pair()
        try write(first, "Idea.md", "start\n", old)
        try await first.syncApproving()
        let before = datesFiles(first)
        #expect(before.count == 1)
        #expect(first.sync.disconnect().status == .done)
        await world.connect(first, "Windows PC", createNew: false)
        try write(first, "Idea.md", "again\n", later)
        try await first.syncApproving()
        #expect(datesFiles(first).count == 2)
    }
}
