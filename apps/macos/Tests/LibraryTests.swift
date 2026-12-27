import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// Automated tests with the real note library (the Rust core) in a throwaway folder
// and a stand-in page. They prove what reaches the disk; the page's own handling
// of text is tested in editor/test/library.cjs.

@MainActor
struct Folder {
    let root: URL
    let paths: AppPaths

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(
            path: "commonplace-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        paths = try AppPaths(root: root)
    }

    func remove() { try? FileManager.default.removeItem(at: root) }

    func file(_ name: String) -> URL { paths.library.appending(path: name) }

    func bytes(_ name: String) -> Data? { try? Data(contentsOf: file(name)) }
}

@MainActor
private func real(_ folder: Folder) throws -> (NotesModel, FakePage, NoteStore) {
    let store = try NoteStore(paths: folder.paths)
    let page = FakePage()
    let model = NotesModel(store: store, page: page, places: MemoryPlaces())
    page.model = model
    return (model, page, store)
}

@MainActor
struct LibraryTests {
    @Test func deletingSeveralNotesTakesOnlyThoseAndUndoBringsBackTheirExactBytes() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let (model, _, _) = try real(folder)
        // No id line: the library knows these only by where they are.
        let files = ["One.md": "first\r\nnote\r\n", "Two.md": "second note\n", "Kept.md": "not selected\n"]
        for (name, text) in files { try Data(text.utf8).write(to: folder.file(name)) }
        await model.start()
        let ids = model.notes.filter { $0.meta.title != "Kept" }.map(\.meta.id)
        #expect(ids.count == 2)
        await model.deleteNotes(ids)
        #expect(folder.bytes("One.md") == nil)
        #expect(folder.bytes("Two.md") == nil)
        #expect(folder.bytes("Kept.md") == Data("not selected\n".utf8))
        await model.undoDelete()
        for (name, text) in files { #expect(folder.bytes(name) == Data(text.utf8)) }
        #expect(model.notes.count == 3)
    }

    @Test func aRolesFileWithBytesThatAreNotTextIsLeftAsItIs() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let (model, _, _) = try real(folder)
        let name = "\(AppConfig.appFolder)/\(AppConfig.rolesFile)"
        try FileManager.default.createDirectory(
            at: folder.file(AppConfig.appFolder), withIntermediateDirectories: true)
        let damaged = Data("{\"Tr".utf8) + Data([0xFF]) + Data("vel\": \"binder\"}".utf8)
        try damaged.write(to: folder.file(name))
        await model.start()
        await model.createBook(named: "Japan", under: "Travel")
        #expect(folder.bytes(name) == damaged)
        #expect(model.notice?.title == "The notebook was not created")
    }

    // MARK: Exact bytes

    nonisolated static let bodies: [(name: String, text: String)] = [
        ("LF", "one\ntwo\nthree\n"),
        ("CRLF", "one\r\ntwo\r\nthree\r\n"),
        ("mixed endings", "one\r\ntwo\nthree\rfour\r\n"),
        ("BOM", "\u{FEFF}starts with a byte order mark\r\nsecond\r\n"),
        ("emoji", "family 👩🏽‍💻 and flags 🇳🇿 and 🧑‍🧑‍🧒\n"),
        ("combining", "e\u{0301} versus \u{00E9}, and a\u{030A}\u{0323}\n"),
        ("empty", ""),
        ("no final newline", "last line has no break"),
        (
            "one megabyte",
            String(repeating: "A line of ordinary words, long enough to count.\r\n", count: 21_800)
        ),
    ]

    @Test(arguments: bodies)
    func anEditedNoteIsWrittenWithExactlyTheTextThePageHolds(_ example: (name: String, text: String))
        async throws
    {
        let folder = try Folder()
        defer { folder.remove() }
        let (model, page, store) = try real(folder)
        let made = try store.create(title: "Exact")
        await model.start()
        await model.openNote(made.meta.id)
        page.type(example.text)
        // Typing nothing at all leaves the note untouched.
        let expected = made.text + example.text
        let outcome = await model.save()
        #expect(outcome == (example.text.isEmpty ? .clean : .saved))
        #expect(folder.bytes(made.meta.path) == Data(expected.utf8), "\(example.name)")
        // And it reads back the same.
        #expect(try store.read(made.meta.id).text.utf8.elementsEqual(expected.utf8))
    }

    @Test(arguments: bodies)
    func aNoteThatIsOnlyOpenedAndClosedIsNeverTouched(_ example: (name: String, text: String)) async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let (model, _, store) = try real(folder)
        let file = folder.file("Untouched.md")
        let original = Data(example.text.utf8)
        try original.write(to: file)
        let date = Date(timeIntervalSince1970: 1_600_000_000)
        try FileManager.default.setAttributes(
            [.modificationDate: date], ofItemAtPath: file.path(percentEncoded: false))
        await model.start()
        guard let id = model.notes.first?.meta.id else {
            Issue.record("not listed: \(example.name)")
            return
        }
        await model.openNote(id)
        #expect(await model.prepareToQuit())
        _ = store
        #expect(folder.bytes("Untouched.md") == original, "\(example.name)")
        let kept =
            try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[
                .modificationDate] as? Date
        #expect(kept == date, "\(example.name)")
    }

    @Test func theIdLineTheCoreAddsComesBackToThePage() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let (model, page, _) = try real(folder)
        try Data("Imported without an id\r\n".utf8).write(to: folder.file("Imported.md"))
        await model.start()
        await model.openNote(model.notes[0].meta.id)
        page.type("more")
        await model.save()
        let onDisk = String(decoding: folder.bytes("Imported.md") ?? Data(), as: UTF8.self)
        #expect(onDisk.hasPrefix("---"))
        #expect(onDisk.hasSuffix("Imported without an id\r\nmore"))
        #expect(page.savedTexts.last! == onDisk)
    }

    // MARK: Quit and reopen

    @Test func typedTextSurvivesQuitAndRelaunch() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        do {
            let (model, page, store) = try real(folder)
            let made = try store.create(title: "Remember")
            await model.start()
            await model.openNote(made.meta.id)
            page.type("remember the milk")
            #expect(await model.prepareToQuit())
        }
        let (model, page, _) = try real(folder)
        await model.start()
        #expect(model.notes.count == 1)
        await model.openNote(model.notes[0].meta.id)
        #expect(page.text.hasSuffix("remember the milk"))
    }

    @Test func looksSurviveQuitAndRelaunch() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let json = "{\"format\":1,\"app\":{},\"notes\":{}}"
        do {
            let (model, page, store) = try real(folder)
            let made = try store.create(title: "Looks")
            await model.start()
            await model.openNote(made.meta.id)
            page.looks = json
            model.pageLooksChanged(session: page.session!)
            #expect(await model.prepareToQuit())
        }
        let (model, page, _) = try real(folder)
        await model.start()
        await model.openNote(model.notes[0].meta.id)
        #expect(page.openRequests.last?.looks == json)
    }

    @Test func aPictureIsKeptWithAReadableNumberedNameAndReadBack() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let (model, page, store) = try real(folder)
        let made = try store.create(title: "Pictures")
        await model.start()
        await model.openNote(made.meta.id)
        let bytes = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        model.pageAttach(
            AttachRequest(session: page.session!, request: 1, name: "Holiday photo.png", data: bytes))
        model.pageAttach(
            AttachRequest(session: page.session!, request: 2, name: "holiday photo.PNG", data: Data([9])))
        await model.idle()
        let links = page.attachedReplies.compactMap(\.link)
        #expect(links.count == 2)
        #expect(Set(links).count == 2)
        #expect(links[0].hasPrefix("attachments/Holiday%20photo"))
        #expect(try store.readAttachment("attachments/Holiday photo.png") == bytes)
    }

    @Test func pictureNamesThatLeaveTheFolderAreReducedToAPlainNameInside() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let (_, _, store) = try real(folder)
        let made = try store.create(title: "Names")
        for name in ["../escape.png", "a/../../b.png", "/etc/passwd.png", "..\\up.png"] {
            let kept = try store.addAttachment(name: name, bytes: Data([1]), noteID: made.meta.id)
            #expect(kept.path.hasPrefix("attachments/"), "\(name)")
            #expect(!kept.path.dropFirst("attachments/".count).contains("/"), "\(name)")
            #expect(!kept.path.contains(".."), "\(name)")
            #expect(folder.bytes(kept.path) == Data([1]), "\(name)")
        }
        // Nothing was written next to the library.
        #expect(
            !FileManager.default.fileExists(
                atPath: folder.root.appending(path: "escape.png").path(percentEncoded: false)))
        #expect(
            !FileManager.default.fileExists(
                atPath: folder.root.appending(path: "b.png").path(percentEncoded: false)))
        for name in ["", "x\0.png", ".png"] {
            if let kept = try? store.addAttachment(name: name, bytes: Data([1]), noteID: made.meta.id) {
                #expect(kept.path.hasPrefix("attachments/"), "\(name)")
            }
        }
        for path in ["../x", "attachments/../../x", "/etc/passwd", "attachments\\x", ""] {
            #expect(throws: (any Error).self, "\(path)") { try store.readAttachment(path) }
        }
        #expect(throws: (any Error).self) { try store.readAttachment("attachments/missing.png") }
    }

    @Test func aPictureOfTheWrongTypeOrSizeIsRefused() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let (_, _, store) = try real(folder)
        let made = try store.create(title: "Limits")
        #expect(throws: (any Error).self) {
            try store.addAttachment(name: "run.sh", bytes: Data([1]), noteID: made.meta.id)
        }
        #expect(throws: (any Error).self) {
            try store.addAttachment(
                name: "huge.png", bytes: Data(count: 11 * 1024 * 1024), noteID: made.meta.id)
        }
    }

    @Test func aLinkInAttachmentsIsNeverFollowedOutOfTheFolder() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let (_, _, store) = try real(folder)
        let secret = folder.root.appending(path: "secret.txt")
        try Data("secret".utf8).write(to: secret)
        let attachments = folder.paths.library.appending(path: "attachments", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: attachments.appending(path: "link.png"), withDestinationURL: secret)
        #expect(throws: (any Error).self) { try store.readAttachment("attachments/link.png") }
    }

    // MARK: Starter notes

    @Test func starterNotesAreAddedOnlyWhenTheLibraryIsFirstCreated() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        let first = try EvaluationLibrary.open(folder.paths)
        let made = try first.search("")
        #expect(made.count == StarterNotes.all.count)
        #expect(made.map(\.meta.title).sorted() == StarterNotes.all.map(\.title).sorted())
        // Removing every note does not bring them back.
        for hit in made { _ = try first.delete(hit.meta.id) }
        let again = try EvaluationLibrary.open(folder.paths)
        #expect(try again.search("").isEmpty)
    }

    @Test func anExistingLibraryIsNeverGivenStarterNotes() async throws {
        let folder = try Folder()
        defer { folder.remove() }
        try FileManager.default.createDirectory(at: folder.paths.library, withIntermediateDirectories: true)
        try Data("mine\n".utf8).write(to: folder.file("Mine.md"))
        let store = try EvaluationLibrary.open(folder.paths)
        #expect(try store.search("").map(\.meta.title) == ["Mine"])
    }

    // MARK: Which library

    @Test func theEvaluationLibraryIsInItsOwnFolder() throws {
        let support = URL(filePath: "/tmp/support-test", directoryHint: .isDirectory)
        let paths = try AppPaths.evaluation(environment: [:], applicationSupport: support)
        #expect(paths.root.lastPathComponent == "Commonplace Evaluation")
        #expect(AppConfig.otherFolderNames.contains(paths.root.lastPathComponent) == false)
    }

    @Test(arguments: [
        "/Users/someone/Library/Application Support/Commonplace",
        "/Users/someone/Library/Application Support/Commonplace M1 Preview",
        "/Users/someone/Library/Application Support/commonplace",
        "/Users/someone/Library/Application Support/COMMONPLACE M1 PREVIEW/Library",
        "/Users/someone/Library/Application Support/Commonplace/Library/notes/..",
        "/tmp/anything/Commonplace/State",
    ])
    func noWayOfNamingAnotherBuildsFolderIsAccepted(_ path: String) {
        #expect(throws: AppPaths.Failure.otherLibrary) {
            try AppPaths(root: URL(filePath: path, directoryHint: .isDirectory))
        }
        #expect(throws: AppPaths.Failure.otherLibrary) {
            try AppPaths.evaluation(environment: [AppConfig.dataDirectoryVariable: path])
        }
    }

    @Test func aLinkToAnotherBuildsFolderIsRefusedToo() throws {
        let folder = try Folder()
        defer { folder.remove() }
        let other = folder.root.appending(path: "Commonplace", directoryHint: .isDirectory)
        // The name is only in the target: the link itself is innocent.
        let target = FileManager.default.temporaryDirectory.appending(
            path: "target-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        _ = target
        let innocent = FileManager.default.temporaryDirectory.appending(path: "innocent-\(UUID().uuidString)")
        try FileManager.default.createSymbolicLink(at: innocent, withDestinationURL: other)
        defer { try? FileManager.default.removeItem(at: innocent) }
        #expect(throws: AppPaths.Failure.otherLibrary) { try AppPaths(root: innocent) }
    }

    @Test func anotherFolderForTestingIsAccepted() throws {
        let paths = try AppPaths.evaluation(environment: [
            AppConfig.dataDirectoryVariable: "/tmp/commonplace-uitest-1"
        ])
        #expect(paths.root.lastPathComponent == "commonplace-uitest-1")
        #expect(paths.library.lastPathComponent == "Library")
    }
}

@MainActor
struct AddressTests {
    @Test(arguments: [
        ("commonplace-attachment://library/attachments/a.png", "attachments/a.png"),
        ("commonplace-attachment://library/attachments/a%20b.png", "attachments/a b.png"),
        ("commonplace-attachment://library/Attachments/sub/x.jpg", "Attachments/sub/x.jpg"),
    ])
    func aPlainAttachmentPathIsAccepted(_ address: String, _ path: String) {
        #expect(AttachmentAddress.path(for: URL(string: address)!) == path)
    }

    @Test(arguments: [
        "commonplace-attachment://library/attachments/../State/x.png",
        "commonplace-attachment://library/attachments/%2e%2e/x.png",
        "commonplace-attachment://library/attachments/..%2fx.png",
        "commonplace-attachment://library/attachments/a%5Cb.png",
        "commonplace-attachment://library/attachments//x.png",
        "commonplace-attachment://library/Library/note.md",
        "commonplace-attachment://library/attachments",
        "commonplace-attachment://library/",
        "commonplace-attachment://elsewhere/attachments/a.png",
        "https://library/attachments/a.png",
        "file:///etc/passwd",
        "commonplace-attachment:attachments/a.png",
    ])
    func anythingElseIsRefused(_ address: String) {
        #expect(AttachmentAddress.path(for: URL(string: address)!) == nil)
    }

    @Test func theKindOfFileComesFromItsName() {
        #expect(AttachmentAddress.mimeType(for: "attachments/a.png") == "image/png")
        #expect(AttachmentAddress.mimeType(for: "attachments/a.PDF") == "application/pdf")
        #expect(AttachmentAddress.mimeType(for: "attachments/a.nope") == "application/octet-stream")
    }
}

@MainActor
struct DateGroupTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }

    /// The grouping is the core's (these expectations are the ones the Swift code it replaced was held to).
    private func group(_ notes: [NoteHit], pinned: [String] = [], now: Date) -> [NoteGroup] {
        groupNotes(
            notes: notes, pinned: pinned, nowMs: Int64(now.timeIntervalSince1970 * 1000),
            utcOffsetSeconds: Int64(calendar.timeZone.secondsFromGMT(for: now)))
    }

    @Test func pinnedNotesComeFirstInPinOrderAndAreNotRepeated() {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
        let notes = [
            hit("today", daysAgo: 0, from: now), hit("three", daysAgo: 3, from: now),
            hit("old", daysAgo: 40, from: now),
        ]
        let groups = group(notes, pinned: ["old", "today", "missing"], now: now)
        #expect(groups.map { $0.title(now: now, calendar: calendar) } == ["Pinned", "Previous 7 Days"])
        #expect(groups.map { $0.notes.map(\.meta.id) } == [["old", "today"], ["three"]])
    }

    private func hit(_ id: String, daysAgo: Int, from now: Date) -> NoteHit {
        let date = now.addingTimeInterval(-Double(daysAgo) * 86_400 - 60)
        let meta = NoteMeta(
            id: id, path: "\(id).md", title: id, modifiedMs: Int64(date.timeIntervalSince1970 * 1000),
            hasStableId: true)
        return NoteHit(meta: meta, preview: id)
    }

    @Test func notesFallIntoTheSidebarsGroupsNewestFirst() {
        // Midday, so "a day ago" is always the day before.
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
        let notes = [
            hit("today", daysAgo: 0, from: now), hit("yesterday", daysAgo: 1, from: now),
            hit("three", daysAgo: 3, from: now), hit("seven", daysAgo: 7, from: now),
            hit("eight", daysAgo: 8, from: now), hit("thirty", daysAgo: 30, from: now),
            hit("old", daysAgo: 31, from: now), hit("older", daysAgo: 400, from: now),
        ]
        let groups = group(notes, now: now)
        #expect(
            groups.map { $0.title(now: now, calendar: calendar) } == [
                "Today", "Yesterday", "Previous 7 Days", "Previous 30 Days", "November", "November 2025",
            ])
        #expect(
            groups.map { $0.notes.map(\.meta.id) } == [
                ["today"], ["yesterday"], ["three", "seven"], ["eight", "thirty"], ["old"], ["older"],
            ])
    }

    @Test func aDateInTheFutureCountsAsToday() {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
        #expect(
            group([hit("soon", daysAgo: -3, from: now)], now: now).map {
                $0.title(now: now, calendar: calendar)
            }
                == ["Today"])
    }

    @Test func noNotesMeansNoGroups() {
        #expect(group([], now: Date()).isEmpty)
    }
}

@MainActor
struct SpeedTests {
    /// A measurement with a generous limit, so a real slowdown fails: listing and searching 1,000 notes.
    @Test func listingAndSearchingAThousandNotesIsQuick() throws {
        let folder = try Folder()
        defer { folder.remove() }
        let store = try NoteStore(paths: folder.paths)
        for number in 0..<1000 {
            let made = try store.create(title: "Note \(number)")
            _ = try store.save(
                made.meta.id, text: made.text + "Some words about topic\(number % 50) and more.\n",
                baseHash: made.hash)
        }
        let clock = ContinuousClock()
        var all: [NoteHit] = []
        var some: [NoteHit] = []
        let list = try clock.measure { all = try store.search("") }
        let found = try clock.measure { some = try store.search("topic7") }
        #expect(all.count == 1000)
        #expect(some.count == 20)
        print("1000 notes: list \(list), search \(found)")
        #expect(list < .seconds(2))
        #expect(found < .seconds(2))
    }
}
